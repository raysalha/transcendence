extends Control

const PLAYER_COLORS := [Color.YELLOW, Color.RED, Color.DODGER_BLUE, Color.GREEN]
const BOT_ROLL_DELAY := 0.45
const FINAL_DELAY := 1.6
const TIEBREAK_MAX := 20

@onready var _cards: Array[Control] = [
	$VBoxContainer/Players/Player1,
	$VBoxContainer/Players/Player2,
	$VBoxContainer/Players/Player3,
	$VBoxContainer/Players/Player4,
]
@onready var _status_label: Label = $VBoxContainer/StatusLabel

var _online := false
var _players: Array = []
var _round := 1
var _finished := false
var _resolving := false
var _pending_roll := false
var _round_token := 0
var _rng := GameRNG.new()
var _rank_by_user: Dictionary = {}


func _ready() -> void:
	_online = bool(get_tree().get_meta("online_mode", false))
	for i in range(_cards.size()):
		var button: Button = _cards[i].get_node("VBox/RollButton")
		button.pressed.connect(_on_roll_pressed.bind(i))

	if _online:
		NetworkManager.turn_order_updated.connect(_on_turn_order_updated)
		NetworkManager.turn_order_finished.connect(_on_turn_order_finished)
		NetworkManager.server_error.connect(_on_server_error)
		NetworkManager.disconnected.connect(_on_disconnected)
		NetworkManager.connection_failed.connect(_on_connection_failed)
		if NetworkManager.last_turn_order_active and not NetworkManager.last_turn_order_state.is_empty():
			_on_turn_order_updated(NetworkManager.last_turn_order_state)
		elif not NetworkManager.last_turn_order_complete.is_empty():
			_on_turn_order_finished(NetworkManager.last_turn_order_complete)
		else:
			_load_online_fallback()
			NetworkManager.get_turn_order()
	else:
		_load_offline_players()
		_start_local_round("Roll the dice. Highest roll goes first.")


func _exit_tree() -> void:
	_round_token += 1
	if not _online:
		return
	if NetworkManager.turn_order_updated.is_connected(_on_turn_order_updated):
		NetworkManager.turn_order_updated.disconnect(_on_turn_order_updated)
	if NetworkManager.turn_order_finished.is_connected(_on_turn_order_finished):
		NetworkManager.turn_order_finished.disconnect(_on_turn_order_finished)
	if NetworkManager.server_error.is_connected(_on_server_error):
		NetworkManager.server_error.disconnect(_on_server_error)
	if NetworkManager.disconnected.is_connected(_on_disconnected):
		NetworkManager.disconnected.disconnect(_on_disconnected)
	if NetworkManager.connection_failed.is_connected(_on_connection_failed):
		NetworkManager.connection_failed.disconnect(_on_connection_failed)


func _load_offline_players() -> void:
	var types: Array = get_tree().get_meta("player_types", [false, true, true, true])
	var names: Array = get_tree().get_meta("player_names", ["Player 1", "Player 2", "Player 3", "Player 4"])
	var characters: Array = get_tree().get_meta("character_ids", [1, 2, 3, 4])
	var difficulties: Array = get_tree().get_meta("bot_difficulties", [1, 1, 1, 1])

	_players.clear()
	for i in range(GameProtocol.PLAYER_COUNT):
		var is_bot := bool(types[i]) if i < types.size() else i > 0
		_players.append({
			"userId": "local_%d" % (i + 1),
			"playerNumber": i + 1,
			"playerName": str(names[i]) if i < names.size() else "Player %d" % (i + 1),
			"characterId": int(characters[i]) if i < characters.size() else i + 1,
			"isBot": is_bot,
			"connected": true,
			"botDifficulty": int(difficulties[i]) if i < difficulties.size() else 1,
			"roll": 0,
			"tiebreak": 0,
			"hasRolled": false,
		})
	_render_players()


func _load_online_fallback() -> void:
	_players = _parse_players(NetworkManager.last_room_players, true)
	_render_players()
	_set_status("Waiting for the roll-off to begin…")


