extends Node2D

var game_manager: Node
var turn_controller: Node
var online_mode := false
var last_online_turn_player := -1

const COIN_SCRAMBLE_SCENE = preload("res://scenes/minigames/coin_scramble.tscn")

@onready var board = $Board
@onready var ui = $UI
@onready var camera: Camera2D = $Camera2D


func _ready():
	randomize()
	online_mode = get_tree().get_meta("online_mode", false) and NetworkManager.is_online

	var player_types = get_tree().get_meta("player_types", [false, true, true, true])
	var player_names = get_tree().get_meta("player_names", ["Player 1", "Player 2", "Player 3", "Player 4"])
	var character_ids = get_tree().get_meta("character_ids", [1, 2, 3, 4])
	var bot_difficulties = get_tree().get_meta("bot_difficulties", [1, 1, 1, 1])
	var max_turns = get_tree().get_meta("max_turns", 20)

	game_manager = preload("res://scripts/game_manager.gd").new()
	add_child(game_manager)
	game_manager.max_turns = clampi(max_turns, 1, 99)
	game_manager.create_players(self, player_types, player_names, character_ids, bot_difficulties)

	turn_controller = preload("res://scripts/turn_controller.gd").new()
	add_child(turn_controller)
	turn_controller.setup(game_manager, board, camera, ui)
	game_manager.turn_controller = turn_controller

	board.star_space_id = game_manager.star_space_id

	game_manager.turn_changed.connect(_on_turn_changed)
	game_manager.game_turn_changed.connect(_on_game_turn_changed)
	game_manager.dice_rolled.connect(_on_dice_rolled)
	game_manager.players_updated.connect(_on_players_updated)
	game_manager.game_over.connect(_on_game_over)

	turn_controller.dice_enabled_changed.connect(ui.set_dice_enabled)

	turn_controller.update_player_positions()
	update_hud()

	_on_turn_changed(game_manager.current_player + 1)
	_on_game_turn_changed(game_manager.current_turn, game_manager.max_turns)

	if get_window():
		get_window().focus_entered.connect(_on_window_focus_entered)

	if online_mode:
		game_manager.enable_online(NetworkManager)
		turn_controller.enable_online(NetworkManager)
		game_manager.online_game_started.connect(_on_online_game_started)
		NetworkManager.server_error.connect(_on_online_error)
		NetworkManager.disconnected.connect(_on_online_disconnected)
		NetworkManager.event_message_received.connect(_on_online_event_message)
		NetworkManager.get_state()
		ui.show_event_message("Room " + NetworkManager.room_id + " — online game in progress...")
	else:
		await get_tree().process_frame
		turn_controller.start_next_turn()


func _on_online_game_started():
	board.star_space_id = game_manager.star_space_id
	turn_controller.update_player_positions()
	ui.hide_event_message()


func _on_online_error(message: String):
	ui.show_event_message("Online error: " + message)


func _on_online_event_message(message: String):
	ui.show_event_message(message)
	await get_tree().create_timer(1.5).timeout
	ui.hide_event_message()


func _notification(what: int):
	# Web builds throttle rAF while the tab is hidden, so WebSocket packets (and
	# therefore turn updates) may be missed or delayed. Refresh authoritative
	# state when focus/visibility returns so the action buttons re-evaluate.
	match what:
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED:
			_refresh_online_state()


func _on_window_focus_entered():
	_refresh_online_state()


func _refresh_online_state():
	if online_mode and NetworkManager.is_online:
		NetworkManager.get_state()

func _on_online_disconnected():
	ui.set_current_player_is_human(false)
	ui.show_event_message("Disconnected from the game server.")


func _on_turn_changed(player_number: int):
	var player = game_manager.players[player_number - 1]

	if online_mode and player_number != last_online_turn_player:
		# Online state arrives after end_turn. Reuse the same camera tween local
		# turns use, but only when ownership actually advances to another player.
		turn_controller.focus_on_player_when_ready(player)
		last_online_turn_player = player_number

	ui.set_turn(player_number, player.player_name)
	var can_act = game_manager.can_local_player_act() if online_mode else not player.is_bot
	ui.set_current_player_is_human(can_act)
	ui.set_use_item_enabled(
		can_act
		and not player.items.is_empty()
		and not turn_controller.item_used_this_turn
		and not online_mode
	)
	ui.set_dice_enabled(can_act)


func _on_game_turn_changed(current: int, maximum: int):
	ui.set_game_turn(current, maximum)


func _on_dice_rolled(_player_number: int, result: int):
	ui.set_dice_result(result)


func _on_players_updated():
	update_hud()
	var player = game_manager.players[game_manager.current_player]
	ui.set_use_item_enabled(
		(not online_mode and not player.is_bot)
		and not player.items.is_empty()
		and not turn_controller.item_used_this_turn
	)


func _on_game_over(players: Array):
	ui.set_dice_enabled(false)
	ui.set_current_player_is_human(false)
	ui.show_game_over(players)


func _on_dice_pressed():
	turn_controller.take_turn()


func _on_restart_pressed():
	get_tree().reload_current_scene()


func play_coin_scramble():
	if online_mode:
		return
	var minigame = COIN_SCRAMBLE_SCENE.instantiate()
	minigame.configure_players(game_manager.players)
	minigame.minigame_finished.connect(_on_coin_scramble_finished)

	# The minigame owns its own arena/UI. Hide board actors and the board HUD
	# while it is active, then restore exactly the same main-game state.
	board.visible = false
	ui.visible = false
	camera.enabled = false
	for player in game_manager.players:
		player.visible = false
	add_child(minigame)

	var results: Array = await minigame.minigame_finished
	for result in results:
		var player_index = int(result["player_number"]) - 1
		if player_index >= 0 and player_index < game_manager.players.size():
			game_manager.add_coins(game_manager.players[player_index], int(result["coins"]))

	minigame.queue_free()
	board.visible = true
	ui.visible = true
	camera.enabled = true
	for player in game_manager.players:
		player.visible = true
	turn_controller.update_player_positions()


func _on_coin_scramble_finished(_results: Array):
	# The awaited signal in play_coin_scramble performs the reward transfer.
	pass


func update_hud():
	ui.update_players(game_manager.players)
