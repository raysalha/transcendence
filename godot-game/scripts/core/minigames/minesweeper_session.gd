class_name MinesweeperSession extends MinigameSession

# Server-authoritative "last penguin standing" minigame. Debris streams in from
# the right; players are pushed toward the left edge. Players can roam freely
# inside the arena so they can dodge vertically. No wall clock is used:
# difficulty ramps with simulation steps so every host produces the same result.

const READY_DURATION := 2.0
const FIXED_STEP := 1.0 / 60.0
const STATE_INTERVAL := 1.0 / 30.0
const INPUT_TIMEOUT := 0.35

const PLAYER_COUNT := 4
const ARENA_LEFT := 180.0
const ARENA_RIGHT := 1020.0
const ARENA_TOP := 210.0
const ARENA_BOTTOM := 520.0
const FALL_X := ARENA_LEFT - 22.0
const PLAYER_RADIUS := 18.0
const PLAYER_ROWS: Array[float] = [250.0, 330.0, 410.0, 490.0]
const PLAYER_SPEED := 240.0

const OBSTACLE_RADIUS := 15.0
const OBSTACLE_SPAWN_X := ARENA_RIGHT + 48.0
const OBSTACLE_PUSH := 310.0
const OBSTACLE_SIDE_PUSH := 130.0
const OBSTACLE_LIFETIME_STEPS := 600
const INITIAL_SPAWN_INTERVAL := 1.15
const MIN_SPAWN_INTERVAL := 0.12
const INITIAL_OBSTACLE_SPEED := 95.0
const MAX_OBSTACLE_SPEED := 520.0
const RAMP_STEPS := 2700
const MAX_DURATION_STEPS := 90 * 60
const START_INTENSITY := 0.5
const BURST_CHANCE_MAX := 0.8

const COIN_REWARDS := [10, 6, 3, 0]
const SURVIVOR_KEY := 1_000_000

var game_over := false
var ready_time_left := READY_DURATION
var elapsed_steps := 0
var _accumulator := 0.0
var _state_timer := 0.0
var _spawn_timer := 0.0
var _next_obstacle_id := 1
var _rng: GameRNG
var players: Array = []
var obstacles: Array = []


func start(player_configs: Array, random_source: GameRNG = null) -> void:
	_rng = random_source if random_source else GameRNG.new()
	players.clear()
	obstacles.clear()
	game_over = false
	ready_time_left = READY_DURATION
	elapsed_steps = 0
	_accumulator = 0.0
	_state_timer = 0.0
	_spawn_timer = 0.0
	_next_obstacle_id = 1

	for i in range(PLAYER_COUNT):
		var cfg: Dictionary = player_configs[i] if i < player_configs.size() else {}
		var row: float = PLAYER_ROWS[i % PLAYER_ROWS.size()]
		players.append({
			"id": i,
			"player_number": i + 1,
			"name": cfg.get("name", "Player %d" % (i + 1)),
			"characterId": clampi(int(cfg.get("characterId", i + 1)), 1, 12),
			"isBot": bool(cfg.get("isBot", i >= 2)),
			"botDifficulty": clampi(int(cfg.get("botDifficulty", 1)), 0, 2),
			"x": ARENA_RIGHT - 90.0 - float(i % 2) * 48.0,
			"y": row,
			"vx": 0.0,
			"vy": 0.0,
			"input_x": 0.0,
			"input_y": 0.0,
			"input_age": INPUT_TIMEOUT,
			"bot_timer": 0.0,
			"bot_direction": Vector2.ZERO,
			"alive": true,
			"elimination_step": -1,
			"pushing": false,
		})


func set_player_automated(player_id: int, automated: bool) -> void:
	if player_id < 0 or player_id >= players.size():
		return
	var p: Dictionary = players[player_id]
	p["isBot"] = automated
	p["vx"] = 0.0
	p["vy"] = 0.0
	p["input_x"] = 0.0
	p["input_y"] = 0.0
	p["input_age"] = INPUT_TIMEOUT
	p["bot_timer"] = 0.0
	p["bot_direction"] = Vector2.ZERO


func apply_input(player_id: int, input: Dictionary) -> void:
	if game_over or player_id < 0 or player_id >= players.size():
		return

	var p: Dictionary = players[player_id]
	if not bool(p["alive"]) or bool(p["isBot"]):
		return

	var x_value: Variant = input.get("x", 0)
	var y_value: Variant = input.get("y", 0)
	if not _is_number(x_value) or not _is_number(y_value):
		return

	var direction := Vector2(float(x_value), float(y_value))
	if direction.length() > 1.0:
		direction = direction.normalized()

	p["input_x"] = direction.x
	p["input_y"] = direction.y
	p["input_age"] = 0.0


