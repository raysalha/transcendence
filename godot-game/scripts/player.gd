extends Node2D

@export var player_color := Color.YELLOW
@export var player_number := 1
@export var is_bot := false

var space_id := 0
var is_moving := false
var coins := 10
var stars := 0


func _ready():
	queue_redraw()


func _draw():
	draw_circle(Vector2.ZERO, 22.0, player_color)

	var font := ThemeDB.fallback_font
	var text := str(player_number)
	var font_size := 18

	var text_size := font.get_string_size(
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size
	)

	draw_string(
		font,
		Vector2(
			-text_size.x / 2.0,
			text_size.y / 2.0
		),
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		Color.BLACK
	)


func move_to_space(target_position: Vector2, duration: float = 0.3):
	is_moving = true

	var start_position := position
	var tween := create_tween()

	tween.tween_method(
		func(t):
			var new_position = start_position.lerp(target_position, t)

			var jump = sin(t * PI) * 25.0
			new_position.y -= jump

			position = new_position,
		0.0,
		1.0,
		duration
	)

	await tween.finished

	position = target_position
	is_moving = false
