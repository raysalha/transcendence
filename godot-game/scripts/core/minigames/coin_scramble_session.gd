extends Node
class_name CoinScrambleSession

signal state_updated(state: Dictionary)
signal finished(results: Array)

const GAME_DURATION := 30.0
const ARENA_SIZE := Vector2(800, 600)

var game_over := false
var time_left := GAME_DURATION
var _elapsed := 0.0
var _coin_spawn_timer := 0.0
var _rng := RandomNumberGenerator.new()

var players: Array = []
var coins: Array = []


func start(player_configs: Array) -> void:
	_rng.randomize()
	players.clear()
	coins.clear()
	game_over = false
	_elapsed = 0.0
	_coin_spawn_timer = 0.0
	var spawn_positions = [Vector2(300,100), Vector2(800,100), Vector2(300,500), Vector2(800,500)]
	for i in range(4):
		var cfg = player_configs[i] if i < player_configs.size() else {}
		var pos = spawn_positions[i]
		players.append({
			"id": i,
			"player_number": i+1,
			"name": cfg.get("name", "Player %d" % (i+1)),
			"isBot": bool(cfg.get("isBot", i>=2)),
			"x": pos.x,
			"y": pos.y,
			"vx": 0.0,
			"vy": 0.0,
			"coins": 0
		})
	for i in range(4):
		_spawn_coin()
	_emit_state()


func _spawn_coin() -> void:
	coins.append({
		"x": _rng.randf_range(200,950),
		"y": _rng.randf_range(40,600)
	})


func apply_input(player_id: int, input: Dictionary) -> void:
	if game_over or player_id < 0 or player_id >= players.size():
		return
	var p = players[player_id]
	var dir = Vector2(float(input.get("x",0)), float(input.get("y",0)))
	if dir.length() > 1.0: dir = dir.normalized()
	p.vx = dir.x * 200.0
	p.vy = dir.y * 200.0


func tick(delta: float) -> void:
	if game_over: return
	_elapsed += delta
	time_left = max(0.0, GAME_DURATION - _elapsed)
	_coin_spawn_timer += delta
	if _coin_spawn_timer >= 1.0:
		_coin_spawn_timer = 0.0
		_spawn_coin()

	for p in players:
		if bool(p.get("isBot", false)) and Vector2(p.vx,p.vy).length() < 1.0:
			var nearest = null
			var best_dist = 1e9
			for c in coins:
				var d = Vector2(c.x-float(p.x),c.y-float(p.y)).length()
				if d < best_dist:
					best_dist = d; nearest = c
			if best_dist > 0 and nearest != null:
				var dir = Vector2(float(nearest.x)-float(p.x), float(nearest.y)-float(p.y)).normalized()
				p.vx = dir.x * 200.0
				p.vy = dir.y * 200.0

		p.x = float(p.x) + float(p.vx) * delta
		p.y = float(p.y) + float(p.vy) * delta
		p.x = clamp(float(p.x), (1152-ARENA_SIZE.x)/2 + 16, (1152+ARENA_SIZE.x)/2 - 16)
		p.y = clamp(float(p.y), (648-ARENA_SIZE.y)/2 + 16, (648+ARENA_SIZE.y)/2 - 16)
		var to_remove = []
		for i in range(coins.size()):
			var c = coins[i]
			if Vector2(float(c.x)-float(p.x),float(c.y)-float(p.y)).length() < 30:
				p.coins = int(p.coins) + 1
				to_remove.append(i)
		to_remove.sort()
		to_remove.reverse()
		for i in to_remove: coins.remove_at(i)

	if time_left <= 0:
		_end_game()
		return
	_emit_state()


func _end_game() -> void:
	game_over = true
	var result: Array = []
	for p in players:
		result.append({"player_number": int(p.player_number), "coins": int(p.coins)})
	result.sort_custom(func(a,b): return int(b.coins) - int(a.coins))
	finished.emit(result)
	_emit_state()


func to_state_dict() -> Dictionary:
	var p_arr = []
	for p in players: p_arr.append(p.duplicate())
	var c_arr = []
	for c in coins: c_arr.append(c.duplicate())
	return {"players": p_arr, "coins": c_arr, "timeLeft": time_left, "gameOver": game_over}


func _emit_state() -> void:
	state_updated.emit(to_state_dict())
