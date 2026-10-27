class_name RoomRegistry extends RefCounted

signal room_updated(room_id: String)

var rooms: Dictionary = {}


func create_room(host_user_id: String) -> Dictionary:
	var room_id := _generate_room_id()
	var room := {
		"id": room_id,
		"hostUserId": host_user_id,
		"players": [],
		"bots": [],
		"maxTurns": 20,
		"gameStarted": false,
		"session": null
	}
	rooms[room_id] = room
	return room


func get_room(room_id: String) -> Dictionary:
	return rooms.get(room_id, {})


func join_room(room_id: String, user_id: String, player_name: String, character_id: int) -> Dictionary:
	if not rooms.has(room_id):
		return {"error": "Room not found"}
	var room = rooms[room_id]
	if room.gameStarted:
		return {"error": "Game already started"}

	# Check if already in room
	for p in room.players:
		if str(p.get("userId", "")) == user_id:
			return {"error": "You are already in this room"}
	
	var player_num: int = room.players.size() + room.bots.size() + 1
	if player_num > 4:
		return {"error": "Room is full"}

	if player_name.is_empty():
		player_name = "Player %d" % player_num
	if character_id <= 0:
		character_id = clampi(player_num, 1, 4)
	
	room.players.append({
		"userId": user_id,
		"playerName": player_name,
		"characterId": character_id,
		"playerNumber": player_num,
		"isBot": false
	})
	room_updated.emit(room_id)
	return room


func add_bot(room_id: String, difficulty: int = 1) -> Dictionary:
	if not rooms.has(room_id):
		return {"error": "Room not found"}
	var room = rooms[room_id]
	if room.gameStarted:
		return {"error": "Game already started"}

	var player_num: int = room.players.size() + room.bots.size() + 1
	if player_num > 4:
		return {"error": "Room is full"}

	var bot_num: int = room.bots.size() + 1
	room.bots.append({
		"userId": "BOT_%d_%d" % [bot_num, Time.get_ticks_msec()],
		"playerName": "Bot %d" % player_num,
		"characterId": clampi(player_num, 1, 4),
		"playerNumber": player_num,
		"isBot": true,
		"botDifficulty": clampi(difficulty, 0, 2)
	})
	room_updated.emit(room_id)
	return room


func remove_bot(room_id: String, bot_user_id: String = "") -> Dictionary:
	if not rooms.has(room_id):
		return {"error": "Room not found"}
	var room = rooms[room_id]
	if room.gameStarted:
		return {"error": "Game already started"}
	if room.bots.is_empty():
		return {"error": "No bots to remove"}

	var removed := false
	if bot_user_id.is_empty():
		room.bots.pop_back()
		removed = true
	else:
		for i in range(room.bots.size()):
			if str(room.bots[i].get("userId", "")) == bot_user_id:
				room.bots.remove_at(i)
				removed = true
				break
	if not removed:
		return {"error": "Bot not found"}

	_reassign_numbers(room)
	room_updated.emit(room_id)
	return room


func start_game(room_id: String) -> Dictionary:
	if not rooms.has(room_id):
		return {"error": "Room not found"}
	var room = rooms[room_id]
	var total = room.players.size() + room.bots.size()
	if total < 4:
		return {"error": "Need 4 players to start"}
	if room.gameStarted:
		return {"error": "Game already started"}

	room.gameStarted = true
	room_updated.emit(room_id)
	return room


func leave_room(room_id: String, user_id: String) -> Dictionary:
	if not rooms.has(room_id):
		return {"error": "Room not found"}
	var room = rooms[room_id]
	
	room.players = room.players.filter(func(p): return p.get("userId", "") != user_id)
	
	# Bots cannot own a room; if the last human leaves, the room is dead.
	if room.players.size() == 0:
		rooms.erase(room_id)
		return {"deleted": true}
	
	if room.hostUserId == user_id and not room.players.is_empty():
		room.hostUserId = room.players[0].get("userId", "")
	
	_reassign_numbers(room)
	room_updated.emit(room_id)
	return room


func _reassign_numbers(room: Dictionary) -> void:
	var all_players: Array = []
	all_players.append_array(room.get("players", []))
	all_players.append_array(room.get("bots", []))
	all_players.sort_custom(func(a, b): return int(a.get("playerNumber", 0)) < int(b.get("playerNumber", 0)))
	var next_number := 1
	for p in all_players:
		p["playerNumber"] = next_number
		next_number += 1


func remove_player_from_all_rooms(user_id: String) -> void:
	for room_id in rooms.keys():
		var room = rooms[room_id]
		var had_player = false
		for p in room.get("players", []):
			if p.get("userId", "") == user_id:
				had_player = true
				break
		if had_player:
			leave_room(room_id, user_id)
			break


func find_room_for_user(user_id: String) -> Dictionary:
	for room_id in rooms.keys():
		var room = rooms[room_id]
		for p in room.get("players", []):
			if p.get("userId", "") == user_id:
				room["id"] = room_id
				return room
		for p in room.get("bots", []):
			if p.get("userId", "") == user_id:
				room["id"] = room_id
				return room
	return {}


func get_room_state(room_id: String) -> Dictionary:
	if not rooms.has(room_id):
		return {"error": "Room not found"}
	var room = rooms[room_id]

	var all_players: Array = []
	all_players.append_array(room.players)
	all_players.append_array(room.bots)
	# Sort by player number
	all_players.sort_custom(func(a, b): return a.playerNumber < b.playerNumber)

	return {
		"type": "room_state",
		"roomId": room_id,
		"players": all_players,
		"hostUserId": room.hostUserId,
		"gameStarted": room.gameStarted,
		"maxTurns": room.maxTurns
	}


func _generate_room_id() -> String:
	var chars = "ABCDEF0123456789"
	var result = ""
	for i in range(6):
		result += chars[randi_range(0, chars.length() - 1)]
	# Ensure uniqueness
	while rooms.has(result):
		result = ""
		for i in range(6):
			result += chars[randi_range(0, chars.length() - 1)]
	return result
