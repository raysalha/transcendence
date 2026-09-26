extends Node2D

@export var game_duration := 5.0

@onready var triangle: TextureRect = $Controller/Triangle
@onready var circle: TextureRect = $Controller/Circle
@onready var square: TextureRect = $Controller/Square
@onready var cross: TextureRect = $Controller/Cross
@onready var timer: Timer = $Timer

@onready var player_label: Label = $PlayerLabel
@onready var score_label: Label = $ScoreLabel
@onready var leaderboard: Label = $Leaderboard

const CELL_WIDTH := 16
const CELL_HEIGHT := 16
const PLAYER_COUNT := 4

var time_left := 0.0
var game_active := false

# Players
var current_player := 0
var player_scores = [0, 0, 0, 0]

# Button sequence
var sequence = [
	"triangle",
	"circle",
	"cross",
	"square"
]

var sequence_index := 0
var successful_presses := 0

# Sprite sheet
var button_texture: Texture2D = preload("res://assets/glyphs/controller_ps.png")

var triangle_normal: AtlasTexture
var triangle_highlight: AtlasTexture

var square_normal: AtlasTexture
var square_highlight: AtlasTexture

var cross_normal: AtlasTexture
var cross_highlight: AtlasTexture

var circle_normal: AtlasTexture
var circle_highlight: AtlasTexture


func setup_buttons():
	triangle_normal = get_button_sprite(1, 1)
	triangle_highlight = get_button_sprite(1, 4)

	square_normal = get_button_sprite(3, 1)
	square_highlight = get_button_sprite(3, 4)

	cross_normal = get_button_sprite(5, 1)
	cross_highlight = get_button_sprite(5, 4)

	circle_normal = get_button_sprite(7, 1)
	circle_highlight = get_button_sprite(7, 4)

	update_button_display()


func get_button_sprite(row: int, column: int) -> AtlasTexture:
	var sprite := AtlasTexture.new()
	sprite.atlas = button_texture

	sprite.region = Rect2(
		(column - 1) * CELL_WIDTH,
		(row - 1) * CELL_HEIGHT,
		CELL_WIDTH,
		CELL_HEIGHT
	)

	return sprite


func update_button_display():
	# Set all buttons to normal
	triangle.texture = triangle_normal
	circle.texture = circle_normal
	square.texture = square_normal
	cross.texture = cross_normal

	# Highlight the required button
	match sequence[sequence_index]:
		"triangle":
			triangle.texture = triangle_highlight

		"circle":
			circle.texture = circle_highlight

		"square":
			square.texture = square_highlight

		"cross":
			cross.texture = cross_highlight


func _ready():
	setup_buttons()

	# Position the buttons around the controller center
	triangle.position = Vector2(-8, -34)
	square.position = Vector2(-34, -8)
	circle.position = Vector2(18, -8)
	cross.position = Vector2(-8, 18)

	# Center the controller on the screen
	$Controller.position = get_viewport_rect().size / 2

	# Position UI
	player_label.position = Vector2(500, 80)
	score_label.position = Vector2(500, 120)
	leaderboard.position = Vector2(950, 200)

	# Initial UI
	player_label.text = "Get Ready!"
	score_label.text = ""
	leaderboard.text = ""

	timer.wait_time = 1.0
	timer.timeout.connect(start_game)
	timer.start()


func start_game():
	time_left = game_duration
	sequence_index = 0
	successful_presses = 0
	game_active = true

	player_label.text = "Player " + str(current_player + 1) + "'s Turn"
	score_label.text = "Score: 0"

	print("Player ", current_player + 1, "'s turn!")

	update_button_display()


func _process(delta):
	if not game_active:
		return

	time_left -= delta

	if time_left <= 0:
		time_left = 0
		end_turn()


func _input(event):
	if not game_active:
		return

	if event.is_action_pressed("UP"):
		check_input("triangle")

	elif event.is_action_pressed("RIGHT"):
		check_input("circle")

	elif event.is_action_pressed("DOWN"):
		check_input("cross")

	elif event.is_action_pressed("LEFT"):
		check_input("square")


func check_input(input: String):
	if input == sequence[sequence_index]:
		sequence_index += 1
		successful_presses += 1

		# Update score on screen
		score_label.text = "Score: " + str(successful_presses)

		if sequence_index >= sequence.size():
			sequence_index = 0

		update_button_display()

		print("Player ", current_player + 1, " score: ", successful_presses)

	else:
		print("Wrong button!")


func end_turn():
	game_active = false

	# Save this player's score
	player_scores[current_player] = successful_presses

	print("Player ", current_player + 1, " finished!")
	print("Score: ", successful_presses)

	# Move to next player
	current_player += 1

	if current_player >= PLAYER_COUNT:
		end_game()
	else:
		timer.wait_time = 1.0
		timer.start()


func end_game():
	print("GAME FINISHED!")

	player_label.text = "Game Over"
	score_label.text = ""

	var leaderboard_text := "LEADERBOARD\n\n"

	# Create player-score pairs
	var results = []

	for i in range(PLAYER_COUNT):
		results.append({
			"player": i + 1,
			"score": player_scores[i]
		})

	# Sort by score, highest first
	results.sort_custom(func(a, b): return a["score"] > b["score"])

	# Display leaderboard
	for i in range(results.size()):
		leaderboard_text += str(i + 1) + ". Player " + str(results[i]["player"])
		leaderboard_text += "  -  " + str(results[i]["score"]) + " points\n"

	leaderboard.text = leaderboard_text
