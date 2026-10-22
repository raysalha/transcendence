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
		if p.userId == user_id:
			return {"error": "Already in room"}
	
	var player_num = room.players.size() + room.bots.size() + 1
	if player_num > 4:
		return {"error": "Room is full"}
	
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

	var player_num = room.players.size() + room.bots.size() + 1
	if player_num > 4:
		return {"error": "Room is full"}

	var bot_num = room.bots.size() + 1
	room.bots.append({
		"playerName": "Bot %d" % bot_num,
		"characterId": randi_range(1, 4),
		"playerNumber": player_num,
		"isBot": true,
		"botDifficulty": difficulty
	})
	room_updated.emit(room_id)
	return room


func remove_bot(room_id: String) -> Dictionary:
	if not rooms.has(room_id):
		return {"error": "Room not found"}
	var room = rooms[room_id]
	if room.gameStarted:
		return {"error": "Game already started"}
	if room.bots.is_empty():
		return {"error": "No bots to remove"}
	room.bots.pop_back()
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

	room.players = room.players.filter(func(p): return p.userId != user_id)

	if room.players.size() == 0 and room.bots.size() == 0:
		rooms.erase(room_id)
		return {"deleted": true}

	if room.hostUserId == user_id and not room.players.is_empty():
		room.hostUserId = room.players[0].userId

	room_updated.emit(room_id)
	return room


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
