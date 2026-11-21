class_name LeafLeapSession extends MinigameSession

const Layout = preload("res://scripts/core/minigames/leaf_leap_layout.gd")

const GAME_DURATION := 30.0
const READY_DURATION := 3.0
const STATE_INTERVAL := 1.0 / 30.0
const PLAYER_COUNT := 4

# One jump per 0.17s gives a perfect run roughly 176 yards, close to the
# original minigame's ceiling.
const JUMP_DURATION := 0.17
const FALL_DURATION := 0.45
const FALL_ROWS := 1
const INPUT_BUFFER := 0.22

const COIN_REWARDS := [10, 6, 3, 0]
# These are post-landing delays, so a bot's full cadence is JUMP_DURATION plus
# the delay. Higher difficulties react faster and aim more accurately.
const BOT_INTERVALS := [0.13, 0.045, 0.03]
const BOT_ACCURACY := [0.70, 0.85, 0.96]

var phase := "ready"
var time_left := GAME_DURATION
var ready_time_left := READY_DURATION
var players: Array = []

var _rng: GameRNG
var _state_timer := 0.0
var _finished := false
var _jump_timers := [0.0, 0.0, 0.0, 0.0]
var _fall_timers := [0.0, 0.0, 0.0, 0.0]
var _bot_timers := [0.0, 0.0, 0.0, 0.0]
var _difficulties := [1, 1, 1, 1]
var _buffered := [0, 0, 0, 0]
var _buffer_ages := [0.0, 0.0, 0.0, 0.0]


func start(player_configs: Array, rng: GameRNG = null) -> void:
	_rng = rng if rng else GameRNG.new()
	phase = "ready"
	time_left = GAME_DURATION
	ready_time_left = READY_DURATION
	_finished = false
	_state_timer = 0.0
	players.clear()
	_jump_timers = [0.0, 0.0, 0.0, 0.0]
	_fall_timers = [0.0, 0.0, 0.0, 0.0]
	_bot_timers = [0.0, 0.0, 0.0, 0.0]
	_difficulties = [1, 1, 1, 1]
	_buffered = [0, 0, 0, 0]
	_buffer_ages = [0.0, 0.0, 0.0, 0.0]

	for i in range(PLAYER_COUNT):
		var cfg: Dictionary = player_configs[i] if i < player_configs.size() else {}
		var difficulty := clampi(int(cfg.get("botDifficulty", 1)), 0, 2)
		_difficulties[i] = difficulty
		players.append({
			"player_number": i + 1,
			"name": str(cfg.get("name", "Player %d" % (i + 1))),
			"characterId": clampi(int(cfg.get("characterId", i + 1)), 1, 12),
			"isBot": bool(cfg.get("isBot", i >= 2)),
			"row": 0,
			"yards": 0,
			"jumping": false,
			"falling": false,
			"jumps": 0,
		})


func tick(delta: float) -> void:
	if _finished or not is_finite(delta) or delta <= 0.0:
		return
	delta = minf(delta, 0.25)

	if phase == "ready":
		ready_time_left = maxf(0.0, ready_time_left - delta)
		if ready_time_left <= 0.0:
			phase = "playing"
			time_left = GAME_DURATION
	elif phase == "playing":
		time_left = maxf(0.0, time_left - delta)
		_tick_players(delta)
		if time_left <= 0.0:
			_finish()
			return

	_state_timer += delta
	if _state_timer >= STATE_INTERVAL:
		_state_timer = fmod(_state_timer, STATE_INTERVAL)
		state_updated.emit(to_state_dict())


func apply_input(player_index: int, input: Dictionary) -> void:
	if _finished or phase != "playing":
		return
	if player_index < 0 or player_index >= players.size():
		return
	if bool(players[player_index]["isBot"]):
		return

	var direction := int(input.get("direction", 0))
	if direction == 0:
		return
	direction = 1 if direction > 0 else -1

	# Buffer a press made mid-jump so it fires as soon as the player lands.
	if bool(players[player_index]["jumping"]) or bool(players[player_index]["falling"]):
		_buffered[player_index] = direction
		_buffer_ages[player_index] = 0.0
		return
	_attempt_jump(player_index, direction)


