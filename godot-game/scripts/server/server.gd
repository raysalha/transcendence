extends Node

# Run locally: godot --headless --path godot-game scenes/server.tscn -- --port=9999
# This listener trusts attach identities from the JWT gateway. Keep it private;
# containers explicitly pass --bind=0.0.0.0 on their internal network.

const DEFAULT_PORT := 9999
const TPS := 30 # FPS but for servers
const MAX_CLIENTS := 256
const RECONNECT_GRACE_MS := 60000

var _tcp := TCPServer.new()
var _clients: Array[ServerClient] = []
var _next_client_id := 1

var _room_registry := RoomRegistry.new()
var _user_to_client: Dictionary = {}      # userId -> active ServerClient
var _room_sessions: Dictionary = {}       # roomId -> GameSession
var _disconnected_until: Dictionary = {}  # userId -> tick timestamp when grace expires


func _ready() -> void:
	Engine.max_fps = TPS

	var port := DEFAULT_PORT
	var address := "127.0.0.1"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			port = int(arg.trim_prefix("--port="))
		elif arg.begins_with("--bind="):
			address = arg.trim_prefix("--bind=")
	if port < 1 or port > 65535:
		push_error("Invalid server port")
		get_tree().quit(1)
		return

	var err := _tcp.listen(port, address)
	if err != OK:
		push_error("Could not listen on %s:%d: %s" % [address, port, error_string(err)])
		get_tree().quit(1)
		return


func _process(delta: float) -> void:
	_accept_connections()
	_serve_clients()
	_expire_disconnected_players()
	for session in _room_sessions.values():
		session.tick(delta)


func _accept_connections() -> void:
	while _tcp.is_connection_available():
		var connection := _tcp.take_connection()
		if _clients.size() >= MAX_CLIENTS:
			connection.disconnect_from_host()
			continue

		var ws := WebSocketPeer.new()
		ws.inbound_buffer_size = 64 * 1024
		ws.outbound_buffer_size = 1024 * 1024
		ws.max_queued_packets = 256
		ws.heartbeat_interval = 20.0
		if ws.accept_stream(connection) != OK:
			connection.disconnect_from_host()
			continue

		_clients.append(ServerClient.new(_next_client_id, ws))
		_next_client_id += 1


func _serve_clients() -> void:
	for client in _clients.duplicate():
		var packets: Array[String] = client.poll()

		if client.get_state() == WebSocketPeer.STATE_CLOSED:
			_cleanup_client(client)
			_clients.erase(client)
			continue

		if not client.is_open():
			# Still completing the handshake; nothing to dispatch yet.
			continue

		client.flush()
		for packet in packets:
			if not client.is_open():
				break
			_handle_message(client, packet)


func _cleanup_client(client: ServerClient) -> void:
	# A replaced socket may close after its successor has already attached.
	if client.user_id.is_empty() or _user_to_client.get(client.user_id) != client:
		return

	_user_to_client.erase(client.user_id)
	var room := _room_registry.find_room_for_user(client.user_id)
	if room.is_empty():
		return

	_disconnected_until[client.user_id] = Time.get_ticks_msec() + RECONNECT_GRACE_MS
	_room_registry.set_connected(room.id, client.user_id, false)
	_set_session_connected(room, client.user_id, false)
	_broadcast_to_room(room.id, _room_registry.get_room_state(room.id))


func _expire_disconnected_players() -> void:
	var now := Time.get_ticks_msec()
	for user_id in _disconnected_until.keys():
		if now >= int(_disconnected_until[user_id]):
			_leave_room(user_id)


func _set_session_connected(room: Dictionary, user_id: String, connected: bool) -> void:
	var session: GameSession = _room_sessions.get(room.id)
	if session != null:
		session.set_player_connected(_get_player_number(room, user_id), connected)


func _leave_room(user_id: String) -> void:
	_disconnected_until.erase(user_id)
	var room := _room_registry.find_room_for_user(user_id)
	if room.is_empty():
		return

	_set_session_connected(room, user_id, false)
	var room_id: String = room.id
	var result := _room_registry.leave_room(room_id, user_id)
	if result.get("deleted", false):
		var session: GameSession = _room_sessions.get(room_id)
		_room_sessions.erase(room_id)
		if session != null:
			session.queue_free()
	else:
		_broadcast_to_room(room_id, _room_registry.get_room_state(room_id))


