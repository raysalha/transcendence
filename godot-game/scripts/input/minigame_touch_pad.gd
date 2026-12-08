class_name MinigameTouchPad extends Control

const KEY_SIZE := 104
const GAP := 12
const INSET := 16

var can_play: Callable
var _focused := true


func setup(kind: String, active: Callable) -> void:
	can_play = active
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()
	match kind:
		"move", "jump":
			_add_key("left", "←", false, Vector2i(0, 0), kind == "move")
			_add_key("right", "→", false, Vector2i(1, 0), kind == "move")
		"mash":
			_add_key("primary", "Mash", true, Vector2i.ZERO, false)
	if kind in ["move", "updown"]:
		_add_key("up", "↑", true, Vector2i(0, 1), true)
		_add_key("down", "↓", true, Vector2i(0, 0), true)


func _add_key(action: String, label: String, right: bool, cell: Vector2i, slide: bool) -> void:
	var face := Button.new()
	face.text = label
	face.focus_mode = Control.FOCUS_NONE
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.toggle_mode = true
	face.modulate.a = 0.85
	face.add_theme_font_size_override("font_size", 34 if action == "primary" else 48)
	add_child(face)
	face.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT if right else Control.PRESET_BOTTOM_LEFT)
	var width := KEY_SIZE * 1.5 if action == "primary" else float(KEY_SIZE)
	var left := INSET + cell.x * (KEY_SIZE + GAP)
	face.offset_left = -left - width if right else left
	face.offset_right = face.offset_left + width
	face.offset_bottom = -INSET - cell.y * (KEY_SIZE + GAP)
	face.offset_top = face.offset_bottom - KEY_SIZE

	var hitbox := RectangleShape2D.new()
	hitbox.size = Vector2(width, KEY_SIZE)
	var key := TouchScreenButton.new()
	key.shape = hitbox
	key.position = hitbox.size / 2.0
	key.action = "touch_" + action
	key.passby_press = slide
	key.pressed.connect(face.set_pressed_no_signal.bind(true))
	key.released.connect(face.set_pressed_no_signal.bind(false))
	face.add_child(key)


func _process(_delta: float) -> void:
	visible = _focused and can_play.call() and not GameInput.gameplay_blocked()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED:
			_focused = false
			hide()
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED:
			_focused = true
