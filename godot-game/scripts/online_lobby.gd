extends Control

@onready var room_code_label = $VBoxContainer/RoomInfo/RoomCodeLabel
@onready var host_label = $VBoxContainer/RoomInfo/HostLabel
@onready var turns_option = $VBoxContainer/Turns/TurnsOption
@onready var eta_label = $VBoxContainer/Turns/ETALabel
@onready var map_option = $VBoxContainer/Map/MapOption
@onready var start_button = $VBoxContainer/Controls/StartButton
@onready var leave_button = $VBoxContainer/Controls/LeaveButton
@onready var status_label = $VBoxContainer/StatusLabel
@onready var slots = [
	$VBoxContainer/Players/Slot1,
	$VBoxContainer/Players/Slot2,
	$VBoxContainer/Players/Slot3,
	$VBoxContainer/Players/Slot4,
]

const TURN_OPTIONS := [5, 10, 15, 20, 25, 30]
const SLOT_EMPTY := 0
const SLOT_CPU := 1
const CHARACTER_COUNT := 4

var is_host := false
var room_id := ""
var players: Array = []
var host_user_id := ""
var _updating_ui := false
var _by_number := {}
var _navigating_to_game := false


func _ready():
	NetworkManager.room_state.connect(_on_room_state)
	NetworkManager.turn_order_updated.connect(_on_turn_order_updated)
	NetworkManager.server_error.connect(_on_server_error)
	NetworkManager.disconnected.connect(_on_disconnected)

	turns_option.clear()
	for turns in TURN_OPTIONS:
		turns_option.add_item(str(turns))
	_populate_maps()

	for i in range(slots.size()):
		var slot: VBoxContainer = slots[i]
		slot.get_node("CharacterOption").item_selected.connect(_on_slot_character_selected.bind(i + 1))
		slot.get_node("TypeOption").item_selected.connect(_on_slot_type_selected.bind(i + 1))
		slot.get_node("DifficultyOption").item_selected.connect(_on_slot_difficulty_selected.bind(i + 1))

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
	_update_eta(turns_option.selected)


func _select_map(map_id: String) -> void:
	map_option.select(MapCatalog.index_for_id(map_id))


func _update_eta(index: int) -> void:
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


func _on_turns_selected(index: int):
	_update_eta(index)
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
	_update_ui()
	_updating_ui = false
	if room_code_label:
		room_code_label.text = "Room Code: " + str(room_id)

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
	_by_number = by_number

	for i in range(slots.size()):
		_render_slot(slots[i], i + 1, by_number.get(i + 1, {}))

	start_button.visible = is_host and not NetworkManager.last_game_started
	start_button.disabled = players.size() != 4 or NetworkManager.last_game_started


func _render_slot(slot: VBoxContainer, player_number: int, player: Dictionary) -> void:
	var character_option: OptionButton = slot.get_node("CharacterOption")
	var preview: TextureRect = slot.get_node("CharacterPreview")
	var name_label: Label = slot.get_node("NameLabel")
	var type_option: OptionButton = slot.get_node("TypeOption")
	var difficulty_option: OptionButton = slot.get_node("DifficultyOption")

	var is_empty := player.is_empty()
	var is_bot := not is_empty and bool(player.get("isBot", false))
	var is_me := not is_empty and str(player.get("userId", "")) == NetworkManager.user_id
	var connected := not is_empty and bool(player.get("connected", true))
	var can_add_bot := is_empty and is_host and player_number == players.size() + 1

	var character_id := clampi(int(player.get("characterId", player_number)) if not is_empty else player_number, 1, CHARACTER_COUNT)
	character_option.select(character_id - 1)
	if is_empty:
		character_option.disabled = not can_add_bot
	elif is_bot:
		character_option.disabled = not is_host
	else:
		character_option.disabled = not is_me
	_update_character_preview(preview, character_id)

	if is_empty:
		name_label.text = "Empty"
		type_option.select(SLOT_EMPTY)
		type_option.disabled = not can_add_bot
		difficulty_option.select(1)
		difficulty_option.disabled = not can_add_bot
		return

	var player_name := str(player.get("playerName", "Player %d" % player_number))
	var tags: Array = []
	if is_me:
		tags.append("You")
	if str(player.get("userId", "")) == host_user_id:
		tags.append("Host")
	if bool(player.get("isGuest", false)):
		tags.append("Guest")
	if not connected:
		tags.append("Offline")
	name_label.text = player_name if tags.is_empty() else "%s (%s)" % [player_name, ", ".join(tags)]

	if is_bot:
		type_option.select(SLOT_CPU)
		type_option.disabled = not is_host
		difficulty_option.select(clampi(int(player.get("botDifficulty", 1)), 0, 2))
		difficulty_option.disabled = not is_host
	else:
		type_option.select(SLOT_EMPTY)
		type_option.disabled = true
		difficulty_option.select(1)
		difficulty_option.disabled = true


func _update_character_preview(preview: TextureRect, character_id: int) -> void:
	var tex_path := "res://assets/characters/%d/character.png" % character_id
	if ResourceLoader.exists(tex_path):
		preview.texture = load(tex_path)
	else:
		preview.texture = null


func _player_at(player_number: int) -> Dictionary:
	return _by_number.get(player_number, {})


func _on_slot_character_selected(index: int, player_number: int) -> void:
	if _updating_ui:
		return
	var slot: VBoxContainer = slots[player_number - 1]
	_update_character_preview(slot.get_node("CharacterPreview"), index + 1)

	var player := _player_at(player_number)
	if player.is_empty():
		return

	if bool(player.get("isBot", false)):
		if is_host:
			NetworkManager.update_bot(str(player.get("userId", "")), -1, index + 1)
	elif str(player.get("userId", "")) == NetworkManager.user_id:
		NetworkManager.set_character(index + 1)


func _on_slot_type_selected(index: int, player_number: int) -> void:
	if _updating_ui or not is_host:
		return

	var slot: VBoxContainer = slots[player_number - 1]
	var player := _player_at(player_number)
	if player.is_empty():
		if index == SLOT_CPU:
			var difficulty: int = slot.get_node("DifficultyOption").selected
			var character_id: int = slot.get_node("CharacterOption").selected + 1
			NetworkManager.add_bot(clampi(difficulty, 0, 2), character_id)
		else:
			_updating_ui = true
			slot.get_node("TypeOption").select(SLOT_EMPTY)
			_updating_ui = false
		return

	if bool(player.get("isBot", false)) and index == SLOT_EMPTY:
		NetworkManager.remove_bot(str(player.get("userId", "")))


func _on_slot_difficulty_selected(index: int, player_number: int) -> void:
	if _updating_ui or not is_host:
		return

	var player := _player_at(player_number)
	if player.is_empty() or not bool(player.get("isBot", false)):
		return

	NetworkManager.update_bot(str(player.get("userId", "")), clampi(index, 0, 2), -1)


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
