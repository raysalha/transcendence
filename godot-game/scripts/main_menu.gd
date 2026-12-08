extends Control


func _ready() -> void:
	if GameInput.touch_enabled:
		TouchLayout.scroll_menu($VBoxContainer)

	get_tree().set_meta("online_mode", false)


func _on_local_button_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/offline_lobby.tscn")


func _on_online_button_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/online_menu.tscn")


func _on_minigames_button_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/minigames.tscn")
