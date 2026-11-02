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
	if turn_in_progress or player.item_used_this_turn or player.items.is_empty():
		return ""
	var use_chance: float = [0.30, 0.65, 0.90][clampi(player.bot_difficulty, 0, 2)]
	if rng.randf() > use_chance:
		return ""
	var item := str(rng.pick_random(player.items))
	if item == "gold_pipe" and player.coins < GameSession.STAR_COST:
		return ""
	return item
