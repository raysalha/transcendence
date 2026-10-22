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


func _ready() -> void:
	Engine.max_fps = TPS

	var port := _resolve_port()
	var err := _tcp.listen(port)
	if err != OK:
		push_error("Could not listen on port %d: %s" % [port, error_string(err)])
		get_tree().quit(1)
		return

	print("[server] listening on port %d (display=%s)" % [port, DisplayServer.get_name()])
	_probe_map_loading()


func _process(_delta: float) -> void:
	_accept_connections()
	_serve_clients()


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

		# Queued now, delivered the moment the handshake completes.
		client.send({"type": "connected"})
		print("[server] client %d connected (%s:%d)" % [
			client.id,
			ws.get_connected_host(),
			ws.get_connected_port(),
		])


func _serve_clients() -> void:
	for client in _clients:
		var packets := client.poll()

		if client.get_state() == WebSocketPeer.STATE_CLOSED:
			print("[server] client %d disconnected (%s)" % [client.id, client.get_close_info()])
			_clients.erase(client)
			continue

		if not client.opened:
			# Still completing the handshake; nothing to dispatch yet.
			continue

		client.flush()
		for text in packets:
			_handle_message(client, text)


func _handle_message(client: ServerClient, text: String) -> void:
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		client.send({"type": "error", "message": "expected a JSON object"})
		return

	var msg: Dictionary = parsed
	var type := str(msg.get("type", ""))

	match type:
		"ping":
			client.send({"type": "pong", "ts": Time.get_unix_time_from_system()})
		"echo":
			client.send({"type": "echo", "payload": msg.get("payload")})
		"map_probe":
			client.send({"type": "map_probe_result", "spaces": _count_map_spaces()})
		_:
			client.send({"type": "error", "message": "unknown type '%s'" % type})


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
