extends Control

@onready var room_code_label = $VBoxContainer/RoomInfo/RoomCodeLabel
@onready var host_label = $VBoxContainer/RoomInfo/HostLabel
@onready var turns_option = $VBoxContainer/Settings/TurnsOption
@onready var map_option = $VBoxContainer/Settings/MapOption
@onready var start_button = $VBoxContainer/Controls/StartButton
@onready var leave_button = $VBoxContainer/Controls/LeaveButton
@onready var status_label = $VBoxContainer/StatusLabel
@onready var slots = [
	$VBoxContainer/Players/Slot1,
	$VBoxContainer/Players/Slot2,
	$VBoxContainer/Players/Slot3,
	$VBoxContainer/Players/Slot4,
]

var is_host := false
var room_id := ""
var players: Array = []
var host_user_id := ""
var _updating_ui := false
var _navigating_to_game := false

const TURN_OPTIONS := [5, 10, 15, 20, 25, 30]


func _ready():
	NetworkManager.room_state.connect(_on_room_state)
	NetworkManager.turn_order_updated.connect(_on_turn_order_updated)
	NetworkManager.server_error.connect(_on_server_error)
	NetworkManager.disconnected.connect(_on_disconnected)

	turns_option.clear()
	for turns in TURN_OPTIONS:
		turns_option.add_item(str(turns))
	turns_option.item_selected.connect(_on_turns_selected)
	_on_turns_option_item_selected(3)
	_populate_maps()

	room_id = NetworkManager.room_id
	if room_code_label:
		room_code_label.text = "Room Code: " + str(room_id)
	_select_turns(NetworkManager.last_max_turns)
	_select_map(NetworkManager.last_map_id)
	if NetworkManager.has_room_state:
		_on_room_state(NetworkManager.last_room_id, NetworkManager.last_room_players, NetworkManager.last_host_user_id)
	_update_ui()


func _populate_maps() -> void:
	map_option.clear()
	for definition in MapCatalog.maps():
		map_option.add_item(str(definition.label))


func _select_turns(value: int) -> void:
	var index := TURN_OPTIONS.find(value)
	turns_option.select(index if index >= 0 else 3)


func _select_map(map_id: String) -> void:
	map_option.select(MapCatalog.index_for_id(map_id))


func _on_turns_selected(index: int):
	if _updating_ui:
		return
	if is_host and index >= 0 and index < TURN_OPTIONS.size():
		NetworkManager.set_room_settings({"maxTurns": TURN_OPTIONS[index]})


func _on_map_selected(index: int) -> void:
	if _updating_ui:
		return
	if is_host:
		NetworkManager.set_room_settings({"mapId": MapCatalog.id_for_index(index)})


func _on_room_state(rid: String, plist: Array, h_uid: String):
	room_id = rid
	players = plist
	host_user_id = h_uid
	is_host = (host_user_id == NetworkManager.user_id)
	_updating_ui = true
	turns_option.disabled = not is_host
	map_option.disabled = not is_host
	_select_turns(NetworkManager.last_max_turns)
	_select_map(NetworkManager.last_map_id)
	_updating_ui = false
	if room_code_label:
		room_code_label.text = "Room Code: " + str(room_id)
	_update_ui()

	# The host receives the same room_state as everyone else. Move on game start
	# here too instead of relying only on turn_order_state, which can arrive before
	# this scene has been fully entered on one of the clients.
	if NetworkManager.last_game_started:
		_start_online_game_scene()


func _start_online_game_scene() -> void:
	if _navigating_to_game or not is_inside_tree():
		return
	_navigating_to_game = true
	get_tree().set_meta("online_mode", true)
	get_tree().set_meta("map_id", NetworkManager.last_map_id)
	var next_scene := "res://scenes/turn_order.tscn"
	if not NetworkManager.last_turn_order_active and not NetworkManager.last_turn_order_complete.is_empty():
		next_scene = "res://scenes/main.tscn"
	get_tree().change_scene_to_file.call_deferred(next_scene)


func _update_ui():
	if host_label:
		var host_name := host_user_id
		for p in players:
			if str(p.get("userId", "")) == host_user_id:
				host_name = str(p.get("playerName", host_user_id))
				break
		host_label.text = "Host: " + host_name

	var by_number := {}
	for p in players:
		by_number[int(p.get("playerNumber", 0))] = p

	for i in range(slots.size()):
		_render_slot(slots[i], i + 1, by_number.get(i + 1, {}))

	start_button.visible = is_host and not NetworkManager.last_game_started
	start_button.disabled = players.size() < 4 or NetworkManager.last_game_started


