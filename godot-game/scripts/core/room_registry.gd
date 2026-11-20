class_name RoomRegistry extends RefCounted

var rooms: Dictionary = {}
var _next_bot_id := 1


func create_room(host_user_id: String) -> Dictionary:
	if not find_room_for_user(host_user_id).is_empty():
		return {"error": "Leave your current room first"}

	var room_id := _generate_room_id()
	var room := {
		"id": room_id, "hostUserId": host_user_id, "players": [], "bots": [],
		"maxTurns": 20, "mapId": MapCatalog.DEFAULT_MAP_ID, "gameStarted": false,
		"turnOrderActive": false,
	}
	rooms[room_id] = room
	return room


func get_room(room_id: String) -> Dictionary:
	return rooms.get(room_id, {})


func join_room(room_id: String, user_id: String, player_name: String, character_id: int, is_guest: bool = false) -> Dictionary:
	if not rooms.has(room_id):
		return {"error": "Room not found"}

	if not find_room_for_user(user_id).is_empty():
		return {"error": "Leave your current room first"}

	var room: Dictionary = rooms[room_id]
	if room.gameStarted:
		return {"error": "Game already started"}

	var player_num: int = room.players.size() + room.bots.size() + 1
	if player_num > GameProtocol.PLAYER_COUNT:
		return {"error": "Room is full"}

	player_name = player_name.strip_edges().left(32)
	if player_name.is_empty():
		player_name = "Player %d" % player_num
	var choice := CharacterVariants.clamp_choice(character_id) if character_id > 0 else CharacterVariants.clamp_choice(player_num)

	room.players.append({
		"userId": user_id, "playerName": player_name,
		"characterChoice": choice, "characterId": choice, "playerNumber": player_num,
		"isBot": false, "isGuest": is_guest, "connected": true,
	})
	_refresh_character_ids(room)
	return room


func set_connected(room_id: String, user_id: String, connected: bool) -> void:
	var room := get_room(room_id)
	for player in room.get("players", []):
		if player.userId == user_id:
			player.connected = connected
			return


func add_bot(room_id: String, difficulty: int = 1, character_id: int = 0) -> Dictionary:
	if not rooms.has(room_id):
		return {"error": "Room not found"}

	var room: Dictionary = rooms[room_id]
	if room.gameStarted:
		return {"error": "Game already started"}

	var player_num: int = room.players.size() + room.bots.size() + 1
	if player_num > GameProtocol.PLAYER_COUNT:
		return {"error": "Room is full"}

	var choice := CharacterVariants.clamp_choice(character_id) if character_id > 0 else CharacterVariants.clamp_choice(player_num)
	room.bots.append({
		"userId": "BOT_%d" % _next_bot_id, "playerName": "Bot %d" % player_num,
		"characterChoice": choice, "characterId": choice, "playerNumber": player_num,
		"isBot": true, "botDifficulty": clampi(difficulty, 0, 2),
	})
	_next_bot_id += 1
	_refresh_character_ids(room)
	return room


func remove_bot(room_id: String, bot_user_id: String = "") -> Dictionary:
	if not rooms.has(room_id):
		return {"error": "Room not found"}

	var room: Dictionary = rooms[room_id]
	if room.gameStarted:
		return {"error": "Game already started"}

	if room.bots.is_empty():
		return {"error": "No bots to remove"}

	var index: int = room.bots.size() - 1
	if not bot_user_id.is_empty():
		index = -1
		for i in range(room.bots.size()):
			if room.bots[i].userId == bot_user_id:
				index = i
				break

	if index < 0:
		return {"error": "Bot not found"}

	room.bots.remove_at(index)
	_reassign_numbers(room)
	return room


func update_bot(room_id: String, bot_user_id: String, difficulty: int = -1, character_id: int = -1) -> Dictionary:
	if not rooms.has(room_id):
		return {"error": "Room not found"}

	var room: Dictionary = rooms[room_id]
	if room.gameStarted:
		return {"error": "Game already started"}
	if bot_user_id.is_empty():
		return {"error": "Bot not found"}

	for bot in room.bots:
		if bot.userId == bot_user_id:
			if difficulty >= 0:
				bot.botDifficulty = clampi(difficulty, 0, 2)
			if character_id > 0:
				bot.characterChoice = CharacterVariants.clamp_choice(character_id)
			_refresh_character_ids(room)
			return room
	return {"error": "Bot not found"}


func set_player_character(room_id: String, user_id: String, character_id: int) -> Dictionary:
	if not rooms.has(room_id):
		return {"error": "Room not found"}

	var room: Dictionary = rooms[room_id]
	if room.gameStarted:
		return {"error": "Game already started"}
	for player in room.players:
		if player.userId == user_id:
			player.characterChoice = CharacterVariants.clamp_choice(character_id)
			_refresh_character_ids(room)
			return room
	return {"error": "Player not found"}


