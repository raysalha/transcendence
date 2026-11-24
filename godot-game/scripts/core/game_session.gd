extends Node
class_name GameSession

# Owns authoritative state, turn lifecycle and events for both game hosts.
# Focused rule helpers operate on this state through the same request API.

signal state_changed
signal dice_rolled(player_number: int, result: int, kind: String, parts: Array)
signal player_moved(player_number: int, spaces_visited: Array, finished: bool)
signal path_choice_required(player_number: int, options: Array)
signal encounter_required(player_number: int, encounter: Dictionary)
signal event_message(message: String)
signal turn_changed(current_player: int, current_turn: int)
signal game_over(players: Array)
signal players_updated
signal minigame_started(minigame: String, state: Dictionary)
signal minigame_state_updated(state: Dictionary)
signal minigame_finished(results: Array)

const DiceRules = preload("res://scripts/core/session_dice.gd")
const MovementRules = preload("res://scripts/core/session_movement.gd")
const EncounterRules = preload("res://scripts/core/session_encounters.gd")
const ItemRules = preload("res://scripts/core/session_items.gd")

const PLAYER_COUNT := GameProtocol.PLAYER_COUNT
const STAR_COST := GameProtocol.STAR_COST
const MUSHROOM_BONUS := GameProtocol.MUSHROOM_BONUS
const MAX_ITEMS := GameProtocol.MAX_ITEMS
const MAX_TURNS := GameProtocol.MAX_TURNS
const ITEM_DEFINITIONS := GameProtocol.ITEM_DEFINITIONS
const SHOP_ITEMS := GameProtocol.SHOP_ITEMS
const BOO_STAR_COST := GameProtocol.BOO_STAR_COST

enum Phase { IDLE, AWAITING_ROLL, AWAITING_MOVE, AWAITING_PATH_CHOICE, AWAITING_ENCOUNTER, AWAITING_END_TURN, MINIGAME }

var board_map: BoardMap
var map_id: String = MapCatalog.DEFAULT_MAP_ID
var rng: GameRNG

var players: Array[PlayerState] = []
var current_player: int = 0
var current_turn: int = 1
var max_turns: int = 20

var dice_roll: int = 0
var last_roll_kind: String = "ROLL"
var last_roll_parts: Array[int] = []
var _last_roll_was_cursed: bool = false

var turn_in_progress: bool = false
var game_over_state: bool = false
var game_started: bool = false

# Match reporting. The dedicated server sends this once at game over.
var game_id: String = ""
var room_id: String = ""
var started_at: float = 0.0
var ended_at: float = 0.0
var _minigame_results: Array = []
var _minigame_round: int = 0

var star_space_id: int = 4
var bank_coins: int = 0

var phase: Phase = Phase.IDLE
var pending_path_choice: Dictionary = {}
var pending_encounter: Dictionary = {}

# Movement state for resumable movement
var _steps_visited: Array[int] = []
var _steps_moved_count: int = 0
var _last_roll_value: int = 0
# True when an encounter interrupted dice movement. Gold Pipe encounters happen
# before the roll, so after resolving they return to AWAITING_ROLL instead.
var _encounter_resumes_movement: bool = true

# Bots are driven by tick(). The host (dedicated server or the offline game)
# calls it every frame; the delay keeps their turns readable instead of
# resolving the whole game in one frame.
const BOT_ACTION_DELAY := 0.7
var bot_action_delay: float = BOT_ACTION_DELAY
var _bot_timer: float = 0.0
var _bot_pacing_delay: float = 0.0

# The dedicated server holds bot turns while clients display event messages.
# Offline play already pauses its host while the client timeline is busy.
var message_hold_enabled := false
var _message_hold: float = 0.0
var _bank_pause_remaining: float = 0.0

# The online host enables deadlines; offline play can wait indefinitely.
var decision_timeout: float = 0.0
var _decision_elapsed: float = 0.0
var _decision_key: String = ""

var current_minigame: MinigameSession = null
var current_minigame_id := ""
var minigame_active := false
var _round_minigame_pending := false
var _minigame_deck: Array = []

