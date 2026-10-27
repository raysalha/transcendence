extends Node
class_name GameSession

# The authoritative game session. This is the ONLY rule implementation.
# to achieve parity in both offline and online modes.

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

const PLAYER_COUNT := 4
const STAR_COST := 20
const MUSHROOM_BONUS := 3
const MAX_ITEMS := 3
const MAX_TURNS := 20

const ITEM_DEFINITIONS := {
	"mushroom": {"label": "Mushroom", "cost": 5},
	"custom_dice": {"label": "Custom Dice", "cost": 8},
	"double_dice": {"label": "Double Dice", "cost": 12},
	"curse_dice": {"label": "Curse Dice", "cost": 8},
	"gold_pipe": {"label": "Gold Pipe", "cost": 15},
	"swap_block": {"label": "Swap Block", "cost": 10},
}

const SHOP_ITEMS := ["mushroom", "custom_dice", "double_dice", "curse_dice", "gold_pipe", "swap_block"]

enum Phase { IDLE, AWAITING_ROLL, AWAITING_MOVE, AWAITING_PATH_CHOICE, AWAITING_ENCOUNTER, AWAITING_END_TURN }

var board_map: BoardMap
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

var star_space_id: int = 4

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

var current_minigame: Node = null
var minigame_active := false


func _init() -> void:
	board_map = BoardMap.new()
	board_map.load_from_file()
	rng = GameRNG.new()
	_setup_players()


func _setup_players() -> void:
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


func start_game(player_configs: Array = []) -> void:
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
	else:
		star_space_id = 4

	game_started = true
	current_player = 0
	current_turn = 1
	game_over_state = false
	turn_in_progress = false
	phase = Phase.AWAITING_ROLL
	players_updated.emit()
	state_changed.emit()
	turn_changed.emit(current_player, current_turn)


func get_current_player() -> PlayerState:
	if current_player >= 0 and current_player < players.size():
		return players[current_player]
	return null


# Advances bot turns. Safe to call every frame for human turns too
# it does nothing until a bot owns the turn.
func tick(delta: float) -> void:
	if not game_started or game_over_state:
		_bot_timer = 0.0
		return

	if minigame_active and current_minigame and current_minigame.has_method("tick"):
		current_minigame.tick(delta)
		return

	var player = get_current_player()
	if player == null or not player.is_bot:
		_bot_timer = 0.0
		return

	_bot_timer += delta
	if _bot_timer < bot_action_delay:
		return
	_bot_timer = 0.0

	_take_bot_action(player)


func _take_bot_action(player: PlayerState) -> void:
	match phase:
		Phase.AWAITING_ROLL:
			var item := BotPolicy.choose_item_to_use(player, turn_in_progress, rng)
			if item != "":
				request_use_item(player.player_number, item)
				if phase != Phase.AWAITING_ROLL:
					return
			if player.pending_dice_mode == "custom":
				request_roll(player.player_number, 6)
			else:
				request_roll(player.player_number)
		Phase.AWAITING_MOVE:
			request_move(player.player_number)
		Phase.AWAITING_PATH_CHOICE:
			var options: Array = pending_path_choice.get("options", [])
			var choice := BotPolicy.choose_path(options, rng)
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
		_:
			_clear_encounter_and_resume(player)


func request_roll(player_number: int, custom_value: int = -1, mode: String = "") -> void:
	if game_over_state or not game_started:
		return
	if current_player + 1 != player_number:
		return
	if phase != Phase.AWAITING_ROLL:
		return

	var player = get_current_player()
	if player == null:
		return

	# Check if player used item this turn that affects dice
	if player.pending_dice_mode == "custom" and custom_value >= 1:
		dice_roll = clampi(custom_value, 1, _roll_maximum(player))
		last_roll_kind = "CURSED" if _last_roll_was_cursed else "CUSTOM"
		last_roll_parts = [dice_roll]
		player.pending_dice_mode = ""
	elif player.pending_dice_mode == "double":
		var maximum = _roll_maximum(player)
		var first_die = rng.randi_range(1, maximum)
		var second_die = rng.randi_range(1, maximum)
		dice_roll = first_die + second_die
		last_roll_kind = "CURSED DOUBLE" if _last_roll_was_cursed else "DOUBLE"
		last_roll_parts = [first_die, second_die]
		player.pending_dice_mode = ""
	else:
		var base_roll: int = rng.randi_range(1, _roll_maximum(player))
		var used_mushroom: bool = player.pending_dice_mode == "mushroom"
		if used_mushroom:
			player.pending_dice_mode = ""
		dice_roll = base_roll + (MUSHROOM_BONUS if used_mushroom else 0)
		last_roll_kind = "CURSED" if _last_roll_was_cursed else "ROLL"
		last_roll_parts = [base_roll]

	player.item_used_this_turn = false
	turn_in_progress = true
	phase = Phase.AWAITING_MOVE
	dice_rolled.emit(player_number, dice_roll, last_roll_kind, last_roll_parts)
	state_changed.emit()

	# Auto-start movement
	request_move(player_number)


