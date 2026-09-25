extends Node2D

var game_manager: Node
var turn_controller: Node

@onready var board = $Board
@onready var ui = $UI
@onready var camera: Camera2D = $Camera2D


func _ready():
	randomize()

	var player_types = get_tree().get_meta("player_types", [false, true, true, true])
	var player_names = get_tree().get_meta("player_names", ["Player 1", "Player 2", "Player 3", "Player 4"])

	game_manager = preload("res://scripts/game_manager.gd").new()
	add_child(game_manager)
	game_manager.create_players(self, player_types, player_names)

	turn_controller = preload("res://scripts/turn_controller.gd").new()
	add_child(turn_controller)
	turn_controller.setup(game_manager, board, camera)

	board.star_space_id = game_manager.star_space_id

	game_manager.turn_changed.connect(_on_turn_changed)
	game_manager.game_turn_changed.connect(_on_game_turn_changed)
	game_manager.dice_rolled.connect(_on_dice_rolled)
	game_manager.players_updated.connect(_on_players_updated)
	game_manager.game_over.connect(_on_game_over)

	ui.buy_mushroom_pressed.connect(turn_controller._on_buy_mushroom)
	ui.leave_shop_pressed.connect(turn_controller._on_leave_shop)
	ui.buy_star_pressed.connect(turn_controller._on_buy_star)
	ui.leave_star_pressed.connect(turn_controller._on_leave_star)

	turn_controller.star_menu_opened.connect(_on_star_menu_opened)
	turn_controller.star_menu_closed.connect(_on_star_menu_closed)
	turn_controller.shop_opened.connect(_on_shop_opened)
	turn_controller.shop_closed.connect(_on_shop_closed)
	turn_controller.event_message.connect(_on_event_message)
	turn_controller.event_message_finished.connect(_on_event_message_finished)
	turn_controller.dice_enabled_changed.connect(_on_dice_enabled_changed)

	turn_controller.update_player_positions()
	update_hud()

	_on_turn_changed(1)
	_on_game_turn_changed(game_manager.current_turn, game_manager.max_turns)

	await get_tree().process_frame
	turn_controller.start_next_turn()


func _on_turn_changed(player_number: int):
	var player = game_manager.players[player_number - 1]
	ui.set_turn(player_number, player.player_name)


func _on_game_turn_changed(current: int, maximum: int):
	ui.set_game_turn(current, maximum)


func _on_dice_rolled(_player_number: int, result: int):
	ui.set_dice_result(result)


func _on_players_updated():
	update_hud()


func _on_game_over(players: Array):
	ui.set_dice_enabled(false)
	ui.show_game_over(players)

func _on_dice_pressed():
	turn_controller.take_turn()


func _on_restart_pressed():
	get_tree().reload_current_scene()


func _on_event_message(message: String):
	ui.show_event_message(message)


func _on_event_message_finished():
	ui.hide_event_message()


func _on_dice_enabled_changed(enabled: bool):
	ui.set_dice_enabled(enabled)


func update_hud():
	ui.update_players(game_manager.players)


func _on_shop_opened(coins: int):
	ui.show_shop(coins)


func _on_shop_closed():
	ui.hide_shop()


func _on_star_menu_opened(coins: int):
	ui.show_star_menu(coins)


func _on_star_menu_closed():
	ui.hide_star_menu()
