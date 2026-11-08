class_name BoardMap extends RefCounted

var spaces: Array = []
var star_allowed: Array = []
var star_space_id: int = 0


func load_from_file(path: String = "res://maps/map1.json") -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("BoardMap: could not open %s" % path)
		return false

	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()

	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("BoardMap: invalid JSON in %s" % path)
		return false

	var data: Dictionary = parsed
	spaces = data.get("spaces", [])
	star_allowed = data.get("star_allowed", [])

	if star_allowed.is_empty() and spaces.size() > 0:
		star_space_id = 4
	else:
		star_space_id = int(star_allowed[0]) if star_allowed.size() > 0 else 0

	return true


func get_space_by_id(id: int):
	for space in spaces:
		if int(space.get("id", -1)) == id:
			return space
	return null


func get_space_next(id: int) -> Array:
	var space = get_space_by_id(id)
	if space == null:
		return []
	var next = space.get("next", [])
	var result: Array[int] = []
	for n in next:
		result.append(int(n))
	return result
