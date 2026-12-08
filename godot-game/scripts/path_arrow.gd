extends Button

signal path_selected(space_id: int)

var target_space_id: int


func setup(id: int, direction: Vector2, clickable: bool = true):
	target_space_id = id
	if clickable and GameInput.touch_enabled:
		size = Vector2(80, 80)
	pivot_offset = size / 2.0
	rotation = direction.angle()

	focus_mode = Control.FOCUS_ALL if clickable else Control.FOCUS_NONE
	var highlight := StyleBoxFlat.new()
	highlight.bg_color = Color(1, 0.85, 0.1, 0.35)
	highlight.set_border_width_all(4)
	highlight.border_color = Color.YELLOW
	add_theme_stylebox_override("focus", highlight)
	disabled = not clickable
	mouse_filter = Control.MOUSE_FILTER_STOP if clickable else Control.MOUSE_FILTER_IGNORE


func _on_pressed():
	if not disabled:
		path_selected.emit(target_space_id)
