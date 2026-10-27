extends Node

# Headless Godot game server.
#
# run with:
# godot --headless --path godot-game scenes/server.tscn -- --port=9999
#
# Everything after a `--` is our flags, Godot's own flags stay before it.

const DEFAULT_PORT := 9999
const TPS := 30 # FPS but for servers

var _tcp := TCPServer.new()
var _clients: Array[ServerClient] = []
var _next_client_id := 1

var _room_registry: RoomRegistry
var _client_to_user: Dictionary = {} # client -> user_id
var _user_to_client: Dictionary = {} # user_id -> client
var _room_sessions: Dictionary = {} # room_id -> GameSession
var _session_to_room: Dictionary = {} # session -> room_id


func _ready() -> void:
	Engine.max_fps = TPS
	_room_registry = RoomRegistry.new()

	var port := _resolve_port()
	var err := _tcp.listen(port)
	if err != OK:
		push_error("Could not listen on port %d: %s" % [port, error_string(err)])
		get_tree().quit(1)
		return

	print("[server] listening on port %d (display=%s)" % [port, DisplayServer.get_name()])
	_probe_map_loading()


func _process(delta: float) -> void:
	_accept_connections()
	_serve_clients()
	for session in _room_sessions.values():
		session.tick(delta)


func _resolve_port() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			return int(arg.split("=")[1])
	return DEFAULT_PORT


# Accepts pending TCP connections and hands them to a WebSocketPeer.
# `accept_stream()` only kicks off the HTTP upgrade; the peer stays in
# STATE_CONNECTING until it is polled. ServerClient takes care of the rest.
func _accept_connections() -> void:
	while _tcp.is_connection_available():
		var conn := _tcp.take_connection()
		var ws := WebSocketPeer.new()
		var err := ws.accept_stream(conn)
		if err != OK:
			push_error("WebSocket handshake failed: %s" % error_string(err))
			continue

		var client := ServerClient.new(_next_client_id, ws)
		_next_client_id += 1
		_clients.append(client)

		print("[server] client %d connected (%s:%d)" % [client.id, ws.get_connected_host(), ws.get_connected_port()])


func _serve_clients() -> void:
	for client in _clients.duplicate():
		var packets: Array[String] = client.poll()

		if client.get_state() == WebSocketPeer.STATE_CLOSED:
			print("[server] client %d disconnected (%s)" % [client.id, client.get_close_info()])
			_cleanup_client(client)
			_clients.erase(client)
			continue

		if not client.opened:
			# Still completing the handshake; nothing to dispatch yet.
			continue

		client.flush()
		for text in packets:
			_handle_message(client, text)


func _cleanup_client(client: ServerClient) -> void:
	if client.user_id == "":
		return

	_user_to_client.erase(client.user_id)
	_client_to_user.erase(client.id)
	var room := _room_registry.find_room_for_user(client.user_id)
	if room.is_empty():
		return

	var room_id := str(room.get("id", ""))
	var result := _room_registry.leave_room(room_id, client.user_id)
	if result.get("deleted", false):
		_room_sessions.erase(room_id)
	else:
		_broadcast_to_room(room_id, _room_registry.get_room_state(room_id))


func _broadcast_to_room(room_id: String, payload: Dictionary) -> void:
	var room = _room_registry.get_room(room_id)
	if room.is_empty():
		return

	var all_players = room.get("players", []) + room.get("bots", [])
	for p in all_players:
		var uid = p.get("userId", "")
		if uid == "":
			continue
		var c = _user_to_client.get(uid)
		if c != null and c.is_open():
			c.send(payload)


