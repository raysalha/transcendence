extends Node

var game_manager
var board
var ui
var turn_controller


func setup_item_controller(game_manager_ref, board_ref, ui_ref, turn_controller_ref):
	game_manager = game_manager_ref
	board = board_ref
	ui = ui_ref
	turn_controller = turn_controller_ref

	ui.use_item_pressed.connect(open_item_menu)
	ui.use_mushroom_pressed.connect(use_mushroom)
	ui.use_custom_dice_pressed.connect(use_custom_dice)
	ui.use_double_dice_pressed.connect(use_double_dice)
	ui.use_curse_dice_pressed.connect(use_curse_dice)
	ui.use_gold_pipe_pressed.connect(use_gold_pipe)
	ui.use_swap_block_pressed.connect(use_swap_block)
	ui.close_item_menu_pressed.connect(close_item_menu)


func open_item_menu():
	# Items are only legal before the dice roll, and exactly one can be committed.
	if game_manager.turn_in_progress or game_manager.game_over_state or turn_controller.item_used_this_turn:
		ui.set_use_item_enabled(false)
		return

	var player = game_manager.players[game_manager.current_player]
	if not player.is_bot and not player.items.is_empty():
		ui.show_item_menu(player.items)


func use_mushroom():
	_prepare_dice_item("mushroom", _current_player_name() + " will use a Mushroom on the next roll!")


func use_double_dice():
	_prepare_dice_item("double_dice", _current_player_name() + " will roll two dice!")


func use_custom_dice():
	if not _can_use_item("custom_dice"):
		return
	var player = game_manager.players[game_manager.current_player]
	game_manager.use_item(player, "custom_dice")
	turn_controller.pending_dice_mode = "custom_dice"
	turn_controller.item_used_this_turn = true
	_finish_item_use(player.player_name + " will choose their Custom Dice roll.")


func use_curse_dice():
	if not _can_use_item("curse_dice"):
		return

	var player = game_manager.players[game_manager.current_player]
	var targets: Array = game_manager.players.filter(func(candidate): return candidate != player)
	if targets.is_empty():
		return

	var target = targets.pick_random()
	game_manager.use_item(player, "curse_dice")
	turn_controller.item_used_this_turn = true
	target.cursed_dice_next_roll = true
	_finish_item_use(player.player_name + " cursed " + target.player_name + "! Their next roll is 1-3.")


func use_gold_pipe():
	if not _can_use_item("gold_pipe"):
		return

	var player = game_manager.players[game_manager.current_player]
	game_manager.use_item(player, "gold_pipe")
	turn_controller.item_used_this_turn = true
	ui.hide_item_menu()
	ui.set_use_item_enabled(false)
	await turn_controller.use_gold_pipe(player)


func use_swap_block():
	if not _can_use_item("swap_block"):
		return

	var player = game_manager.players[game_manager.current_player]
	var targets: Array = game_manager.players.filter(func(candidate): return candidate != player)
	if targets.is_empty():
		return

	var target = targets.pick_random()
	game_manager.use_item(player, "swap_block")
	turn_controller.item_used_this_turn = true
	var player_space = player.space_id
	player.space_id = target.space_id
	target.space_id = player_space
	turn_controller.update_player_positions()
	_finish_item_use(player.player_name + " swapped places with " + target.player_name + "!")


func _prepare_dice_item(item_name: String, message: String):
	if not _can_use_item(item_name):
		return

	var player = game_manager.players[game_manager.current_player]
	game_manager.use_item(player, item_name)
	turn_controller.pending_dice_mode = item_name
	turn_controller.item_used_this_turn = true
	_finish_item_use(message)


func _can_use_item(item_name: String) -> bool:
	if game_manager.turn_in_progress or turn_controller.item_used_this_turn:
		return false

	var player = game_manager.players[game_manager.current_player]
	return not player.is_bot and player.has_item(item_name)


func _finish_item_use(message: String):
	ui.set_use_item_enabled(false)
	ui.hide_item_menu()
	ui.show_event_message(message)


func _current_player_name() -> String:
	return game_manager.players[game_manager.current_player].player_name


func close_item_menu():
	ui.hide_item_menu()
