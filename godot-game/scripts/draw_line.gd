extends Node2D

@onready var target_line: Line2D = $TargetLine
@onready var player_line: Line2D = $PlayerLine
@onready var player: Node2D = $Player
@onready var score_label: Label = $ScoreLabel
@onready var instruction_label: Label = $InstructionLabel


# --------------------------------------------------
# SETTINGS
# --------------------------------------------------

const MOVE_SPEED := 100.0

# Maximum distance from the target line
# before accuracy becomes 0%.
const MAX_ERROR := 20.0

const SHAPE_CENTER := Vector2(500, 350)
const SHAPE_RADIUS := 200.0

const CIRCLE_POINTS := 100
const STAR_POINTS := 10
const TRIANGLE_POINTS := 3


# --------------------------------------------------
# SHAPE
# --------------------------------------------------

var target_points: Array[Vector2] = []


# --------------------------------------------------
# GAME STATE
# --------------------------------------------------

var player_position := Vector2.ZERO

var total_accuracy := 0.0
var accuracy_samples := 0

var game_active := true

# How far around the shape the player has progressed.
var progress := 0.0


# --------------------------------------------------
# READY
# --------------------------------------------------

func _ready():

	randomize()

	# --------------------------------------------------
	# RANDOMLY SELECT SHAPE
	# --------------------------------------------------

	var shapes = [
		"circle",
		"star",
		"triangle"
	]

	var selected_shape = shapes[randi() % shapes.size()]

	match selected_shape:

		"circle":
			create_circle()

		"star":
			create_star()

		"triangle":
			create_triangle()


	# --------------------------------------------------
	# CREATE TARGET LINE
	# --------------------------------------------------

	target_line.points = PackedVector2Array(target_points)


	# --------------------------------------------------
	# PLAYER START
	# --------------------------------------------------

	player_position = target_points[0]

	player.position = player_position

	player_line.clear_points()
	player_line.add_point(player_position)


	# --------------------------------------------------
	# UI
	# --------------------------------------------------

	instruction_label.text = "Follow the shape!"
	score_label.text = "Accuracy: 100%"


# --------------------------------------------------
# PROCESS
# --------------------------------------------------

func _process(delta):

	if not game_active:
		return

	move_player(delta)

	player.position = player_position

	update_player_line()

	update_accuracy()

	check_finish()


# ==================================================
# SHAPE GENERATION
# ==================================================


# --------------------------------------------------
# CIRCLE
# --------------------------------------------------

func create_circle():

	target_points.clear()

	for i in range(CIRCLE_POINTS + 1):

		var angle = (TAU * i) / CIRCLE_POINTS

		var point = SHAPE_CENTER + Vector2(
			cos(angle),
			sin(angle)
		) * SHAPE_RADIUS

		target_points.append(point)


# --------------------------------------------------
# STAR
# --------------------------------------------------

func create_star():

	target_points.clear()

	var outer_radius := 200.0
	var inner_radius := 90.0

	for i in range(STAR_POINTS + 1):

		var angle = -PI / 2 + (TAU * i) / STAR_POINTS

		var radius = outer_radius if i % 2 == 0 else inner_radius

		var point = SHAPE_CENTER + Vector2(
			cos(angle),
			sin(angle)
		) * radius

		target_points.append(point)


# --------------------------------------------------
# TRIANGLE
# --------------------------------------------------

func create_triangle():

	target_points.clear()

	for i in range(TRIANGLE_POINTS + 1):

		var angle = -PI / 2 + (TAU * i) / TRIANGLE_POINTS

		var point = SHAPE_CENTER + Vector2(
			cos(angle),
			sin(angle)
		) * SHAPE_RADIUS

		target_points.append(point)


# ==================================================
# PLAYER MOVEMENT
# ==================================================


