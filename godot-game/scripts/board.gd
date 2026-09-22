extends Node2D

const TILE_SIZE := 120.0
const BOARD_OFFSET := Vector2(200, 150)

var spaces: Array = []


func _ready():
	load_map("res://maps/map1.json")
	queue_redraw()


func load_map(path: String):
	var file = FileAccess.open(path, FileAccess.READ)

	if file == null:
		push_error("Could not open map: " + path)
		return

	var json_text = file.get_as_text()
	file.close()

	var json = JSON.new()
	var error = json.parse(json_text)

	if error != OK:
		push_error("Could not parse map JSON: " + json.get_error_message())
		return

	var map_data = json.data

	if not map_data is Dictionary:
		push_error("Map JSON root must be an object")
		return

	if not map_data.has("spaces"):
		push_error("Map JSON is missing 'spaces'")
		return

	spaces = map_data["spaces"]


func _draw():
	# Draw connections first
	for space in spaces:
		var start := get_space_position(space)

		for next_id in space["next"]:
			var next_space = get_space_by_id(next_id)

			if next_space != null:
				var end := get_space_position(next_space)

				draw_line(start, end, Color.WHITE, 20.0)

	# Draw spaces
	for space in spaces:
		var pos := get_space_position(space)

		var color := Color(0.2, 0.6, 1.0)

		if space["type"] == "red":
			color = Color(1.0, 0.25, 0.25)

		draw_circle(pos, 35.0, Color.WHITE, false, 10.0)
		draw_circle(pos, 35.0, color)


func get_space_position(space: Dictionary) -> Vector2:
	return BOARD_OFFSET + Vector2(
		space["x"] * TILE_SIZE,
		space["y"] * TILE_SIZE
	)


func get_space_by_id(id: int):
	for space in spaces:
		if space["id"] == id:
			return space

	return null
