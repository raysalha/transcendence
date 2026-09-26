extends Node

signal dice_enabled_changed(enabled: bool)

const PATH_ARROW_SCENE = preload("res://scenes/path_arrow.tscn")
const SPACE_EVENTS_SCRIPT = preload("res://scripts/space_events.gd")

var game_manager
var board
var camera: Camera2D
var ui
var space_events

var pending_dice_bonus := 0
var waiting_for_path := false
var selected_path := -1


func setup(game_manager_ref, board_ref, camera_ref, ui_ref):
	game_manager = game_manager_ref
	board = board_ref
	camera = camera_ref
	ui = ui_ref

	space_events = SPACE_EVENTS_SCRIPT.new()
	add_child(space_events)
	space_events.setup(game_manager, board, ui, self)


func take_turn():
	if game_manager.turn_in_progress or game_manager.game_over_state:
		return

	var player = game_manager.players[game_manager.current_player]
	game_manager.start_turn()
	dice_enabled_changed.emit(false)

	if player.is_bot:
		await take_bot_turn()
	else:
		await take_human_turn()


func take_human_turn():
	var player = game_manager.players[game_manager.current_player]
	var bonus = pending_dice_bonus
	pending_dice_bonus = 0

	game_manager.dice_roll = game_manager.roll_dice() + bonus

	if bonus > 0:
		space_events.show_message(player.player_name + " used a Mushroom! +" + str(bonus) + " steps!")
		await get_tree().create_timer(1.5).timeout
		space_events.hide_message()

	await get_tree().create_timer(0.5).timeout
	await move_current_player()

	if not game_manager.game_over_state:
		game_manager.end_turn()
		await start_next_turn()


func take_bot_turn():
	await get_tree().create_timer(0.75).timeout
	var player = game_manager.players[game_manager.current_player]
	var bonus := 0

	if player.has_item("mushroom"):
		bonus = game_manager.use_mushroom(player)

	game_manager.dice_roll = game_manager.roll_dice() + bonus

	if bonus > 0:
		space_events.show_message(player.player_name + " used a Mushroom! +" + str(bonus) + " steps!")
		await get_tree().create_timer(1.5).timeout
		space_events.hide_message()

	await get_tree().create_timer(0.5).timeout
	await move_current_player()

	if not game_manager.game_over_state:
		game_manager.end_turn()
		await get_tree().create_timer(0.5).timeout
		await start_next_turn()


func start_next_turn():
	if game_manager.game_over_state:
		return

	var player = game_manager.players[game_manager.current_player]
	await focus_on_player(player)

	if player.is_bot:
		await take_bot_turn()
	else:
		ui.set_dice_enabled(true)


func move_current_player():
	var player = game_manager.players[game_manager.current_player]
	if game_manager.dice_roll <= 0:
		return

	await move_player_steps(player, game_manager.dice_roll)

	if not game_manager.game_over_state:
		await space_events.resolve_landed_space(player)


func move_player_steps(player, steps: int):
	for _i in range(steps):
		var current_space = board.get_space_by_id(player.space_id)
		if current_space == null:
			return

		var next_ids = current_space["next"]
		if next_ids.is_empty():
			print("Reached the end of the path.")
			break

		var next_space_id: int
		if next_ids.size() == 1:
			next_space_id = next_ids[0]
		elif player.is_bot:
			next_space_id = await choose_bot_path(next_ids)
		else:
			next_space_id = await show_path_choices(current_space)

		if next_space_id == -1:
			return

		var next_space = board.get_space_by_id(next_space_id)
		if next_space == null:
			return

		var target_position = board.get_space_position(next_space)
		focus_on_player(player)
		await player.move_to_space(target_position)
		player.space_id = next_space_id
		update_player_positions()
		focus_on_player(player)
		await get_tree().create_timer(0.1).timeout

		await space_events.resolve_passed_space(player)
		if game_manager.game_over_state:
			return


func choose_bot_path(next_ids: Array) -> int:
	if next_ids.is_empty():
		return -1

	var arrows: Array = []

	for next_id in next_ids:
		var current_space = board.get_space_by_id(game_manager.players[game_manager.current_player].space_id)
		var next_space = board.get_space_by_id(next_id)

		if current_space == null or next_space == null:
			continue

		var start_pos = board.get_space_position(current_space)
		var end_pos = board.get_space_position(next_space)
		var direction = end_pos - start_pos
		var midpoint = (start_pos + end_pos) / 2.0

		var arrow = PATH_ARROW_SCENE.instantiate()
		arrow.setup(next_id, direction, false)
		board.add_child(arrow)
		arrow.position = midpoint - arrow.size / 2.0
		arrows.append(arrow)

	await get_tree().create_timer(0.8).timeout

	var chosen_id = next_ids.pick_random()

	for arrow in arrows:
		arrow.queue_free()

	return chosen_id


func show_path_choices(space: Dictionary) -> int:
	var next_ids = space["next"]
	if next_ids.is_empty():
		return -1
	if next_ids.size() == 1:
		return next_ids[0]

	waiting_for_path = true
	selected_path = -1
	var arrows: Array = []
	var start_position = board.get_space_position(space)

	for next_id in next_ids:
		var next_space = board.get_space_by_id(next_id)
		if next_space == null:
			continue

		var end_position = board.get_space_position(next_space)
		var direction = end_position - start_position
		var midpoint = (start_position + end_position) / 2.0

		var arrow = PATH_ARROW_SCENE.instantiate()
		arrow.setup(next_id, direction)
		board.add_child(arrow)
		arrow.position = midpoint - arrow.size / 2.0
		arrow.path_selected.connect(_on_path_selected)
		arrows.append(arrow)

	while selected_path == -1:
		await get_tree().process_frame

	for arrow in arrows:
		if is_instance_valid(arrow):
			arrow.queue_free()

	waiting_for_path = false
	return selected_path


func _on_path_selected(space_id: int):
	selected_path = space_id


func update_player_positions():
	var players_by_space := {}
	for player in game_manager.players:
		if not players_by_space.has(player.space_id):
			players_by_space[player.space_id] = []
		players_by_space[player.space_id].append(player)

	for space_id in players_by_space:
		var players_here = players_by_space[space_id]
		var space = board.get_space_by_id(space_id)
		if space == null:
			continue

		var center = board.get_space_position(space)
		for i in range(players_here.size()):
			var player = players_here[i]
			player.position = center + get_group_offset(i, players_here.size())


func get_group_offset(index: int, count: int) -> Vector2:
	if count == 1:
		return Vector2.ZERO
	if count == 2:
		return [Vector2(-22, 0), Vector2(22, 0)][index]
	if count == 3:
		return [Vector2(0, -25), Vector2(-22, 18), Vector2(22, 18)][index]
	if count == 4:
		return [
			Vector2(-22, -22), Vector2(22, -22),
			Vector2(-22, 22), Vector2(22, 22)
		][index]

	var angle = (TAU / count) * index
	return Vector2(cos(angle), sin(angle)) * 25.0


func focus_on_player(player):
	var tween := create_tween()
	tween.tween_property(camera, "position", player.position, 0.25)
	await tween.finished
