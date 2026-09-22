extends Node2D

@export var game_duration := 5.0
@onready var next_button: Label = $NextButton
@onready var timer: Timer = $Timer

var time_left := 0.0
var game_active := false

# Players
var current_player := 0
var player_scores = [0, 0, 0, 0]

# Button sequence
var sequence = [
	"up",
	"right",
	"down",
	"left"
]

var arrows = [
	"△",
	"○",
	"X",
	"□"
]

var sequence_index := 0
var successful_presses := 0


func _ready():
	timer.wait_time = 1.0
	timer.timeout.connect(start_game)
	timer.start()


func start_game():
	time_left = game_duration
	sequence_index = 0
	successful_presses = 0
	game_active = true

	print("Player ", current_player + 1, "'s turn!")

	update_arrow()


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

	if event.is_action_pressed("triangle"):
		check_input("up")

	elif event.is_action_pressed("circle"):
		check_input("right")

	elif event.is_action_pressed("X"):
		check_input("down")

	elif event.is_action_pressed("square"):
		check_input("left")


func check_input(input):
	if input == sequence[sequence_index]:
		sequence_index += 1
		successful_presses += 1

		if sequence_index >= sequence.size():
			sequence_index = 0

		update_arrow()

		print("Player ", current_player + 1, " score: ", successful_presses)

	else:
		print("Wrong button!")


func update_arrow():
	next_button.text = arrows[sequence_index]


func end_turn():
	game_active = false

	# Save this player's score
	player_scores[current_player] = successful_presses

	print("Player ", current_player + 1, " finished!")
	print("Score: ", successful_presses)

	# Move to next player
	current_player += 1

	if current_player >= 4:
		end_game()
	else:
		timer.wait_time = 1.0
		timer.start()


func end_game():
	print("GAME FINISHED!")

	for i in range(4):
		print("Player ", i + 1, ": ", player_scores[i])
