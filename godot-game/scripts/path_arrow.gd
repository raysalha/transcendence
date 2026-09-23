extends Button

signal path_selected(space_id: int)

var target_space_id: int


func setup(id: int, direction: Vector2):
	target_space_id = id
	pivot_offset = size / 2.0
	rotation = direction.angle()


func _on_pressed():
	path_selected.emit(target_space_id)
