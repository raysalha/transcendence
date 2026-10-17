extends "res://scripts/turn_movement_controller.gd"

const SPACE_EVENTS_SCRIPT = preload("res://scripts/space_events.gd")

var pending_dice_mode := "normal"
var pending_custom_dice_value := 1
var item_used_this_turn := false
var waiting_for_custom_dice := false
var _online_network
var _online_moving := false
var _online_path_pending := false
var _move_queue: Array = []
var _processing_moves := false


func setup(game_manager_ref, board_ref, camera_ref, ui_ref):
	setup_movement(game_manager_ref, board_ref, camera_ref, ui_ref)

	space_events = SPACE_EVENTS_SCRIPT.new()
	add_child(space_events)
	space_events.setup(game_manager, board, ui, self)
	ui.custom_dice_confirmed.connect(_on_custom_dice_confirmed)


func enable_online(network):
	_online_network = network
	network.dice_rolled.connect(_on_online_dice_rolled)
	network.player_moved.connect(_on_online_player_moved)
	network.path_choice_required.connect(_on_online_path_choice_required)


func take_turn():
	if game_manager.online_mode:
		if game_manager.can_local_player_act():
			dice_enabled_changed.emit(false)
			ui.set_use_item_enabled(false)
			_online_network.roll_dice()
		return

	if game_manager.turn_in_progress or game_manager.game_over_state:
		return

	var player = game_manager.players[game_manager.current_player]
	game_manager.start_turn()
	dice_enabled_changed.emit(false)
	ui.set_use_item_enabled(false)

	if player.is_bot:
		await take_bot_turn()
	else:
		await take_human_turn()


func _on_online_dice_rolled(player_number: int, result: int):
	game_manager.dice_roll = result
	ui.show_dice_roll("ROLL", [result], result)
	if player_number == game_manager.online_local_player_number:
		_online_network.move_player()


func _on_online_player_moved(player_number: int, spaces_visited: Array):
	_move_queue.append({"player": player_number, "spaces": spaces_visited.duplicate()})

	if _processing_moves:
		return
	_processing_moves = true
	_run_move_queue()


func _run_move_queue():
	while _move_queue.size() > 0:
		var item = _move_queue.pop_front()
		var player_number = int(item.get("player", 0))
		var spaces_visited = item.get("spaces", [])
		var player_index = player_number - 1
		if player_index < 0 or player_index >= game_manager.players.size():
			continue

		_online_moving = true
		await move_player_along_spaces(game_manager.players[player_index], spaces_visited)
		_online_moving = false

		# The server may send a path-choice packet directly after a partial move.
		# Wait one frame so that packet can mark the move as incomplete before
		# deciding whether this local move can end the turn.
		await get_tree().process_frame
		if player_number == game_manager.online_local_player_number and not _online_path_pending:
			_online_network.end_turn()

	_processing_moves = false
	ui.set_dice_enabled(game_manager.can_local_player_act())


func _on_online_path_choice_required(player_number: int, options: Array):
	if player_number != game_manager.online_local_player_number:
		_show_bot_path_choice(player_number, options)
		return

	_online_path_pending = true
	while _online_moving or _move_queue.size() > 0 or _processing_moves:
		await get_tree().process_frame

	var player = game_manager.players[player_number - 1]
	var current_space = board.get_space_by_id(player.space_id)
	if current_space == null:
		_online_path_pending = false
		return

	var path_space = current_space.duplicate(true)
	path_space["next"] = options
	var selected_space = await show_path_choices(path_space)
	_online_path_pending = false
	if selected_space != -1:
		_online_network.choose_path(selected_space)


func take_human_turn():
	var player = game_manager.players[game_manager.current_player]
	var used_mushroom = pending_dice_mode == "mushroom"
	if pending_dice_mode == "custom_dice":
		await choose_custom_dice_value()
	_roll_for_current_player()

	if used_mushroom:
		space_events.show_message(player.player_name + " used a Mushroom! +" + str(game_manager.MUSHROOM_BONUS) + " steps!")
		await get_tree().create_timer(1.5).timeout
		space_events.hide_message()

	await get_tree().create_timer(0.5).timeout
	await move_current_player()

	if not game_manager.game_over_state:
		game_manager.end_turn()
		await _play_round_minigame_if_needed()
		await start_next_turn()


func take_bot_turn():
	await get_tree().create_timer(0.75).timeout
	var player = game_manager.players[game_manager.current_player]
	await _bot_use_item(player)

	var used_mushroom = pending_dice_mode == "mushroom"
	_roll_for_current_player()

	if used_mushroom:
		space_events.show_message(player.player_name + " used a Mushroom! +" + str(game_manager.MUSHROOM_BONUS) + " steps!")
		await get_tree().create_timer(1.5).timeout
		space_events.hide_message()

	await get_tree().create_timer(0.5).timeout
	await move_current_player()

	if not game_manager.game_over_state:
		game_manager.end_turn()
		await _play_round_minigame_if_needed()
		await get_tree().create_timer(0.5).timeout
		await start_next_turn()


