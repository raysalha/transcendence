extends Node

signal dice_enabled_changed(enabled: bool)

const PATH_ARROW_SCENE = preload("res://scenes/path_arrow.tscn")

var game_manager
var board
var camera: Camera2D
var ui
var space_events

var waiting_for_path := false
var selected_path := -1


func setup_movement(game_manager_ref, board_ref, camera_ref, ui_ref):
	game_manager = game_manager_ref
	board = board_ref
	camera = camera_ref
	ui = ui_ref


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

		if not await move_player_to_space(player, next_space_id):
			return

		# Resolve pass-through spaces after each step so stars and shops work even
		# when the player does not finish their movement there.
		await space_events.resolve_passed_space(player)
		if game_manager.game_over_state:
			return


func move_player_along_spaces(player, space_ids: Array):
	for space_id in space_ids:
		if not await move_player_to_space(player, int(space_id)):
			return


func move_player_to_space(player, space_id: int) -> bool:
	var next_space = board.get_space_by_id(space_id)
	if next_space == null:
		return false
	# Local and remote moves share one camera-following walk implementation.
	await player.move_to_space(board.get_space_position(next_space))
	player.space_id = space_id
	game_manager.dice_roll = max(0, game_manager.dice_roll - 1)
	ui.set_dice_remaining(game_manager.dice_roll)
	update_player_positions()
	await focus_on_player(player)
	await get_tree().create_timer(0.1).timeout
	return true


func choose_bot_path(next_ids: Array) -> int:
	if next_ids.is_empty():
		return -1

	# CPU turns still render non-interactive arrows, so spectators can see the
	# available fork before the delayed random choice is made.
	var arrows: Array = []
	var current_space = board.get_space_by_id(game_manager.players[game_manager.current_player].space_id)
	if current_space == null:
		return -1

	var start_position = board.get_space_position(current_space)
	for next_id in next_ids:
		var next_space = board.get_space_by_id(next_id)
		if next_space == null:
			continue

		var arrow = PATH_ARROW_SCENE.instantiate()
		arrow.setup(next_id, board.get_space_position(next_space) - start_position, false)
		board.add_child(arrow)
		arrow.position = (start_position + board.get_space_position(next_space)) / 2.0 - arrow.size / 2.0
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

		var direction = board.get_space_position(next_space) - start_position
		var arrow = PATH_ARROW_SCENE.instantiate()
		arrow.setup(next_id, direction)
		board.add_child(arrow)
		arrow.position = (start_position + board.get_space_position(next_space)) / 2.0 - arrow.size / 2.0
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
		var space = board.get_space_by_id(space_id)
		if space == null:
			continue
		var players_here = players_by_space[space_id]
		for i in range(players_here.size()):
			players_here[i].position = board.get_space_position(space) + get_group_offset(i, players_here.size())


func get_group_offset(index: int, count: int) -> Vector2:
	if count == 1:
		return Vector2.ZERO
	if count == 2:
		return [Vector2(-22, 0), Vector2(22, 0)][index]
	if count == 3:
		return [Vector2(0, -25), Vector2(-22, 18), Vector2(22, 18)][index]
	if count == 4:
		return [Vector2(-22, -22), Vector2(22, -22), Vector2(-22, 22), Vector2(22, 22)][index]
	var angle = (TAU / count) * index
	return Vector2(cos(angle), sin(angle)) * 25.0


func focus_on_player(player):
	var tween := create_tween()
	tween.tween_property(camera, "position", player.position, 0.25)
	await tween.finished


func use_gold_pipe(player):
	dice_enabled_changed.emit(false)
	var star_space = board.get_space_by_id(game_manager.star_space_id)
	if star_space == null:
		dice_enabled_changed.emit(true)
		return

	player.space_id = game_manager.star_space_id
	update_player_positions()
	await focus_on_player(player)

	space_events.show_message(player.player_name + " used a Gold Pipe and reached the star!")
	await get_tree().create_timer(1.25).timeout
	space_events.hide_message()

	await space_events.star_space_event(player)
	if not game_manager.game_over_state:
		dice_enabled_changed.emit(true)