func _parse_players(raw_players: Array, sort_by_number: bool) -> Array:
	var parsed: Array = []
	for raw in raw_players:
		if not raw is Dictionary:
			continue
		parsed.append({
			"userId": str(raw.get("userId", "")),
			"playerNumber": int(raw.get("playerNumber", 0)),
			"playerName": str(raw.get("playerName", "Player")),
			"characterId": int(raw.get("characterId", 1)),
			"isBot": bool(raw.get("isBot", false)),
			"connected": bool(raw.get("connected", true)),
			"botDifficulty": int(raw.get("botDifficulty", 1)),
			"roll": int(raw.get("roll", 0)),
			"tiebreak": int(raw.get("tiebreak", 0)),
			"hasRolled": bool(raw.get("hasRolled", false)),
		})
	if sort_by_number:
		parsed.sort_custom(func(a, b): return int(a.playerNumber) < int(b.playerNumber))
	return parsed


func _start_local_round(message: String) -> void:
	_round_token += 1
	_resolving = false
	_finished = false
	_pending_roll = false
	_rank_by_user.clear()
	for player in _players:
		player.roll = 0
		player.tiebreak = 0
		player.hasRolled = false
	_render_players()
	_set_status(message)
	_roll_bots(_round_token)


func _roll_bots(token: int) -> void:
	await get_tree().create_timer(BOT_ROLL_DELAY).timeout
	if not is_inside_tree() or token != _round_token:
		return
	for i in range(_players.size()):
		if not is_inside_tree() or token != _round_token or _finished or _resolving:
			return
		var player: Dictionary = _players[i]
		if not player.isBot or player.hasRolled:
			continue
		player.roll = _rng.randi_range(1, GameProtocol.DICE_MAX)
		player.tiebreak = _rng.randi_range(1, TIEBREAK_MAX)
		player.hasRolled = true
		_render_players()
		await get_tree().create_timer(0.22).timeout
	_check_local_complete()


func _on_roll_pressed(index: int) -> void:
	if index < 0 or index >= _players.size():
		return
	if _online:
		_on_online_roll(index)
		return
	if _resolving or _finished:
		return
	var player: Dictionary = _players[index]
	if player.isBot or player.hasRolled:
		return
	player.roll = _rng.randi_range(1, GameProtocol.DICE_MAX)
	player.tiebreak = _rng.randi_range(1, TIEBREAK_MAX)
	player.hasRolled = true
	_render_players()
	_check_local_complete()


func _on_online_roll(index: int) -> void:
	if _resolving or _finished or _pending_roll:
		return
	if not _can_roll(index):
		return
	_pending_roll = true
	_render_players()
	_set_status("Rolling…")
	NetworkManager.roll_turn_order()


func _check_local_complete() -> void:
	if _online or _resolving or _finished:
		return
	for player in _players:
		if not player.hasRolled:
			return
	_finish_local_round()


func _finish_local_round() -> void:
	_resolving = true
	_finished = true
	# The visible d10 decides the order; a bonus roll breaks any primary ties.
	var ordered := _players.duplicate()
	ordered.sort_custom(func(a, b):
		if int(a.roll) != int(b.roll):
			return int(a.roll) > int(b.roll)
		if int(a.tiebreak) != int(b.tiebreak):
			return int(a.tiebreak) > int(b.tiebreak)
		return int(a.playerNumber) < int(b.playerNumber)
	)
	_players = ordered
	_rank_by_user.clear()
	for i in range(_players.size()):
		_rank_by_user[str(_players[i].userId)] = i + 1
	_render_players()
	_set_status("Turn order: " + _ordered_names())
	await get_tree().create_timer(FINAL_DELAY).timeout
	if not is_inside_tree():
		return
	_store_local_order()
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _store_local_order() -> void:
	var types: Array = []
	var names: Array = []
	var characters: Array = []
	var difficulties: Array = []
	for player in _players:
		types.append(bool(player.isBot))
		names.append(str(player.playerName))
		characters.append(int(player.characterId))
		difficulties.append(int(player.get("botDifficulty", 1)))

	get_tree().set_meta("player_types", types)
	get_tree().set_meta("player_names", names)
	get_tree().set_meta("character_ids", characters)
	get_tree().set_meta("bot_difficulties", difficulties)
	get_tree().set_meta("turn_order", names)


func _on_turn_order_updated(state: Dictionary) -> void:
	if _finished:
		return
	var previous_round := _round
	_round = int(state.get("round", 1))
	_players = _parse_players(state.get("players", []), true)
	var local_rolled := false
	for player in _players:
		if str(player.userId) == NetworkManager.user_id and bool(player.hasRolled):
			local_rolled = true
			break
	if _round != previous_round or local_rolled:
		_pending_roll = false
	_render_players()

	var message := str(state.get("message", ""))
	if not message.is_empty():
		_set_status(message)
	elif _pending_roll:
		_set_status("Rolling…")
	elif _local_can_roll():
		_set_status("Round %d — your turn to roll!" % _round)
	else:
		_set_status("Round %d — waiting for the other players…" % _round)


