extends CanvasLayer

signal resume_requested
signal exit_requested

@onready var _resume_button: Button = $Backdrop/CenterContainer/Panel/Margin/VBoxContainer/ResumeButton

var _open := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return

	if _open:
		close()
	else:
		open()
	get_viewport().set_input_as_handled()


func open() -> void:
	if _open:
		return
	_open = true
	visible = true
	_resume_button.grab_focus()


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false


func is_open() -> bool:
	return _open


func _on_resume_button_pressed() -> void:
	close()
	resume_requested.emit()


func _on_exit_button_pressed() -> void:
	close()
	exit_requested.emit()
