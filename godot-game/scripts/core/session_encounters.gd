extends RefCounted

# Landing effects, star encounters and shop purchases.


static func _apply_landed_space(session, player: PlayerState) -> String:
	var space = session.board_map.get_space_by_id(player.space_id)
	if space == null:
		return ""

	if player.space_id == session.star_space_id or str(space.get("type", "")) == "shop":
		return ""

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

	# Star and shop are handled when passed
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

	return {}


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
		_move_star(session)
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
	session.pending_encounter["coins"] = player.coins
	session.players_updated.emit()
	session.state_changed.emit()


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


static func _move_star(session) -> void:
	var possible: Array[int] = []
	for id in session.board_map.star_allowed:
		var space = session.board_map.get_space_by_id(int(id))
		if space != null:
			possible.append(int(id))
	if possible.is_empty():
		return
	session.star_space_id = session.rng.pick_random(possible)