func tick(delta: float) -> void:
	if game_over or not is_finite(delta) or delta <= 0.0:
		return

	_accumulator += minf(delta, 0.25)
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
	elapsed_steps += 1

	_spawn_obstacles(delta)
	_update_players(delta)
	_move_obstacles()
	_resolve_obstacle_collisions(delta)
	_resolve_player_collisions()

	if _alive_count() <= 1 or elapsed_steps >= MAX_DURATION_STEPS:
		_finish()


func _spawn_obstacles(delta: float) -> void:
	_spawn_timer += delta
	var interval := spawn_interval()
	while _spawn_timer + 0.0000001 >= interval:
		_spawn_timer -= interval
		_spawn_obstacle()
		if _rng.randf() < burst_chance():
			_spawn_obstacle()
		interval = spawn_interval()


func _spawn_obstacle() -> void:
	var heavy := _rng.randf() < 0.28
	var row_index := _rng.randi_range(0, PLAYER_ROWS.size() - 1)
	var jitter := (_rng.randf() - 0.5) * 48.0
	obstacles.append({
		"id": _next_obstacle_id,
		"x": OBSTACLE_SPAWN_X + float(_rng.randi_range(0, 40)),
		"y": clampf(PLAYER_ROWS[row_index] + jitter, ARENA_TOP, ARENA_BOTTOM),
		"radius": OBSTACLE_RADIUS + (7.0 if heavy else 0.0),
		"speed": obstacle_speed() * (0.78 if heavy else 1.0),
		"kind": 1 if heavy else 0,
		"age": 0,
	})
	_next_obstacle_id += 1


func _update_players(delta: float) -> void:
	for i in range(players.size()):
		var p: Dictionary = players[i]
		if not bool(p["alive"]):
			p["vx"] = 0.0
			p["vy"] = 0.0
			continue

		var direction := Vector2.ZERO
		if bool(p["isBot"]):
			direction = _bot_direction(i, p, delta)
		else:
			p["input_age"] = float(p["input_age"]) + delta
			if float(p["input_age"]) <= INPUT_TIMEOUT:
				direction = Vector2(float(p["input_x"]), float(p["input_y"]))

		p["vx"] = direction.x * PLAYER_SPEED
		p["vy"] = direction.y * PLAYER_SPEED
		p["x"] = float(p["x"]) + float(p["vx"]) * delta
		p["y"] = float(p["y"]) + float(p["vy"]) * delta
		p["x"] = minf(p["x"], ARENA_RIGHT - PLAYER_RADIUS)
		p["y"] = clampf(p["y"], ARENA_TOP + PLAYER_RADIUS, ARENA_BOTTOM - PLAYER_RADIUS)
		p["pushing"] = direction.x < -0.1


func _bot_direction(_index: int, p: Dictionary, delta: float) -> Vector2:
	var difficulty := int(p["botDifficulty"])
	if difficulty == 0:
		p["bot_timer"] = float(p["bot_timer"]) - delta
		if float(p["bot_timer"]) <= 0.0:
			p["bot_timer"] = 0.45 + _rng.randf() * 0.55
			p["bot_direction"] = Vector2(
				float(_rng.pick_random([-1.0, 0.0, 1.0])),
				float(_rng.pick_random([-1.0, 0.0, 1.0]))
			)
		return _stored_direction(p)

	var px := float(p["x"])
	var py := float(p["y"])
	var reaction := 130.0 if difficulty == 1 else 180.0
	var threat: Variant = _nearest_threat(p, reaction)
	var aligned := false
	var threat_dx := 0.0
	if threat != null:
		var o: Dictionary = threat
		threat_dx = float(o["x"]) - px
		aligned = absf(float(o["y"]) - py) < PLAYER_RADIUS + float(o["radius"]) + 12.0

	var x_dir := 0.1
	if px < ARENA_LEFT + 190.0:
		x_dir = 1.0
	elif px > ARENA_RIGHT - 55.0:
		x_dir = -0.1
	elif aligned and threat_dx > -30.0 and threat_dx < 130.0:
		x_dir = -0.18 if difficulty == 1 else -0.12
	elif difficulty == 2:
		x_dir = 0.22

	var target_y := _best_target_y(p, difficulty, reaction)
	var y_delta := target_y - py
	var y_dir := clampf(y_delta / (75.0 if difficulty == 2 else 85.0), -1.0, 1.0)
	if absf(y_delta) < 10.0:
		y_dir = 0.0
	elif _rng.randf() < (0.5 if difficulty == 1 else 0.2):
		y_dir += (_rng.randf() - 0.5) * 0.5

	return _clamp_direction(Vector2(x_dir, y_dir))