func _handle_message(client: ServerClient, text: String) -> void:
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		client.send({"type": "error", "message": "expected a JSON object"})
		return

	var msg: Dictionary = parsed
	var type := str(msg.get("type", ""))

	match type:
		"attach":
			if msg.has("userId"):
				client.user_id = str(msg.get("userId"))
				_client_to_user[client.id] = client.user_id
				_user_to_client[client.user_id] = client
				client.send({"type": "connected", "userId": client.user_id})
				print("[server] client %d attached user %s" % [client.id, client.user_id])
			else:
				client.send({"type": "error", "message": "userId required"})
		"create_room":
			if client.user_id == "":
				client.send({"type": "error", "message": "Not authenticated"})
				return
			var room = _room_registry.create_room(client.user_id)
			var room_id = room["id"]
			_room_registry.join_room(room_id, client.user_id, str(msg.get("playerName", "")), int(msg.get("characterId", 0)))
			client.send({"type": "room_created", "roomId": room_id, "players": _room_registry.get_room_state(room_id).get("players", []), "hostUserId": client.user_id})
			client.send(_room_registry.get_room_state(room_id))
		"join_room":
			if client.user_id == "":
				client.send({"type": "error", "message": "Not authenticated"})
				return
			var room_id = str(msg.get("roomId", "")).to_upper()
			var res = _room_registry.join_room(room_id, client.user_id, str(msg.get("playerName", "")), int(msg.get("characterId", 0)))
			if res.has("error"):
				client.send({"type": "error", "message": res["error"]})
				return
			_broadcast_to_room(room_id, _room_registry.get_room_state(room_id))
		"leave_room":
			if client.user_id == "":
				client.send({"type": "error", "message": "Not authenticated"})
				return
			var room = _find_room_for_user(client.user_id)
			if room.is_empty():
				client.send({"type": "error", "message": "You are not in a room"})
				return
			var leave_res = _room_registry.leave_room(room["id"], client.user_id)
			if not leave_res.get("deleted", false):
				_broadcast_to_room(room["id"], _room_registry.get_room_state(room["id"]))
			client.send({"type": "left_room"})
		"add_bot":
			if client.user_id == "":
				client.send({"type": "error", "message": "Not authenticated"})
				return
			var room = _find_room_for_user(client.user_id)
			if room.is_empty():
				client.send({"type": "error", "message": "You are not in a room"})
				return
			if room["hostUserId"] != client.user_id:
				client.send({"type": "error", "message": "Only host can add bots"})
				return
			var bot_res = _room_registry.add_bot(room["id"], int(msg.get("botDifficulty", 1)))
			if bot_res.has("error"):
				client.send({"type": "error", "message": bot_res["error"]})
				return
			_broadcast_to_room(room["id"], _room_registry.get_room_state(room["id"]))
		"remove_bot":
			if client.user_id == "":
				client.send({"type": "error", "message": "Not authenticated"})
				return
			var room = _find_room_for_user(client.user_id)
			if room.is_empty():
				client.send({"type": "error", "message": "You are not in a room"})
				return
			if room["hostUserId"] != client.user_id:
				client.send({"type": "error", "message": "Only host can remove bots"})
				return
			var bot_res = _room_registry.remove_bot(room["id"], str(msg.get("botUserId", "")))
			if bot_res.has("error"):
				client.send({"type": "error", "message": bot_res["error"]})
				return
			_broadcast_to_room(room["id"], _room_registry.get_room_state(room["id"]))
		"set_room_settings":
			if client.user_id == "":
				client.send({"type": "error", "message": "Not authenticated"})
				return
			var room = _find_room_for_user(client.user_id)
			if room.is_empty():
				client.send({"type": "error", "message": "You are not in a room"})
				return
			if room["hostUserId"] != client.user_id:
				client.send({"type": "error", "message": "Only host can change settings"})
				return
			if room.has("gameStarted") and room["gameStarted"]:
				client.send({"type": "error", "message": "Game already started"})
				return
			if msg.has("maxTurns"):
				room["maxTurns"] = int(msg["maxTurns"])
			_broadcast_to_room(room["id"], _room_registry.get_room_state(room["id"]))
		"start_game":
			if client.user_id == "":
				client.send({"type": "error", "message": "Not authenticated"})
				return
			var room = _find_room_for_user(client.user_id)
			if room.is_empty():
				client.send({"type": "error", "message": "You are not in a room"})
				return
			if room["hostUserId"] != client.user_id:
				client.send({"type": "error", "message": "Only host can start the game"})
				return
			var total_players = (room.get("players", []) as Array).size() + (room.get("bots", []) as Array).size()
			if total_players < 4:
				client.send({"type": "error", "message": "Need 4 total players (humans + bots) to start"})
				return
			var start_res = _room_registry.start_game(room["id"])
			if start_res.has("error"):
				client.send({"type": "error", "message": start_res["error"]})
				return
			var session = GameSession.new()
			session.max_turns = clampi(int(room.get("maxTurns", 20)), 1, 99)
			var configs: Array = []
			var all_p = (room.get("players", []) as Array) + (room.get("bots", []) as Array)
			all_p.sort_custom(func(a, b): return a.get("playerNumber", 0) < b.get("playerNumber", 0))
			for p in all_p:
				configs.append({
					"name": p.get("playerName", "Player"),
					"characterId": p.get("characterId", 1),
					"isBot": p.get("isBot", false),
					"botDifficulty": p.get("botDifficulty", 1),
					"userId": p.get("userId", "")
				})
			session.start_game(configs)
			_room_sessions[room["id"]] = session
			_session_to_room[session] = room["id"]
			_connect_session_signals(session, room["id"])
			_broadcast_to_room(room["id"], {"type": "game_starting", "roomId": room["id"]})
			_broadcast_to_room(room["id"], {"type": "game_state", "state": session.to_state_dict()})
		"roll_dice":
			if client.user_id == "": return
			var room = _find_room_for_user(client.user_id)
			if room.is_empty(): return
			var session = _room_sessions.get(room["id"])
			if session == null: return
			var pn = _get_player_number_for_user(room, client.user_id)
			if pn > 0: session.request_roll(pn)
		"move_player":
			if client.user_id == "": return
			var room = _find_room_for_user(client.user_id)
			if room.is_empty(): return
			var session = _room_sessions.get(room["id"])
			if session == null: return
			var pn = _get_player_number_for_user(room, client.user_id)
			if pn > 0: session.request_move(pn)
		"choose_path":
			if client.user_id == "": return
			var room = _find_room_for_user(client.user_id)
			if room.is_empty(): return
			var session = _room_sessions.get(room["id"])
			if session == null: return
			var pn = _get_player_number_for_user(room, client.user_id)
			if pn > 0 and msg.has("spaceId"): session.request_choose_path(pn, int(msg["spaceId"]))
		"use_item":
			if client.user_id == "": return
			var room = _find_room_for_user(client.user_id)
			if room.is_empty(): return
			var session = _room_sessions.get(room["id"])
			if session == null: return
			var pn = _get_player_number_for_user(room, client.user_id)
			if pn > 0 and msg.has("itemName"): session.request_use_item(pn, str(msg["itemName"]))
		"buy_item":
			if client.user_id == "": return
			var room = _find_room_for_user(client.user_id)
			if room.is_empty(): return
			var session = _room_sessions.get(room["id"])
			if session == null: return
			var pn = _get_player_number_for_user(room, client.user_id)
			if pn > 0 and msg.has("itemName"): session.request_buy_item(pn, str(msg["itemName"]))
		"leave_shop":
			if client.user_id == "": return
			var room = _find_room_for_user(client.user_id)
			if room.is_empty(): return
			var session = _room_sessions.get(room["id"])
			if session == null: return
			var pn = _get_player_number_for_user(room, client.user_id)
			if pn > 0: session.request_leave_shop(pn)
		"buy_star":
			if client.user_id == "": return
			var room = _find_room_for_user(client.user_id)
			if room.is_empty(): return
			var session = _room_sessions.get(room["id"])
			if session == null: return
			var pn = _get_player_number_for_user(room, client.user_id)
			if pn > 0: session.request_buy_star(pn)
		"leave_star":
			if client.user_id == "": return
			var room = _find_room_for_user(client.user_id)
			if room.is_empty(): return
			var session = _room_sessions.get(room["id"])
			if session == null: return
			var pn = _get_player_number_for_user(room, client.user_id)
			if pn > 0: session.request_leave_star(pn)
		"end_turn":
			if client.user_id == "": return
			var room = _find_room_for_user(client.user_id)
			if room.is_empty(): return
			var session = _room_sessions.get(room["id"])
			if session == null: return
			var pn = _get_player_number_for_user(room, client.user_id)
			if pn > 0: session.request_end_turn(pn)
		"get_state":
			if client.user_id == "": return
			var room = _find_room_for_user(client.user_id)
			if room.is_empty():
				client.send({"type": "error", "message": "You are not in a room"})
				return
			var session = _room_sessions.get(room["id"])
			if session != null:
				client.send({"type": "game_state", "state": session.to_state_dict()})
			else:
				client.send(_room_registry.get_room_state(room["id"]))
		"ping":
			client.send({"type": "pong", "ts": Time.get_unix_time_from_system()})
		"echo":
			client.send({"type": "echo", "payload": msg.get("payload")})
		"map_probe":
			client.send({"type": "map_probe_result", "spaces": _count_map_spaces()})
		_:
			client.send({"type": "error", "message": "unknown type '%s'" % type})