func _broadcast_to_room(room_id: String, payload: Dictionary) -> void:
	var room := _room_registry.get_room(room_id)
	for player in room.get("players", []):
		var client: ServerClient = _user_to_client.get(player.userId)
		if client != null:
			client.send(payload)


func _handle_message(client: ServerClient, text: String) -> void:
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary or not parsed.get("type") is String:
		_error(client, "Expected a JSON object with a string type")
		return

	var msg: Dictionary = parsed
	var type: String = msg.type

	# Diagnostic frames carry no state and remain available to local health checks.
	if type == "ping":
		client.send({"type": "pong", "ts": Time.get_unix_time_from_system()})
		return
	if type == "map_probe":
		client.send({"type": "map_probe_result", "spaces": _count_map_spaces()})
		return
	if type == "echo":
		client.send({"type": "echo", "payload": msg.get("payload")})
		return
	if type == "attach":
		_attach(client, msg)
		return

	if client.user_id.is_empty():
		_error(client, "Not authenticated")
		return
	if not _valid_fields(msg):
		_error(client, "Invalid request fields")
		return

	if type == "create_room":
		var room := _room_registry.create_room(client.user_id)
		if room.has("error"):
			_error(client, room.error)
			return
		_room_registry.join_room(room.id, client.user_id, msg.get("playerName", ""), int(msg.get("characterId", 0)))
		client.send({"type": "room_created", "roomId": room.id, "players": room.players, "hostUserId": client.user_id})
		client.send(_room_registry.get_room_state(room.id))
		return
	if type == "join_room":
		var room_id: String = msg.get("roomId", "").strip_edges().to_upper()
		var result := _room_registry.join_room(room_id, client.user_id, msg.get("playerName", ""), int(msg.get("characterId", 0)))
		if result.has("error"):
			_error(client, result.error)
		else:
			_broadcast_to_room(room_id, _room_registry.get_room_state(room_id))
		return

	var room := _room_registry.find_room_for_user(client.user_id)
	if room.is_empty():
		_error(client, "You are not in a room")
		return

	match type:
		"leave_room":
			_leave_room(client.user_id)
			client.send({"type": "left_room"})
		"get_state":
			_send_state(client, room)
		"set_character":
			if room.gameStarted:
				_error(client, "Game already started")
				return
			var result := _room_registry.set_player_character(room.id, client.user_id, int(msg.get("characterId", 0)))
			if result.has("error"):
				_error(client, result.error)
				return
			_broadcast_to_room(room.id, _room_registry.get_room_state(room.id))
		"add_bot", "remove_bot", "update_bot", "set_room_settings", "start_game":
			if room.hostUserId != client.user_id:
				_error(client, "Only host can change the room or start the game")
				return
			if room.gameStarted:
				_error(client, "Game already started")
				return
			var host_result: Dictionary = {}
			match type:
				"add_bot":
					host_result = _room_registry.add_bot(room.id, int(msg.get("botDifficulty", 1)), int(msg.get("characterId", 0)))
				"remove_bot":
					host_result = _room_registry.remove_bot(room.id, msg.get("botUserId", ""))
				"update_bot":
					host_result = _room_registry.update_bot(room.id, str(msg.get("botUserId", "")), int(msg.get("botDifficulty", -1)), int(msg.get("characterId", -1)))
				"set_room_settings":
					if msg.has("mapId") and not MapCatalog.has_map(str(msg.mapId)):
						_error(client, "Unknown map")
						return
					room.maxTurns = clampi(int(msg.get("maxTurns", room.maxTurns)), 1, 99)
					if msg.has("mapId"):
						room.mapId = str(msg.mapId)
				"start_game":
					host_result = _room_registry.start_game(room.id)
			if host_result.has("error"):
				_error(client, host_result.error)
				return
			_broadcast_to_room(room.id, _room_registry.get_room_state(room.id))
			if type == "start_game":
				_start_game(room)
		_:
			var session: GameSession = _room_sessions.get(room.id)
			if session == null:
				_error(client, "Game has not started")
			elif not GameProtocol.dispatch_request(session, _get_player_number(room, client.user_id), msg):
				_error(client, "Unknown request")


