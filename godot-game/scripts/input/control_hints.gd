class_name ControlHints extends PanelContainer

var entries: Array = []
var _row: HBoxContainer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	offset_top = -44
	offset_bottom = -4
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.055, 0.09, 0.92)
	style.content_margin_left = 12
	style.content_margin_right = 12
	add_theme_stylebox_override("panel", style)

	_row = HBoxContainer.new()
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_theme_constant_override("separation", 8)
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_row)

	GameInput.hints_changed.connect(refresh)
	refresh()


func refresh() -> void:
	if _row == null:
		return

	for child in _row.get_children():
		_row.remove_child(child)
		child.queue_free()

	for entry in entries:
		var slot := int(entry.get("slot", 1))

		if entry.has("prefix"):
			_label(str(entry.prefix))

		var actions: Array = entry.get("actions", [])
		if GameInput.using_pad[slot - 1] and entry.get("movement", false):
			actions = ["move"]

		for action in actions:
			var icon := TextureRect.new()
			icon.texture = InputGlyphs.glyph(slot, action)
			icon.custom_minimum_size = Vector2(32, 32)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_row.add_child(icon)

		_label(str(entry.get("text", "")) + "  ")


func _label(value: String) -> void:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color.WHITE)
	_row.add_child(label)


static func for_minigame(host: Node, players: Array, local_number: int, kind: String) -> void:
	var hints := ControlHints.new()
	hints.name = "ControlHints"

	for player in players:
		if player.is_bot or (local_number > 0 and player.player_number != local_number):
			continue

		var slot := GameInput.slot_for_player(player.player_number, players, local_number)
		if GameInput.touch_enabled and slot == 1:
			continue

		var actions: Array = []
		if kind == "move":
			actions = ["up", "left", "down", "right"]
		elif kind == "jump":
			actions = ["left", "right"]
		elif kind == "updown":
			actions = ["up", "down"]
		else:
			actions = ["primary"]

		var text: String = str({"move": "Move", "jump": "Jump", "mash": "Mash", "updown": "Move"}.get(kind, ""))

		hints.entries.append({
			"slot": slot,
			"prefix": "P%d" % player.player_number,
			"actions": actions,
			"movement": kind != "mash" and kind != "updown",
			"text": text,
		})

	if GameInput.touch_enabled:
		if hints.entries.is_empty():
			hints.free()
			return
	else:
		hints.entries.append({
			"slot": GameInput.slot_for(local_number if local_number > 0 else 1, local_number),
			"actions": ["pause"],
			"text": "Menu",
		})

	host.get_node("UI").add_child(hints)
