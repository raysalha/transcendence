extends Node2D

var players: Array = []

var current_player := 0
var dice_roll := 0
var turn_in_progress := false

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

		var next_space_id = next_ids[0] # TODO multi path choice

		var next_space = board.get_space_by_id(next_space_id)

		if next_space == null:
			return

		player.space_id = next_space_id

		var target_position = (
			board.get_space_position(next_space)
			+ get_player_offset(current_player)
		)

		await player.move_to_space(target_position)

		# Small pause between spaces
		await get_tree().create_timer(0.1).timeout


func roll_dice():
	dice_roll = randi_range(1, 6)
	ui.set_dice_result(dice_roll)
	#print("Player ", current_player + 1, " rolled ", dice_roll)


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
