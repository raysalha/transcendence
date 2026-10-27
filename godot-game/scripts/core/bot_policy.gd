class_name BotPolicy extends RefCounted

# Bot decisions live here, not in the UI and not in the transport.
#
# The session asks for a decision; the policy answers. That keeps bot behaviour
# identical whether the game runs in the browser (offline) or on the dedicated
# server (online).


static func should_buy_star(player: PlayerState) -> bool:
	return player.coins >= GameSession.STAR_COST


static func choose_shop_item(player: PlayerState, rng: GameRNG) -> String:
	# Bots sometimes browse without buying, like a human would.
	if rng.randf() < 0.5:
		return ""
	if player.items.size() >= PlayerState.MAX_ITEMS:
		return ""

	var affordable: Array[String] = []
	for item_name in GameSession.SHOP_ITEMS:
		if player.coins >= int(GameSession.ITEM_DEFINITIONS[item_name]["cost"]):
			affordable.append(item_name)

	if affordable.is_empty():
		return ""
	return str(rng.pick_random(affordable))


static func choose_path(options: Array, rng: GameRNG) -> int:
	if options.is_empty():
		return -1
	return int(rng.pick_random(options))


static func choose_item_to_use(player: PlayerState, turn_in_progress: bool, rng: GameRNG) -> String:
	# Items are used before the roll, one per turn.
	if turn_in_progress or player.items.is_empty():
		return ""

	# Cheap, predictable priority for now: roll manipulation first.
	for wanted in ["double_dice", "mushroom", "custom_dice"]:
		if player.has_item(wanted):
			return wanted

	# Gold pipe is only useful when the bot can still afford the star afterwards.
	if player.has_item("gold_pipe") and player.coins >= GameSession.STAR_COST:
		return "gold_pipe"

	if player.has_item("curse_dice"):
		return "curse_dice"
	if player.has_item("swap_block"):
		return "swap_block"

	return ""