func request_move(player_number: int) -> void:
	if game_over_state or not game_started:
		return
	if current_player + 1 != player_number:
		return
	if phase != Phase.AWAITING_MOVE:
		return

	var player = get_current_player()
	if player == null:
		return

	_steps_visited.clear()
	_steps_moved_count = 0
	_last_roll_value = dice_roll
	phase = Phase.AWAITING_MOVE
	_advance(player)


func _advance(player: PlayerState) -> void:
	while _steps_moved_count < _last_roll_value:
		var next_spaces = board_map.get_space_next(player.space_id)
		if next_spaces.is_empty():
			break

		if next_spaces.size() > 1:
			pending_path_choice = {
				"player_number": player.player_number,
				"options": next_spaces
			}
			phase = Phase.AWAITING_PATH_CHOICE
			path_choice_required.emit(player.player_number, next_spaces)
			return

		# Move one step
		var next_space = next_spaces[0]
		player.space_id = next_space
		_steps_moved_count += 1
		_steps_visited.append(next_space)

		# Check for encounter while passing/landing on space
		var encounter = _check_encounter_at(player, next_space)
		if not encounter.is_empty():
			pending_encounter = encounter
			_encounter_resumes_movement = true
			phase = Phase.AWAITING_ENCOUNTER
			if player.is_bot:
				_resolve_bot_encounter()
				return
			encounter_required.emit(player.player_number, encounter)
			player_moved.emit(player.player_number, _steps_visited.duplicate(), false)
			return

	_finish_movement(player)


func _finish_movement(player: PlayerState) -> void:
	var message := _apply_landed_space(player)
	phase = Phase.AWAITING_END_TURN
	if message != "":
		event_message.emit(message)
	player_moved.emit(player.player_number, _steps_visited.duplicate(), true)
	state_changed.emit()


func _apply_landed_space(player: PlayerState) -> String:
	var space = board_map.get_space_by_id(player.space_id)
	if space == null:
		return ""

	if player.space_id == star_space_id or str(space.get("type", "")) == "shop":
		return ""

	match str(space.get("type", "")):
		"blue":
			player.coins += 3
			return "%s gained 3 coins!" % player.player_name
		"red":
			player.coins = max(0, player.coins - 3)
			return "%s lost 3 coins!" % player.player_name
		"event":
			match rng.randi_range(0, 2):
				0:
					player.coins += 5
					return "%s found 5 coins!" % player.player_name
				1:
					player.coins = max(0, player.coins - 5)
					return "%s lost 5 coins!" % player.player_name
				_:
					player.coins += 10
					return "%s found 10 coins!" % player.player_name

	return ""


func _check_encounter_at(player: PlayerState, space_id: int) -> Dictionary:
	var space = board_map.get_space_by_id(space_id)
	if space == null:
		return {}

	# Star and shop are handled when passed
	if space_id == star_space_id:
		return {
			"kind": "star",
			"space_id": space_id,
			"coins": player.coins,
			"can_buy": player.coins >= STAR_COST
		}

	if space.get("type") == "shop":
		return {
			"kind": "shop",
			"space_id": space_id,
			"coins": player.coins,
			"items_for_sale": SHOP_ITEMS
		}

	return {}


func request_choose_path(player_number: int, space_id: int) -> void:
	if game_over_state or not game_started:
		return
	if current_player + 1 != player_number:
		return
	if phase != Phase.AWAITING_PATH_CHOICE:
		return

	var player = get_current_player()
	if player == null:
		return

	# Move along chosen path
	player.space_id = space_id
	_steps_moved_count += 1
	_steps_visited.append(space_id)

	# Check for encounter
	var encounter = _check_encounter_at(player, space_id)
	if not encounter.is_empty():
		pending_encounter = encounter
		_encounter_resumes_movement = true
		phase = Phase.AWAITING_ENCOUNTER
		if player.is_bot:
			_resolve_bot_encounter()
			return
		encounter_required.emit(player.player_number, encounter)
		player_moved.emit(player.player_number, _steps_visited.duplicate(), false)
		return

	# Continue advancing
	if _steps_moved_count < _last_roll_value:
		_advance(player)
	else:
		_finish_movement(player)


