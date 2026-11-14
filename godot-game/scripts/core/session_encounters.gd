extends RefCounted

# Landing effects, star encounters and shop purchases.


static func _apply_landed_space(session, player: PlayerState) -> String:
	var space = session.board_map.get_space_by_id(player.space_id)
	if space == null:
		return ""

	if (
		player.space_id == session.star_space_id
		or str(space.get("type", "")) in ["shop", "boo"]
	):
		return ""

	if space.get("type") == "bank":
		var amount: int = session.bank_coins
		session.bank_coins = 0
		player.coins += amount
		if amount <= 0:
			return "%s landed on the bank, but it was empty." % player.player_name
		return "%s collected %d coins from the bank!" % [player.player_name, amount]

	match str(space.get("type", "")):
		"blue":
			player.coins += 3
			return "%s gained 3 coins!" % player.player_name
		"red":
			player.coins = max(0, player.coins - 3)
			return "%s lost 3 coins!" % player.player_name
		"event":
			match session.rng.randi_range(0, 2):
				0:
					player.coins += 5
					return "%s found 5 coins!" % player.player_name
				1:
					player.coins = max(0, player.coins - 5)
					return "%s lost 5 coins!" % player.player_name
				_:
					player.coins += 10
					return "%s found 10 coins!" % player.player_name

	return ""


static func _check_encounter_at(session, player: PlayerState, space_id: int) -> Dictionary:
	var space = session.board_map.get_space_by_id(space_id)
	if space == null:
		return {}

	if space.get("type") == "bank":
		# Passing and landing on the bank are resolved by movement rules.
		return {}

	# Star, shop and boo are handled when passed
	if space_id == session.star_space_id:
		return {
			"kind": "star",
			"space_id": space_id,
			"coins": player.coins,
			"can_buy": player.coins >= GameProtocol.STAR_COST
		}

	if space.get("type") == "shop":
		return {
			"kind": "shop",
			"space_id": space_id,
			"coins": player.coins,
			"items_for_sale": GameProtocol.SHOP_ITEMS
		}

	if space.get("type") == "boo":
		var targets: Array = []
		for other in session.players:
			if other.player_number == player.player_number:
				continue
			targets.append({
				"playerNumber": other.player_number,
				"playerName": other.player_name,
				"coins": other.coins,
				"stars": other.stars
			})
		return {
			"kind": "boo",
			"space_id": space_id,
			"coins": player.coins,
			"star_cost": GameProtocol.BOO_STAR_COST,
			"can_steal_star": player.coins >= GameProtocol.BOO_STAR_COST,
			"targets": targets
		}

	return {}


static func _apply_bank_pass(session, player: PlayerState) -> String:
	var fee: int = mini(GameProtocol.BANK_PASS_FEE, player.coins)
	if fee <= 0:
		return ""
	player.coins -= fee
	session.bank_coins += fee
	return "%s deposited %d coins in the bank!" % [player.player_name, fee]


static func request_buy_star(session, player_number: int) -> void:
	if session.game_over_state or not session.game_started or session.minigame_active:
		return
	if session.current_player + 1 != player_number:
		return
	if session.phase != session.Phase.AWAITING_ENCOUNTER:
		return
	if session.pending_encounter.get("kind") != "star":
		return

	var player = session.get_current_player()
	if player == null:
		return

	if player.coins >= GameProtocol.STAR_COST:
		player.coins -= GameProtocol.STAR_COST
		player.stars += 1
		session.event_message.emit("%s bought a STAR!" % player.player_name)
		move_star(session)
	else:
		session.event_message.emit("Not enough coins to buy the star!")

	session._clear_encounter_and_resume(player)


static func request_leave_star(session, player_number: int) -> void:
	if session.game_over_state or not session.game_started or session.minigame_active:
		return
	if session.current_player + 1 != player_number:
		return
	if session.phase != session.Phase.AWAITING_ENCOUNTER:
		return
	if session.pending_encounter.get("kind") != "star":
		return

	var player = session.get_current_player()
	if player == null:
		return

	session.event_message.emit("%s passed on the star." % player.player_name)
	session._clear_encounter_and_resume(player)


