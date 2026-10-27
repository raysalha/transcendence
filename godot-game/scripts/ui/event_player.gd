extends Node
class_name EventPlayer

signal ready_for_input
signal encounter_panel_requested(encounter: Dictionary, player_number: int)
signal path_choice_requested(options: Array)
signal dice_animation_requested(player_number: int, result: int, kind: String)
signal move_animation_requested(player_number: int, spaces: Array, finished: bool)
signal message_requested(message: String)
signal state_updated(state: Dictionary)
signal game_over_received(players: Array)

var _timeline: Array = []
var _playing := false
var _paused := false


func push(event: Dictionary) -> void:
	_timeline.append(event)
	if not _playing:
		_play_next()


func clear() -> void:
	_timeline.clear()
	_playing = false
	_paused = false


func _play_next() -> void:
	if _playing or _timeline.is_empty():
		return
	_playing = true
	while _timeline.size() > 0 and not _paused:
		var event = _timeline.pop_front()
		await _play_event(event)
	_playing = false


func _play_event(event: Dictionary) -> void:
	var type = event.get("type", "")
	match type:
		"dice_rolled":
			dice_animation_requested.emit(event.get("playerNumber", 0), event.get("result", 0), event.get("kind", "ROLL"))
			await get_tree().create_timer(0.6).timeout
		"player_moved":
			move_animation_requested.emit(event.get("playerNumber", 0), event.get("spacesVisited", []), event.get("finished", false))
			await get_tree().create_timer(0.4).timeout
		"path_choice_required":
			path_choice_requested.emit(event.get("options", []))
			_paused = true
			await ready_for_input
			_paused = false
			_play_next.call_deferred()
			return
		"encounter_required":
			encounter_panel_requested.emit(event.get("encounter", {}), event.get("playerNumber", 0))
			_paused = true
			await ready_for_input
			_paused = false
			_play_next.call_deferred()
			return
		"event_message":
			message_requested.emit(event.get("message", ""))
			await get_tree().create_timer(1.0).timeout
		"turn_changed":
			await get_tree().create_timer(0.2).timeout
		"state_changed":
			state_updated.emit(event.get("state", {}))
		"game_over":
			game_over_received.emit(event.get("players", []))
		_:
			pass


func resume() -> void:
	if _paused:
		ready_for_input.emit()
