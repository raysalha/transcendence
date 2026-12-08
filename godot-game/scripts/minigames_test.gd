extends Control


func _ready() -> void:
	if GameInput.touch_enabled:
		$VBoxContainer/Games.columns = 2
		$VBoxContainer/Games.add_theme_constant_override("h_separation", 16)
		$VBoxContainer/Games.add_theme_constant_override("v_separation", 16)
		TouchLayout.scroll_menu($VBoxContainer)


func _on_coin_scramble_pressed() -> void:
	_launch("coin_scramble")


func _on_button_mash_pressed() -> void:
	_launch("button_mash")


func _on_leaf_leap_pressed() -> void:
	_launch("leaf_leap")


func _on_speed_hockey_pressed() -> void:
	_launch("speed_hockey")

func _on_minesweeper_pressed() -> void:
	_launch("pushy_penguins")


func _on_back_button_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _launch(minigame_id: String) -> void:
	get_tree().set_meta("test_minigame_id", minigame_id)
	get_tree().set_meta("online_mode", false)
	get_tree().change_scene_to_file("res://scenes/minigame_test.tscn")