func _best_target_y(p: Dictionary, difficulty: int, reaction: float) -> float:
	var px := float(p["x"])
	var py := float(p["y"])
	var min_y := ARENA_TOP + PLAYER_RADIUS
	var max_y := ARENA_BOTTOM - PLAYER_RADIUS

	var candidates: Array[float] = [py, py - 70.0, py + 70.0, (ARENA_TOP + ARENA_BOTTOM) * 0.5]
	for obstacle in obstacles:
		var o: Dictionary = obstacle
		var dx := float(o["x"]) - px
		if dx < -80.0 or dx > reaction:
			continue
		var clearance := PLAYER_RADIUS + float(o["radius"]) + 12.0
		candidates.append(float(o["y"]) - clearance)
		candidates.append(float(o["y"]) + clearance)

	var best_y := clampf(py, min_y, max_y)
	var best_score := INF
	for candidate in candidates:
		var y := clampf(candidate, min_y, max_y)
		var score := absf(y - py) * 0.01
		score += maxf(0.0, ARENA_TOP + 48.0 - y) * 0.06
		score += maxf(0.0, y - (ARENA_BOTTOM - 48.0)) * 0.06

		for obstacle in obstacles:
			var o: Dictionary = obstacle
			var dx := float(o["x"]) - px
			if dx < -80.0 or dx > reaction:
				continue
			var future_dx := dx - float(o["speed"]) * (0.05 + 0.05 * float(difficulty))
			var clearance := PLAYER_RADIUS + float(o["radius"]) + 12.0
			var distance_y := absf(y - float(o["y"]))
			if distance_y >= clearance:
				continue
			var overlap := (clearance - distance_y) / clearance
			var proximity := clampf(1.0 - maxf(future_dx, 0.0) / reaction, 0.0, 1.0)
			var danger_weight := 2.2 if difficulty == 1 else 2.5
			score += overlap * proximity * danger_weight * (1.6 if int(o["kind"]) == 1 else 1.0)

		if score < best_score:
			best_score = score
			best_y = y

	return best_y


func _nearest_threat(p: Dictionary, reaction: float) -> Variant:
	var best: Variant = null
	var best_score := INF
	var px := float(p["x"])
	var py := float(p["y"])
	for obstacle in obstacles:
		var o: Dictionary = obstacle
		var dx := float(o["x"]) - px
		var dy := absf(float(o["y"]) - py)
		if dx < -80.0 or dx > reaction or dy > 160.0:
			continue
		var score := dx + dy * 0.8
		if score < best_score:
			best_score = score
			best = o
	return best


func _stored_direction(p: Dictionary) -> Vector2:
	var stored: Variant = p["bot_direction"]
	if stored is Vector2:
		return stored
	return Vector2.ZERO


func _clamp_direction(direction: Vector2) -> Vector2:
	if direction.length() > 1.0:
		return direction.normalized()
	return direction


func _is_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


func _move_obstacles() -> void:
	for i in range(obstacles.size() - 1, -1, -1):
		var o: Dictionary = obstacles[i]
		o["x"] = float(o["x"]) - float(o["speed"]) * FIXED_STEP
		o["age"] = int(o["age"]) + 1
		if o["x"] < ARENA_LEFT - 80.0 or int(o["age"]) > OBSTACLE_LIFETIME_STEPS:
			obstacles.remove_at(i)


func _resolve_obstacle_collisions(delta: float) -> void:
	for p in players:
		if not bool(p["alive"]):
			continue
		for obstacle in obstacles:
			if not bool(p["alive"]):
				break
			var o: Dictionary = obstacle
			var dx := float(p["x"]) - float(o["x"])
			var dy := float(p["y"]) - float(o["y"])
			var min_distance := PLAYER_RADIUS + float(o["radius"])
			if dx * dx + dy * dy >= min_distance * min_distance:
				continue

			var distance: float = maxf(sqrt(dx * dx + dy * dy), 0.001)
			var force := OBSTACLE_PUSH * (1.0 if int(o["kind"]) == 0 else 1.35)
			p["x"] = float(p["x"]) - force * delta
			p["y"] = float(p["y"]) + (dy / distance) * OBSTACLE_SIDE_PUSH * delta
			p["y"] = clampf(p["y"], ARENA_TOP + PLAYER_RADIUS, ARENA_BOTTOM - PLAYER_RADIUS)
			o["x"] = float(o["x"]) + 18.0 * delta
			p["pushing"] = true
			if float(p["x"]) <= FALL_X:
				_eliminate(p)


