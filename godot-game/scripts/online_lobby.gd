extends Control

@onready var room_code_label = $MainLayout/VBoxContainer/RoomInfo/RoomCodeLabel
@onready var host_label = $MainLayout/VBoxContainer/RoomInfo/HostLabel
@onready var turns_option = $MainLayout/VBoxContainer/Turns/TurnsOption
@onready var eta_label = $MainLayout/VBoxContainer/Turns/ETALabel
@onready var map_option = $MainLayout/VBoxContainer/Map/MapOption
@onready var start_button = $MainLayout/VBoxContainer/Controls/StartButton
@onready var leave_button = $MainLayout/VBoxContainer/Controls/LeaveButton
@onready var status_label = $MainLayout/VBoxContainer/StatusLabel
@onready var friends_rows = $MainLayout/FriendsPanel/FriendsMargin/FriendsList/FriendsScroll/FriendsRows
@onready var friends_hint = $MainLayout/FriendsPanel/FriendsMargin/FriendsList/FriendsHint
@onready var slots = [
	$MainLayout/VBoxContainer/Players/Slot1,
	$MainLayout/VBoxContainer/Players/Slot2,
	$MainLayout/VBoxContainer/Players/Slot3,
	$MainLayout/VBoxContainer/Players/Slot4,
]

const TURN_OPTIONS := [5, 10, 15, 20, 25, 30]
const SLOT_EMPTY := 0
const SLOT_CPU := 1
const CHARACTER_OPTION_COUNT := 3

var _preview_character_ids: Array[int] = []
var is_host := false
var room_id := ""
var players: Array = []
var host_user_id := ""
var _updating_ui := false
var _by_number := {}
var _navigating_to_game := false


func _ready():
	if GameInput.touch_enabled:
		TouchLayout.scroll_menu($MainLayout)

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
	else:
		_populate_friends()
	_update_ui()


func _populate_friends() -> void:
	if not friends_rows:
		return
	for child in friends_rows.get_children():
		child.queue_free()

	var friends := _get_embedded_friends()
	if friends.is_empty():
		friends_hint.text = "Sign in with an account to invite friends."
		return

	var lobby_ids := {}
	for player in players:
		lobby_ids[str(player.get("userId", ""))] = true

	friends_hint.text = "Invites are sent as chat messages."
	for entry in friends:
		if not entry is Dictionary:
			continue
		var friend: Dictionary = entry
		var username := _json_string(friend, "username")
		if username.is_empty():
			continue
		var display_name := _json_string(friend, "displayName")
		if display_name.is_empty():
			display_name = username
		var friend_id := _json_string(friend, "id")
		var in_lobby := not friend_id.is_empty() and lobby_ids.has(friend_id)
		friends_rows.add_child(_create_friend_invite_row(display_name, "@" + username, username, in_lobby))


func _json_string(entry: Dictionary, key: String) -> String:
	var value = entry.get(key, null)
	return "" if value == null else str(value).strip_edges()


func _create_friend_invite_row(display_text: String, tooltip_text: String, username: String, in_lobby: bool) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, 34)

	var name_label := Label.new()
	name_label.text = display_text
	name_label.tooltip_text = tooltip_text
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.text_overrun_behavior = 3

	var invite_button := Button.new()
	if GameInput.touch_enabled:
		TouchLayout.enlarge(invite_button)
	invite_button.text = "In lobby" if in_lobby else "Invite"
	invite_button.tooltip_text = "Already in this lobby" if in_lobby else "Send this room's link in chat"
	invite_button.disabled = in_lobby
	if not in_lobby:
		invite_button.pressed.connect(_on_invite_pressed.bind(username))

	row.add_child(name_label)
	row.add_child(invite_button)
	return row


func _get_embedded_friends() -> Array:
	if not OS.has_feature("web"):
		return []
	var raw := str(JavaScriptBridge.eval("JSON.stringify(window.parent.__GAME_FRIENDS || [])"))
	var parsed = JSON.parse_string(raw)
	if parsed is Array:
		return parsed
	return []


func _on_invite_pressed(username: String) -> void:
	if room_id.is_empty():
		status_label.text = "The room code is not ready yet."
		return
	if not OS.has_feature("web"):
		status_label.text = "Invites are available in the web client."
		return

	var js := "window.parent.__GAME_SEND_INVITE ? JSON.stringify(window.parent.__GAME_SEND_INVITE(%s, %s)) : JSON.stringify({ok:false,message:'Chat is unavailable in this client.'})" % [
		JSON.stringify(username), JSON.stringify(room_id)
	]
	var raw := str(JavaScriptBridge.eval(js))
	var result = JSON.parse_string(raw)
	if result is Dictionary and bool(result.get("ok", false)):
		status_label.text = str(result.get("message", "Invite sent."))
		return
	if result is Dictionary:
		status_label.text = str(result.get("message", "Invite could not be sent."))
		return
	status_label.text = "Invite could not be sent."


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
	_populate_friends()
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

	_refresh_character_previews(_current_character_choices())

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

	var choice := clampi(player_number, 1, CHARACTER_OPTION_COUNT)
	if not is_empty:
		choice = CharacterVariants.archetype_for_asset(int(player.get("characterId", choice)))
	character_option.select(choice - 1)
	if is_empty:
		character_option.disabled = not can_add_bot
	elif is_bot:
		character_option.disabled = not is_host
	else:
		character_option.disabled = not is_me

	var preview_id := choice
	if player_number <= _preview_character_ids.size():
		preview_id = _preview_character_ids[player_number - 1]
	_update_character_preview(preview, preview_id)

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


func _current_character_choices() -> Array[int]:
	var choices: Array[int] = []
	for i in range(slots.size()):
		var player: Dictionary = _by_number.get(i + 1, {})
		if player.is_empty():
			choices.append(clampi(i + 1, 1, CHARACTER_OPTION_COUNT))
		else:
			choices.append(CharacterVariants.archetype_for_asset(
				int(player.get("characterId", i + 1))
			))
	return choices


func _refresh_character_previews(choices: Array) -> void:
	_preview_character_ids = CharacterVariants.resolve_many(choices)
	for i in range(slots.size()):
		if i >= _preview_character_ids.size():
			break
		var preview := slots[i].get_node("CharacterPreview") as TextureRect
		if preview != null:
			_update_character_preview(preview, _preview_character_ids[i])


func _player_at(player_number: int) -> Dictionary:
	return _by_number.get(player_number, {})


func _on_slot_character_selected(index: int, player_number: int) -> void:
	if _updating_ui:
		return
	var choices := _current_character_choices()
	choices[player_number - 1] = index + 1
	_refresh_character_previews(choices)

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
