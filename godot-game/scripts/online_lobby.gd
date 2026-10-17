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

var is_host = false
var room_id = ""
var players: Array = []
var host_user_id = ""

func _ready():
	NetworkManager.room_state.connect(_on_room_state)
	NetworkManager.game_starting.connect(_on_game_starting)
	NetworkManager.server_error.connect(_on_server_error)
	NetworkManager.disconnected.connect(_on_disconnected)

	room_id = NetworkManager.room_id
	if room_code_label:
		room_code_label.text = "Room Code: " + str(room_id)
	turns_option.select(3)
	if NetworkManager.has_room_state:
		_on_room_state(NetworkManager.last_room_id, NetworkManager.last_room_players, NetworkManager.last_host_user_id)
	_update_ui()

func _on_turns_selected(index: int):
	var turns = [5, 10, 15, 20, 25, 30][index]
	if is_host:
		NetworkManager.set_room_settings({"maxTurns": turns})

func _on_room_state(rid: String, plist: Array, h_uid: String):
	room_id = rid
	players = plist
	host_user_id = h_uid
	is_host = (host_user_id == NetworkManager.user_id)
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
				text += "  %d. %s [Bot, diff:%d]\n" % [num, player_name, int(p.get("botDifficulty", 1))]
			else:
				text += "  %d. %s [Human]\n" % [num, player_name]
		players_list.text = text
	if add_bot_button:
		add_bot_button.visible = is_host
	if start_button:
		start_button.visible = is_host
		var total = players.size()
		start_button.disabled = (total < 4)
	if bot_slot_container:
		bot_slot_container.visible = is_host
		# rebuild simple slot controls
		for child in bot_slot_container.get_children():
			child.queue_free()
		var bots = []
		for p in players:
			if bool(p.get("isBot", false)):
				bots.append(p)
		# show controls for each bot
		for p in bots:
			var h = HBoxContainer.new()
			var lbl = Label.new()
			lbl.text = "%s (diff:%d)" % [p.get("playerName", "Bot"), int(p.get("botDifficulty", 1))]
			var diff = OptionButton.new()
			diff.add_item("Easy", 0)
			diff.add_item("Normal", 1)
			diff.add_item("Hard", 2)
			diff.select(int(p.get("botDifficulty", 1)))
			var rem = Button.new()
			rem.text = "Remove"
			h.add_child(lbl)
			h.add_child(diff)
			h.add_child(rem)
			bot_slot_container.add_child(h)
			diff.item_selected.connect(func(idx): _on_bot_diff_changed(p.get("userId", ""), idx))
			rem.pressed.connect(func(): _on_remove_bot(p.get("userId", "")))

func _on_bot_diff_changed(_bot_user_id: String, _idx: int):
	if not is_host: return
	pass

func _on_remove_bot(bot_user_id: String):
	if is_host and bot_user_id != "":
		NetworkManager.remove_bot(bot_user_id)

func _on_add_bot_pressed():
	NetworkManager.add_bot(1)

func _on_start_game_pressed():
	if is_host:
		NetworkManager.start_game()

func _on_leave_pressed():
	NetworkManager.leave_room()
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
