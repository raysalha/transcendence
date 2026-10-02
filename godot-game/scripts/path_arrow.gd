extends Button

signal path_selected(space_id: int)

var target_space_id: int


func setup(id: int, direction: Vector2, clickable: bool = true):
	target_space_id = id
	pivot_offset = size / 2.0
	rotation = direction.angle()

	disabled = not clickable
	mouse_filter = Control.MOUSE_FILTER_STOP if clickable else Control.MOUSE_FILTER_IGNORE


func _on_pressed():
	if not disabled:
		path_selected.emit(target_space_id)