func start_game(room_id: String) -> Dictionary:
	if not rooms.has(room_id):
		return {"error": "Room not found"}

	var room: Dictionary = rooms[room_id]
	if room.gameStarted:
		return {"error": "Game already started"}

	if room.players.size() + room.bots.size() != GameProtocol.PLAYER_COUNT:
		return {"error": "Need 4 total players (humans + bots) to start"}

	for player in room.players:
		if not player.get("connected", true):
			return {"error": "Wait for disconnected players to reconnect or leave"}

	room.gameStarted = true
	return room


func apply_turn_order(room_id: String, ordered_user_ids: Array) -> bool:
	var room := get_room(room_id)
	if room.is_empty() or not room.gameStarted:
		return false

	var all_players: Array = room.players + room.bots
	all_players.sort_custom(func(a, b): return a.playerNumber < b.playerNumber)
	var by_user := {}
	for player in all_players:
		by_user[str(player.userId)] = player

	var ordered: Array = []
	var used := {}
	for user_id in ordered_user_ids:
		var key := str(user_id)
		if used.has(key) or not by_user.has(key):
			continue
		ordered.append(by_user[key])
		used[key] = true

	# Keep any player omitted from the order in a stable trailing seat.
	for player in all_players:
		var key := str(player.userId)
		if used.has(key):
			continue
		ordered.append(player)
		used[key] = true

	for i in range(ordered.size()):
		ordered[i].playerNumber = i + 1

	return true


func leave_room(room_id: String, user_id: String) -> Dictionary:
	if not rooms.has(room_id):
		return {"error": "Room not found"}

	var room: Dictionary = rooms[room_id]
	var leaving: Dictionary = {}
	for player in room.players:
		if player.userId == user_id:
			leaving = player
			break

	if leaving.is_empty():
		return {"error": "You are not in this room"}

	room.players.erase(leaving)
	if room.players.is_empty():
		rooms.erase(room_id)
		return {"deleted": true}

	if room.hostUserId == user_id:
		var next_host := ""
		for player in room.players:
			if not bool(player.get("isGuest", false)):
				next_host = str(player.userId)
				break
		if next_host.is_empty() and not room.gameStarted:
			# Guests cannot host, so a lobby with only guests cannot continue.
			rooms.erase(room_id)
			return {"deleted": true}
		room.hostUserId = next_host
	if room.gameStarted:
		# Active sessions keep their original seats. Reindexing would let the next
		# human submit requests on behalf of the departed player's character.
		leaving.isBot = true
		leaving.connected = false
		leaving.botDifficulty = 1
		room.bots.append(leaving)
	else:
		_reassign_numbers(room)
	return room


func _reassign_numbers(room: Dictionary) -> void:
	var all_players: Array = room.players + room.bots
	all_players.sort_custom(func(a, b): return a.playerNumber < b.playerNumber)
	for i in range(all_players.size()):
		all_players[i].playerNumber = i + 1
	_refresh_character_ids(room)


func _refresh_character_ids(room: Dictionary) -> void:
	var all_players: Array = room.players + room.bots
	all_players.sort_custom(func(a, b): return a.playerNumber < b.playerNumber)

	var choices: Array[int] = []
	for player in all_players:
		var choice := int(player.get("characterChoice", 0))
		if choice <= 0:
			choice = CharacterVariants.archetype_for_asset(int(player.get("characterId", 1)))
		player.characterChoice = CharacterVariants.clamp_choice(choice)
		choices.append(player.characterChoice)

	var resolved := CharacterVariants.resolve_many(choices)
	for i in range(all_players.size()):
		all_players[i].characterId = resolved[i]


func find_room_for_user(user_id: String) -> Dictionary:
	# Bots may retain a departed user's seat, but do not retain membership.
	for room in rooms.values():
		for player in room.players:
			if player.userId == user_id:
				return room
	return {}


func get_room_state(room_id: String) -> Dictionary:
	if not rooms.has(room_id):
		return {"error": "Room not found"}

	var room: Dictionary = rooms[room_id]
	var all_players: Array = room.players + room.bots
	all_players.sort_custom(func(a, b): return a.playerNumber < b.playerNumber)

	return {
		"type": "room_state", "roomId": room_id, "players": all_players,
		"hostUserId": room.hostUserId, "gameStarted": room.gameStarted,
		"turnOrderActive": bool(room.get("turnOrderActive", false)),
		"maxTurns": room.maxTurns, "mapId": room.get("mapId", MapCatalog.DEFAULT_MAP_ID),
	}


func _generate_room_id() -> String:
	const CHARS := "ABCDEF0123456789"
	while true:
		var result := ""
		for i in range(6):
			result += CHARS[randi_range(0, CHARS.length() - 1)]
		if not rooms.has(result):
			return result
	return ""
