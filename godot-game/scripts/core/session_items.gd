extends RefCounted

# Pre-roll item effects. Rules mutate only the authoritative session.
const EncounterRules = preload("res://scripts/core/session_encounters.gd")


static func request_use_item(session, player_number: int, item_name: String) -> void:
	if session.game_over_state or not session.game_started or session.minigame_active:
		return
	if session.current_player + 1 != player_number:
		return
	if session.phase != session.Phase.AWAITING_ROLL:
		return

	var player = session.get_current_player()
	if player == null:
		return

	if player.item_used_this_turn:
		return
	if not player.has_item(item_name):
		return

	if item_name == "mushroom":
		player.remove_item("mushroom")
		player.pending_dice_mode = "mushroom"
		player.item_used_this_turn = true
		session.event_message.emit("%s used Mushroom!" % player.player_name)
		session.players_updated.emit()
		return

	if item_name == "move_star":
		if not EncounterRules.move_star(session):
			return
		player.remove_item("move_star")
		player.item_used_this_turn = true
		session.event_message.emit("%s moved the STAR!" % player.player_name)
		session.players_updated.emit()
		return

	if item_name == "custom_dice":
		player.remove_item("custom_dice")
		player.pending_dice_mode = "custom"
		player.item_used_this_turn = true
		session.event_message.emit("%s used Custom Dice!" % player.player_name)
		session.players_updated.emit()
		return

	if item_name == "double_dice":
		player.remove_item("double_dice")
		player.pending_dice_mode = "double"
		player.item_used_this_turn = true
		session.event_message.emit("%s used Double Dice!" % player.player_name)
		session.players_updated.emit()
		return

	if item_name == "curse_dice":
		player.remove_item("curse_dice")
		var targets: Array[int] = []
		for i in range(session.players.size()):
			if i != session.current_player:
				targets.append(i)
		if not targets.is_empty():
			var target: PlayerState = session.players[int(session.rng.pick_random(targets))]
			target.cursed_dice_next_roll = true
			player.item_used_this_turn = true
			session.event_message.emit("%s cursed %s!" % [player.player_name, target.player_name])
		else:
			player.add_item("curse_dice")
		session.players_updated.emit()
		return

	if item_name == "gold_pipe":
		player.remove_item("gold_pipe")
		player.space_id = session.star_space_id
		player.item_used_this_turn = true
		# Check for encounter at star
		if player.space_id == session.star_space_id:
			var encounter = {
				"kind": "star",
				"space_id": session.star_space_id,
				"coins": player.coins,
				"can_buy": player.coins >= GameProtocol.STAR_COST
			}
			session.pending_encounter = encounter
			session._encounter_resumes_movement = false
			session.phase = session.Phase.AWAITING_ENCOUNTER
		session.event_message.emit("%s used Gold Pipe!" % player.player_name)
		session.players_updated.emit()
		if session.phase == session.Phase.AWAITING_ENCOUNTER:
			session.encounter_required.emit(player.player_number, session.pending_encounter)
		return

	if item_name == "swap_block":
		player.remove_item("swap_block")
		player.item_used_this_turn = true
		var candidates = []
		for i in range(session.players.size()):
			if i != session.current_player:
				candidates.append(i)
		if not candidates.is_empty():
			var target_idx = session.rng.pick_random(candidates)
			var target = session.players[target_idx]
			var swap_pos = target.space_id
			target.space_id = player.space_id
			player.space_id = swap_pos
			session.event_message.emit("%s used Swap Block!" % player.player_name)
		session.players_updated.emit()
		return
