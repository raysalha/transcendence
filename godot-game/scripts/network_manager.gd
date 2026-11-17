extends Node

signal event_received(event: Dictionary)
signal connected(user_id: String)
signal connection_failed(message: String)
signal disconnected
signal room_created(room_id: String)
signal room_state(room_id: String, players: Array, host_user_id: String)
signal left_room
signal turn_order_updated(state: Dictionary)
signal turn_order_finished(state: Dictionary)
signal server_error(message: String)

var is_online := false
var user_id := ""
var room_id := ""
var last_room_id := ""
var last_room_players: Array = []
var last_host_user_id := ""
var has_room_state := false
var last_max_turns := 20
var last_map_id := MapCatalog.DEFAULT_MAP_ID
var last_game_started := false
var last_turn_order_active := false
var last_turn_order_state: Dictionary = {}
var last_turn_order_complete: Dictionary = {}
var _connection_generation := 0
var _server_url := ""
var _reconnect_token := ""
var _connection_elapsed := 0.0
var _retry_count := 0
var _retrying := false

var _socket := WebSocketPeer.new()
var _connecting := false
var _auth_sent := false
var _pending_access_token := ""


func connect_to_server(server_url: String, access_token: String):
	_connection_generation += 1
	is_online = false
	_connecting = false
	if access_token.is_empty():
		connection_failed.emit("An access token is required for online play.")
		return

	_server_url = server_url
	_reconnect_token = access_token
	_connection_elapsed = 0.0
	if _socket.get_ready_state() != WebSocketPeer.STATE_CLOSED:
		_socket.close()
	var url = server_url.trim_suffix("/") + "/game"
	_pending_access_token = access_token
	_socket = WebSocketPeer.new()
	var error = _socket.connect_to_url(url)
	if error != OK:
		connection_failed.emit("Could not connect to the game server.")
		return
	_connecting = true
	_auth_sent = false
	is_online = true


func _process(delta):
	if not is_online:
		return
	_connection_elapsed += delta
	if _connecting and _connection_elapsed > 10.0:
		_socket.close()
	_socket.poll()
	var state = _socket.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN:
		if _connecting and not _auth_sent:
			_socket.send_text(JSON.stringify({"type": "authenticate", "token": _pending_access_token}))
			_pending_access_token = ""
			_auth_sent = true
		while _socket.get_available_packet_count() > 0:
			_handle_packet(_socket.get_packet().get_string_from_utf8())
	elif state == WebSocketPeer.STATE_CLOSED:
		var was_connecting := _connecting
		_connecting = false
		is_online = false
		if _socket.get_close_code() == 4001:
			_retrying = false
			connection_failed.emit("This account connected from another window. Return to the menu to reconnect.")
		elif _retrying and _retry_count < 5:
			reconnect()
		elif was_connecting:
			connection_failed.emit("The game server rejected the connection. Sign in again if your session expired.")
		else:
			disconnected.emit()


func reconnect() -> void:
	if _retry_count >= 5:
		connection_failed.emit("Could not reconnect. Return to the menu to join again.")
		return
	_retrying = true
	_retry_count += 1
	var generation := _connection_generation
	await get_tree().create_timer(float(_retry_count)).timeout
	if generation != _connection_generation: return
	var token := _reconnect_token
	if OS.has_feature("web"):
		token = str(JavaScriptBridge.eval("window.parent.__GAME_ACCESS_TOKEN || ''"))
	connect_to_server(_server_url, token)


func send_request(message: Dictionary) -> void:
	_send(message)


func create_room(player_name: String = "", character_id: int = 1):
	_send({"type": "create_room", "playerName": player_name, "characterId": character_id})


func join_room(id: String, player_name: String = "", character_id: int = 1):
	_send({"type": "join_room", "roomId": id.to_upper(), "playerName": player_name, "characterId": character_id})


func get_state():
	_send({"type": "get_state"})


func get_turn_order():
	_send({"type": "get_turn_order"})


func roll_turn_order():
	_send({"type": "roll_turn_order"})


func add_bot(bot_difficulty: int = 1, character_id: int = 0):
	_send({"type": "add_bot", "botDifficulty": bot_difficulty, "characterId": character_id})


func update_bot(bot_user_id: String, bot_difficulty: int = -1, character_id: int = -1):
	if bot_user_id.is_empty(): return
	var msg := {"type": "update_bot", "botUserId": bot_user_id}
	if bot_difficulty >= 0:
		msg["botDifficulty"] = bot_difficulty
	if character_id > 0:
		msg["characterId"] = character_id
	_send(msg)


func remove_bot(bot_user_id: String = ""):
	if bot_user_id.is_empty(): return
	_send({"type": "remove_bot", "botUserId": bot_user_id})


func leave_room():
	_retrying = false
	_retry_count = 0
	_connection_generation += 1
	_send({"type": "leave_room"})


func start_game():
	_send({"type": "start_game"})


func set_character(character_id: int):
	_send({"type": "set_character", "characterId": character_id})


func set_room_settings(settings: Dictionary):
	var msg = {"type": "set_room_settings"}
	for key in settings.keys():
		msg[key] = settings[key]
	_send(msg)


func _send(message: Dictionary):
	if is_online and not _connecting and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_socket.send_text(JSON.stringify(message))


func _handle_packet(raw_message: String):
	var json = JSON.new()
	if json.parse(raw_message) != OK or not json.data is Dictionary:
		return
	var message: Dictionary = json.data
	if message.get("type") in ["game_state", "dice_rolled", "player_moved", "path_choice_required", "encounter_required", "event_message", "turn_changed", "game_over", "minigame_started", "minigame_state_updated", "minigame_finished"]:
		event_received.emit(message)
	match message.get("type", ""):
		"connected":
			_connecting = false
			_retrying = false
			_retry_count = 0
			user_id = str(message.get("userId", ""))
			connected.emit(user_id)
		"room_created":
			room_id = str(message.get("roomId", ""))
			room_created.emit(room_id)
		"room_state":
			room_id = str(message.get("roomId", ""))
			last_room_id = room_id
			last_room_players = message.get("players", [])
			last_host_user_id = str(message.get("hostUserId", ""))
			has_room_state = true
			last_max_turns = int(message.get("maxTurns", 20))
			var incoming_map := str(message.get("mapId", MapCatalog.DEFAULT_MAP_ID))
			last_map_id = incoming_map if MapCatalog.has_map(incoming_map) else MapCatalog.DEFAULT_MAP_ID
			last_game_started = bool(message.get("gameStarted", false))
			last_turn_order_active = bool(message.get("turnOrderActive", false))
			room_state.emit(room_id, last_room_players, last_host_user_id)
		"turn_order_state":
			last_turn_order_active = true
			last_turn_order_complete = {}
			last_turn_order_state = message.duplicate(true)
			turn_order_updated.emit(last_turn_order_state)
		"turn_order_complete":
			last_turn_order_active = false
			last_turn_order_complete = message.duplicate(true)
			turn_order_finished.emit(last_turn_order_complete)
		"left_room":
			room_id = ""
			last_room_id = ""
			last_room_players = []
			last_host_user_id = ""
			has_room_state = false
			last_map_id = MapCatalog.DEFAULT_MAP_ID
			last_game_started = false
			last_turn_order_active = false
			last_turn_order_state = {}
			last_turn_order_complete = {}
			left_room.emit()
		"error": server_error.emit(str(message.get("message", "Unknown server error")))
