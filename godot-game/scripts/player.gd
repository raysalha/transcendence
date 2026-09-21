extends Node2D

@export var player_color := Color.YELLOW

var space_id := 0
var is_moving := false


func _ready():
	queue_redraw()


func _draw():
	draw_circle(Vector2.ZERO, 22.0, player_color)


func move_to_space(target_position: Vector2, duration: float = 0.3):
	is_moving = true

	var tween = create_tween()

	tween.tween_property(
		self,
		"position",
		target_position,
		duration
	)

	await tween.finished

	is_moving = false
