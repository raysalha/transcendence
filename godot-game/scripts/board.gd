extends Node2D

const TILE_SIZE := 120.0
const BOARD_OFFSET := Vector2(200, 150)

var spaces: Array = []
var star_allowed: Array[int] = []
var star_space_id := -1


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

	star_allowed.clear()

	if map_data.has("star_allowed"):
		for id in map_data["star_allowed"]:
			star_allowed.append(int(id))
	else:
		push_error("Map JSON is missing 'star_allowed'")

	star_allowed.clear()

	if map_data.has("star_allowed"):
		for id in map_data["star_allowed"]:
			star_allowed.append(int(id))
	else:
		push_error("Map JSON is missing 'star_allowed'")


func _draw():
	for space in spaces:
		var start = get_space_position(space)

		for next_id in space["next"]:
			var next_space = get_space_by_id(next_id)

			if next_space != null:
				var end = get_space_position(next_space)

				draw_line(start, end, Color.WHITE, 20.0)

	for space in spaces:
		var pos = get_space_position(space)

		var color = get_space_color(space["type"])

		draw_circle(pos, 35.0, Color.WHITE, false, 10.0)
		draw_circle(pos, 35.0, color)

	if star_space_id != -1:
		var star_space = get_space_by_id(star_space_id)

		if star_space != null:
			draw_star(
				get_space_position(star_space)
			)


func draw_star(pos: Vector2):
	var points = PackedVector2Array()

	for i in range(10):
		var angle = -PI / 2.0 + i * PI / 5.0
		var radius = 28.0 if i % 2 == 0 else 12.0

		points.append(
			pos + Vector2(cos(angle), sin(angle)) * radius
		)

	draw_colored_polygon(
		points,
		Color(1.0, 0.85, 0.1)
	)


func get_space_color(type: String) -> Color:
	match type:
		"blue":
			return Color(0.2, 0.6, 1.0)

		"red":
			return Color(1.0, 0.25, 0.25)

		"event":
			return Color(0.4, 0.9, 0.4)

		"shop":
			return Color(0.9, 0.7, 0.2)

		_:
			return Color.GRAY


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
