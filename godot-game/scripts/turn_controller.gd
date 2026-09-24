extends Node

signal event_message(message: String)
signal event_message_finished
signal dice_enabled_changed(enabled: bool)

var game_manager
var board
var camera

var path_arrow_scene = preload("res://scenes/path_arrow.tscn")
var waiting_for_path := false
var selected_path := -1


func setup(game_manager_ref, board_ref, camera_ref):
	game_manager = game_manager_ref
	board = board_ref
	camera = camera_ref


func take_turn():
	if game_manager.turn_in_progress:
		return

	if game_manager.game_over_state:
		return

	var player = game_manager.players[game_manager.current_player]
	game_manager.start_turn()
	dice_enabled_changed.emit(false)

	if player.is_bot:
		await take_bot_turn()
	else:
		await take_human_turn()


func take_human_turn():
	game_manager.roll_dice()
	await get_tree().create_timer(0.5).timeout
	await move_current_player()

	if not game_manager.game_over_state:
		game_manager.end_turn()
		await start_next_turn()


func take_bot_turn():
	await get_tree().create_timer(0.75).timeout
	game_manager.roll_dice()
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

	if player.is_bot:
		await take_turn()
	else:
		dice_enabled_changed.emit(true)


func move_current_player():
	var player = game_manager.players[game_manager.current_player]

	if game_manager.dice_roll <= 0:
		return

	await move_player_steps(player, game_manager.dice_roll)
	await resolve_space(player)


func move_player_steps(player, steps: int):
	for i in range(steps):
		var current_space = board.get_space_by_id(player.space_id)
		if current_space == null:
			return

		var next_ids = current_space["next"]
		if next_ids.is_empty():
			print("Reached the end of the path.")
			return

		var next_space_id: int
		if next_ids.size() == 1:
			next_space_id = next_ids[0]
		else:
			var player_is_bot = player.is_bot

			if player_is_bot:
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


func choose_bot_path(next_ids: Array) -> int:
	await get_tree().create_timer(0.4).timeout
	return next_ids.pick_random()


func show_path_choices(space: Dictionary) -> int:
	var next_ids = space["next"]

	if next_ids.is_empty():
		return -1

	if next_ids.size() == 1:
		return next_ids[0]

	waiting_for_path = true
	selected_path = -1

	var arrows = []
	var start_position = board.get_space_position(space)

	for next_id in next_ids:
		var next_space = board.get_space_by_id(next_id)

		if next_space == null:
			continue

		var end_position = board.get_space_position(next_space)
		var direction = end_position - start_position
		var midpoint = (start_position + end_position) / 2.0

		var arrow = path_arrow_scene.instantiate()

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


func resolve_space(player):
	var space = board.get_space_by_id(player.space_id)

	if space == null:
		return

	if player.space_id == game_manager.star_space_id:
		await star_space_event(player)
		return

	match space["type"]:
		"blue":
			await blue_space_event(player)

		"red":
			await red_space_event(player)

		"event":
			await event_space_event(player)

		"shop":
			await shop_space_event(player)

		_:
			print("Unknown space type: ", space["type"])


func star_space_event(player):
	if player.coins < game_manager.STAR_COST:
		var message = (
			"Player " +
			str(player.player_number) +
			" needs " +
			str(game_manager.STAR_COST) +
			" coins to buy the star!"
		)

		event_message.emit(message)
		await get_tree().create_timer(1.5).timeout
		event_message_finished.emit()
		return

	game_manager.buy_star(player)

	var message = ("Player " + str(player.player_number) + " bought a STAR!")

	event_message.emit(message)
	await get_tree().create_timer(1.5).timeout
	event_message_finished.emit()
	game_manager.move_star(board)


func blue_space_event(player):
	game_manager.add_coins(player, 3)

	var message = ("Player " + str(player.player_number) + " gained 3 coins!")

	event_message.emit(message)
	await get_tree().create_timer(1.5).timeout
	event_message_finished.emit()


func red_space_event(player):
	game_manager.remove_coins(player, 3)

	var message = ("Player " + str(player.player_number) + " lost 3 coins!")

	event_message.emit(message)
	await get_tree().create_timer(1.5).timeout
	event_message_finished.emit()


func event_space_event(player):
	var event = randi_range(0, 2)
	var message := ""

	match event:
		0:
			game_manager.add_coins(player, 5)
			message = "Player " + str(player.player_number) + " found 5 coins!"

		1:
			game_manager.remove_coins(player, 5)
			message = "Player " + str(player.player_number) + " lost 5 coins!"

		2:
			game_manager.add_coins(player, 10)
			message = "Player " + str(player.player_number) + " found 10 coins!"

	event_message.emit(message)
	await get_tree().create_timer(1.5).timeout
	event_message_finished.emit()


func shop_space_event(player):
	var message = ("Player " + str(player.player_number) + " landed on a shop!")

	event_message.emit(message)
	await get_tree().create_timer(1.5).timeout
	event_message_finished.emit()


func update_player_positions():
	var players_by_space = {}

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
			var offset = get_group_offset(i, players_here.size())

			player.position = center + offset


func get_group_offset(index: int, count: int) -> Vector2:
	if count == 1:
		return Vector2.ZERO

	if count == 2:
		return [
			Vector2(-22, 0),
			Vector2(22, 0)
		][index]

	if count == 3:
		return [
			Vector2(0, -25),
			Vector2(-22, 18),
			Vector2(22, 18)
		][index]

	if count == 4:
		return [
			Vector2(-22, -22),
			Vector2(22, -22),
			Vector2(-22, 22),
			Vector2(22, 22)
		][index]

	var angle = (TAU / count) * index

	return Vector2(cos(angle), sin(angle)) * 25.0


func focus_on_player(player):
	var tween := create_tween()
	tween.tween_property(camera, "position", player.position, 0.25)
	await tween.finished
