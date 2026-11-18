extends Node2D

const TILE_SIZE := 120.0
const BOARD_OFFSET := Vector2(200, 150)
const STAR_TEXTURE = preload("res://assets/iconpack/star.png")
const STAR_SIZE := 60.0
const SHOP_TEXTURE = preload("res://assets/iconpack/shop.png")
const SHOP_SIZE := 50.0
const EVENT_MARK_SIZE := 56

var map_id: String = MapCatalog.DEFAULT_MAP_ID
var spaces: Array = []
var star_allowed: Array[int] = []
var star_space_id := -1
var bank_coins := 0


func _ready():
	var requested_map := str(get_tree().get_meta("map_id", MapCatalog.DEFAULT_MAP_ID))
	if not set_map(requested_map):
		set_map(MapCatalog.DEFAULT_MAP_ID)


func set_map(value: String) -> bool:
	if value == map_id and not spaces.is_empty():
		return true

	var definition := MapCatalog.get_definition(value)
	if definition.is_empty():
		push_error("Unknown map: " + value)
		return false

	if not load_map(str(definition.json_path)):
		return false

	map_id = str(definition.id)
	for node_name in ["Map0", "Map1"]:
		var map_node := get_node_or_null(node_name)
		if map_node != null:
			map_node.visible = node_name == str(definition.scene_node)
	queue_redraw()
	return true


func load_map(path: String) -> bool:
	var file = FileAccess.open(path, FileAccess.READ)

	if file == null:
		push_error("Could not open map: " + path)
		return false

	var json_text = file.get_as_text()
	file.close()

	var json = JSON.new()
	var error = json.parse(json_text)

	if error != OK:
		push_error("Could not parse map JSON: " + json.get_error_message())
		return false

	var map_data = json.data

	if not map_data is Dictionary:
		push_error("Map JSON root must be an object")
		return false

	if not map_data.has("spaces"):
		push_error("Map JSON is missing 'spaces'")
		return false

	spaces = map_data["spaces"]

	star_allowed.clear()

	if map_data.has("star_allowed"):
		for id in map_data["star_allowed"]:
			star_allowed.append(int(id))
	else:
		push_error("Map JSON is missing 'star_allowed'")

	return true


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

		match str(space["type"]):
			"shop":
				draw_texture_rect(
					SHOP_TEXTURE,
					Rect2(pos - Vector2(SHOP_SIZE, SHOP_SIZE) / 2.0, Vector2(SHOP_SIZE, SHOP_SIZE)),
					false
				)

			"event":
				var event_baseline: Vector2 = pos + Vector2(-35.0, 20.0)
				# Offset shadow keeps the mark readable against the green tile.
				draw_string(
					ThemeDB.fallback_font,
					event_baseline + Vector2(2.0, 2.0),
					"!",
					HORIZONTAL_ALIGNMENT_CENTER,
					70.0,
					EVENT_MARK_SIZE,
					Color(0.0, 0.0, 0.0, 0.35)
				)
				draw_string(
					ThemeDB.fallback_font,
					event_baseline,
					"!",
					HORIZONTAL_ALIGNMENT_CENTER,
					70.0,
					EVENT_MARK_SIZE,
					Color.WHITE
				)

		if str(space["type"]) == "bank":
			draw_string(
				ThemeDB.fallback_font,
				pos + Vector2(-35.0, -2.0),
				"BANK",
				HORIZONTAL_ALIGNMENT_CENTER,
				70.0,
				11,
				Color(0.15, 0.1, 0.0)
			)
			draw_string(
				ThemeDB.fallback_font,
				pos + Vector2(-35.0, 16.0),
				str(bank_coins),
				HORIZONTAL_ALIGNMENT_CENTER,
				70.0,
				14,
				Color(0.15, 0.1, 0.0)
			)

	if star_space_id != -1:
		var star_space = get_space_by_id(star_space_id)

		if star_space != null:
			var star_pos = get_space_position(star_space)
			draw_texture_rect(
				STAR_TEXTURE,
				Rect2(star_pos - Vector2(STAR_SIZE, STAR_SIZE) / 2.0, Vector2(STAR_SIZE, STAR_SIZE)),
				false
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

		"boo":
			return Color(0.65, 0.35, 0.95)

		"bank":
			return Color(1.0, 0.92, 0.1)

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


func get_map_bounds() -> Rect2:
	if spaces.is_empty():
		return Rect2()

	var min_position: Vector2 = get_space_position(spaces[0])
	var max_position: Vector2 = min_position
	for space in spaces:
		var position_on_board: Vector2 = get_space_position(space)
		min_position = min_position.min(position_on_board)
		max_position = max_position.max(position_on_board)

	return Rect2(min_position, max_position - min_position)


# Breadth-first search over the board's next-space links.
func get_distance(from_space_id: int, to_space_id: int) -> int:
	if from_space_id == to_space_id:
		return 0

	var distances := {from_space_id: 0}
	var queue: Array = [from_space_id]

	while not queue.is_empty():
		var space_id := int(queue.pop_front())
		var space = get_space_by_id(space_id)
		if not (space is Dictionary):
			continue

		var next_ids = space.get("next", [])
		if not (next_ids is Array):
			continue

		for next_id in next_ids:
			var next_space_id := int(next_id)
			if next_space_id == to_space_id:
				return int(distances[space_id]) + 1
			if distances.has(next_space_id):
				continue
			distances[next_space_id] = int(distances[space_id]) + 1
			queue.append(next_space_id)

	return -1
