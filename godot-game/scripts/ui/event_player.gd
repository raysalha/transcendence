extends Node
class_name EventPlayer

signal drained
var handler: Callable
var _timeline: Array[Dictionary] = []
var _playing := false


func push(event: Dictionary) -> void:
	# Finish the current tween before applying a resync. An old animation must
	# never overwrite the authoritative position from a newer snapshot.
	if event.get("resync", false):
		_timeline.clear()
	# Real-time frames are replaceable; board events retain their order.
	if event.get("type") == "minigame_state_updated" and not _timeline.is_empty() and _timeline.back().get("type") == "minigame_state_updated":
		_timeline[-1] = event.duplicate(true)
	else:
		_timeline.append(event.duplicate(true))
	if not _playing:
		_playing = true
		_play_next.call_deferred()


func is_busy() -> bool:
	return _playing


func _play_next() -> void:
	while not _timeline.is_empty():
		await handler.call(_timeline.pop_front())
	_playing = false
	drained.emit()
