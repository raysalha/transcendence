extends CharacterBody2D

@export var player_speed := 250.0
@export var player_color := Color.YELLOW

var player_number := 1
var is_bot := false
var coins_collected := 0

var bot_direction := Vector2.ZERO
var bot_change_timer := 0.0


func _ready():
	queue_redraw()


func _draw():
	draw_circle(Vector2.ZERO, 16.0, player_color)


func _physics_process(delta):
	var direction := Vector2.ZERO

	if is_bot:
		direction = get_bot_direction(delta)
	else:
		direction = get_player_direction()

	velocity = direction.normalized() * player_speed
	move_and_slide()


func get_player_direction() -> Vector2:
	var direction := Vector2.ZERO

	if player_number == 1:
		direction.x = Input.get_axis("move_left", "move_right")
		direction.y = Input.get_axis("move_up", "move_down")

	elif player_number == 2:
		if Input.is_key_pressed(KEY_LEFT):
			direction.x -= 1
		if Input.is_key_pressed(KEY_RIGHT):
			direction.x += 1
		if Input.is_key_pressed(KEY_UP):
			direction.y -= 1
		if Input.is_key_pressed(KEY_DOWN):
			direction.y += 1

	elif player_number == 3:
		direction.x = Input.get_axis("ui_left", "ui_right")
		direction.y = Input.get_axis("ui_up", "ui_down")

	elif player_number == 4:
		if Input.is_key_pressed(KEY_J):
			direction.x -= 1
		if Input.is_key_pressed(KEY_L):
			direction.x += 1
		if Input.is_key_pressed(KEY_I):
			direction.y -= 1
		if Input.is_key_pressed(KEY_K):
			direction.y += 1

	return direction


func get_bot_direction(delta: float) -> Vector2:
	bot_change_timer -= delta

	if bot_change_timer <= 0:
		bot_change_timer = randf_range(0.5, 1.5)

		bot_direction = Vector2(
			randf_range(-1.0, 1.0),
			randf_range(-1.0, 1.0)
		).normalized()

	return bot_direction


func collect_coin():
	coins_collected += 1
