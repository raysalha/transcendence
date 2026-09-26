extends Node

signal turn_changed(player_number: int)
signal game_turn_changed(current_turn: int, max_turns: int)
signal dice_rolled(player_number: int, result: int)
signal players_updated
signal game_over(players: Array)

const PLAYER_COUNT := 4
const STAR_COST := 20
const MUSHROOM_BONUS := 3
const MUSHROOM_COST := 5
const SHOP_ITEMS := ["mushroom"]

var players: Array = []

var current_player := 0
var current_turn := 1
var max_turns := 20

var dice_roll := 0

var turn_in_progress := false
var game_over_state := false

var star_space_id := 4


func create_players(parent: Node, player_types: Array, player_names: Array):
	var colors = [
		Color.YELLOW,
		Color.RED,
		Color.BLUE,
		Color.GREEN
	]

	var player_scene = preload("res://scenes/player.tscn")

	for i in range(PLAYER_COUNT):
		var player = player_scene.instantiate()

		player.player_color = colors[i]
		player.player_number = i + 1
		player.is_bot = player_types[i]
		player.player_name = player_names[i]
		parent.add_child(player)
		player.space_id = 0
		player.setup()
		player.queue_redraw()

		players.append(player)


func roll_dice() -> int:
	dice_roll = randi_range(1, 6)
	dice_rolled.emit(current_player + 1, dice_roll)

	return dice_roll


func start_turn():
	if game_over_state:
		return

	turn_in_progress = true
	dice_roll = 0

	turn_changed.emit(current_player + 1)


func end_turn():
	current_player += 1

	if current_player >= players.size():
		current_player = 0
		current_turn += 1

		game_turn_changed.emit(current_turn, max_turns)

		if current_turn > max_turns:
			finish_game()
			return

	dice_roll = 0
	turn_in_progress = false

	turn_changed.emit(current_player + 1)


func get_winner():
	if players.is_empty():
		return null

	var winner = players[0]

	for player in players:
		if player.stars > winner.stars:
			winner = player

		elif player.stars == winner.stars:
			if player.coins > winner.coins:
				winner = player

	return winner


func finish_game():
	game_over_state = true
	turn_in_progress = false

	game_over.emit(players)


func move_star(board):
	var possible_spaces: Array[int] = []

	for id in board.star_allowed:
		if board.get_space_by_id(id) != null:
			possible_spaces.append(id)

	if possible_spaces.is_empty():
		push_error("No valid star spaces found in map")
		return

	star_space_id = possible_spaces.pick_random()
	board.star_space_id = star_space_id
	board.queue_redraw()


func buy_star(player) -> bool:
	if player.coins < STAR_COST:
		return false

	player.coins -= STAR_COST
	player.stars += 1

	players_updated.emit()

	return true


func add_coins(player, amount: int):
	player.coins += amount
	players_updated.emit()


func remove_coins(player, amount: int):
	player.coins = max(0, player.coins - amount)
	players_updated.emit()


func use_mushroom(player) -> int:
	if not player.remove_item("mushroom"):
		return 0

	players_updated.emit()
	return MUSHROOM_BONUS


func buy_item(player, item_name: String) -> bool:
	if player.items.size() >= player.MAX_ITEMS:
		return false

	match item_name:
		"mushroom":
			if player.coins < MUSHROOM_COST:
				return false
			player.coins -= MUSHROOM_COST
		_:
			return false

	if not player.add_item(item_name):
		player.coins += MUSHROOM_COST
		return false

	players_updated.emit()
	return true
