extends Area2D

func _ready():
	body_entered.connect(_on_body_entered)
	queue_redraw()


func _draw():
	draw_circle(Vector2.ZERO, 12.0, Color.GOLD)
	draw_circle(Vector2.ZERO, 6.0, Color.YELLOW)


func _on_body_entered(body):
	if body.has_method("collect_coin"):
		body.collect_coin()
		queue_free()
