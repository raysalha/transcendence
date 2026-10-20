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

@onready var turns_option = $VBoxContainer/Turns/TurnsOption
@onready var server_url = $VBoxContainer/Online/ServerUrl
@onready var room_id_input = $VBoxContainer/Online/RoomId
@onready var status_label = $VBoxContainer/Online/StatusLabel


func _ready():
	if OS.has_feature("web"):
		server_url.hide()
	turns_option.select(3)
	_on_turns_option_item_selected(3)

	player_options[0].select(0)
	for i in range(1, 4):
		player_options[i].select(1)

	for i in range(4):
		character_options[i].select(i)
		difficulty_options[i].select(1)
		_update_difficulty_control(i)
		_update_character_preview(i)


func _on_start_button_pressed():
	var player_types := []
	var names := []
	var character_ids := []
	var bot_difficulties := []

	for i in range(4):
		player_types.append(player_options[i].selected == 1)
		character_ids.append(character_options[i].selected + 1)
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
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _on_host_button_pressed():
	await _start_online_game_host()


func _on_join_button_pressed():
	await _start_online_game_join()


func _start_online_game_host():
	var token := _get_embedded_access_token()
	if token.is_empty():
		status_label.text = "Sign in through the website to play online."
		return
	status_label.text = "Connecting to game server..."
	NetworkManager.connect_to_server(_get_game_server_url(), token)
	var user_id: String = await NetworkManager.connected
	if user_id.is_empty():
		status_label.text = "The game server did not authenticate this client."
		return

	get_tree().set_meta("online_mode", true)
	NetworkManager.create_room()
	await NetworkManager.room_created
	get_tree().set_meta("online_mode", true)
	get_tree().change_scene_to_file("res://scenes/online_lobby.tscn")


func _start_online_game_join():
	var token := _get_embedded_access_token()
	if token.is_empty():
		status_label.text = "Sign in through the website to play online."
		return
	var room_id = room_id_input.text.strip_edges()
	if room_id.is_empty():
		status_label.text = "Enter a room code to join."
		return
	status_label.text = "Connecting to game server..."
	NetworkManager.connect_to_server(_get_game_server_url(), token)
	var user_id: String = await NetworkManager.connected
	if user_id.is_empty():
		status_label.text = "The game server did not authenticate this client."
		return

	get_tree().set_meta("online_mode", true)
	NetworkManager.join_room(room_id)
	await NetworkManager.room_state
	get_tree().change_scene_to_file("res://scenes/online_lobby.tscn")


func _get_embedded_access_token() -> String:
	if not OS.has_feature("web"):
		return ""
	return str(JavaScriptBridge.eval("window.parent.__GAME_ACCESS_TOKEN || ''"))


func _get_game_server_url() -> String:
	if OS.has_feature("web"):
		return str(JavaScriptBridge.eval("window.parent.__GAME_SERVER_URL || ''"))
	return server_url.text.strip_edges()


func _update_difficulty_control(player_index: int):
	difficulty_options[player_index].disabled = player_options[player_index].selected == 0


func _update_character_preview(player_index: int):
	var character_id = character_options[player_index].selected + 1
	character_previews[player_index].texture = load(
		"res://assets/characters/%d/character.png" % character_id
	)


func _on_character_selected_1(_index: int):
	_update_character_preview(0)


func _on_character_selected_2(_index: int):
	_update_character_preview(1)


func _on_character_selected_3(_index: int):
	_update_character_preview(2)


func _on_character_selected_4(_index: int):
	_update_character_preview(3)


func _on_player_type_selected_1(_index: int):
	_update_difficulty_control(0)


func _on_player_type_selected_2(_index: int):
	_update_difficulty_control(1)


func _on_player_type_selected_3(_index: int):
	_update_difficulty_control(2)


func _on_player_type_selected_4(_index: int):
	_update_difficulty_control(3)


func _on_turns_option_item_selected(index: int) -> void:
	match index:
		0:
			$VBoxContainer/Turns/ETALabel.text = "15 min."
		1:
			$VBoxContainer/Turns/ETALabel.text = "30 min."
		2:
			$VBoxContainer/Turns/ETALabel.text = "45 min."
		3:
			$VBoxContainer/Turns/ETALabel.text = "60 min."
		4:
			$VBoxContainer/Turns/ETALabel.text = "75 min."
		5:
			$VBoxContainer/Turns/ETALabel.text = "90 min."
