extends Control

@onready var room_code_label = $VBoxContainer/RoomInfo/RoomCodeLabel
@onready var host_label = $VBoxContainer/RoomInfo/HostLabel
@onready var players_list = $VBoxContainer/PlayersList
@onready var turns_option = $VBoxContainer/Settings/TurnsOption
@onready var start_button = $VBoxContainer/Controls/StartButton
@onready var leave_button = $VBoxContainer/Controls/LeaveButton
@onready var status_label = $VBoxContainer/StatusLabel
@onready var bot_slot_container = $VBoxContainer/BotSlots
@onready var add_bot_button = $VBoxContainer/Settings/AddBotButton
@onready var settings_box = $VBoxContainer/Settings

var is_host = false
var room_id = ""
var players: Array = []
var host_user_id = ""
var _updating_ui := false
var _add_bot_difficulty: OptionButton
var _add_bot_character: OptionButton

func _ready():
	NetworkManager.room_state.connect(_on_room_state)
	NetworkManager.game_starting.connect(_on_game_starting)
	NetworkManager.server_error.connect(_on_server_error)
	NetworkManager.disconnected.connect(_on_disconnected)

	_add_bot_difficulty = OptionButton.new()
	for label in ["Easy", "Normal", "Hard"]:
		_add_bot_difficulty.add_item(label)
	_add_bot_difficulty.select(1)
	settings_box.add_child(_add_bot_difficulty)
	settings_box.move_child(_add_bot_difficulty, add_bot_button.get_index())

	_add_bot_character = OptionButton.new()
	for i in range(1, 5):
		_add_bot_character.add_item("Char %d" % i)
	_add_bot_character.select(0)
	settings_box.add_child(_add_bot_character)
	settings_box.move_child(_add_bot_character, add_bot_button.get_index())

	room_id = NetworkManager.room_id
	if room_code_label:
		room_code_label.text = "Room Code: " + str(room_id)
	turns_option.select([5, 10, 15, 20, 25, 30].find(NetworkManager.last_max_turns))
	if NetworkManager.has_room_state:
		_on_room_state(NetworkManager.last_room_id, NetworkManager.last_room_players, NetworkManager.last_host_user_id)
	_update_ui()

func _on_turns_selected(index: int):
	if _updating_ui:
		return
	var turns = [5, 10, 15, 20, 25, 30][index]
	if is_host:
		NetworkManager.set_room_settings({"maxTurns": turns})

func _on_room_state(rid: String, plist: Array, h_uid: String):
	room_id = rid
	players = plist
	host_user_id = h_uid
	is_host = (host_user_id == NetworkManager.user_id)
	_updating_ui = true
	turns_option.disabled = not is_host
	turns_option.select([5, 10, 15, 20, 25, 30].find(NetworkManager.last_max_turns))
	_updating_ui = false
	_update_ui()

func _update_ui():
	if host_label:
		host_label.text = "Host: " + (host_user_id if host_user_id != "" else NetworkManager.user_id)
	if players_list:
		var text = ""
		for p in players:
			var player_name = p.get("playerName", "Player")
			var num = p.get("playerNumber", 0)
			var is_bot = bool(p.get("isBot", false))
			if is_bot:
				text += "  %d. %s [Bot, %s, Char %d]\n" % [num, player_name, _difficulty_label(int(p.get("botDifficulty", 1))), int(p.get("characterId", 1))]
			else:
				text += "  %d. %s [Human, Char %d]\n" % [num, player_name, int(p.get("characterId", 1))]
		players_list.text = text
	if add_bot_button:
		add_bot_button.visible = is_host
	if _add_bot_difficulty:
		_add_bot_difficulty.visible = is_host
	if _add_bot_character:
		_add_bot_character.visible = is_host
	if start_button:
		start_button.visible = is_host
		var total = players.size()
		start_button.disabled = (total < 4)
	if bot_slot_container:
		bot_slot_container.visible = is_host
		for child in bot_slot_container.get_children():
			child.queue_free()
		for p in players:
			if not bool(p.get("isBot", false)):
				continue
			var h = HBoxContainer.new()
			var lbl = Label.new()
			lbl.text = str(p.get("playerName", "Bot"))
			lbl.custom_minimum_size.x = 90
			var diff = OptionButton.new()
			for label in ["Easy", "Normal", "Hard"]:
				diff.add_item(label)
			diff.select(clampi(int(p.get("botDifficulty", 1)), 0, 2))
			var char_opt = OptionButton.new()
			for i in range(1, 5):
				char_opt.add_item("Char %d" % i)
			char_opt.select(clampi(int(p.get("characterId", 1)), 1, 4) - 1)
			var rem = Button.new()
			rem.text = "Remove"
			h.add_child(lbl)
			h.add_child(diff)
			h.add_child(char_opt)
			h.add_child(rem)
			bot_slot_container.add_child(h)
			var bot_id := str(p.get("userId", ""))
			diff.item_selected.connect(func(index): _on_bot_config_changed(bot_id, index, char_opt.selected + 1))
			char_opt.item_selected.connect(func(index): _on_bot_config_changed(bot_id, diff.selected, index + 1))
			rem.pressed.connect(func(): _on_remove_bot(bot_id))

func _difficulty_label(difficulty: int) -> String:
	return ["Easy", "Normal", "Hard"][clampi(difficulty, 0, 2)]

func _on_bot_config_changed(bot_user_id: String, difficulty: int, character_id: int):
	if is_host and bot_user_id != "":
		NetworkManager.update_bot(bot_user_id, difficulty, character_id)

func _on_remove_bot(bot_user_id: String):
	if is_host and bot_user_id != "":
		NetworkManager.remove_bot(bot_user_id)

func _on_add_bot_pressed():
	if not is_host:
		return
	var difficulty := _add_bot_difficulty.selected if _add_bot_difficulty else 1
	var character_id := (_add_bot_character.selected + 1) if _add_bot_character else 0
	NetworkManager.add_bot(difficulty, character_id)

func _on_start_game_pressed():
	if is_host:
		NetworkManager.start_game()

func _on_leave_pressed():
	NetworkManager.leave_room()
	get_tree().set_meta("online_mode", false)
	get_tree().change_scene_to_file("res://scenes/setup.tscn")

func _on_game_starting(_rid: String):
	get_tree().set_meta("online_mode", true)
	get_tree().change_scene_to_file("res://scenes/main.tscn")

func _on_server_error(msg: String):
	if status_label:
		status_label.text = msg

func _on_disconnected():
	get_tree().change_scene_to_file("res://scenes/setup.tscn")

func _exit_tree():
	NetworkManager.room_state.disconnect(_on_room_state)
	NetworkManager.game_starting.disconnect(_on_game_starting)
	NetworkManager.server_error.disconnect(_on_server_error)
	NetworkManager.disconnected.disconnect(_on_disconnected)