func _play_round_minigame_if_needed():
	# end_turn resets current_player to 0 after player four. Do not start a
	# minigame after the final round because the game-over screen takes priority.
	if game_manager.current_player == 0 and not game_manager.game_over_state:
		await get_tree().current_scene.play_coin_scramble()


func _roll_for_current_player() -> int:
	var mode = pending_dice_mode
	var result: int
	match mode:
		"custom_dice":
			result = game_manager.roll_custom_dice(pending_custom_dice_value)
		"double_dice":
			result = game_manager.roll_double_dice()
		"mushroom":
			result = game_manager.roll_dice() + game_manager.MUSHROOM_BONUS
		_:
			result = game_manager.roll_dice()
	pending_dice_mode = "normal"
	pending_custom_dice_value = 1
	item_used_this_turn = false
	game_manager.dice_roll = result
	ui.show_dice_roll(game_manager.last_roll_kind, game_manager.last_roll_parts, result)
	return result


func start_next_turn():
	if game_manager.game_over_state:
		return

	var player = game_manager.players[game_manager.current_player]
	await focus_on_player(player)

	if player.is_bot:
		await take_turn()
	else:
		ui.set_dice_enabled(true)
		ui.set_use_item_enabled(not player.items.is_empty() and not item_used_this_turn)


func choose_custom_dice_value():
	waiting_for_custom_dice = true
	ui.show_custom_dice_prompt(pending_custom_dice_value)
	while waiting_for_custom_dice:
		await get_tree().process_frame


func _on_custom_dice_confirmed(value: int):
	if not waiting_for_custom_dice:
		return

	pending_custom_dice_value = clampi(value, 1, 6)
	waiting_for_custom_dice = false
	ui.hide_custom_dice_prompt()


func _bot_use_item(player):
	var item_use_chance = [0.30, 0.65, 0.90][player.bot_difficulty]
	# Difficulty changes how aggressively a CPU spends items before its roll.
	if player.items.is_empty() or randf() > item_use_chance:
		return

	var item_name: String = player.items.pick_random()
	match item_name:
		"mushroom", "double_dice":
			game_manager.use_item(player, item_name)
			pending_dice_mode = item_name
			space_events.show_message(player.player_name + " used " + game_manager.ITEM_DEFINITIONS[item_name]["label"] + "!")
			await get_tree().create_timer(1.0).timeout
			space_events.hide_message()
		"custom_dice":
			game_manager.use_item(player, item_name)
			pending_dice_mode = item_name
			pending_custom_dice_value = randi_range(1, 6)
			space_events.show_message(player.player_name + " set Custom Dice to " + str(pending_custom_dice_value) + ".")
			await get_tree().create_timer(1.0).timeout
			space_events.hide_message()
		"curse_dice":
			var targets: Array = game_manager.players.filter(func(candidate): return candidate != player)
			if targets.is_empty():
				return
			var target = targets.pick_random()
			game_manager.use_item(player, item_name)
			target.cursed_dice_next_roll = true
			space_events.show_message(player.player_name + " cursed " + target.player_name + "!")
			await get_tree().create_timer(1.0).timeout
			space_events.hide_message()
		"swap_block":
			var swap_targets: Array = game_manager.players.filter(func(candidate): return candidate != player)
			if swap_targets.is_empty():
				return
			var swap_target = swap_targets.pick_random()
			game_manager.use_item(player, item_name)
			var player_space = player.space_id
			player.space_id = swap_target.space_id
			swap_target.space_id = player_space
			update_player_positions()
			space_events.show_message(player.player_name + " swapped with " + swap_target.player_name + "!")
			await get_tree().create_timer(1.0).timeout
			space_events.hide_message()
		"gold_pipe":
			if player.coins < game_manager.STAR_COST:
				return
			game_manager.use_item(player, item_name)
			await use_gold_pipe(player)

func is_online_animation_busy() -> bool:
	return _online_moving or _move_queue.size() > 0 or _processing_moves


func focus_on_player_when_ready(player):
	while _online_moving or _move_queue.size() > 0 or _processing_moves:
		await get_tree().process_frame
	await focus_on_player(player)


func _show_bot_path_choice(player_number: int, options: Array):
	var player_index = player_number - 1
	if player_index < 0 or player_index >= game_manager.players.size():
		return

	while _online_moving or _move_queue.size() > 0 or _processing_moves:
		await get_tree().process_frame

	var player = game_manager.players[player_index]
	var current_space = board.get_space_by_id(player.space_id)
	if current_space == null:
		return

	var arrows: Array = []
	var start_position = board.get_space_position(current_space)
	for option in options:
		var option_id = int(option)
		var next_space = board.get_space_by_id(option_id)
		if next_space == null:
			continue

		var arrow = PATH_ARROW_SCENE.instantiate()
		arrow.setup(option_id, board.get_space_position(next_space) - start_position, false)
		board.add_child(arrow)
		arrow.position = (start_position + board.get_space_position(next_space)) / 2.0 - arrow.size / 2.0
		arrows.append(arrow)

	await get_tree().create_timer(0.8).timeout
	for arrow in arrows:
		if is_instance_valid(arrow):
			arrow.queue_free()