func move_player(delta):

	var direction := Vector2.ZERO


	# --------------------------------------------------
	# CONTROLLER / KEYBOARD INPUT
	# --------------------------------------------------

	if Input.is_action_pressed("move_up"):
		direction.y -= 1

	if Input.is_action_pressed("move_down"):
		direction.y += 1

	if Input.is_action_pressed("move_left"):
		direction.x -= 1

	if Input.is_action_pressed("move_right"):
		direction.x += 1


	# --------------------------------------------------
	# NO INPUT
	# --------------------------------------------------

	if direction == Vector2.ZERO:
		return


	# Normalize so diagonal movement
	# isn't faster.
	direction = direction.normalized()


	# --------------------------------------------------
	# CALCULATE MOVEMENT
	# --------------------------------------------------

	var movement = direction * MOVE_SPEED * delta

	var new_position = player_position + movement


	# --------------------------------------------------
	# CHECK BACKWARD MOVEMENT
	# --------------------------------------------------

	var current_angle = get_angle_from_center(player_position)
	var new_angle = get_angle_from_center(new_position)

	var angle_diff = angle_difference(
		current_angle,
		new_angle
	)


	# Prevent moving backward around the shape.
	if angle_diff < 0:
		return


	# --------------------------------------------------
	# MOVE PLAYER
	# --------------------------------------------------

	player_position = new_position


	# Keep player inside the game area.
	player_position.x = clamp(
		player_position.x,
		100.0,
		900.0
	)

	player_position.y = clamp(
		player_position.y,
		100.0,
		600.0
	)


	# --------------------------------------------------
	# UPDATE PROGRESS
	# --------------------------------------------------

	progress += angle_diff


# --------------------------------------------------
# GET ANGLE FROM CENTER
# --------------------------------------------------

func get_angle_from_center(position: Vector2) -> float:

	var offset = position - SHAPE_CENTER

	return atan2(
		offset.y,
		offset.x
	)


# ==================================================
# PLAYER TRAIL
# ==================================================


func update_player_line():

	var point_count = player_line.get_point_count()


	if point_count == 0:

		player_line.add_point(player_position)

		return


	var last_point = player_line.get_point_position(
		point_count - 1
	)


	if last_point.distance_to(player_position) > 3.0:

		player_line.add_point(player_position)


# ==================================================
# ACCURACY
# ==================================================


func update_accuracy():

	var distance_from_line := get_distance_from_target()


	# --------------------------------------------------
	# STRICT ACCURACY
	# --------------------------------------------------

	var accuracy := 0.0


	if distance_from_line <= MAX_ERROR:

		accuracy = 1.0 - (
			distance_from_line / MAX_ERROR
		)

		# Make the penalty harsher.
		accuracy = accuracy * accuracy


	# --------------------------------------------------
	# AVERAGE ACCURACY
	# --------------------------------------------------

	total_accuracy += accuracy

	accuracy_samples += 1


	var current_accuracy = (
		total_accuracy / accuracy_samples
	) * 100.0


	score_label.text = "Accuracy: %.1f%%" % current_accuracy


# --------------------------------------------------
# FIND DISTANCE TO TARGET LINE
# --------------------------------------------------

func get_distance_from_target() -> float:

	var closest_distance := INF


	# Check every segment of the target shape.
	for i in range(target_points.size() - 1):

		var start_point = target_points[i]
		var end_point = target_points[i + 1]

		var distance = distance_to_segment(
			player_position,
			start_point,
			end_point
		)

		if distance < closest_distance:

			closest_distance = distance


	return closest_distance


# --------------------------------------------------
# DISTANCE FROM POINT TO LINE SEGMENT
# --------------------------------------------------

func distance_to_segment(
	point: Vector2,
	line_start: Vector2,
	line_end: Vector2
) -> float:

	var line = line_end - line_start

	var line_length_squared = line.length_squared()


	# Avoid division by zero.
	if line_length_squared == 0:

		return point.distance_to(line_start)


	var t = (
		(point - line_start).dot(line)
		/ line_length_squared
	)


	# Keep the closest point inside the segment.
	t = clamp(t, 0.0, 1.0)


	var closest_point = (
		line_start + line * t
	)


	return point.distance_to(closest_point)


# ==================================================
# FINISH
# ==================================================


func check_finish():

	# One full rotation.
	if progress >= TAU:

		finish_game()


# ==================================================
# FINISH GAME
# ==================================================


func finish_game():

	game_active = false


	var final_accuracy := 0.0


	if accuracy_samples > 0:

		final_accuracy = (
			total_accuracy / accuracy_samples
		) * 100.0


	score_label.text = (
		"Final Accuracy: %.1f%%"
		% final_accuracy
	)

	instruction_label.text = "Finished!"
