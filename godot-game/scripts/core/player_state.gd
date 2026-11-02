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


func copy_from_node(player) -> void:
	player_name = player.player_name
	character_id = player.character_id
	is_bot = player.is_bot
	bot_difficulty = player.bot_difficulty
	space_id = player.space_id
	coins = player.coins
	stars = player.stars
	items.clear()
	for item in player.items:
		items.append(str(item))
	cursed_dice_next_roll = player.cursed_dice_next_roll
	item_used_this_turn = player.item_used_this_roll if player.has_method("get") and "item_used_this_roll" in player else false
	pending_dice_mode = player.pending_dice_mode if "pending_dice_mode" in player else ""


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
