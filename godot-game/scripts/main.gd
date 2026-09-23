extends Node2D

const STAR_COST := 20

var players: Array = []
var current_player := 0
var dice_roll := 0
var turn_in_progress := false
var waiting_for_path := false
var selected_path: int = -1
var star_space_id := 4
var current_turn := 1
var max_turns := 1
var game_over := false

var path_arrow_scene = preload("res://scenes/path_arrow.tscn")

@onready var board = $Board
@onready var camera: Camera2D = $Camera2D
@onready var ui = $UI


func _ready():
	randomize()
	board.star_space_id = star_space_id
	create_players()
	update_turn_ui()
	update_hud()
	update_game_turn_ui()


func update_hud():
	ui.update_players(players)


func create_players():
	var colors = [
		Color.YELLOW,
		Color.RED,
		Color.BLUE,
		Color.GREEN
	]

	for i in range(4):
		var player_scene = preload("res://scenes/player.tscn")
		var player = player_scene.instantiate()

		player.player_color = colors[i]
		player.player_number = i + 1

		add_child(player)

		var starting_space = board.get_space_by_id(0)

		player.space_id = 0
		player.position = (
			board.get_space_position(starting_space)
			+ get_player_offset(i)
		)

		players.append(player)


func get_player_offset(player_index: int) -> Vector2:
	var offsets = [
		Vector2(-20, -20),
		Vector2(20, -20),
		Vector2(-20, 20),
		Vector2(20, 20)
	]

	return offsets[player_index]


func move_current_player():
	var player = players[current_player]

	if dice_roll <= 0:
		return

	await move_player_steps(player, dice_roll)
	await resolve_space(player)
	end_turn()


func move_player_steps(player, steps: int):
	for i in range(steps):
		var current_space = board.get_space_by_id(player.space_id)

		if current_space == null:
			return

		var next_ids = current_space["next"]

		if next_ids.is_empty():
			print("Player reached the end of the path.")
			return

		var next_space_id: int

		if next_ids.size() == 1:
			next_space_id = next_ids[0]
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

		# Small pause between spaces
		await get_tree().create_timer(0.1).timeout


func update_player_positions():
	var players_by_space = {}

	for player in players:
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

			var offset = get_group_offset(
				i,
				players_here.size()
			)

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

	# Fallback for more than 4 players
	var angle = (TAU / count) * index

	return Vector2(
		cos(angle),
		sin(angle)
	) * 25.0


func resolve_space(player):
	var space = board.get_space_by_id(player.space_id)

	if space == null:
		return

	if player.space_id == star_space_id:
		await star_space_event(player)
		update_hud()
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

	update_hud()


func star_space_event(player):
	if player.coins < STAR_COST:
		var message = (
			"Player " +
			str(player.player_number) +
			" needs " +
			str(STAR_COST) +
			" coins to buy the star!"
		)

		ui.show_event_message(message)
		await get_tree().create_timer(1.5).timeout
		ui.hide_event_message()

		return

	player.coins -= STAR_COST
	player.stars += 1

	var message = (
		"Player " +
		str(player.player_number) +
		" bought a STAR!"
	)

	ui.show_event_message(message)
	update_hud()
	await get_tree().create_timer(1.5).timeout
	ui.hide_event_message()

	move_star()


func move_star():
	var possible_spaces = []

	for space in board.spaces:
		if space["id"] == 0:
			continue

		possible_spaces.append(space["id"])

	if possible_spaces.is_empty():
		return

	star_space_id = possible_spaces.pick_random()

	board.star_space_id = star_space_id
	board.queue_redraw()

	print("Star moved to space ", star_space_id)


func blue_space_event(player):
	player.coins += 3

	var message = (
		"Player " +
		str(player.player_number) +
		" gained 3 coins!"
	)

	ui.show_event_message(message)
	await get_tree().create_timer(1.5).timeout
	ui.hide_event_message()


func red_space_event(player):
	player.coins = max(0, player.coins - 3)

	var message = (
		"Player " +
		str(player.player_number) +
		" lost 3 coins!"
	)

	ui.show_event_message(message)
	await get_tree().create_timer(1.5).timeout
	ui.hide_event_message()


func event_space_event(player):
	var event = randi_range(0, 2)

	match event:
		0:
			player.coins += 5

			print(
				"Player ",
				player.player_number,
				" found 5 coins!"
			)

		1:
			player.coins = max(0, player.coins - 5)

			print(
				"Player ",
				player.player_number,
				" lost 5 coins!"
			)

		2:
			player.coins += 10

			print(
				"Player ",
				player.player_number,
				" found 10 coins!"
			)


func shop_space_event(player):
	print(
		"Player ",
		player.player_number,
		" landed on a shop!"
	)


func roll_dice():
	dice_roll = randi_range(1, 6)
	ui.set_dice_result(dice_roll)


func end_turn():
	current_player += 1

	if current_player >= players.size():
		current_player = 0
		current_turn += 1
		#update_game_turn_ui()
		if current_turn > max_turns:
			end_game()
			return

	dice_roll = 0
	update_turn_ui()


func end_game():
	game_over = true
	turn_in_progress = false
	ui.set_dice_enabled(false)
	ui.show_game_over(players)


func get_winner():
	var winner = players[0]

	for player in players:
		if player.stars > winner.stars:
			winner = player

		elif player.stars == winner.stars:
			if player.coins > winner.coins:
				winner = player

	return winner


func update_turn_ui():
	ui.set_turn(current_player + 1)
	ui.update_players(players)


func _on_ui_dice_pressed():
	if turn_in_progress:
		return

	if game_over:
		return

	turn_in_progress = true
	ui.set_dice_enabled(false)
	roll_dice()
	await get_tree().create_timer(0.5).timeout
	await move_current_player()

	if not game_over:
		turn_in_progress = false
		ui.set_dice_enabled(true)


func _on_ui_restart_pressed():
	get_tree().reload_current_scene()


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


func wait_for_path_selection():
	while selected_path == -1:
		await get_tree().process_frame


func update_game_turn_ui():
	ui.set_game_turn(current_turn, max_turns)


func focus_on_player(player):
	var tween := create_tween()
	tween.tween_property(camera, "position", player.position, 0.25)
