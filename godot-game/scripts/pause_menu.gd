extends CanvasLayer

signal exit_requested

@onready var _resume_button: Button = $Backdrop/CenterContainer/Panel/Margin/VBoxContainer/ResumeButton

var _open := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	$MenuButton.visible = GameInput.touch_enabled
	if GameInput.touch_enabled:
		TouchLayout.enlarge_controls($Backdrop)


func open() -> void:
	if _open:
		return

	_open = true
	$MenuButton.hide()
	$Backdrop.show()
	_resume_button.grab_focus()


func close() -> void:
	if not _open:
		return

	_open = false
	$Backdrop.hide()
	$MenuButton.visible = GameInput.touch_enabled


func is_open() -> bool:
	return _open


func _on_resume_button_pressed() -> void:
	close()


func _on_exit_button_pressed() -> void:
	close()
	exit_requested.emit()