func request_buy_star(player_number: int) -> void:
	if game_over_state or not game_started:
		return
	if current_player + 1 != player_number:
		return
	if phase != Phase.AWAITING_ENCOUNTER:
		return
	if pending_encounter.get("kind") != "star":
		return

	var player = get_current_player()
	if player == null:
		return

	if player.coins >= STAR_COST:
		player.coins -= STAR_COST
		player.stars += 1
		event_message.emit("%s bought a STAR!" % player.player_name)
		_move_star()
	else:
		event_message.emit("Not enough coins to buy the star!")

	_clear_encounter_and_resume(player)


func request_leave_star(player_number: int) -> void:
	if game_over_state or not game_started:
		return
	if current_player + 1 != player_number:
		return
	if phase != Phase.AWAITING_ENCOUNTER:
		return
	if pending_encounter.get("kind") != "star":
		return

	var player = get_current_player()
	if player == null:
		return

	event_message.emit("%s passed on the star." % player.player_name)
	_clear_encounter_and_resume(player)


func request_buy_item(player_number: int, item_name: String) -> void:
	if game_over_state or not game_started:
		return
	if current_player + 1 != player_number:
		return
	if phase != Phase.AWAITING_ENCOUNTER:
		return
	if pending_encounter.get("kind") != "shop":
		return

	var player = get_current_player()
	if player == null:
		return

	if player.items.size() >= MAX_ITEMS:
		event_message.emit("You cannot buy that item!")
		return
	if not ITEM_DEFINITIONS.has(item_name):
		event_message.emit("You cannot buy that item!")
		return

	var cost = int(ITEM_DEFINITIONS[item_name]["cost"])
	if player.coins < cost:
		event_message.emit("You cannot buy that item!")
		return

	player.coins -= cost
	if not player.add_item(item_name):
		player.coins += cost
		event_message.emit("You cannot buy that item!")
		return

	event_message.emit("%s bought %s!" % [player.player_name, ITEM_DEFINITIONS[item_name]["label"]])
	players_updated.emit()


func request_leave_shop(player_number: int) -> void:
	if game_over_state or not game_started:
		return
	if current_player + 1 != player_number:
		return
	if phase != Phase.AWAITING_ENCOUNTER:
		return
	if pending_encounter.get("kind") != "shop":
		return

	var player = get_current_player()
	if player == null:
		return

	_clear_encounter_and_resume(player)


func request_use_item(player_number: int, item_name: String) -> void:
	if game_over_state or not game_started:
		return
	if current_player + 1 != player_number:
		return
	if phase != Phase.AWAITING_ROLL:
		return

	var player = get_current_player()
	if player == null:
		return

	if player.item_used_this_turn:
		return
	if not player.has_item(item_name):
		return

	if item_name == "mushroom":
		player.remove_item("mushroom")
		player.pending_dice_mode = "mushroom"
		player.item_used_this_turn = true
		event_message.emit("%s used Mushroom!" % player.player_name)
		players_updated.emit()
		return

	if item_name == "custom_dice":
		player.remove_item("custom_dice")
		player.pending_dice_mode = "custom"
		player.item_used_this_turn = true
		event_message.emit("%s used Custom Dice!" % player.player_name)
		players_updated.emit()
		return

	if item_name == "double_dice":
		player.remove_item("double_dice")
		player.pending_dice_mode = "double"
		player.item_used_this_turn = true
		event_message.emit("%s used Double Dice!" % player.player_name)
		players_updated.emit()
		return

	if item_name == "curse_dice":
		player.remove_item("curse_dice")
		var targets: Array[int] = []
		for i in range(players.size()):
			if i != current_player:
				targets.append(i)
		if not targets.is_empty():
			var target: PlayerState = players[int(rng.pick_random(targets))]
			target.cursed_dice_next_roll = true
			player.item_used_this_turn = true
			event_message.emit("%s cursed %s!" % [player.player_name, target.player_name])
		else:
			player.add_item("curse_dice")
		players_updated.emit()
		return

	if item_name == "gold_pipe":
		player.remove_item("gold_pipe")
		player.space_id = star_space_id
		player.item_used_this_turn = true
		# Check for encounter at star
		if player.space_id == star_space_id:
			var encounter = {
				"kind": "star",
				"space_id": star_space_id,
				"coins": player.coins,
				"can_buy": player.coins >= STAR_COST
			}
			pending_encounter = encounter
			_encounter_resumes_movement = false
			phase = Phase.AWAITING_ENCOUNTER
		event_message.emit("%s used Gold Pipe!" % player.player_name)
		players_updated.emit()
		if phase == Phase.AWAITING_ENCOUNTER:
			encounter_required.emit(player.player_number, pending_encounter)
		return

	if item_name == "swap_block":
		player.remove_item("swap_block")
		player.item_used_this_turn = true
		var candidates = []
		for i in range(players.size()):
			if i != current_player:
				candidates.append(i)
		if not candidates.is_empty():
			var target_idx = rng.pick_random(candidates)
			var target = players[target_idx]
			var swap_pos = target.space_id
			target.space_id = player.space_id
			player.space_id = swap_pos
			event_message.emit("%s used Swap Block!" % player.player_name)
		players_updated.emit()
		return


