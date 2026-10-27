extends Node2D

var game_manager: Node
var turn_controller: Node
var online_mode := false
var last_online_turn_player := -1

var local_transport: LocalTransport
var event_player: EventPlayer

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
		if NetworkManager.has_signal("encounter_required"):
			NetworkManager.encounter_required.connect(_on_online_encounter_required)
		if ui.has_signal("buy_star_pressed"):
			ui.buy_star_pressed.connect(func(): 
				if ui.has_method("hide_star_menu"): ui.hide_star_menu()
				if NetworkManager.has_method("buy_star"): NetworkManager.buy_star()
			)
		if ui.has_signal("leave_star_pressed"):
			ui.leave_star_pressed.connect(func(): 
				if ui.has_method("hide_star_menu"): ui.hide_star_menu()
				if NetworkManager.has_method("leave_star"): NetworkManager.leave_star()
			)
		if ui.has_signal("leave_shop_pressed"):
			ui.leave_shop_pressed.connect(func(): 
				if ui.has_method("hide_shop"): ui.hide_shop()
				if NetworkManager.has_method("leave_shop"): NetworkManager.leave_shop()
			)
		if ui.has_signal("buy_mushroom_pressed"):
			ui.buy_mushroom_pressed.connect(func(): if ui.has_method("hide_shop"): ui.hide_shop(); if NetworkManager.has_method("buy_item"): NetworkManager.buy_item("mushroom"))
		if ui.has_signal("buy_custom_dice_pressed"):
			ui.buy_custom_dice_pressed.connect(func(): if ui.has_method("hide_shop"): ui.hide_shop(); if NetworkManager.has_method("buy_item"): NetworkManager.buy_item("custom_dice"))
		if ui.has_signal("buy_double_dice_pressed"):
			ui.buy_double_dice_pressed.connect(func(): if ui.has_method("hide_shop"): ui.hide_shop(); if NetworkManager.has_method("buy_item"): NetworkManager.buy_item("double_dice"))
		if ui.has_signal("buy_curse_dice_pressed"):
			ui.buy_curse_dice_pressed.connect(func(): if ui.has_method("hide_shop"): ui.hide_shop(); if NetworkManager.has_method("buy_item"): NetworkManager.buy_item("curse_dice"))
		if ui.has_signal("buy_gold_pipe_pressed"):
			ui.buy_gold_pipe_pressed.connect(func(): if ui.has_method("hide_shop"): ui.hide_shop(); if NetworkManager.has_method("buy_item"): NetworkManager.buy_item("gold_pipe"))
		if ui.has_signal("buy_swap_block_pressed"):
			ui.buy_swap_block_pressed.connect(func(): if ui.has_method("hide_shop"): ui.hide_shop(); if NetworkManager.has_method("buy_item"): NetworkManager.buy_item("swap_block"))
		NetworkManager.get_state()
		ui.show_event_message("Room " + NetworkManager.room_id + " — online game in progress...")
	else:
		_setup_offline_session(player_types, player_names, character_ids, bot_difficulties, max_turns)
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


func _on_online_encounter_required(_player_number: int, encounter: Dictionary):
	var kind = encounter.get("kind", "")
	if kind == "star":
		if ui.has_method("hide_shop"):
			ui.hide_shop()
		if ui.has_method("show_star_menu"):
			ui.show_star_menu(int(encounter.get("coins", 0)))
	elif kind == "shop":
		if ui.has_method("hide_star_menu"):
			ui.hide_star_menu()
		if ui.has_method("show_shop"):
			ui.show_shop(int(encounter.get("coins", 0)))


func _setup_offline_session(player_types: Array, player_names: Array, character_ids: Array, bot_difficulties: Array, max_turns: int):
	local_transport = LocalTransport.new()
	add_child(local_transport)
	event_player = EventPlayer.new()
	add_child(event_player)
	var configs: Array = []
	for i in range(4):
		configs.append({
			"name": player_names[i] if i < player_names.size() else ("Player %d" % (i + 1)),
			"characterId": character_ids[i] if i < character_ids.size() else (i + 1),
			"isBot": player_types[i] if i < player_types.size() else true,
			"botDifficulty": bot_difficulties[i] if i < bot_difficulties.size() else 1,
		})
	local_transport.setup(configs)
	local_transport.session.max_turns = clampi(max_turns, 1, 99)
	local_transport.event_received.connect(func(event): event_player.push(event))
	set_process(true)


func _process(delta: float):
	if local_transport and not online_mode:
		local_transport.tick(delta)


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
	)
	ui.set_dice_enabled(can_act)


func _on_game_turn_changed(current: int, maximum: int):
	ui.set_game_turn(current, maximum)


func _on_dice_rolled(_player_number: int, result: int):
	ui.set_dice_result(result)


func _on_players_updated():
	update_hud()
	var player = game_manager.players[game_manager.current_player]
	var can_act = game_manager.can_local_player_act() if online_mode else (player and not player.is_bot)
	if player:
		ui.set_use_item_enabled(
			can_act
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
		if NetworkManager.has_method("start_minigame"):
			NetworkManager.start_minigame("coin_scramble")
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
