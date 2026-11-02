class_name GameRNG extends RefCounted

var _rng := RandomNumberGenerator.new()


func _init(seed: int = 0) -> void:
	if seed == 0:
		_rng.randomize()
	else:
		_rng.seed = seed


func randi_range(from: int, to: int) -> int:
	return _rng.randi_range(from, to)


func randf() -> float:
	return _rng.randf()


func pick_random(array: Array):
	if array.is_empty():
		return null
	return array[_rng.randi_range(0, array.size() - 1)]
