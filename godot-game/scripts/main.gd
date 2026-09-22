extends Node2D

var players: Array = []

var current_player := 0
var dice_roll := 0
var turn_in_progress := false
var waiting_for_path := false
var selected_path: int = -1

var path_arrow_scene = preload("res://scenes/path_arrow.tscn")

@onready var board = $Board
@onready var ui = $UI


func _ready():
	randomize()
	create_players()
	update_turn_ui()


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

		$Players.add_child(player)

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
	resolve_space(player)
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

		var target_position = (
			board.get_space_position(next_space)
			+ get_player_offset(current_player)
		)

		await player.move_to_space(target_position)

		player.space_id = next_space_id

		# Small pause between spaces
		await get_tree().create_timer(0.1).timeout


func resolve_space(player):
	var space = board.get_space_by_id(player.space_id)

	if space == null:
		return

	match space["type"]:
		"blue":
			player.coins += 3
			print("Player ", current_player + 1, " gained 3 coins.")

		"red":
			player.coins = max(0, player.coins - 3)
			print("Player ", current_player + 1, " lost 3 coins.")

	print("Coins:", player.coins, " Stars:", player.stars)


func roll_dice():
	dice_roll = randi_range(1, 6)
	ui.set_dice_result(dice_roll)


func end_turn():
	current_player = (current_player + 1) % players.size()
	dice_roll = 0
	update_turn_ui()


func update_turn_ui():
	ui.set_turn(current_player + 1)


func _on_ui_dice_pressed():
	if turn_in_progress:
		return
	turn_in_progress = true
	roll_dice()
	await get_tree().create_timer(0.5).timeout
	await move_current_player()
	turn_in_progress = false


func show_path_choices(space: Dictionary) -> int:
	var next_ids = space["next"]

	if next_ids.size() <= 1:
		return next_ids[0] if next_ids.size() == 1 else -1

	waiting_for_path = true
	selected_path = -1

	var arrows = []

	for next_id in next_ids:
		var next_space = board.get_space_by_id(next_id)

		if next_space == null:
			continue

		var start_position = board.get_space_position(space)
		var end_position = board.get_space_position(next_space)
		var direction = end_position - start_position
		var midpoint = (start_position + end_position) / 2.0
		var arrow = path_arrow_scene.instantiate()

		arrow.setup(next_id, direction)
		board.add_child(arrow)
		arrow.position = midpoint - arrow.size / 2.0
		arrow.path_selected.connect(_on_path_selected)

		arrows.append(arrow)

	await wait_for_path_selection()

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
