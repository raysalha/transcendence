extends Node

# Local slots are independent of network seats. Holes stay empty on disconnect
# so unplugging P1 never transfers P2's controller to a different player.
signal hints_changed

const KEYS := [
	[KEY_W, KEY_A, KEY_S, KEY_D],
	[KEY_UP, KEY_LEFT, KEY_DOWN, KEY_RIGHT],
	[KEY_T, KEY_F, KEY_G, KEY_H],
	[KEY_I, KEY_J, KEY_K, KEY_L],
]

const DEADZONE := 0.3

var devices: Array[int] = [-1, -1, -1, -1]
var using_pad: Array[bool] = [false, false, false, false]
var menu_slot := 1
var touch_enabled := DisplayServer.is_touchscreen_available()

var _axis_held := {}
var _focus_elapsed := 0.0

var _controller_profile := ControllerProfile.new()

var _hint_layer: CanvasLayer
var _hints: ControlHints
var _hint_context := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if touch_enabled:
		for action in ["left", "right", "up", "down", "primary"]:
			InputMap.add_action("touch_" + action)
	Input.joy_connection_changed.connect(_connection_changed)
	for device in Input.get_connected_joypads():
		_connection_changed(device, true)
	_controller_profile.refresh_web_pad_ids(true)


func _connection_changed(device: int, connected: bool) -> void:
	var index := devices.find(device)
	if connected and index < 0:
		index = devices.find(-1)
		if index >= 0:
			devices[index] = device
			using_pad[index] = true
	elif not connected and index >= 0:
		devices[index] = -1
		using_pad[index] = false

	_axis_held.clear()
	_controller_profile.refresh_web_pad_ids(true)
	hints_changed.emit()


func slot_for(player_number: int, online_player_number: int = 0) -> int:
	return 1 if online_player_number > 0 else clampi(player_number, 1, 4)


# Offline humans take keyboard slots in seat order so a lone human keeps WASD
# after the turn-order roll-off reorders seats. Online local players use slot 1.
func slot_for_player(player_number: int, players: Array, online_player_number: int = 0) -> int:
	if online_player_number > 0:
		return 1

	var slot := 0
	for i in range(players.size()):
		if players[i].is_bot:
			continue
		slot += 1
		if i + 1 == player_number:
			return slot

	return 1


func device_for(slot: int) -> int:
	return devices[clampi(slot - 1, 0, 3)]


func key_for(slot: int, action: String) -> int:
	var index := ["up", "left", "down", "right"].find(action)
	if index >= 0:
		return KEYS[clampi(slot - 1, 0, 3)][index]

	return {
		"primary": KEYS[clampi(slot - 1, 0, 3)][0],
		"accept": KEY_ENTER,
		"roll": KEY_Z,
		"item": KEY_X,
		"map": KEY_C,
		"back": KEY_ESCAPE,
		"pause": KEY_ESCAPE,
	}.get(action, 0)


func button_for(action: String) -> int:
	return {
		"primary": JOY_BUTTON_A,
		"accept": JOY_BUTTON_A,
		"roll": JOY_BUTTON_A,
		"item": JOY_BUTTON_X,
		"map": JOY_BUTTON_Y,
		"back": JOY_BUTTON_B,
		"pause": JOY_BUTTON_START,
		"up": JOY_BUTTON_DPAD_UP,
		"down": JOY_BUTTON_DPAD_DOWN,
		"left": JOY_BUTTON_DPAD_LEFT,
		"right": JOY_BUTTON_DPAD_RIGHT,
	}.get(action, -1)


func matches(event: InputEvent, slot: int, action: String) -> bool:
	if event is InputEventAction:
		return slot == 1 and event.pressed and event.action == "touch_" + action

	if event is InputEventKey:
		return event.pressed and not event.echo and event.physical_keycode == key_for(slot, action)

	if event is InputEventJoypadButton:
		return event.device == device_for(slot) and event.pressed and event.button_index == button_for(action)

	return false


func direction(slot: int) -> Vector2:
	if gameplay_blocked():
		return Vector2.ZERO

	var keys: Array = KEYS[slot - 1]
	var result := Vector2(
		float(Input.is_physical_key_pressed(keys[3])) - float(Input.is_physical_key_pressed(keys[1])),
		float(Input.is_physical_key_pressed(keys[2])) - float(Input.is_physical_key_pressed(keys[0]))
	)
	if touch_enabled and slot == 1:
		result += Input.get_vector("touch_left", "touch_right", "touch_up", "touch_down")

	var device := device_for(slot)
	if device >= 0:
		var stick := Vector2(
			Input.get_joy_axis(device, JOY_AXIS_LEFT_X),
			Input.get_joy_axis(device, JOY_AXIS_LEFT_Y)
		)

		if stick.length() > DEADZONE:
			result += stick.normalized() * minf(1.0, (stick.length() - DEADZONE) / (1.0 - DEADZONE))

		result += Vector2(
			float(Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_RIGHT)) - float(Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_LEFT)),
			float(Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_DOWN)) - float(Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_UP))
		)

	return result.limit_length()


