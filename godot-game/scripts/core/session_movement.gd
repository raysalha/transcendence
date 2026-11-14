extends RefCounted

# Resumable board movement, fork choices and movement event ordering.


static func request_move(session, player_number: int) -> void:
	if session.game_over_state or not session.game_started or session.minigame_active:
		return
	if session.current_player + 1 != player_number:
		return
	if session.phase != session.Phase.AWAITING_MOVE:
		return

	var player = session.get_current_player()
	if player == null:
		return

	session._steps_visited.clear()
	session._steps_moved_count = 0
	session._last_roll_value = session.dice_roll
	session.phase = session.Phase.AWAITING_MOVE
	_advance(session, player)


static func _advance(session, player: PlayerState) -> void:
	while session._steps_moved_count < session._last_roll_value:
		var next_spaces = session.board_map.get_space_next(player.space_id)
		if next_spaces.is_empty():
			break

		if next_spaces.size() > 1:
			session.pending_path_choice = {
				"player_number": player.player_number,
				"options": next_spaces
			}
			session.phase = session.Phase.AWAITING_PATH_CHOICE
			_emit_movement(session, player, false)
			session.path_choice_required.emit(player.player_number, next_spaces)
			session.state_changed.emit()
			return

		# Move one step
		var next_space = next_spaces[0]
		player.space_id = next_space
		session._steps_moved_count += 1
		session._steps_visited.append(next_space)
		_apply_bank_pass(session, player, next_space)

		# Check for encounter while passing/landing on space
		var encounter = session._check_encounter_at(player, next_space)
		if not encounter.is_empty():
			_enter_movement_encounter(session, player, encounter)
			return

	_finish_movement(session, player)


static func _apply_bank_pass(session, player: PlayerState, space_id: int) -> void:
	# Only passing through the bank charges the fee. Landing collects it later
	# when the movement finishes and _apply_landed_space runs.
	if session._steps_moved_count >= session._last_roll_value:
		return
	if session.board_map.get_space_next(space_id).is_empty():
		return
	var space = session.board_map.get_space_by_id(space_id)
	if space == null or space.get("type") != "bank":
		return
	var message: String = session._apply_bank_pass(player)
	if message != "":
		session.event_message.emit(message)


static func _emit_movement(session, player: PlayerState, finished: bool) -> void:
	if session._steps_visited.is_empty() and not finished:
		return
	var segment = session._steps_visited.duplicate()
	session._steps_visited.clear()
	session._bot_pacing_delay += segment.size() * 0.5
	session.player_moved.emit(player.player_number, segment, finished)


static func _enter_movement_encounter(session, player: PlayerState, encounter: Dictionary) -> void:
	session.pending_encounter = encounter
	session._encounter_resumes_movement = true
	session.phase = session.Phase.AWAITING_ENCOUNTER
	_emit_movement(session, player, false)
	session.encounter_required.emit(player.player_number, encounter.duplicate(true))
	session.state_changed.emit()


static func _finish_movement(session, player: PlayerState) -> void:
	var message = session._apply_landed_space(player)
	session.phase = session.Phase.AWAITING_END_TURN
	session.pending_path_choice = {}
	_emit_movement(session, player, true)
	if message != "":
		session._bot_pacing_delay += 1.5
		session.event_message.emit(message)
	session.state_changed.emit()


static func request_choose_path(session, player_number: int, space_id: int) -> void:
	if session.game_over_state or not session.game_started or session.minigame_active:
		return
	if session.current_player + 1 != player_number:
		return
	if session.phase != session.Phase.AWAITING_PATH_CHOICE:
		return

	var player = session.get_current_player()
	if player == null:
		return

	var options: Array = session.pending_path_choice.get("options", [])
	if not options.has(space_id):
		return
	session.pending_path_choice = {}
	# Move along the validated path, then continue the remaining dice steps.
	player.space_id = space_id
	session._steps_moved_count += 1
	session._steps_visited.append(space_id)
	_apply_bank_pass(session, player, space_id)

	# Check for encounter
	var encounter = session._check_encounter_at(player, space_id)
	if not encounter.is_empty():
		_enter_movement_encounter(session, player, encounter)
		return

	# Continue advancing
	if session._steps_moved_count < session._last_roll_value:
		_advance(session, player)
	else:
		_finish_movement(session, player)


static func _clear_encounter_and_resume(session, player: PlayerState) -> void:
	session.pending_encounter = {}

	if not session._encounter_resumes_movement:
		session.phase = session.Phase.AWAITING_ROLL
		session.state_changed.emit()
		return

	if session._steps_moved_count < session._last_roll_value:
		session.phase = session.Phase.AWAITING_MOVE
		_advance(session, player)
	else:
		_finish_movement(session, player)