func _on_turn_order_finished(state: Dictionary) -> void:
	if _finished:
		return
	_finished = true
	_resolving = true
	_pending_roll = false
	_players = _parse_players(state.get("players", []), false)
	_rank_by_user.clear()
	for i in range(_players.size()):
		_rank_by_user[str(_players[i].userId)] = i + 1
	_render_players()
	_set_status("Turn order: " + _ordered_names())

	get_tree().set_meta("online_mode", true)
	get_tree().set_meta("map_id", NetworkManager.last_map_id)
	await get_tree().create_timer(FINAL_DELAY).timeout
	if not is_inside_tree():
		return
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _on_server_error(message: String) -> void:
	if _finished:
		return
	_pending_roll = false
	_render_players()
	_set_status(message)


func _on_disconnected() -> void:
	_set_status("Connection lost. Reconnecting…")
	NetworkManager.reconnect()


func _on_connection_failed(message: String) -> void:
	get_tree().set_meta("online_error", message)
	get_tree().set_meta("online_mode", false)
	get_tree().change_scene_to_file.call_deferred("res://scenes/main_menu.tscn")


func _has_shared_primary(index: int) -> bool:
	var value := int(_players[index].roll)
	for i in range(_players.size()):
		if i == index or not bool(_players[i].hasRolled):
			continue
		if int(_players[i].roll) == value:
			return true
	return false


func _can_roll(index: int) -> bool:
	if index < 0 or index >= _players.size() or _finished or _resolving or _pending_roll:
		return false
	var player: Dictionary = _players[index]
	if player.isBot or player.hasRolled:
		return false
	if _online:
		return str(player.userId) == NetworkManager.user_id and NetworkManager.is_online
	return true


func _local_can_roll() -> bool:
	for i in range(_players.size()):
		if _can_roll(i):
			return true
	return false


func _render_players() -> void:
	for i in range(_cards.size()):
		var card: Control = _cards[i]
		if i >= _players.size():
			card.visible = false
			continue

		var player: Dictionary = _players[i]
		card.visible = true
		var name_label: Label = card.get_node("VBox/NameLabel")
		var preview: TextureRect = card.get_node("VBox/CharacterPreview")
		var roll_label: Label = card.get_node("VBox/RollLabel")
		var card_status: Label = card.get_node("VBox/CardStatus")
		var button: Button = card.get_node("VBox/RollButton")

		name_label.text = str(player.playerName)
		name_label.modulate = PLAYER_COLORS[i % PLAYER_COLORS.size()]
		var character_id := clampi(int(player.characterId), 1, 4)
		var tex_path := "res://assets/characters/%d/character.png" % character_id
		preview.texture = load(tex_path) if ResourceLoader.exists(tex_path) else null

		roll_label.text = str(int(player.roll)) if bool(player.hasRolled) else "?"
		var uid := str(player.userId)
		if _rank_by_user.has(uid):
			if _has_shared_primary(i):
				card_status.text = "#%d • bonus %d" % [int(_rank_by_user[uid]), int(player.tiebreak)]
			else:
				card_status.text = "#%d in turn order" % int(_rank_by_user[uid])
		elif _pending_roll and uid == NetworkManager.user_id:
			card_status.text = "Rolling…"
		elif not bool(player.connected):
			card_status.text = "Disconnected"
		elif bool(player.isBot) and not bool(player.hasRolled):
			card_status.text = "CPU rolling…"
		elif bool(player.hasRolled):
			if _has_shared_primary(i):
				card_status.text = "Rolled • bonus %d" % int(player.tiebreak)
			else:
				card_status.text = "Rolled"
		elif _can_roll(i):
			card_status.text = "Ready to roll"
		else:
			card_status.text = "Waiting…"

		button.visible = _can_roll(i)
		button.disabled = _finished or _resolving or _pending_roll


func _ordered_names() -> String:
	var names := PackedStringArray()
	for player in _players:
		names.append(str(player.playerName))
	return " → ".join(names)


func _set_status(text: String) -> void:
	if _status_label:
		_status_label.text = text