func _attach(client: ServerClient, msg: Dictionary) -> void:
	if not client.user_id.is_empty():
		_error(client, "Connection is already attached")
		return

	var user_id: Variant = msg.get("userId")
	if not user_id is String or user_id.is_empty() or user_id.length() > 128 or user_id.begins_with("BOT_"):
		_error(client, "Invalid userId")
		return

	var old: ServerClient = _user_to_client.get(user_id)
	if old != null:
		old.peer.close(4001, "Connected from another session")

	client.user_id = user_id
	_user_to_client[user_id] = client
	_disconnected_until.erase(user_id)
	client.send({"type": "connected", "userId": user_id})

	var room := _room_registry.find_room_for_user(user_id)
	if not room.is_empty():
		_room_registry.set_connected(room.id, user_id, true)
		_set_session_connected(room, user_id, true)
		_broadcast_to_room(room.id, _room_registry.get_room_state(room.id))
		if room.gameStarted:
			_send_state(client, room)


func _start_game(room: Dictionary) -> void:
	var session := GameSession.new()
	session.set_map(str(room.get("mapId", MapCatalog.DEFAULT_MAP_ID)))
	session.max_turns = room.maxTurns
	session.decision_timeout = 90.0
	add_child(session)
	var configs: Array = []
	var all_players: Array = room.players + room.bots
	all_players.sort_custom(func(a, b): return a.playerNumber < b.playerNumber)
	for player in all_players:
		configs.append({
			"name": player.playerName, "characterId": player.characterId,
			"isBot": player.isBot, "botDifficulty": player.get("botDifficulty", 1),
			"userId": player.userId,
		})
	session.room_id = room.id
	_room_sessions[room.id] = session
	GameProtocol.connect_session(session, func(event: Dictionary): _broadcast_to_room(room.id, event))
	session.game_over.connect(_on_session_game_over.bind(session))
	_broadcast_to_room(room.id, {"type": "game_starting", "roomId": room.id})
	session.start_game(configs)


func _on_session_game_over(_players: Array, session: GameSession) -> void:
	_report_match_result(session.get_match_result())


func _report_match_result(payload: Dictionary) -> void:
	var backend_url := OS.get_environment("BACKEND_URL").strip_edges()
	var secret := OS.get_environment("GAME_RESULTS_SECRET").strip_edges()

	if backend_url.is_empty() or secret.is_empty():
		push_warning("Skipping match report: BACKEND_URL and GAME_RESULTS_SECRET must be set")
		return

	var http := HTTPRequest.new()
	http.timeout = 10.0
	add_child(http)
	http.request_completed.connect(func(_result, response_code, _headers, _body):
		if response_code < 200 or response_code >= 300:
			push_error("Match report rejected with HTTP %d" % response_code)
		http.queue_free()
	)

	var error := http.request(
		backend_url.trim_suffix("/") + "/internal/game-results",
		["Content-Type: application/json", "X-Game-Server-Secret: " + secret],
		HTTPClient.METHOD_POST,
		JSON.stringify(payload)
	)

	if error != OK:
		push_error("Could not send match report: %s" % error_string(error))
		http.queue_free()


func _send_state(client: ServerClient, room: Dictionary) -> void:
	var session: GameSession = _room_sessions.get(room.id)
	if session != null:
		client.send({"type": "game_state", "state": session.to_state_dict(), "resync": true})
	else:
		client.send(_room_registry.get_room_state(room.id))


func _get_player_number(room: Dictionary, user_id: String) -> int:
	for player in room.players:
		if player.userId == user_id:
			return int(player.playerNumber)
	return 0


func _valid_fields(msg: Dictionary) -> bool:
	for field in ["playerName", "roomId", "botUserId", "itemName", "mode", "mapId"]:
		if msg.has(field) and (not msg[field] is String or msg[field].length() > 128):
			return false

	for field in ["characterId", "botDifficulty", "maxTurns", "spaceId", "customValue"]:
		if msg.has(field):
			var value: Variant = msg[field]
			if not (value is int or value is float) or not is_finite(float(value)) or value != floor(float(value)) or abs(float(value)) > 1000000:
				return false

	if msg.has("input"):
		if not msg.input is Dictionary:
			return false
		for value in msg.input.values():
			if value is String:
				if value.length() > 32:
					return false
			elif value is int or value is float:
				if not is_finite(float(value)) or abs(float(value)) > 1000000:
					return false
			elif not value is bool:
				return false

	return true


func _error(client: ServerClient, message: String) -> void:
	client.send({"type": "error", "message": message})


func _count_map_spaces() -> int:
	var file := FileAccess.open(MapCatalog.json_path(MapCatalog.DEFAULT_MAP_ID), FileAccess.READ)
	if file == null:
		return -1
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		return -1
	return parsed.get("spaces", []).size()
