extends Node

signal connected(user_id: String)
signal connection_failed(message: String)
signal disconnected
signal room_created(room_id: String)
signal room_state(room_id: String, players: Array, host_user_id: String)
signal left_room
signal game_starting(room_id: String)
signal game_state_received(state: Dictionary)
signal dice_rolled(player_number: int, result: int)
signal player_moved(player_number: int, spaces_visited: Array)
signal path_choice_required(player_number: int, options: Array)
signal turn_changed(current_player: int, current_turn: int)
signal game_over_received
signal event_message_received(message: String)
signal server_error(message: String)
signal encounter_required(player_number: int, encounter: Dictionary)
signal minigame_started(minigame: String, state: Dictionary)
signal minigame_state_updated(state: Dictionary)
signal minigame_finished(results: Array)

var is_online := false
var user_id := ""
var room_id := ""
var last_room_id := ""
var last_room_players: Array = []
var last_host_user_id := ""
var has_room_state := false

var _socket := WebSocketPeer.new()
var _connecting := false
var _auth_sent := false
var _pending_access_token := ""


func connect_to_server(server_url: String, access_token: String):
	if access_token.is_empty():
		connection_failed.emit("An access token is required for online play.")
		return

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


func _process(_delta):
	if not is_online:
		return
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
		if _connecting:
			connection_failed.emit("The game server rejected the connection.")
		else:
			disconnected.emit()
		_connecting = false
		is_online = false


func create_room():
	_send({"type": "create_room"})


func join_room(id: String):
	_send({"type": "join_room", "roomId": id.to_upper()})


func get_state():
	_send({"type": "get_state"})


func roll_dice():
	_send({"type": "roll_dice"})


func move_player():
	_send({"type": "move_player"})


func choose_path(space_id: int):
	_send({"type": "choose_path", "spaceId": space_id})


func end_turn():
	_send({"type": "end_turn"})


func send_minigame_input(input: Dictionary):
	_send({"type": "minigame_input", "input": input})


func start_minigame(minigame: String = "coin_scramble"):
	_send({"type": "start_minigame", "minigame": minigame})


func use_item(item_name: String):
	_send({"type": "use_item", "itemName": item_name})


func buy_item(item_name: String):
	_send({"type": "buy_item", "itemName": item_name})


func leave_shop():
	_send({"type": "leave_shop"})


func buy_star():
	_send({"type": "buy_star"})


func leave_star():
	_send({"type": "leave_star"})


func add_bot(bot_difficulty: int = 1):
	_send({"type": "add_bot", "botDifficulty": bot_difficulty})


func remove_bot(bot_user_id: String = ""):
	if bot_user_id.is_empty(): return
	_send({"type": "remove_bot", "botUserId": bot_user_id})


func leave_room():
	_send({"type": "leave_room"})


func start_game():
	_send({"type": "start_game"})


func set_room_settings(settings: Dictionary):
	var msg = {"type": "set_room_settings"}
	for key in settings.keys():
		msg[key] = settings[key]
	_send(msg)


func _send(message: Dictionary):
	if is_online and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_socket.send_text(JSON.stringify(message))


func _handle_packet(raw_message: String):
	var json = JSON.new()
	if json.parse(raw_message) != OK or not json.data is Dictionary:
		return
	var message: Dictionary = json.data
	match message.get("type", ""):
		"connected":
			_connecting = false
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
			room_state.emit(room_id, last_room_players, last_host_user_id)
		"game_starting":
			room_id = str(message.get("roomId", ""))
			game_starting.emit(str(message.get("roomId", "")))
		"game_state": game_state_received.emit(message.get("state", {}))
		"dice_rolled": dice_rolled.emit(int(message.get("playerNumber", 0)), int(message.get("result", 0)))
		"player_moved": player_moved.emit(int(message.get("playerNumber", 0)), message.get("spacesVisited", []))
		"path_choice_required": path_choice_required.emit(int(message.get("playerNumber", 0)), message.get("options", []))
		"encounter_required": encounter_required.emit(int(message.get("playerNumber", 0)), message.get("encounter", {}))
		"turn_changed": turn_changed.emit(int(message.get("currentPlayer", 0)), int(message.get("currentTurn", 1)))
		"game_over": game_over_received.emit()
		"event_message": event_message_received.emit(str(message.get("message", "")))
		"minigame_started": emit_signal("minigame_started", message.get("minigame", ""), message.get("state", {}))
		"minigame_state_updated": emit_signal("minigame_state_updated", message.get("state", {}))
		"minigame_finished": emit_signal("minigame_finished", message.get("results", []))
		"left_room":
			room_id = ""
			last_room_id = ""
			last_room_players = []
			last_host_user_id = ""
			has_room_state = false
			left_room.emit()
		"error": server_error.emit(str(message.get("message", "Unknown server error")))
