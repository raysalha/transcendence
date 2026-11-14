class_name BotPolicy extends RefCounted

# Bot decisions live here, not in the UI and not in the transport.
#
# The session asks for a decision; the policy answers. That keeps bot behaviour
# identical whether the game runs in the browser (offline) or on the dedicated
# server (online).
#
# Difficulty: 0 = Easy (random), 1 = Normal (mix), 2 = Hard (strategic).


static func should_buy_star(player: PlayerState) -> bool:
	return player.coins >= GameSession.STAR_COST


static func choose_boo_decision(player: PlayerState, players: Array, rng: GameRNG) -> Dictionary:
	var difficulty := clampi(player.bot_difficulty, 0, 2)
	var star_targets: Array = []
	var coin_targets: Array = []
	for target in players:
		if target.player_number == player.player_number:
			continue
		if target.stars > 0:
			star_targets.append(target)
		if target.coins > 0:
			coin_targets.append(target)

	if not star_targets.is_empty() and player.coins >= GameSession.BOO_STAR_COST:
		var star_chance: float = [0.25, 0.55, 0.85][difficulty]
		if rng.randf() < star_chance:
			var star_target: PlayerState = _pick_boo_target(star_targets, "stars", difficulty, rng)
			return {
				"action": GameProtocol.BOO_STEAL_STAR,
				"target": star_target.player_number
			}

	if coin_targets.is_empty():
		return {}
	var coin_target: PlayerState = _pick_boo_target(coin_targets, "coins", difficulty, rng)
	return {
		"action": GameProtocol.BOO_STEAL_COINS,
		"target": coin_target.player_number
	}


static func _pick_boo_target(candidates: Array, stat: String, difficulty: int, rng: GameRNG) -> PlayerState:
	if difficulty <= 0 or (difficulty == 1 and rng.randf() < 0.5):
		return candidates[rng.randi_range(0, candidates.size() - 1)]

	var best: PlayerState = candidates[0]
	for target in candidates:
		if int(target.get(stat)) > int(best.get(stat)):
			best = target
	return best


static func choose_shop_item(player: PlayerState, rng: GameRNG) -> String:
	var difficulty := clampi(player.bot_difficulty, 0, 2)
	# Easy is random/casual, hard buys more often.
	var buy_chance: float = [0.45, 0.70, 0.90][difficulty]
	if rng.randf() > buy_chance:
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


static func choose_path(options: Array, rng: GameRNG, player: PlayerState = null, session = null) -> int:
	if options.is_empty():
		return -1

	var difficulty := clampi(player.bot_difficulty if player else 1, 0, 2)
	if difficulty == 0 or session == null or player == null:
		return int(rng.pick_random(options))
	if difficulty == 1 and rng.randf() < 0.5:
		return int(rng.pick_random(options))

	# peak programming
	var best_score := -999999
	var remaining_steps := maxi(0, int(session._last_roll_value) - int(session._steps_moved_count) - 1)
	var best_options: Array[int] = []
	for option in options:
		var space_id := int(option)
		var score := _score_path(session.board_map, session.star_space_id, space_id, remaining_steps)
		if score > best_score:
			best_score = score
			best_options = [space_id]
		elif score == best_score:
			best_options.append(space_id)
	return int(rng.pick_random(best_options)) if not best_options.is_empty() else int(rng.pick_random(options))


static func _score_path(board_map: BoardMap, star_space_id: int, space_id: int, remaining_steps: int) -> int:
	var space = board_map.get_space_by_id(space_id)
	if space == null:
		return 0

	if remaining_steps <= 0:
		return _landing_score(space, star_space_id, space_id)

	var next_spaces: Array = board_map.get_space_next(space_id)
	if next_spaces.is_empty():
		return _landing_score(space, star_space_id, space_id)
	if next_spaces.size() == 1:
		return _score_path(board_map, star_space_id, int(next_spaces[0]), remaining_steps - 1)

	var best := -999999
	for next_id in next_spaces:
		best = maxi(best, _score_path(board_map, star_space_id, int(next_id), remaining_steps - 1))
	return best


static func _landing_score(space: Dictionary, star_space_id: int, space_id: int) -> int:
	if space_id == star_space_id:
		return 100

	match str(space.get("type", "")):
		"shop": return 20
		"boo": return 15
		"blue": return 10
		"event": return 0
		"red": return -100
		_: return 0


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