func family(slot: int) -> String:
	return _controller_profile.family_for_device(device_for(slot))


func classify_name(device_name: String) -> String:
	return _controller_profile.classify_name(device_name)


func family_for_name(device_name: String) -> String:
	return _controller_profile.family_for_name(device_name)


func _pause_menu() -> Node:
	var scene := get_tree().current_scene
	return scene.get_node_or_null("PauseMenu") if scene else null


func gameplay_blocked() -> bool:
	var pause := _pause_menu()
	return pause != null and pause.is_open()


func _process(delta: float) -> void:
	_focus_elapsed += delta
	if _focus_elapsed < 0.1:
		return

	_focus_elapsed = 0.0
	_controller_profile.tick(0.1)

	# Touch selects controls directly. Grabbing focus here can also summon
	# the software keyboard as soon as a room-code field appears.
	if touch_enabled:
		return

	_update_navigation_hints()

	var controls := navigation_controls()
	if not controls.is_empty() and not controls.has(get_viewport().gui_get_focus_owner()):
		controls[0].grab_focus()


func collect_controls(root: Node) -> Array[Control]:
	var result: Array[Control] = []

	if root is CanvasLayer and not root.visible:
		return result

	if root is Control and not root.is_visible_in_tree():
		return result

	if root is BaseButton and not root.disabled and root.focus_mode != Control.FOCUS_NONE:
		result.append(root)
	elif root is LineEdit and root.editable:
		result.append(root)

	for child in root.get_children():
		result.append_array(collect_controls(child))

	return result


func navigation_controls() -> Array[Control]:
	var pause := _pause_menu()
	if pause != null and pause.is_open():
		return collect_controls(pause)

	var scene := get_tree().current_scene
	if scene == null:
		return []

	if scene.has_method("input_controls"):
		return scene.input_controls()

	return collect_controls(scene)


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return

	var scene := get_tree().current_scene
	if scene == null:
		return

	var slot := menu_slot

	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		slot = devices.find(event.device) + 1
		if slot <= 0:
			return

		if event is InputEventJoypadMotion and absf(event.axis_value) < DEADZONE:
			_axis_held.erase(str(event.device) + ":" + str(event.axis))
			return

		if not using_pad[slot - 1] or menu_slot != slot:
			using_pad[slot - 1] = true
			menu_slot = slot
			hints_changed.emit()

	elif event.pressed:
		var keyboard_slot := 0

		for i in range(4):
			if KEYS[i].has(event.physical_keycode):
				keyboard_slot = i + 1

		if event.physical_keycode in [KEY_Z, KEY_X, KEY_C, KEY_ENTER, KEY_ESCAPE]:
			keyboard_slot = int(scene.input_slot()) if scene.has_method("input_slot") else 1

		if keyboard_slot > 0:
			var changed := using_pad[keyboard_slot - 1]
			using_pad[keyboard_slot - 1] = false

			if not scene.has_method("input_slot") or gameplay_blocked():
				changed = changed or menu_slot != keyboard_slot
				menu_slot = keyboard_slot

			if changed:
				hints_changed.emit()

	var controls := navigation_controls()
	var focus := get_viewport().gui_get_focus_owner()

	# Native keyboard typing remains available in focused text fields.
	if (
		event is InputEventKey
		and focus is LineEdit
		and event.physical_keycode != KEY_ESCAPE
		and event.physical_keycode != KEY_TAB
		and event.physical_keycode != KEY_ENTER
	):
		return

	var pause := _pause_menu()
	if matches(event, slot, "pause"):
		if pause != null:
			if pause.is_open():
				pause.close()
			else:
				pause.open()

			get_viewport().set_input_as_handled()
			return

	if not gameplay_blocked() and scene.has_method("handle_game_input"):
		if event is InputEventJoypadButton or event is InputEventJoypadMotion:
			if not scene.accepts_controller(slot, event):
				get_viewport().set_input_as_handled()
				return

		if scene.handle_game_input(event):
			get_viewport().set_input_as_handled()
			return

	if controls.is_empty():
		return

	if not controls.has(focus):
		focus = controls[0]
		focus.grab_focus()

	if matches(event, slot, "back") or (
		event is InputEventKey and event.pressed and event.physical_keycode == KEY_X
	):
		if pause != null and pause.is_open():
			pause.close()
		elif scene.has_method("input_back"):
			scene.input_back()
		elif scene.has_method("_on_back_button_pressed"):
			scene._on_back_button_pressed()
		elif scene.has_method("_on_leave_pressed"):
			scene._on_leave_pressed()

		get_viewport().set_input_as_handled()
		return

	var accept: bool = (
		matches(event, slot, "accept")
		or (
			event is InputEventKey
			and event.pressed
			and not event.echo
			and event.physical_keycode in [KEY_Z, KEY_SPACE]
		)
	)

	var nav_slot := int(scene.input_slot()) if scene.has_method("input_slot") else 1
	var step := navigation_step(event, nav_slot)

	if accept:
		if focus is OptionButton:
			_cycle_option(focus, 1)

		elif focus is BaseButton:
			focus.pressed.emit()

		elif focus is LineEdit:
			controls[(controls.find(focus) + 1) % controls.size()].grab_focus()

	elif step != Vector2.ZERO:
		if focus is OptionButton and step.x != 0:
			_cycle_option(focus, int(step.x))

		else:
			var offset := 1 if step.x + step.y > 0 else -1
			if focus.get_parent() is GridContainer and step.y != 0:
				offset *= focus.get_parent().columns

			controls[posmod(controls.find(focus) + offset, controls.size())].grab_focus()

	if accept or step != Vector2.ZERO:
		get_viewport().set_input_as_handled()