func _render_slot(slot: VBoxContainer, player_number: int, player: Dictionary) -> void:
	var preview: TextureRect = slot.get_node("CharacterPreview")
	var name_label: Label = slot.get_node("NameLabel")
	var info_label: Label = slot.get_node("InfoLabel")
	var controls: VBoxContainer = slot.get_node("Controls")
	for child in controls.get_children():
		child.queue_free()

	if player.is_empty():
		preview.texture = null
		name_label.text = "Player %d" % player_number
		info_label.text = "Empty"
		if is_host:
			var add := Button.new()
			add.text = "Add Bot Here"
			add.disabled = players.size() >= 4
			add.pressed.connect(func(): _add_bot_with_defaults(player_number))
			controls.add_child(add)
		return

	var character_id := clampi(int(player.get("characterId", player_number)), 1, 4)
	var tex_path := "res://assets/characters/%d/character.png" % character_id
	if ResourceLoader.exists(tex_path):
		preview.texture = load(tex_path)
	else:
		preview.texture = null
	name_label.text = str(player.get("playerName", "Player %d" % player_number))

	var is_bot := bool(player.get("isBot", false))
	var connected := bool(player.get("connected", true))
	var is_me := str(player.get("userId", "")) == NetworkManager.user_id
	if is_bot:
		info_label.text = "Bot • %s" % _difficulty_label(int(player.get("botDifficulty", 1)))
		if is_host:
			_add_bot_controls(controls, player)
	elif not connected:
		info_label.text = "Disconnected"
	elif is_me:
		var guest_tag := " (Guest)" if bool(player.get("isGuest", false)) else ""
		info_label.text = "You" + guest_tag + (" (Host)" if is_host else "")
		_add_character_controls(controls, character_id)
	else:
		var kind := "Guest" if bool(player.get("isGuest", false)) else "Human"
		info_label.text = kind + (" (Host)" if str(player.get("userId", "")) == host_user_id else "")


func _add_bot_controls(controls: VBoxContainer, player: Dictionary) -> void:
	var bot_id := str(player.get("userId", ""))
	var diff := OptionButton.new()
	for label in ["Easy", "Normal", "Hard"]:
		diff.add_item(label)
	diff.select(clampi(int(player.get("botDifficulty", 1)), 0, 2))
	var char_opt := OptionButton.new()
	for i in range(1, 5):
		char_opt.add_item("Character %d" % i)
	char_opt.select(clampi(int(player.get("characterId", 1)), 1, 4) - 1)
	var rem := Button.new()
	rem.text = "Remove"
	controls.add_child(diff)
	controls.add_child(char_opt)
	controls.add_child(rem)
	diff.item_selected.connect(func(index): _on_bot_config_changed(bot_id, index, char_opt.selected + 1))
	char_opt.item_selected.connect(func(index): _on_bot_config_changed(bot_id, diff.selected, index + 1))
	rem.pressed.connect(func(): _on_remove_bot(bot_id))


func _add_character_controls(controls: VBoxContainer, current_character_id: int) -> void:
	var char_opt := OptionButton.new()
	for i in range(1, 5):
		char_opt.add_item("Character %d" % i)
	char_opt.select(clampi(current_character_id, 1, 4) - 1)
	controls.add_child(char_opt)
	char_opt.item_selected.connect(func(index):
		if _updating_ui:
			return
		var character_id = index + 1
		if character_id != clampi(current_character_id, 1, 4):
			NetworkManager.set_character(character_id)
	)


func _difficulty_label(difficulty: int) -> String:
	return ["Easy", "Normal", "Hard"][clampi(difficulty, 0, 2)]


func _add_bot_with_defaults(character_id: int = 0) -> void:
	if not is_host:
		return
	var difficulty = 1
	NetworkManager.add_bot(difficulty, character_id)


func _on_bot_config_changed(bot_user_id: String, difficulty: int, character_id: int):
	if is_host and bot_user_id != "":
		NetworkManager.update_bot(bot_user_id, difficulty, character_id)


func _on_remove_bot(bot_user_id: String):
	if is_host and bot_user_id != "":
		NetworkManager.remove_bot(bot_user_id)


func _on_start_game_pressed():
	if is_host:
		NetworkManager.start_game()


func _on_leave_pressed():
	NetworkManager.leave_room()
	get_tree().set_meta("online_mode", false)
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _on_turn_order_updated(_state: Dictionary):
	_start_online_game_scene()


func _on_server_error(msg: String):
	if status_label:
		status_label.text = msg


func _on_disconnected():
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _exit_tree():
	if NetworkManager.room_state.is_connected(_on_room_state):
		NetworkManager.room_state.disconnect(_on_room_state)
	if NetworkManager.turn_order_updated.is_connected(_on_turn_order_updated):
		NetworkManager.turn_order_updated.disconnect(_on_turn_order_updated)
	if NetworkManager.server_error.is_connected(_on_server_error):
		NetworkManager.server_error.disconnect(_on_server_error)
	if NetworkManager.disconnected.is_connected(_on_disconnected):
		NetworkManager.disconnected.disconnect(_on_disconnected)


func _on_turns_option_item_selected(index: int) -> void:
	match index:
		0:
			$VBoxContainer/Settings/ETALabel.text = "15 min."
		1:
			$VBoxContainer/Settings/ETALabel.text = "30 min."
		2:
			$VBoxContainer/Settings/ETALabel.text = "45 min."
		3:
			$VBoxContainer/Settings/ETALabel.text = "60 min."
		4:
			$VBoxContainer/Settings/ETALabel.text = "75 min."
		5:
			$VBoxContainer/Settings/ETALabel.text = "90 min."
