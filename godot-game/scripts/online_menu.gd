extends Control

@onready var server_url: LineEdit = $VBoxContainer/ServerUrl
@onready var room_id_input: LineEdit = $VBoxContainer/JoinRow/RoomId
@onready var status_label: Label = $VBoxContainer/StatusLabel
@onready var host_button: Button = $VBoxContainer/Buttons/HostButton

var _online_action := ""
var _is_guest := false


func _ready() -> void:
	if GameInput.touch_enabled:
		TouchLayout.scroll_menu($VBoxContainer)

	get_tree().set_meta("online_mode", false)

	if OS.has_feature("web"):
		server_url.hide()

	_is_guest = _is_guest_session()
	if _is_guest:
		host_button.hide()
		status_label.text = "Guests can join an existing room. Ask the host for a room code."

	if get_tree().has_meta("online_error"):
		status_label.text = str(get_tree().get_meta("online_error"))
		get_tree().remove_meta("online_error")

	NetworkManager.connected.connect(_on_online_connected)
	NetworkManager.room_state.connect(_on_online_room)
	NetworkManager.connection_failed.connect(_on_online_failure)
	NetworkManager.server_error.connect(_on_online_failure)

	var join_code := _get_invite_join_code()
	if not join_code.is_empty():
		room_id_input.text = join_code
		status_label.text = "Joining room " + join_code + "…"
		_consume_invite_join_code()
		call_deferred("_begin_online", "join_room")


func _exit_tree() -> void:
	if NetworkManager.connected.is_connected(_on_online_connected):
		NetworkManager.connected.disconnect(_on_online_connected)
	if NetworkManager.room_state.is_connected(_on_online_room):
		NetworkManager.room_state.disconnect(_on_online_room)
	if NetworkManager.connection_failed.is_connected(_on_online_failure):
		NetworkManager.connection_failed.disconnect(_on_online_failure)
	if NetworkManager.server_error.is_connected(_on_online_failure):
		NetworkManager.server_error.disconnect(_on_online_failure)


func _on_host_button_pressed() -> void:
	if _is_guest:
		status_label.text = "Guests can join an existing room. Ask the host for a room code."
		return
	_begin_online("create_room")


func _on_join_button_pressed() -> void:
	if room_id_input.text.strip_edges().is_empty():
		status_label.text = "Enter a room code to join."
		return
	_begin_online("join_room")


func _on_reconnect_button_pressed() -> void:
	_begin_online("reconnect")


func _on_back_button_pressed() -> void:
	_online_action = ""
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _begin_online(action: String) -> void:
	if not _online_action.is_empty():
		return
	var token := _get_embedded_access_token()
	if token.is_empty():
		status_label.text = "Sign in through the website to play online."
		return
	_online_action = action
	if action == "reconnect":
		status_label.text = "Reconnecting to your room…"
	else:
		status_label.text = "Connecting to game server…"
	NetworkManager.connect_to_server(_get_game_server_url(), token)


func _on_online_connected(_user_id: String) -> void:
	var name_text := _resolve_online_player_name()
	if _online_action == "create_room":
		NetworkManager.create_room(name_text, 1)
	elif _online_action == "join_room":
		NetworkManager.join_room(room_id_input.text.strip_edges(), name_text, 1)
	elif _online_action == "reconnect":
		# The server re-attaches us to a room that still holds our seat and
		# pushes its state. Ask for state too so an empty lobby reports back.
		NetworkManager.get_state()


func _on_online_room(_id: String, _players: Array, _host: String) -> void:
	if _online_action.is_empty():
		return
	_online_action = ""
	get_tree().set_meta("online_mode", true)
	get_tree().set_meta("map_id", NetworkManager.last_map_id)
	var next_scene := "res://scenes/online_lobby.tscn"
	if NetworkManager.last_game_started:
		next_scene = "res://scenes/turn_order.tscn" if NetworkManager.last_turn_order_active else "res://scenes/main.tscn"
	get_tree().change_scene_to_file.call_deferred(next_scene)


func _on_online_failure(message: String) -> void:
	if _online_action == "reconnect" and message == "You are not in a room":
		message = "Your previous room is no longer available."
	_online_action = ""
	status_label.text = message


func _resolve_online_player_name() -> String:
	if not OS.has_feature("web"):
		return ""
	return str(JavaScriptBridge.eval(
		"window.parent.__GAME_PLAYER_NAME || window.parent.__GAME_DISPLAY_NAME || window.parent.__GAME_USERNAME || ''"
	)).strip_edges()


func _is_guest_session() -> bool:
	if not OS.has_feature("web"):
		return false
	return bool(JavaScriptBridge.eval("window.parent.__GAME_IS_GUEST === true"))


func _get_embedded_access_token() -> String:
	if not OS.has_feature("web"):
		return ""
	return str(JavaScriptBridge.eval("window.parent.__GAME_ACCESS_TOKEN || ''"))


func _get_game_server_url() -> String:
	if OS.has_feature("web"):
		return str(JavaScriptBridge.eval("window.parent.__GAME_SERVER_URL || ''"))
	return server_url.text.strip_edges()


func _get_invite_join_code() -> String:
	if not OS.has_feature("web"):
		return ""
	var code := str(JavaScriptBridge.eval("window.parent.__GAME_JOIN_ROOM || ''")).strip_edges().to_upper()
	if code.is_empty():
		code = str(JavaScriptBridge.eval(
			"new URLSearchParams(window.location.search).get('join') || ''"
		)).strip_edges().to_upper()
	return code


func _consume_invite_join_code() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.parent.__GAME_JOIN_ROOM = ''; window.history.replaceState({}, '', window.location.pathname)")
