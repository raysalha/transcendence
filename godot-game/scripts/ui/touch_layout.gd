class_name TouchLayout extends RefCounted

# Sizes are in the game's 1152 x 648 design viewport.
const TARGET := 92
const FONT_SIZE := 28


static func enlarge(control: Control) -> void:
	control.custom_minimum_size = control.custom_minimum_size.max(Vector2(TARGET, TARGET))
	control.add_theme_font_size_override("font_size", FONT_SIZE)
	if control is OptionButton:
		var popup := (control as OptionButton).get_popup()
		popup.add_theme_font_size_override("font_size", FONT_SIZE)
		popup.add_theme_constant_override("v_separation", 48)


static func enlarge_controls(root: Node) -> void:
	for child in root.find_children("*", "Control", true, false):
		if child is Button or child is LineEdit:
			enlarge(child)
		elif child is Label:
			var font_size := 36 if child.name == &"Title" else 24
			child.add_theme_font_size_override("font_size", maxi(font_size, child.get_theme_font_size("font_size")))


# Center short menus and allow swiping through taller ones. Keep the
# existing buttons, signals and keyboard/controller focus order.
static func scroll_menu(content: Container) -> void:
	var parent := content.get_parent()
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.scroll_deadzone = 10
	parent.add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 12
	scroll.offset_right = -12
	scroll.offset_top = 8
	scroll.offset_bottom = -8

	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	if content.anchor_left == content.anchor_right:
		var design_width := content.offset_right - content.offset_left
		content.custom_minimum_size.x = maxf(content.custom_minimum_size.x, design_width)
	content.reparent(center, false)
	enlarge_controls(content)


static func dialog(panel: Panel, content: VBoxContainer, extent: Vector2) -> void:
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.offset_left = -extent.x / 2
	panel.offset_top = -extent.y / 2
	panel.offset_right = extent.x / 2
	panel.offset_bottom = extent.y / 2
	content.custom_minimum_size.x = extent.x - 56
	scroll_menu(content)
