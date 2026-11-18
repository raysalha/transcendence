class_name PlayerState extends RefCounted

var user_id: String = ""
var player_number: int = 0
var player_name: String = ""
var character_id: int = 1

var is_bot: bool = false
var connected: bool = true
var bot_difficulty: int = 1

var space_id: int = 0

var coins: int = 10
var stars: int = 0

var items: Array[String] = []
var cursed_dice_next_roll: bool = false
var item_used_this_turn: bool = false
var pending_dice_mode: String = ""

const MAX_ITEMS := 3


func to_dict() -> Dictionary:
	return {
		"userId": user_id,
		"playerNumber": player_number,
		"playerName": player_name,
		"characterId": character_id,
		"isBot": is_bot,
		"botDifficulty": bot_difficulty,
		"spaceId": space_id,
		"coins": coins,
		"stars": stars,
		"items": items.duplicate(),
		"connected": connected,
		"cursedDiceNextRoll": cursed_dice_next_roll,
		"itemUsedThisTurn": item_used_this_turn,
		"pendingDiceMode": pending_dice_mode,
	}


func has_item(item_name: String) -> bool:
	return item_name in items


func add_item(item_name: String) -> bool:
	if items.size() >= MAX_ITEMS:
		return false
	items.append(item_name)
	return true


func remove_item(item_name: String) -> bool:
	var idx := items.find(item_name)
	if idx == -1:
		return false
	items.remove_at(idx)
	return true
