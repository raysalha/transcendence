extends Control

@onready var player_options = [
	$VBoxContainer/OptionButton1,
	$VBoxContainer/OptionButton2,
	$VBoxContainer/OptionButton3,
	$VBoxContainer/OptionButton4
]

@onready var player_names = [
	$VBoxContainer/LineEdit1,
	$VBoxContainer/LineEdit2,
	$VBoxContainer/LineEdit3,
	$VBoxContainer/LineEdit4
]

func _ready():
	player_options[0].select(0)
	for i in range(1, 4):
		player_options[i].select(1)

func _on_start_button_pressed():
	var player_types := []
	var names := []

	for i in range(4):
		player_types.append(player_options[i].selected == 1)

		var player_name = player_names[i].text.strip_edges()

		if player_name.is_empty():
			player_name = "Player " + str(i + 1)

		names.append(player_name)

	get_tree().set_meta("player_types", player_types)
	get_tree().set_meta("player_names", names)
	get_tree().change_scene_to_file("res://scenes/main.tscn")
