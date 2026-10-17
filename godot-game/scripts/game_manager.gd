extends Node

signal turn_changed(player_number: int)
signal game_turn_changed(current_turn: int, max_turns: int)
signal dice_rolled(player_number: int, result: int)
signal players_updated
signal game_over(players: Array)
signal online_game_started

const PLAYER_COUNT := 4
const STAR_COST := 20
const MUSHROOM_BONUS := 3
const ITEM_DEFINITIONS := {
	"mushroom": {"label": "Mushroom", "cost": 5},
	"custom_dice": {"label": "Custom Dice", "cost": 8},
	"double_dice": {"label": "Double Dice", "cost": 12},
	"curse_dice": {"label": "Curse Dice", "cost": 8},
	"gold_pipe": {"label": "Gold Pipe", "cost": 15},
	"swap_block": {"label": "Swap Block", "cost": 10},
}
const SHOP_ITEMS := [
	"mushroom",
	"custom_dice",
	"double_dice",
	"curse_dice",
	"gold_pipe",
	"swap_block"
]

var players: Array = []

var current_player := 0
var current_turn := 1
var max_turns := 20

var dice_roll := 0
var last_roll_kind := "ROLL"
var last_roll_parts: Array[int] = []
var _last_roll_was_cursed := false

var turn_in_progress := false
var game_over_state := false

var star_space_id := 4
var online_mode := false
var online_started := false
var online_local_player_number := 0
var _online_network
var turn_controller = null


func create_players(parent: Node, player_types: Array, player_names: Array, character_ids: Array, bot_difficulties: Array):
	var colors = [
		Color.YELLOW,
		Color.RED,
		Color.DODGER_BLUE,
		Color.GREEN
	]

	var player_scene = preload("res://scenes/player.tscn")

	for i in range(PLAYER_COUNT):
		var player = player_scene.instantiate()

		player.player_color = colors[i]
		player.player_number = i + 1
		player.character_id = clampi(int(character_ids[i]), 1, 4)
		player.is_bot = player_types[i]
		player.bot_difficulty = clampi(int(bot_difficulties[i]), 0, 2)
		player.player_name = player_names[i]
		parent.add_child(player)
		player.space_id = 0
		player.setup()
		player.queue_redraw()

		players.append(player)


func enable_online(network):
	online_mode = true
	_online_network = network
	network.game_state_received.connect(_apply_online_state)
	network.game_over_received.connect(func(): finish_game())


func can_local_player_act() -> bool:
	var animation_busy := false
	if turn_controller != null and turn_controller.has_method("is_online_animation_busy"):
		animation_busy = bool(turn_controller.is_online_animation_busy())
	return (
		online_mode
		and online_started
		and not game_over_state
		and not turn_in_progress
		and not animation_busy
		and current_player + 1 == online_local_player_number
	)


func _apply_online_state(state: Dictionary):
	var remote_players: Array = state.get("players", [])
	var just_started = bool(state.get("gameStarted", false)) and not online_started
	online_started = bool(state.get("gameStarted", false))

	for remote_player in remote_players:
		var index = int(remote_player.get("playerNumber", 0)) - 1
		if index < 0 or index >= players.size():
			continue

		var player = players[index]
		player.player_name = str(remote_player.get("playerName", "Player " + str(index + 1)))
		player.character_id = clampi(int(remote_player.get("characterId", player.character_id)), 1, 4)
		player.is_bot = bool(remote_player.get("isBot", false))
		player.bot_difficulty = int(remote_player.get("botDifficulty", player.bot_difficulty))
		player.coins = int(remote_player.get("coins", player.coins))
		player.stars = int(remote_player.get("stars", player.stars))

		var synced_items: Array[String] = []
		for item in remote_player.get("items", []):
			synced_items.append(str(item))
		player.items = synced_items

		if just_started:
			# Future positions are advanced by TurnController's network move events.
			# Applying server final positions here would snap over that animation.
			player.space_id = int(remote_player.get("spaceId", player.space_id))

		if str(remote_player.get("userId", "")) == _online_network.user_id:
			online_local_player_number = index + 1

	current_player = int(state.get("currentPlayer", 0))
	current_turn = int(state.get("currentTurn", 1))
	max_turns = int(state.get("maxTurns", max_turns))
	turn_in_progress = bool(state.get("turnInProgress", false))
	game_over_state = bool(state.get("gameOver", false))
	star_space_id = int(state.get("starSpaceId", star_space_id))
	players_updated.emit()
	game_turn_changed.emit(current_turn, max_turns)
	turn_changed.emit(current_player + 1)
	if just_started:
		online_game_started.emit()
	if game_over_state:
		game_over.emit(players)


func roll_dice() -> int:
	dice_roll = randi_range(1, _roll_maximum())
	last_roll_kind = "CURSED" if _last_roll_was_cursed else "ROLL"
	last_roll_parts = [dice_roll]
	dice_rolled.emit(current_player + 1, dice_roll)

	return dice_roll


func roll_custom_dice(value: int) -> int:
	dice_roll = clampi(value, 1, _roll_maximum())
	last_roll_kind = "CURSED" if _last_roll_was_cursed else "CUSTOM"
	last_roll_parts = [dice_roll]
	dice_rolled.emit(current_player + 1, dice_roll)
	return dice_roll


func roll_double_dice() -> int:
	var maximum = _roll_maximum()
	var first_die = randi_range(1, maximum)
	var second_die = randi_range(1, maximum)
	dice_roll = first_die + second_die
	last_roll_kind = "CURSED DOUBLE" if _last_roll_was_cursed else "DOUBLE"
	last_roll_parts = [first_die, second_die]
	dice_rolled.emit(current_player + 1, dice_roll)
	return dice_roll


func _roll_maximum() -> int:
	var player = players[current_player]
	_last_roll_was_cursed = false
	if player.cursed_dice_next_roll:
		player.cursed_dice_next_roll = false
		_last_roll_was_cursed = true
		return 3
	return 6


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


func buy_item(player, item_name: String) -> bool:
	if player.items.size() >= player.MAX_ITEMS:
		return false

	if not ITEM_DEFINITIONS.has(item_name):
		return false

	var cost: int = ITEM_DEFINITIONS[item_name]["cost"]
	if player.coins < cost:
		return false
	player.coins -= cost

	if not player.add_item(item_name):
		player.coins += cost
		return false

	players_updated.emit()
	return true


func use_item(player, item_name: String) -> bool:
	if not player.remove_item(item_name):
		return false
	players_updated.emit()
	return true
