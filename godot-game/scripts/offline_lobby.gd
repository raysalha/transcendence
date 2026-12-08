extends Control

@onready var player_options = [
	$VBoxContainer/Players/Player1/OptionButton,
	$VBoxContainer/Players/Player2/OptionButton,
	$VBoxContainer/Players/Player3/OptionButton,
	$VBoxContainer/Players/Player4/OptionButton
]

@onready var player_names = [
	$VBoxContainer/Players/Player1/LineEdit,
	$VBoxContainer/Players/Player2/LineEdit,
	$VBoxContainer/Players/Player3/LineEdit,
	$VBoxContainer/Players/Player4/LineEdit
]

@onready var character_options = [
	$VBoxContainer/Players/Player1/CharacterOption,
	$VBoxContainer/Players/Player2/CharacterOption,
	$VBoxContainer/Players/Player3/CharacterOption,
	$VBoxContainer/Players/Player4/CharacterOption
]

@onready var character_previews = [
	$VBoxContainer/Players/Player1/CharacterPreview,
	$VBoxContainer/Players/Player2/CharacterPreview,
	$VBoxContainer/Players/Player3/CharacterPreview,
	$VBoxContainer/Players/Player4/CharacterPreview
]

@onready var difficulty_options = [
	$VBoxContainer/Players/Player1/DifficultyOption,
	$VBoxContainer/Players/Player2/DifficultyOption,
	$VBoxContainer/Players/Player3/DifficultyOption,
	$VBoxContainer/Players/Player4/DifficultyOption
]

@onready var eta_label: Label = $VBoxContainer/Turns/ETALabel
@onready var turns_option = $VBoxContainer/Turns/TurnsOption
@onready var map_option = $VBoxContainer/Map/MapOption


func _ready():
	if GameInput.touch_enabled:
		TouchLayout.scroll_menu($VBoxContainer)

	get_tree().set_meta("online_mode", false)
	turns_option.select(3)
	_on_turns_option_item_selected(3)
	_populate_maps()

	player_options[0].select(0)
	for i in range(1, 4):
		player_options[i].select(1)

	for i in range(4):
		character_options[i].item_selected.connect(_on_character_selected.bind(i))
		player_options[i].item_selected.connect(_on_player_type_selected.bind(i))
		character_options[i].select(i % 3)
		difficulty_options[i].select(1)
		_update_difficulty_control(i)
	_refresh_character_previews()


func _on_start_button_pressed():
	if NetworkManager.is_online and not NetworkManager.room_id.is_empty():
		NetworkManager.leave_room()
	get_tree().set_meta("online_mode", false)
	var player_types := []
	var names := []
	var character_ids := _resolved_character_ids()
	var bot_difficulties := []

	for i in range(4):
		player_types.append(player_options[i].selected == 1)
		bot_difficulties.append(difficulty_options[i].selected)

		var player_name = player_names[i].text.strip_edges()
		if player_name.is_empty():
			player_name = "Player " + str(i + 1)
		names.append(player_name)

	get_tree().set_meta("player_types", player_types)
	get_tree().set_meta("player_names", names)
	get_tree().set_meta("character_ids", character_ids)
	get_tree().set_meta("bot_difficulties", bot_difficulties)
	get_tree().set_meta("max_turns", int(turns_option.get_item_text(turns_option.selected)))
	get_tree().set_meta("map_id", MapCatalog.id_for_index(map_option.selected))
	get_tree().change_scene_to_file("res://scenes/turn_order.tscn")


func _on_back_button_pressed():
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _populate_maps() -> void:
	map_option.clear()
	for definition in MapCatalog.maps():
		map_option.add_item(str(definition.label))
	map_option.select(MapCatalog.default_index())


func _update_difficulty_control(player_index: int):
	difficulty_options[player_index].disabled = player_options[player_index].selected == 0


func _selected_character_choices() -> Array[int]:
	var choices: Array[int] = []
	for option in character_options:
		choices.append(option.selected + 1)
	return choices


func _resolved_character_ids() -> Array[int]:
	return CharacterVariants.resolve_many(_selected_character_choices())


func _refresh_character_previews() -> void:
	var ids := _resolved_character_ids()
	for i in range(character_previews.size()):
		var tex_path := "res://assets/characters/%d/character.png" % ids[i]
		if ResourceLoader.exists(tex_path):
			character_previews[i].texture = load(tex_path)
		else:
			character_previews[i].texture = null


func _on_character_selected(_index: int, _player_index: int):
	_refresh_character_previews()


func _on_player_type_selected(_index: int, player_index: int):
	_update_difficulty_control(player_index)


func _on_turns_option_item_selected(index: int) -> void:
	match index:
		0:
			eta_label.text = "15 min."
		1:
			eta_label.text = "30 min."
		2:
			eta_label.text = "45 min."
		3:
			eta_label.text = "60 min."
		4:
			eta_label.text = "75 min."
		5:
			eta_label.text = "90 min."
