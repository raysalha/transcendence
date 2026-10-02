extends Node2D

signal minigame_finished(results: Array)

const SIZE := Vector2(1152, 648)
const ARENA_SIZE := Vector2(800, 600)
const GAME_DURATION := 30.0

const PLAYER_SCENE = preload("res://scenes/minigames/minigame_player.tscn")
const COIN_SCENE = preload("res://scenes/minigames/coin.tscn")

const PLAYER_COLORS = [
	Color.YELLOW,
	Color.RED,
	Color.DODGER_BLUE,
	Color.GREEN
]

@onready var arena = $Arena
@onready var players = $Players
@onready var coins = $Coins
@onready var ui = $UI
@onready var game_timer = $GameTimer
@onready var coin_timer = $CoinTimer

@onready var timer_label: Label = $UI/TimerLabel
@onready var scoreboard: VBoxContainer = $UI/Scoreboard
@onready var winner_label: Label = $UI/WinnerLabel

var game_over := false
var board_players: Array = []

var score_labels: Array[Label] = []


func configure_players(players_from_board: Array):
	# Called before this scene enters the tree, so _ready can create a minigame
	# player for each configured board-game participant.
	board_players = players_from_board


func _ready():
	randomize()

	game_timer.start(GAME_DURATION)
	coin_timer.start(1)
	minigame_finished.connect(_on_minigame_finished)

	spawn_players()
	spawn_coins()
	setup_scoreboard()

	winner_label.visible = false

	update_timer_display()
	update_scoreboard()

	queue_redraw()


func _process(_delta):
	if game_over:
		return

	update_timer_display()
	update_scoreboard()


func _draw():
	draw_rect(
		Rect2((SIZE - ARENA_SIZE) / 2, ARENA_SIZE),
		Color(0.15, 0.45, 0.2)
	)

	draw_rect(
		Rect2((SIZE - ARENA_SIZE) / 2, ARENA_SIZE),
		Color.WHITE,
		false,
		8.0
	)


func spawn_players():
	var spawn_positions = [
		Vector2(300, 100),
		Vector2(800, 100),
		Vector2(300, 500),
		Vector2(800, 500)
	]

	for i in range(4):
		var player = PLAYER_SCENE.instantiate()

		var board_player = board_players[i] if i < board_players.size() else null
		player.player_number = i + 1
		player.player_color = board_player.player_color if board_player else PLAYER_COLORS[i]
		player.is_bot = board_player.is_bot if board_player else i >= 2
		player.position = spawn_positions[i]

		players.add_child(player)


func spawn_coins():
	for i in range(4):
		var coin = COIN_SCENE.instantiate()

		coin.position = Vector2(
			randf_range(200, 950),
			randf_range(40, 600)
		)

		coins.add_child(coin)


func setup_scoreboard():
	for child in scoreboard.get_children():
		child.queue_free()

	score_labels.clear()

	for i in range(4):
		var label = Label.new()

		label.add_theme_font_size_override("font_size", 22)
		label.add_theme_color_override(
			"font_color",
			PLAYER_COLORS[i]
		)

		scoreboard.add_child(label)
		score_labels.append(label)


func update_timer_display():
	timer_label.text = "Time: %02d" % int(ceil(game_timer.time_left))


func update_scoreboard():
	var all_players = players.get_children()

	for i in range(min(all_players.size(), score_labels.size())):
		var player = all_players[i]

		score_labels[i].text = "Player %d: %d coins" % [
			player.player_number,
			player.coins_collected
		]


func _on_coin_timer_timeout() -> void:
	var coin = COIN_SCENE.instantiate()

	coin.position = Vector2(
		randf_range(200, 950),
		randf_range(40, 600)
	)

	coins.add_child(coin)


func _on_game_timer_timeout() -> void:
	end_game()


func end_game():
	if game_over:
		return

	game_over = true

	coin_timer.stop()
	for child in coins.get_children():
		child.queue_free()

	var all_players = players.get_children()
	if all_players.is_empty():
		winner_label.text = "Game Over!"
		winner_label.visible = true
		return

	var highest_score := -1
	var winners: Array = []
	for player in all_players:
		if player.coins_collected > highest_score:
			highest_score = player.coins_collected
			winners.clear()
			winners.append(player)

		elif player.coins_collected == highest_score:
			winners.append(player)

	if winners.size() == 1:
		winner_label.text = "Player %d wins with %d coins!" % [
			winners[0].player_number,
			highest_score
		]
	else:
		var winner_names: Array[String] = []
		for player in winners:
			winner_names.append("Player %d" % player.player_number)

		winner_label.text = "Tie! %s\n%d coins each!" % [", ".join(winner_names), highest_score]

	winner_label.visible = true

	# Stop all player movement
	for player in all_players:
		player.set_physics_process(false)

	update_scoreboard()
	update_timer_display()
	
	var results: Array = []

	for player in players.get_children():
		results.append({
			"player_number": player.player_number,
			"coins": player.coins_collected
		})

	await get_tree().create_timer(5.0).timeout
	minigame_finished.emit(results)


func _on_minigame_finished(results: Array):
	print("Coin Scramble finished!")

	for result in results:
		print(
			"Player %d collected %d coins" % [
				result["player_number"],
				result["coins"]
			]
		)
