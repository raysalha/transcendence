class_name CoinScrambleSession extends MinigameSession

# Server-authoritative party minigame. Clients only receive snapshots.

const GAME_DURATION := 30.0
const READY_DURATION := 3.0
const ARENA_SIZE := Vector2(800, 600)
const ARENA_CENTER := Vector2(576, 324)
const PLAYER_RADIUS := 16.0
const PLAYER_SPEED := 200.0
const FIXED_STEP := 1.0 / 60.0
const STATE_INTERVAL := 0.1
const INPUT_TIMEOUT := 0.5

var game_over := false
var time_left := GAME_DURATION
var ready_time_left := READY_DURATION
var _coin_spawn_timer := 0.0
var _state_timer := 0.0
var _accumulator := 0.0
var _rng: GameRNG
var players: Array = []
var coins: Array = []
var _input_ages: Array[float] = []


func start(player_configs: Array, random_source: GameRNG = null) -> void:
	_rng = random_source if random_source else GameRNG.new()
	players.clear()
	coins.clear()
	_input_ages.clear()
	game_over = false
	time_left = GAME_DURATION
	ready_time_left = READY_DURATION
	_coin_spawn_timer = 0.0
	_state_timer = 0.0
	_accumulator = 0.0
	var spawn_positions := [Vector2(300, 100), Vector2(800, 100), Vector2(300, 500), Vector2(800, 500)]
	for i in range(4):
		var cfg: Dictionary = player_configs[i] if i < player_configs.size() else {}
		var pos: Vector2 = spawn_positions[i]
		players.append({
			"id": i,
			"player_number": i + 1,
			"name": cfg.get("name", "Player %d" % (i + 1)),
			"isBot": bool(cfg.get("isBot", i >= 2)),
			"x": pos.x,
			"y": pos.y,
			"vx": 0.0,
			"vy": 0.0,
			"coins": 0,
		})
		_input_ages.append(0.0)
	for _i in range(4):
		_spawn_coin()


func _spawn_coin() -> void:
	coins.append({
		"x": 200.0 + _rng.randf() * 750.0,
		"y": 40.0 + _rng.randf() * 560.0,
	})


func set_player_automated(player_id: int, automated: bool) -> void:
	if player_id < 0 or player_id >= players.size():
		return
	players[player_id]["isBot"] = automated
	players[player_id]["vx"] = 0.0
	players[player_id]["vy"] = 0.0
	_input_ages[player_id] = 0.0


func apply_input(player_id: int, input: Dictionary) -> void:
	if game_over or player_id < 0 or player_id >= players.size():
		return
	var p: Dictionary = players[player_id]
	if bool(p["isBot"]):
		return
	var x: Variant = input.get("x", 0)
	var y: Variant = input.get("y", 0)
	if not (x is int or x is float) or not (y is int or y is float):
		return
	if not is_finite(float(x)) or not is_finite(float(y)):
		return
	# Clamp before normalization so huge values cannot overflow length_squared.
	var direction := Vector2(clampf(float(x), -1.0, 1.0), clampf(float(y), -1.0, 1.0)).limit_length()
	p["vx"] = direction.x * PLAYER_SPEED
	p["vy"] = direction.y * PLAYER_SPEED
	_input_ages[player_id] = 0.0


func tick(delta: float) -> void:
	if game_over or not is_finite(delta) or delta <= 0.0:
		return
	_accumulator += minf(delta, READY_DURATION + GAME_DURATION)
	while _accumulator + 0.0000001 >= FIXED_STEP and not game_over:
		_accumulator -= FIXED_STEP
		_step(FIXED_STEP)
	_state_timer += delta
	if not game_over and _state_timer >= STATE_INTERVAL:
		_state_timer = fmod(_state_timer, STATE_INTERVAL)
		state_updated.emit(to_state_dict())


func _step(delta: float) -> void:
	if ready_time_left > 0.0000001:
		ready_time_left = maxf(0.0, ready_time_left - delta)
		return
	ready_time_left = 0.0
	time_left = maxf(0.0, time_left - delta)
	_coin_spawn_timer += delta
	if _coin_spawn_timer + 0.0000001 >= 1.0:
		_coin_spawn_timer -= 1.0
		_spawn_coin()

	for i in range(players.size()):
		var p: Dictionary = players[i]
		if bool(p["isBot"]):
			var direction := Vector2.ZERO
			var best_distance := INF
			for c in coins:
				var offset := Vector2(float(c["x"]) - float(p["x"]), float(c["y"]) - float(p["y"]))
				if offset.length_squared() < best_distance:
					best_distance = offset.length_squared()
					direction = offset.normalized()
			p["vx"] = direction.x * PLAYER_SPEED
			p["vy"] = direction.y * PLAYER_SPEED
		else:
			_input_ages[i] += delta
			if _input_ages[i] > INPUT_TIMEOUT:
				p["vx"] = 0.0
				p["vy"] = 0.0

		var minimum := ARENA_CENTER - ARENA_SIZE / 2.0 + Vector2.ONE * PLAYER_RADIUS
		var maximum := ARENA_CENTER + ARENA_SIZE / 2.0 - Vector2.ONE * PLAYER_RADIUS
		p["x"] = clampf(float(p["x"]) + float(p["vx"]) * delta, minimum.x, maximum.x)
		p["y"] = clampf(float(p["y"]) + float(p["vy"]) * delta, minimum.y, maximum.y)
		for coin_index in range(coins.size() - 1, -1, -1):
			var c: Dictionary = coins[coin_index]
			if Vector2(float(c["x"]) - float(p["x"]), float(c["y"]) - float(p["y"])).length_squared() < 900.0:
				p["coins"] = int(p["coins"]) + 1
				coins.remove_at(coin_index)

	if time_left <= 0.0000001:
		time_left = 0.0
		_end_game()


func _end_game() -> void:
	if game_over:
		return
	game_over = true
	var results: Array = []
	for p in players:
		results.append({"player_number": int(p["player_number"]), "coins": int(p["coins"])})
	results.sort_custom(func(a, b): return int(a["coins"]) > int(b["coins"]))
	# The final frame precedes results so clients cannot reopen a completed game.
	state_updated.emit(to_state_dict())
	finished.emit(results)


func to_state_dict() -> Dictionary:
	return {
		"players": players.duplicate(true),
		"coins": coins.duplicate(true),
		"timeLeft": time_left,
		"readyTimeLeft": ready_time_left,
		"gameOver": game_over,
	}