const MINIGAME_ROTATION := ["speed_hockey", "pushy_penguins", "leaf_leap", "coin_scramble", "button_mash"]

func _init() -> void:
	board_map = BoardMap.new()
	set_map(MapCatalog.DEFAULT_MAP_ID)
	rng = GameRNG.new()
	event_message.connect(_on_event_message)

	players.clear()
	for i in range(PLAYER_COUNT):
		var p := PlayerState.new()
		p.player_number = i + 1
		p.player_name = "Player %d" % (i + 1)
		p.character_id = i + 1
		p.space_id = 0
		p.coins = 10
		p.stars = 0
		players.append(p)


func set_map(value: String) -> bool:
	var definition := MapCatalog.get_definition(value)
	if definition.is_empty():
		return false
	if not board_map.load_from_file(str(definition.json_path)):
		return false
	map_id = str(definition.id)
	return true


func start_game(player_configs: Array = []) -> void:
	if game_started:
		return
	game_id = "%d-%d" % [int(Time.get_unix_time_from_system() * 1000.0), rng.randi_range(100000, 999999)]
	started_at = Time.get_unix_time_from_system()
	ended_at = 0.0
	_minigame_results = []
	_minigame_round = 0
	_minigame_deck.clear()
	if player_configs.size() == PLAYER_COUNT:
		for i in range(PLAYER_COUNT):
			var cfg = player_configs[i]
			var p = players[i]
			p.player_name = cfg.get("name", p.player_name)
			p.character_id = int(cfg.get("characterId", p.character_id))
			p.is_bot = bool(cfg.get("isBot", false))
			p.bot_difficulty = int(cfg.get("botDifficulty", 1))
			if cfg.has("userId"):
				p.user_id = str(cfg.get("userId"))

	if board_map.star_allowed.size() > 0:
		star_space_id = int(board_map.star_allowed[0])
		for id in board_map.star_allowed:
			var space = board_map.get_space_by_id(int(id))
			if space != null and space.get("type") != "bank":
				star_space_id = int(id)
				break
	else:
		star_space_id = 4

	game_started = true
	current_player = 0
	current_turn = 1
	game_over_state = false
	turn_in_progress = false
	bank_coins = 0
	_bank_pause_remaining = 0.0
	phase = Phase.AWAITING_ROLL
	players_updated.emit()
	state_changed.emit()
	turn_changed.emit(current_player, current_turn)


func get_current_player() -> PlayerState:
	if current_player >= 0 and current_player < players.size():
		return players[current_player]
	return null


# Shared guard for client requests: active game, matching player and phase,
# plus an optional expected encounter kind.
func can_request(player_number: int, required_phase: int, encounter_kind: String = "") -> bool:
	if game_over_state or not game_started or minigame_active:
		return false
	if current_player + 1 != player_number:
		return false
	if phase != required_phase:
		return false
	if not encounter_kind.is_empty() and str(pending_encounter.get("kind", "")) != encounter_kind:
		return false
	return true


