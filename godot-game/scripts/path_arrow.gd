extends Button

signal path_selected(space_id: int)

var target_space_id: int


func setup(id: int, direction: Vector2):
	target_space_id = id
	rotation = direction.angle()
	pressed.connect(_on_pressed)


func _on_pressed():
	path_selected.emit(target_space_id)