func _find_room_for_user(user_id: String) -> Dictionary:
	return _room_registry.find_room_for_user(user_id)


func _get_player_number_for_user(room: Dictionary, user_id: String) -> int:
	var all_p = (room.get("players", []) as Array) + (room.get("bots", []) as Array)
	for p in all_p:
		if p.get("userId", "") == user_id:
			return int(p.get("playerNumber", 0))
	return 0


func _connect_session_signals(session: GameSession, room_id: String) -> void:
	session.state_changed.connect(func():
		_broadcast_to_room(room_id, {"type": "game_state", "state": session.to_state_dict()})
	)
	session.dice_rolled.connect(func(pn, result, kind, parts):
		_broadcast_to_room(room_id, {"type": "dice_rolled", "playerNumber": pn, "result": result, "kind": kind, "parts": parts})
		_broadcast_to_room(room_id, {"type": "game_state", "state": session.to_state_dict()})
	)
	session.player_moved.connect(func(pn, spaces, finished):
		_broadcast_to_room(room_id, {"type": "player_moved", "playerNumber": pn, "spacesVisited": spaces, "finished": finished})
		_broadcast_to_room(room_id, {"type": "game_state", "state": session.to_state_dict()})
	)
	session.path_choice_required.connect(func(pn, options):
		_broadcast_to_room(room_id, {"type": "path_choice_required", "playerNumber": pn, "options": options})
	)
	session.encounter_required.connect(func(pn, encounter):
		_broadcast_to_room(room_id, {"type": "encounter_required", "playerNumber": pn, "encounter": encounter})
	)
	session.event_message.connect(func(msg):
		_broadcast_to_room(room_id, {"type": "event_message", "message": msg})
	)
	session.turn_changed.connect(func(pn, turn):
		_broadcast_to_room(room_id, {"type": "turn_changed", "currentPlayer": pn, "currentTurn": turn})
		_broadcast_to_room(room_id, {"type": "game_state", "state": session.to_state_dict()})
	)
	session.game_over.connect(func(players):
		_broadcast_to_room(room_id, {"type": "game_over", "players": players})
		_broadcast_to_room(room_id, {"type": "game_state", "state": session.to_state_dict()})
	)
	session.players_updated.connect(func():
		_broadcast_to_room(room_id, {"type": "game_state", "state": session.to_state_dict()})
	)


func _probe_map_loading() -> void:
	var count := _count_map_spaces()
	if count < 0:
		push_error("[server] could not read res://maps/map1.json")
		return
	print("[server] map loaded: %d spaces" % count)


func _count_map_spaces() -> int:
	var file := FileAccess.open("res://maps/map1.json", FileAccess.READ)
	if file == null:
		return -1
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return -1
	return (parsed as Dictionary).get("spaces", []).size()