# Advances bot turns. Safe to call every frame for human turns too
# it does nothing until a bot owns the turn.
func tick(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	if not game_started or game_over_state:
		_bot_timer = 0.0
		return

	if minigame_active and current_minigame:
		# Retain the simulation during finished callbacks that release the session's reference.
		var minigame := current_minigame
		minigame.tick(delta)
		return

	if _message_hold > 0.0:
		_message_hold = maxf(0.0, _message_hold - delta)
		return

	if phase == Phase.AWAITING_ENCOUNTER and str(pending_encounter.get("kind", "")) == "bank":
		_bank_pause_remaining -= delta
		if _bank_pause_remaining <= 0.0:
			_bank_pause_remaining = 0.0
			MovementRules.resume_after_bank(self, get_current_player())
		return

	var player := get_current_player()
	if player == null:
		return
	if not _is_automated(player):
		_bot_timer = 0.0
		var key := "%d:%d:%d" % [current_turn, current_player, phase]
		if key != _decision_key:
			_decision_key = key
			_decision_elapsed = 0.0
		_decision_elapsed += delta
		if decision_timeout > 0.0 and _decision_elapsed >= decision_timeout:
			_decision_elapsed = 0.0
			_take_bot_action(player)
		return

	_bot_timer += delta
	if _bot_timer < bot_action_delay + _bot_pacing_delay:
		return
	_bot_timer = 0.0
	_bot_pacing_delay = 0.0
	_take_bot_action(player)


# The movement rules call this after a player lands on the bank while passing.
# The short hold lets clients finish the coin feedback before walking again.
func enter_bank_pause(_player: PlayerState, _space_id: int) -> void:
	_bank_pause_remaining = GameProtocol.BANK_PAUSE_DURATION
	_bot_timer = 0.0
	_bot_pacing_delay = 0.0


func _is_automated(player: PlayerState) -> bool:
	return player.is_bot or not player.connected


# Messages are broadcast immediately; this pause keeps the host from advancing
# a bot turn before clients have finished reading them.
func _on_event_message(_message: String) -> void:
	if not message_hold_enabled:
		return
	_message_hold = GameProtocol.EVENT_MESSAGE_DURATION
	_bot_timer = 0.0
	_decision_elapsed = 0.0


func set_player_connected(player_number: int, connected: bool) -> void:
	if player_number < 1 or player_number > players.size():
		return
	var player := players[player_number - 1]
	player.connected = connected
	if current_minigame:
		current_minigame.set_player_automated(player_number - 1, _is_automated(player))
	_bot_timer = 0.0
	_decision_elapsed = 0.0
	players_updated.emit()


func _take_bot_action(player: PlayerState) -> void:
	match phase:
		Phase.AWAITING_ROLL:
			var item := BotPolicy.choose_item_to_use(player, turn_in_progress, rng)
			if item != "":
				request_use_item(player.player_number, item)
				if phase != Phase.AWAITING_ROLL:
					return
			if player.pending_dice_mode == "custom":
				request_roll(player.player_number, rng.randi_range(1, GameProtocol.DICE_MAX))
			else:
				request_roll(player.player_number)
		Phase.AWAITING_MOVE:
			request_move(player.player_number)
		Phase.AWAITING_PATH_CHOICE:
			var options: Array = pending_path_choice.get("options", [])
			var choice := BotPolicy.choose_path(options, rng, player, self)
			if choice >= 0:
				request_choose_path(player.player_number, choice)
		Phase.AWAITING_ENCOUNTER:
			_resolve_bot_encounter()
		Phase.AWAITING_END_TURN:
			request_end_turn(player.player_number)


func _resolve_bot_encounter() -> void:
	var player = get_current_player()
	if player == null:
		return

	match pending_encounter.get("kind", ""):
		"star":
			if BotPolicy.should_buy_star(player):
				request_buy_star(player.player_number)
			else:
				request_leave_star(player.player_number)
		"shop":
			var item := BotPolicy.choose_shop_item(player, rng)
			if item != "":
				request_buy_item(player.player_number, item)
			request_leave_shop(player.player_number)
		"boo":
			var decision := BotPolicy.choose_boo_decision(player, players, rng)
			if decision.is_empty():
				request_leave_boo(player.player_number)
			else:
				request_boo_steal(player.player_number, str(decision.get("action", "")), int(decision.get("target", -1)))
		_:
			_clear_encounter_and_resume(player)


func request_roll(player_number: int, custom_value: int = -1, _mode: String = "") -> void:
	DiceRules.request_roll(self, player_number, custom_value, _mode)


func request_move(player_number: int) -> void:
	MovementRules.request_move(self, player_number)


func request_choose_path(player_number: int, space_id: int) -> void:
	MovementRules.request_choose_path(self, player_number, space_id)


func request_buy_star(player_number: int) -> void:
	EncounterRules.request_buy_star(self, player_number)


func request_leave_star(player_number: int) -> void:
	EncounterRules.request_leave_star(self, player_number)


func request_buy_item(player_number: int, item_name: String) -> void:
	EncounterRules.request_buy_item(self, player_number, item_name)


func request_leave_shop(player_number: int) -> void:
	EncounterRules.request_leave_shop(self, player_number)


func request_boo_steal(player_number: int, action: String, target_player: int) -> void:
	EncounterRules.request_boo_steal(self, player_number, action, target_player)


func request_leave_boo(player_number: int) -> void:
	EncounterRules.request_leave_boo(self, player_number)


func request_use_item(player_number: int, item_name: String) -> void:
	ItemRules.request_use_item(self, player_number, item_name)


func request_end_turn(player_number: int) -> void:
	if not can_request(player_number, Phase.AWAITING_END_TURN):
		return

	_end_turn()


func _end_turn() -> void:
	var player = get_current_player()
	if player:
		player.item_used_this_turn = false
		player.pending_dice_mode = ""

	current_player += 1
	if current_player >= players.size():
		current_player = 0
		current_turn += 1

	dice_roll = 0
	turn_in_progress = false
	phase = Phase.AWAITING_ROLL
	pending_path_choice = {}
	pending_encounter = {}
	_decision_elapsed = 0.0
	_bot_timer = 0.0
	_bot_pacing_delay = 0.0

	if current_turn > max_turns:
		_finish_game()
		return

	if current_player == 0:
		_round_minigame_pending = true
		if start_minigame():
			return
		_round_minigame_pending = false
	turn_changed.emit(current_player, current_turn)
	state_changed.emit()


func _advance(player: PlayerState) -> void:
	MovementRules._advance(self, player)


func _apply_landed_space(player: PlayerState) -> String:
	return EncounterRules._apply_landed_space(self, player)


func _apply_bank_pass(player: PlayerState) -> String:
	return EncounterRules._apply_bank_pass(self, player)


func _check_encounter_at(player: PlayerState, space_id: int) -> Dictionary:
	return EncounterRules._check_encounter_at(self, player, space_id)


func _clear_encounter_and_resume(player: PlayerState) -> void:
	MovementRules._clear_encounter_and_resume(self, player)


func start_minigame(name: String = "") -> bool:
	# Only the round transition may start a minigame. Client requests cannot
	# interrupt a turn, pick an unknown game, or award the same round twice.
	if not _round_minigame_pending or minigame_active:
		return false
	if not game_started or game_over_state:
		return false

	if name.is_empty():
		name = _next_minigame_name()
	var session_script := MinigameCatalog.session_script(name)
	if session_script == null:
		return false
	var instance = session_script.new()
	if not instance is MinigameSession:
		return false

	_minigame_round += 1
	minigame_active = true
	phase = Phase.MINIGAME
	current_minigame_id = name
	var configs: Array = []
	for p in players:
		configs.append({
			"name": p.player_name,
			"isBot": _is_automated(p),
			"botDifficulty": p.bot_difficulty,
			"characterId": p.character_id,
			"stars": p.stars,
			"coins": p.coins,
		})
	current_minigame = instance
	current_minigame.state_updated.connect(func(s): minigame_state_updated.emit(s))
	current_minigame.finished.connect(_on_minigame_finished)
	current_minigame.start(configs, GameRNG.new(rng.randi_range(1, 2147483647)))
	minigame_started.emit(name, current_minigame.to_state_dict())
	state_changed.emit()
	return true


func _next_minigame_name() -> String:
	# Shuffle a fresh deck when empty so all games appear before any repeat.
	if _minigame_deck.is_empty():
		_minigame_deck.assign(MINIGAME_ROTATION)
		for i in range(_minigame_deck.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var swap = _minigame_deck[i]
			_minigame_deck[i] = _minigame_deck[j]
			_minigame_deck[j] = swap
	return str(_minigame_deck.pop_back())


func request_minigame_input(player_number: int, input: Dictionary) -> void:
	if not minigame_active or current_minigame == null:
		return
	if player_number < 1 or player_number > players.size():
		return
	if _is_automated(players[player_number - 1]):
		return
	current_minigame.apply_input(player_number - 1, input)


func _on_minigame_finished(results: Array) -> void:
	if not minigame_active:
		return
	_record_minigame_results(results)
	for result in results:
		var index := int(result.get("player_number", 0)) - 1
		if index >= 0 and index < players.size():
			players[index].coins += maxi(0, int(result.get("coins", 0)))
	minigame_active = false
	_round_minigame_pending = false
	current_minigame = null
	current_minigame_id = ""
	phase = Phase.AWAITING_ROLL
	_bot_timer = 0.0
	_bot_pacing_delay = 3.0
	_decision_elapsed = 0.0
	minigame_finished.emit(results)
	players_updated.emit()
	turn_changed.emit(current_player, current_turn)
	state_changed.emit()


func _record_minigame_results(results: Array) -> void:
	var ranked: Array = []
	for result in results:
		ranked.append(result.duplicate())

	# Sessions with tied ranks already ordered their results; only Coin Scramble
	# still needs sorting by coins here.
	var has_ranks := ranked.size() > 0 and ranked[0] is Dictionary and (ranked[0] as Dictionary).has("rank")
	if not has_ranks:
		ranked.sort_custom(func(a, b):
			var score_a := int(a.get("score", a.get("coins", 0)))
			var score_b := int(b.get("score", b.get("coins", 0)))
			if score_a == score_b:
				return int(a.get("player_number", 0)) < int(b.get("player_number", 0))
			return score_a > score_b
		)

	for i in range(ranked.size()):
		var result: Dictionary = ranked[i]
		var player_number := int(result.get("player_number", 0))
		var index := player_number - 1
		var user_id := ""
		var player_name := str(result.get("player_name", ""))
		if index >= 0 and index < players.size():
			user_id = players[index].user_id
			if player_name.is_empty():
				player_name = players[index].player_name
		_minigame_results.append({
			"minigameId": current_minigame_id,
			"roundNumber": _minigame_round,
			"playerNumber": player_number,
			"userId": user_id,
			"playerName": player_name,
			"score": int(result.get("score", result.get("coins", 0))),
			"placement": int(result.get("rank", i + 1)),
			"coinsEarned": maxi(0, int(result.get("coins", 0))),
		})


func get_match_result() -> Dictionary:
	var player_entries: Array = []
	for p in players:
		player_entries.append({
			"userId": p.user_id,
			"playerNumber": p.player_number,
			"playerName": p.player_name,
			"characterId": p.character_id,
			"isBot": p.is_bot,
			"stars": p.stars,
			"coins": p.coins,
		})

	return {
		"gameId": game_id,
		"roomId": room_id,
		"maxTurns": max_turns,
		"totalTurns": clampi(current_turn, 1, max_turns),
		"durationSeconds": maxi(0, int(round(ended_at - started_at))),
		"startedAtUnix": started_at,
		"endedAtUnix": ended_at,
		"players": player_entries,
		"minigameResults": _minigame_results.duplicate(true),
	}


func _finish_game() -> void:
	game_over_state = true
	turn_in_progress = false
	phase = Phase.IDLE
	ended_at = Time.get_unix_time_from_system()
	var result: Array = []
	for p in players:
		result.append(p.to_dict())
	state_changed.emit()
	game_over.emit(result)


func to_state_dict() -> Dictionary:
	var players_arr: Array = []
	for p in players:
		players_arr.append(p.to_dict())
	return {
		"currentPlayer": current_player,
		"currentTurn": current_turn,
		"maxTurns": max_turns,
		"mapId": map_id,
		"turnInProgress": turn_in_progress,
		"gameStarted": game_started,
		"gameOver": game_over_state,
		"starSpaceId": star_space_id,
		"bankCoins": bank_coins,
		"lastDiceRoll": dice_roll,
		"lastRollKind": last_roll_kind,
		"lastRollParts": last_roll_parts.duplicate(),
		"players": players_arr,
		"phase": phase,
		"pendingPathChoice": pending_path_choice.duplicate(true),
		"pendingEncounter": pending_encounter.duplicate(true),
		"minigameActive": minigame_active,
		"currentMinigame": current_minigame_id if minigame_active else "",
		"minigameState": current_minigame.to_state_dict() if current_minigame else {},
	}