static func request_buy_item(session, player_number: int, item_name: String) -> void:
	if session.game_over_state or not session.game_started or session.minigame_active:
		return
	if session.current_player + 1 != player_number:
		return
	if session.phase != session.Phase.AWAITING_ENCOUNTER:
		return
	if session.pending_encounter.get("kind") != "shop":
		return

	var player = session.get_current_player()
	if player == null:
		return

	if player.items.size() >= GameProtocol.MAX_ITEMS:
		session.event_message.emit("You cannot buy that item!")
		return
	if not GameProtocol.ITEM_DEFINITIONS.has(item_name):
		session.event_message.emit("You cannot buy that item!")
		return

	var cost = int(GameProtocol.ITEM_DEFINITIONS[item_name]["cost"])
	if player.coins < cost:
		session.event_message.emit("You cannot buy that item!")
		return

	player.coins -= cost
	if not player.add_item(item_name):
		player.coins += cost
		session.event_message.emit("You cannot buy that item!")
		return

	session.event_message.emit("%s bought %s!" % [player.player_name, GameProtocol.ITEM_DEFINITIONS[item_name]["label"]])
	session.players_updated.emit()
	session._clear_encounter_and_resume(player)


static func request_leave_shop(session, player_number: int) -> void:
	if session.game_over_state or not session.game_started or session.minigame_active:
		return
	if session.current_player + 1 != player_number:
		return
	if session.phase != session.Phase.AWAITING_ENCOUNTER:
		return
	if session.pending_encounter.get("kind") != "shop":
		return

	var player = session.get_current_player()
	if player == null:
		return

	session._clear_encounter_and_resume(player)


static func request_boo_steal(session, player_number: int, action: String, target_player: int) -> void:
	if session.game_over_state or not session.game_started or session.minigame_active:
		return
	if session.current_player + 1 != player_number:
		return
	if session.phase != session.Phase.AWAITING_ENCOUNTER:
		return
	if session.pending_encounter.get("kind") != "boo":
		return

	var player = session.get_current_player()
	if player == null:
		return

	if target_player < 1 or target_player > session.players.size():
		session.event_message.emit("Choose a valid player to steal from!")
		return
	if target_player - 1 == session.current_player:
		session.event_message.emit("You cannot steal from yourself!")
		return
	var target: PlayerState = session.players[target_player - 1]

	if action == GameProtocol.BOO_STEAL_COINS:
		if target.coins <= 0:
			session.event_message.emit("%s has no coins to steal!" % target.player_name)
			return
		var amount := mini(
			session.rng.randi_range(GameProtocol.BOO_COIN_MIN, GameProtocol.BOO_COIN_MAX),
			target.coins
		)
		target.coins -= amount
		player.coins += amount
		session.event_message.emit(
			"%s stole %d coins from %s!" % [player.player_name, amount, target.player_name]
		)
		session.players_updated.emit()
		session._clear_encounter_and_resume(player)
		return

	if action == GameProtocol.BOO_STEAL_STAR:
		if player.coins < GameProtocol.BOO_STAR_COST:
			session.event_message.emit("Not enough coins to steal a star!")
			return
		if target.stars <= 0:
			session.event_message.emit("%s has no stars to steal!" % target.player_name)
			return
		player.coins -= GameProtocol.BOO_STAR_COST
		target.stars -= 1
		player.stars += 1
		session.event_message.emit(
			"%s paid %d coins and stole a STAR from %s!"
			% [player.player_name, GameProtocol.BOO_STAR_COST, target.player_name]
		)
		session.players_updated.emit()
		session._clear_encounter_and_resume(player)


static func request_leave_boo(session, player_number: int) -> void:
	if session.game_over_state or not session.game_started or session.minigame_active:
		return
	if session.current_player + 1 != player_number:
		return
	if session.phase != session.Phase.AWAITING_ENCOUNTER:
		return
	if session.pending_encounter.get("kind") != "boo":
		return

	var player = session.get_current_player()
	if player == null:
		return

	session._clear_encounter_and_resume(player)


static func move_star(session) -> bool:
	var possible: Array[int] = []
	for id in session.board_map.star_allowed:
		var space_id := int(id)
		# The star always moves somewhere new, never to its current space.
		if space_id == session.star_space_id:
			continue
		var space = session.board_map.get_space_by_id(space_id)
		if space != null and space.get("type") != "bank":
			possible.append(space_id)
	if possible.is_empty():
		return false
	session.star_space_id = int(session.rng.pick_random(possible))
	return true