func navigation_step(event: InputEvent, slot: int) -> Vector2:
	for action in ["up", "down", "left", "right"]:
		var matched := matches(event, slot, action)

		if event is InputEventJoypadButton:
			matched = event.pressed and event.button_index == button_for(action)

		if event is InputEventKey and event.pressed and not event.echo:
			matched = matched or event.physical_keycode == {
				"up": KEY_UP,
				"down": KEY_DOWN,
				"left": KEY_LEFT,
				"right": KEY_RIGHT,
			}[action]

		if matched:
			return {
				"up": Vector2.UP,
				"down": Vector2.DOWN,
				"left": Vector2.LEFT,
				"right": Vector2.RIGHT,
			}[action]

	if event is InputEventKey and event.pressed and event.physical_keycode == KEY_TAB:
		return Vector2.UP if event.shift_pressed else Vector2.DOWN

	if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		var id := str(event.device) + ":" + str(event.axis)
		if absf(event.axis_value) >= 0.55 and not _axis_held.has(id):
			_axis_held[id] = true

			if event.axis == JOY_AXIS_LEFT_X:
				return Vector2(signf(event.axis_value), 0)

			return Vector2(0, signf(event.axis_value))

	return Vector2.ZERO


func _cycle_option(option: OptionButton, step: int) -> void:
	for offset in range(1, option.item_count + 1):
		var index := posmod(option.selected + step * offset, option.item_count)
		if not option.is_item_disabled(index) and not option.is_item_separator(index):
			option.select(index)
			option.item_selected.emit(index)
			return


func _update_navigation_hints() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return

	var controls := navigation_controls()
	var show_hints := not controls.is_empty()

	if not show_hints and not is_instance_valid(_hint_layer):
		return

	if not is_instance_valid(_hint_layer):
		_hint_layer = CanvasLayer.new()
		_hint_layer.layer = 210
		add_child(_hint_layer)

		_hints = ControlHints.new()
		_hint_layer.add_child(_hints)

	_hint_layer.visible = show_hints
	if not show_hints:
		return

	var slot := menu_slot
	if not gameplay_blocked() and scene.has_method("input_slot"):
		slot = int(scene.input_slot())

	var context := str(scene.get_instance_id()) + ":" + str(slot) + ":" + str(gameplay_blocked())
	if context == _hint_context:
		return

	_hint_context = context

	_hints.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hints.offset_top = -44
	_hints.offset_bottom = -4

	_hints.entries = [
		{"slot": slot, "actions": ["up", "down"], "movement": true, "text": "Navigate"},
		{"slot": slot, "actions": ["left", "right"], "movement": true, "text": "Change option"},
		{"slot": slot, "actions": ["accept"], "text": "Confirm"},
		{"slot": slot, "actions": ["back"], "text": "Back"},
	]

	if scene.has_method("input_slot") and not gameplay_blocked():
		_hints.entries = [
			{"slot": slot, "actions": ["up", "left", "down", "right"], "movement": true, "text": "Navigate / choose path"},
			{"slot": slot, "actions": ["accept"], "text": "Confirm"},
			{"slot": slot, "actions": ["pause"], "text": "Menu"},
		]
		_hints.anchor_left = 0.5
		_hints.anchor_right = 0.5
		_hints.offset_left = -350
		_hints.offset_right = 350

	_hints.refresh()