func set_player_automated(player_index: int, automated: bool) -> void:
	if player_index < 0 or player_index >= players.size():
		return
	players[player_index]["isBot"] = automated
	_bot_timers[player_index] = 0.0
	_buffered[player_index] = 0


func to_state_dict() -> Dictionary:
	return {
		"phase": "finished" if _finished else phase,
		"timeLeft": maxf(time_left, 0.0),
		"readyTimeLeft": maxf(ready_time_left, 0.0),
		"gameDuration": GAME_DURATION,
		"players": players.duplicate(true),
	}


func _tick_players(delta: float) -> void:
	for i in range(players.size()):
		var p: Dictionary = players[i]
		if bool(p["jumping"]):
			_jump_timers[i] = maxf(0.0, float(_jump_timers[i]) - delta)
			if float(_jump_timers[i]) <= 0.0:
				p["jumping"] = false
			continue
		if bool(p["falling"]):
			_fall_timers[i] = maxf(0.0, float(_fall_timers[i]) - delta)
			if float(_fall_timers[i]) <= 0.0:
				p["falling"] = false
			continue

		if int(_buffered[i]) != 0:
			_buffer_ages[i] = float(_buffer_ages[i]) + delta
			if float(_buffer_ages[i]) > INPUT_BUFFER:
				_buffered[i] = 0

		if bool(p["isBot"]):
			_tick_bot(i, delta)
			continue

		if int(_buffered[i]) != 0:
			var direction := int(_buffered[i])
			_buffered[i] = 0
			_attempt_jump(i, direction)


func _tick_bot(index: int, delta: float) -> void:
	var difficulty := clampi(int(_difficulties[index]), 0, 2)
	_bot_timers[index] = float(_bot_timers[index]) + delta
	var interval := float(BOT_INTERVALS[difficulty]) * (0.85 + _rng.randf() * 0.3)
	if float(_bot_timers[index]) < interval:
		return

	_bot_timers[index] = 0.0
	var next_side := int(Layout.side_for_row(int(players[index]["row"]) + 1))
	var aim := next_side
	if _rng.randf() > float(BOT_ACCURACY[difficulty]):
		aim = -next_side
	_attempt_jump(index, aim)


func _attempt_jump(player_index: int, direction: int) -> void:
	var p: Dictionary = players[player_index]
	if bool(p["jumping"]) or bool(p["falling"]):
		return

	# The counter lets clients restart the jump animation even when landing and
	# taking off happen between two snapshots.
	p["jumps"] = int(p["jumps"]) + 1
	var next_row := int(p["row"]) + 1
	if direction == int(Layout.side_for_row(next_row)):
		p["row"] = next_row
		p["yards"] = int(Layout.yards_for_row(next_row))
		p["jumping"] = true
		_jump_timers[player_index] = JUMP_DURATION
		return

	# A mistimed or mis-aimed jump drops the player back down the stalk.
	p["row"] = maxi(0, int(p["row"]) - FALL_ROWS)
	p["yards"] = int(Layout.yards_for_row(int(p["row"])))
	p["falling"] = true
	_fall_timers[player_index] = FALL_DURATION
	_buffered[player_index] = 0


func _finish() -> void:
	if _finished:
		return
	_finished = true
	phase = "finished"
	time_left = 0.0

	var ranking: Array = players.duplicate()
	ranking.sort_custom(func(a, b):
		if int(a["yards"]) == int(b["yards"]):
			return int(a["player_number"]) < int(b["player_number"])
		return int(a["yards"]) > int(b["yards"])
	)

	var results: Array = []
	var tie_keys: Array = []
	for entry in ranking:
		tie_keys.append(int(entry["yards"]))
		results.append({
			"player_number": int(entry["player_number"]),
			"player_name": str(entry["name"]),
			"score": int(entry["yards"]),
			"yards": int(entry["yards"]),
		})
	assign_tied_rewards(results, tie_keys, COIN_REWARDS)

	# The final frame precedes results, matching the other minigames.
	state_updated.emit(to_state_dict())
	finished.emit(results)
