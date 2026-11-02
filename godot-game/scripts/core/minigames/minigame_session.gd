class_name MinigameSession extends RefCounted

# Shared contract for server-authoritative minigames. GameSession owns the
# instance; clients only ever receive to_state_dict() snapshots.

signal state_updated(state: Dictionary)
signal finished(results: Array)


func start(_player_configs: Array, _rng: GameRNG = null) -> void:
	pass


func tick(_delta: float) -> void:
	pass


func apply_input(_player_index: int, _input: Dictionary) -> void:
	pass


func set_player_automated(_player_index: int, _automated: bool) -> void:
	pass


func to_state_dict() -> Dictionary:
	return {}
