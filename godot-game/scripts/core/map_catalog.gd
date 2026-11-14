class_name MapCatalog extends RefCounted

# Shared map definitions used by the lobby, board, and authoritative game session.
# map1 is the current board and remains the default so existing games behave the same.
const DEFAULT_MAP_ID := "map1"

const MAPS := [
	{
		"id": "map0",
		"label": "Map 1",
		"json_path": "res://maps/map0.json",
		"scene_node": "Map0",
	},
	{
		"id": "map1",
		"label": "Map 2",
		"json_path": "res://maps/map1.json",
		"scene_node": "Map1",
	},
]


static func maps() -> Array:
	return MAPS


static func get_definition(map_id: String) -> Dictionary:
	for definition in MAPS:
		if str(definition.id) == map_id:
			return definition
	return {}


static func has_map(map_id: String) -> bool:
	return not get_definition(map_id).is_empty()


static func json_path(map_id: String) -> String:
	return str(get_definition(map_id).get("json_path", "res://maps/map1.json"))


static func scene_node(map_id: String) -> String:
	return str(get_definition(map_id).get("scene_node", "Map1"))


static func id_for_index(index: int) -> String:
	if index < 0 or index >= MAPS.size():
		return DEFAULT_MAP_ID
	return str(MAPS[index].id)


static func index_for_id(map_id: String) -> int:
	for i in range(MAPS.size()):
		if str(MAPS[i].id) == map_id:
			return i
	return index_for_id(DEFAULT_MAP_ID)


static func default_index() -> int:
	return index_for_id(DEFAULT_MAP_ID)
