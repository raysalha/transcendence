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


# Competition ranking: equal scores share a rank and that rank's coin reward.
static func assign_tied_rewards(results: Array, tie_keys: Array, coin_rewards: Array) -> void:
	var rank := 1
	for i in range(results.size()):
		if i > 0 and tie_keys[i] != tie_keys[i - 1]:
			rank = i + 1
		var result: Dictionary = results[i]
		result["rank"] = rank
		result["coins"] = int(coin_rewards[mini(rank - 1, coin_rewards.size() - 1)])
