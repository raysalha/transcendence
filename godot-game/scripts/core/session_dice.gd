extends RefCounted

# Dice modes and curse consumption. The session owns state and emits events.


static func request_roll(session, player_number: int, custom_value: int = -1, _mode: String = "") -> void:
	if session.game_over_state or not session.game_started or session.minigame_active:
		return
	if session.current_player + 1 != player_number:
		return
	if session.phase != session.Phase.AWAITING_ROLL:
		return

	var player = session.get_current_player()
	if player == null:
		return

	if player.pending_dice_mode == "custom" and (custom_value < 1 or custom_value > GameProtocol.DICE_MAX):
		return

	var roll_parts: Array[int] = []
	# Check if player used item this turn that affects dice
	if player.pending_dice_mode == "custom" and custom_value >= 1:
		session.dice_roll = clampi(custom_value, 1, _roll_maximum(session, player))
		session.last_roll_kind = "CURSED" if session._last_roll_was_cursed else "CUSTOM"
		roll_parts = [session.dice_roll]
		player.pending_dice_mode = ""
	elif player.pending_dice_mode == "double":
		var maximum = _roll_maximum(session, player)
		var first_die = session.rng.randi_range(1, maximum)
		var second_die = session.rng.randi_range(1, maximum)
		session.dice_roll = first_die + second_die
		session.last_roll_kind = "CURSED DOUBLE" if session._last_roll_was_cursed else "DOUBLE"
		roll_parts = [first_die, second_die]
		player.pending_dice_mode = ""
	else:
		var base_roll: int = session.rng.randi_range(1, _roll_maximum(session, player))
		var used_mushroom: bool = player.pending_dice_mode == "mushroom"
		if used_mushroom:
			player.pending_dice_mode = ""
		session.dice_roll = base_roll + (GameProtocol.MUSHROOM_BONUS if used_mushroom else 0)
		session.last_roll_kind = "CURSED" if session._last_roll_was_cursed else "ROLL"
		roll_parts = [base_roll]

	session.last_roll_parts = roll_parts
	session.turn_in_progress = true
	session.phase = session.Phase.AWAITING_MOVE
	session._bot_pacing_delay += 1.0
	session.dice_rolled.emit(player_number, session.dice_roll, session.last_roll_kind, session.last_roll_parts.duplicate())
	session.state_changed.emit()

	# Auto-start movement
	session.request_move(player_number)


static func _roll_maximum(session, player: PlayerState) -> int:
	session._last_roll_was_cursed = false
	if player.cursed_dice_next_roll:
		player.cursed_dice_next_roll = false
		session._last_roll_was_cursed = true
		return 3
	return GameProtocol.DICE_MAX