func _resolve_player_collisions() -> void:
	for i in range(players.size()):
		var a: Dictionary = players[i]
		if not bool(a["alive"]):
			continue
		for j in range(i + 1, players.size()):
			var b: Dictionary = players[j]
			if not bool(b["alive"]):
				continue

			var dx := float(b["x"]) - float(a["x"])
			var dy := float(b["y"]) - float(a["y"])
			var min_distance := PLAYER_RADIUS * 2.0
			var distance_squared := dx * dx + dy * dy
			if distance_squared >= min_distance * min_distance:
				continue

			var distance: float = sqrt(maxf(distance_squared, 0.0001))
			var nx: float = dx / distance
			var ny: float = dy / distance
			if distance_squared < 0.0001:
				nx = 1.0
				ny = 0.0

			var overlap: float = (min_distance - distance) * 0.5
			a["x"] = float(a["x"]) - nx * overlap
			a["y"] = float(a["y"]) - ny * overlap
			b["x"] = float(b["x"]) + nx * overlap
			b["y"] = float(b["y"]) + ny * overlap

			a["y"] = clampf(a["y"], ARENA_TOP + PLAYER_RADIUS, ARENA_BOTTOM - PLAYER_RADIUS)
			b["y"] = clampf(b["y"], ARENA_TOP + PLAYER_RADIUS, ARENA_BOTTOM - PLAYER_RADIUS)
			b["x"] = minf(float(b["x"]), ARENA_RIGHT - PLAYER_RADIUS)

			if float(a["x"]) <= FALL_X:
				_eliminate(a)
			if float(b["x"]) <= FALL_X:
				_eliminate(b)


func _eliminate(p: Dictionary) -> void:
	if not bool(p["alive"]):
		return
	p["alive"] = false
	p["elimination_step"] = elapsed_steps
	p["vx"] = 0.0
	p["vy"] = 0.0
	p["pushing"] = false


func _alive_count() -> int:
	var count := 0
	for p in players:
		if bool(p["alive"]):
			count += 1
	return count


func _finish() -> void:
	if game_over:
		return
	game_over = true

	var ranking: Array = players.duplicate(true)
	ranking.sort_custom(func(a, b):
		var key_a := _survival_key(a)
		var key_b := _survival_key(b)
		if key_a != key_b:
			return key_a > key_b
		return int(a["player_number"]) < int(b["player_number"])
	)

	var results: Array = []
	var tie_keys: Array = []
	for entry in ranking:
		var key := _survival_key(entry)
		tie_keys.append(key)
		results.append({
			"player_number": int(entry["player_number"]),
			"player_name": str(entry["name"]),
			"characterId": int(entry["characterId"]),
			"score": 0,
		})

	assign_tied_rewards(results, tie_keys, COIN_REWARDS)
	for result in results:
		result["score"] = PLAYER_COUNT - int(result["rank"]) + 1

	state_updated.emit(to_state_dict())
	finished.emit(results)


func _survival_key(p: Dictionary) -> int:
	if bool(p["alive"]):
		return SURVIVOR_KEY
	return maxi(0, int(p["elimination_step"]))


# Intensity is deliberately uncapped: 100% is the end of the "warm-up" ramp,
# not the end of the minigame. Debris keeps getting worse for as long as the
# round lasts.
func intensity() -> float:
	return START_INTENSITY + float(elapsed_steps) / float(RAMP_STEPS)


func difficulty() -> float:
	return clampf(intensity(), 0.0, 1.0)


func spawn_interval() -> float:
	return maxf(MIN_SPAWN_INTERVAL, INITIAL_SPAWN_INTERVAL / (1.0 + intensity() * 2.9))


func obstacle_speed() -> float:
	return minf(MAX_OBSTACLE_SPEED, INITIAL_OBSTACLE_SPEED + intensity() * 140.0)


func burst_chance() -> float:
	return minf(BURST_CHANCE_MAX, 0.35 * intensity())


func to_state_dict() -> Dictionary:
	var player_states: Array = []
	for p in players:
		player_states.append({
			"player_number": int(p["player_number"]),
			"name": str(p["name"]),
			"characterId": int(p["characterId"]),
			"x": float(p["x"]),
			"y": float(p["y"]),
			"vx": float(p["vx"]),
			"vy": float(p["vy"]),
			"alive": bool(p["alive"]),
			"eliminationStep": int(p["elimination_step"]),
			"pushing": bool(p["pushing"]),
		})

	return {
		"phase": "ready" if ready_time_left > 0.0 else ("finished" if game_over else "playing"),
		"readyTimeLeft": ready_time_left,
		"elapsedSteps": elapsed_steps,
		"intensity": intensity(),
		"difficulty": difficulty(),
		"spawnInterval": spawn_interval(),
		"obstacleSpeed": obstacle_speed(),
		"players": player_states,
		"obstacles": obstacles.duplicate(true),
		"gameOver": game_over,
	}
