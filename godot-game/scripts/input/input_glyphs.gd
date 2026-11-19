class_name InputGlyphs extends RefCounted

const KEYBOARD = preload("res://assets/glyphs/kb_dark_all.png")

const PADS := {
	"xbox": preload("res://assets/glyphs/controller_xbox.png"),
	"ps": preload("res://assets/glyphs/controller_ps.png"),
	"switch": preload("res://assets/glyphs/controller_switch.png"),
}


static func glyph(slot: int, action: String) -> AtlasTexture:
	var atlas := AtlasTexture.new()
	var cell := Vector2i.ZERO

	if GameInput.using_pad[slot - 1] and GameInput.device_for(slot) >= 0:
		var family_name := GameInput.family(slot)
		atlas.atlas = PADS[family_name]

		var row: int = {
			"primary": 4,
			"online_mash": 4,
			"accept": 4,
			"roll": 4,
			"item": 2,
			"map": 0,
			"back": 6,
			"move": 8,
			"left": 8,
			"right": 8,
			"up": 8,
			"down": 8,
		}.get(action, 8)

		if action == "pause":
			row = {"xbox": 11, "ps": 19, "switch": 19}[family_name]

		# Use the filled, dark variants, never the light rows.
		cell = Vector2i(0, row)

	else:
		atlas.atlas = KEYBOARD

		var key := GameInput.key_for(slot, action)
		if key >= KEY_A and key <= KEY_Z:
			cell = Vector2i(0, key - KEY_A)
		else:
			cell = {
				KEY_UP: Vector2i(12, 12),
				KEY_LEFT: Vector2i(12, 13),
				KEY_DOWN: Vector2i(12, 14),
				KEY_RIGHT: Vector2i(12, 15),
				KEY_ENTER: Vector2i(8, 24),
				KEY_SPACE: Vector2i(8, 8),
				KEY_ESCAPE: Vector2i(8, 0),
			}.get(key, Vector2i(8, 0))

	atlas.region = Rect2(cell * 16, Vector2i(16, 16))
	return atlas
