extends Node

# Boot scene to route the correct entry point because godot is stupid.
#
# - Web export -> client main scene
# - Dedicated-server export -> game server

const MAIN_SCENE := "res://scenes/main_menu.tscn"
const SERVER_SCENE := "res://scenes/server.tscn"


func _ready() -> void:
	# yes this line is necesary.
	# Because the tree is still adding this scene during _ready, so defer the swap.
	_route.call_deferred()


func _route() -> void:
	if OS.has_feature("web"):
		get_tree().change_scene_to_file(MAIN_SCENE)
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