func request_end_turn(player_number: int) -> void:
	if game_over_state or not game_started:
		return
	if current_player + 1 != player_number:
		return
	if phase != Phase.AWAITING_END_TURN:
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

	if current_turn > max_turns:
		_finish_game()
		return

	turn_changed.emit(current_player, current_turn)
	state_changed.emit()


func _clear_encounter_and_resume(player: PlayerState) -> void:
	pending_encounter = {}

	if not _encounter_resumes_movement:
		phase = Phase.AWAITING_ROLL
		state_changed.emit()
		return

	if _steps_moved_count < _last_roll_value:
		phase = Phase.AWAITING_MOVE
		_advance(player)
	else:
		_finish_movement(player)


func _move_star() -> void:
	var possible: Array[int] = []
	for id in board_map.star_allowed:
		var space = board_map.get_space_by_id(int(id))
		if space != null:
			possible.append(int(id))
	if possible.is_empty():
		return
	star_space_id = rng.pick_random(possible)


func _roll_maximum(player: PlayerState) -> int:
	_last_roll_was_cursed = false
	if player.cursed_dice_next_roll:
		player.cursed_dice_next_roll = false
		_last_roll_was_cursed = true
		return 3
	return 6


func start_minigame(name: String = "coin_scramble") -> void:
	if minigame_active: return
	minigame_active = true
	var configs: Array = []
	for p in players:
		configs.append({"name": p.player_name, "isBot": p.is_bot, "botDifficulty": p.bot_difficulty})
	if name == "coin_scramble":
		current_minigame = CoinScrambleSession.new()
		add_child(current_minigame)
		current_minigame.state_updated.connect(func(s): minigame_state_updated.emit(s))
		current_minigame.finished.connect(_on_minigame_finished)
		current_minigame.start(configs)
		if current_minigame.has_method("to_state_dict"):
			minigame_started.emit(name, current_minigame.to_state_dict())


func request_minigame_input(player_number: int, input: Dictionary) -> void:
	if not minigame_active or current_minigame == null: return
	if current_minigame.has_method("apply_input"):
		current_minigame.apply_input(player_number - 1, input)


func _on_minigame_finished(results: Array) -> void:
	minigame_active = false
	if current_minigame:
		current_minigame.queue_free()
		current_minigame = null
	minigame_finished.emit(results)


func _finish_game() -> void:
	game_over_state = true
	turn_in_progress = false
	phase = Phase.IDLE
	var result: Array = []
	for p in players:
		result.append(p.to_dict())
	game_over.emit(result)


func get_winner() -> Dictionary:
	if players.is_empty():
		return {}
	var winner = players[0]
	for p in players:
		if p.stars > winner.stars:
			winner = p
		elif p.stars == winner.stars and p.coins > winner.coins:
			winner = p
	return winner.to_dict()


func to_state_dict() -> Dictionary:
	var players_arr: Array = []
	for p in players:
		players_arr.append(p.to_dict())
	return {
		"currentPlayer": current_player,
		"currentTurn": current_turn,
		"maxTurns": max_turns,
		"turnInProgress": turn_in_progress,
		"gameStarted": game_started,
		"gameOver": game_over_state,
		"starSpaceId": star_space_id,
		"lastDiceRoll": dice_roll,
		"players": players_arr,
		"phase": phase,
	}
