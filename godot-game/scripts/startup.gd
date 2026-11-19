extends Node

# Boot scene to route the correct entry point because godot is stupid.
#
# - Web export -> client main scene
# - Dedicated-server export -> game server

const MAIN_SCENE := "res://scenes/main_menu.tscn"
const ONLINE_MENU_SCENE := "res://scenes/online_menu.tscn"
const SERVER_SCENE := "res://scenes/server.tscn"


func _ready() -> void:
	# yes this line is necesary.
	# Because the tree is still adding this scene during _ready, so defer the swap.
	_route.call_deferred()


func _route() -> void:
	if OS.has_feature("web"):
		var next_scene := MAIN_SCENE
		if not _get_invite_join_code().is_empty():
			next_scene = ONLINE_MENU_SCENE
		get_tree().change_scene_to_file(next_scene)
		return

	if OS.has_feature("dedicated_server"):
		get_tree().change_scene_to_file(SERVER_SCENE)
		return

	if DisplayServer.get_name() == "headless":
		var args := OS.get_cmdline_user_args()
		for arg in args:
			if arg == "--server" or arg.begins_with("--port="):
				get_tree().change_scene_to_file(SERVER_SCENE)
				return
		get_tree().change_scene_to_file(MAIN_SCENE)
		return

	get_tree().change_scene_to_file(MAIN_SCENE)


func _get_invite_join_code() -> String:
	if not OS.has_feature("web"):
		return ""
	var code := str(JavaScriptBridge.eval("window.parent.__GAME_JOIN_ROOM || ''")).strip_edges().to_upper()
	if code.is_empty():
		code = str(JavaScriptBridge.eval(
			"new URLSearchParams(window.location.search).get('join') || ''"
		)).strip_edges().to_upper()
	return code
