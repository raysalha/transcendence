class_name SpeedHockeySession extends MinigameSession

# Server-authoritative 2v2 hockey. Players are ranked by stars, then coins,
# then seat number; ranks 1+4 play against ranks 2+3. Everyone moves only up
# or down.

const PLAYER_COUNT := 4
# Best + worst versus the two middle players.
const TEAM_BY_RANK := [0, 1, 1, 0]
# Left team: defender then forward. Right team: defender then forward.
const PADDLE_X_BY_RANK := [190.0, 962.0, 842.0, 310.0]
const PADDLE_Y_BY_RANK := [336.0, 336.0, 216.0, 456.0]

const GAME_DURATION := 60.0
const READY_DURATION := 3.0
const GOAL_DELAY := 1.2
const WIN_GOALS := 3
const FIXED_STEP := 1.0 / 60.0
const STATE_INTERVAL := 1.0 / 30.0
const INPUT_TIMEOUT := 0.4

const RINK_TOP := 96.0
const RINK_BOTTOM := 576.0
const GOAL_LEFT := 96.0
const GOAL_RIGHT := 1056.0
const PADDLE_HALF_WIDTH := 10.0
const PADDLE_HALF_HEIGHT := 52.0
const PADDLE_SPEED := 340.0
const PUCK_RADIUS := 11.0
const PUCK_MIN_SPEED := 340.0
const PUCK_MAX_SPEED := 760.0
const PADDLE_HIT_COOLDOWN := 0.08

const BOT_INTERVALS := [0.45, 0.25, 0.12]
# Chance of aiming at the puck; a miss picks a random height instead.
const BOT_ACCURACY := [0.0, 0.5, 0.9]

var phase := "ready" # "ready" | "playing" | "goal" | "finished"
var time_left := GAME_DURATION
var ready_time_left := READY_DURATION
var goal_time_left := 0.0
var goals := [0, 0]
var winner_team := -1
var puck := {"x": 576.0, "y": 336.0, "vx": 0.0, "vy": 0.0}
var players: Array = []

var _rng: GameRNG
var _directions := [0, 0, 0, 0]
var _input_ages := [0.0, 0.0, 0.0, 0.0]
var _bot_timers := [0.0, 0.0, 0.0, 0.0]
var _bot_targets := [0.0, 0.0, 0.0, 0.0]
var _hit_timers := [0.0, 0.0, 0.0, 0.0]
var _difficulties := [1, 1, 1, 1]
var _team_of := [0, 1, 1, 0]
var _paddle_x := [190.0, 962.0, 842.0, 310.0]
var _team_players := [[], []]
var _accumulator := 0.0
var _state_timer := 0.0
var _finished := false


func start(player_configs: Array, rng: GameRNG = null) -> void:
	_rng = rng if rng else GameRNG.new()
	_finished = false
	phase = "ready"
	time_left = GAME_DURATION
	ready_time_left = READY_DURATION
	goal_time_left = 0.0
	goals = [0, 0]
	winner_team = -1
	puck = {"x": 576.0, "y": 336.0, "vx": 0.0, "vy": 0.0}
	_directions = [0, 0, 0, 0]
	_input_ages = [0.0, 0.0, 0.0, 0.0]
	_bot_timers = [0.0, 0.0, 0.0, 0.0]
	_hit_timers = [0.0, 0.0, 0.0, 0.0]
	_difficulties = [1, 1, 1, 1]
	_team_players = [[], []]
	_accumulator = 0.0
	_state_timer = 0.0
	players.clear()

	# Stars decide the pairing, coins break ties, then the seat number.
	var ranking: Array = []
	for i in range(PLAYER_COUNT):
		var cfg: Dictionary = player_configs[i] if i < player_configs.size() else {}
		ranking.append({
			"index": i,
			"number": i + 1,
			"stars": int(cfg.get("stars", 0)),
			"coins": int(cfg.get("coins", 0)),
		})
	ranking.sort_custom(func(a, b):
		if int(a["stars"]) != int(b["stars"]):
			return int(a["stars"]) > int(b["stars"])
		if int(a["coins"]) != int(b["coins"]):
			return int(a["coins"]) > int(b["coins"])
		return int(a["number"]) < int(b["number"])
	)

	var rank_by_seat := [0, 0, 0, 0]
	for rank in range(PLAYER_COUNT):
		rank_by_seat[int(ranking[rank]["index"])] = rank

	# Keep players in seat order. Inputs arrive as player_number - 1 and every
	# per-player array is seat-indexed, so rank must only decide team and paddle.
	for i in range(PLAYER_COUNT):
		var rank := int(rank_by_seat[i])
		var cfg: Dictionary = player_configs[i] if i < player_configs.size() else {}
		var difficulty := clampi(int(cfg.get("botDifficulty", 1)), 0, 2)
		var team := int(TEAM_BY_RANK[rank])
		var y := float(PADDLE_Y_BY_RANK[rank])
		_difficulties[i] = difficulty
		_team_of[i] = team
		_paddle_x[i] = float(PADDLE_X_BY_RANK[rank])
		_bot_targets[i] = y
		_team_players[team].append(i + 1)
		players.append({
			"player_number": i + 1,
			"name": str(cfg.get("name", "Player %d" % (i + 1))),
			"characterId": clampi(int(cfg.get("characterId", i + 1)), 1, 12),
			"isBot": bool(cfg.get("isBot", i >= 2)),
			"team": team,
			"x": _paddle_x[i],
			"y": y,
			"direction": 0,
		})


func tick(delta: float) -> void:
	if _finished or not is_finite(delta) or delta <= 0.0:
		return
	_accumulator += minf(delta, 0.25)
	while _accumulator + 0.0000001 >= FIXED_STEP and not _finished:
		_accumulator -= FIXED_STEP
		_step(FIXED_STEP)

	_state_timer += delta
	if not _finished and _state_timer >= STATE_INTERVAL:
		_state_timer = fmod(_state_timer, STATE_INTERVAL)
		state_updated.emit(to_state_dict())


func apply_input(player_index: int, input: Dictionary) -> void:
	if _finished or phase != "playing":
		return
	if player_index < 0 or player_index >= PLAYER_COUNT:
		return
	if bool(players[player_index]["isBot"]):
		return

	var raw: Variant = input.get("direction", 0)
	if not (raw is int or raw is float) or not is_finite(float(raw)):
		return
	var direction := int(signf(clampf(float(raw), -1.0, 1.0)))
	_directions[player_index] = direction
	_input_ages[player_index] = 0.0


func set_player_automated(player_index: int, automated: bool) -> void:
	if player_index < 0 or player_index >= PLAYER_COUNT:
		return
	players[player_index]["isBot"] = automated
	_directions[player_index] = 0
	_input_ages[player_index] = 0.0
	_bot_timers[player_index] = 0.0
	_bot_targets[player_index] = float(players[player_index]["y"])


func to_state_dict() -> Dictionary:
	return {
		"phase": phase,
		"timeLeft": maxf(time_left, 0.0),
		"readyTimeLeft": maxf(ready_time_left, 0.0),
		"gameDuration": GAME_DURATION,
		"winGoals": WIN_GOALS,
		"goals": goals.duplicate(),
		"winnerTeam": winner_team,
		"teams": _team_players.duplicate(true),
		"puck": puck.duplicate(),
		"players": players.duplicate(true),
	}


func _step(delta: float) -> void:
	if phase == "ready":
		ready_time_left = maxf(0.0, ready_time_left - delta)
		if ready_time_left <= 0.0:
			phase = "playing"
			_serve()
		return

	if phase == "goal":
		goal_time_left = maxf(0.0, goal_time_left - delta)
		if goal_time_left > 0.0:
			return
		if goals[winner_team] >= WIN_GOALS or time_left <= 0.0:
			_finish()
		else:
			phase = "playing"
			_serve()
		return

	if phase != "playing":
		return

	time_left = maxf(0.0, time_left - delta)
	_tick_paddles(delta)
	_tick_puck(delta)
	if time_left <= 0.0:
		_finish()


func _serve() -> void:
	var direction := 1 if _rng.randf() < 0.5 else -1
	var angle := (_rng.randf() * 2.0 - 1.0) * 0.45
	puck = {
		"x": 576.0,
		"y": 336.0,
		"vx": direction * PUCK_MIN_SPEED * cos(angle),
		"vy": PUCK_MIN_SPEED * sin(angle),
	}
	state_updated.emit(to_state_dict())


func _tick_paddles(delta: float) -> void:
	for i in range(PLAYER_COUNT):
		var p: Dictionary = players[i]
		var direction := 0
		if bool(p["isBot"]):
			direction = _bot_direction(i, delta)
		else:
			_input_ages[i] += delta
			if _input_ages[i] > INPUT_TIMEOUT:
				_directions[i] = 0
			direction = _directions[i]

		p["direction"] = direction
		p["y"] = clampf(
			float(p["y"]) + float(direction) * PADDLE_SPEED * delta,
			RINK_TOP + PADDLE_HALF_HEIGHT,
			RINK_BOTTOM - PADDLE_HALF_HEIGHT
		)
		_hit_timers[i] = maxf(0.0, float(_hit_timers[i]) - delta)


func _bot_direction(index: int, delta: float) -> int:
	var difficulty := clampi(int(_difficulties[index]), 0, 2)
	_bot_timers[index] += delta
	if float(_bot_timers[index]) >= float(BOT_INTERVALS[difficulty]):
		_bot_timers[index] = 0.0
		var minimum := RINK_TOP + PADDLE_HALF_HEIGHT
		var maximum := RINK_BOTTOM - PADDLE_HALF_HEIGHT
		# Difficulty controls how often a bot tracks the puck instead of guessing.
		if _rng.randf() < float(BOT_ACCURACY[difficulty]):
			_bot_targets[index] = clampf(float(puck["y"]), minimum, maximum)
		else:
			_bot_targets[index] = minimum + _rng.randf() * (maximum - minimum)

	var difference := float(_bot_targets[index]) - float(players[index]["y"])
	if absf(difference) < 8.0:
		return 0
	return 1 if difference > 0.0 else -1


func _tick_puck(delta: float) -> void:
	puck["x"] = float(puck["x"]) + float(puck["vx"]) * delta
	puck["y"] = float(puck["y"]) + float(puck["vy"]) * delta

	if float(puck["y"]) < RINK_TOP + PUCK_RADIUS:
		puck["y"] = RINK_TOP + PUCK_RADIUS
		puck["vy"] = absf(float(puck["vy"]))
	elif float(puck["y"]) > RINK_BOTTOM - PUCK_RADIUS:
		puck["y"] = RINK_BOTTOM - PUCK_RADIUS
		puck["vy"] = -absf(float(puck["vy"]))

	for i in range(PLAYER_COUNT):
		_check_paddle_hit(i)
	_clamp_puck_speed()

	if float(puck["x"]) < GOAL_LEFT:
		_score_goal(1)
	elif float(puck["x"]) > GOAL_RIGHT:
		_score_goal(0)


func _check_paddle_hit(index: int) -> void:
	if float(_hit_timers[index]) > 0.0:
		return
	var p: Dictionary = players[index]
	if absf(float(puck["x"]) - float(p["x"])) > PADDLE_HALF_WIDTH + PUCK_RADIUS:
		return
	if absf(float(puck["y"]) - float(p["y"])) > PADDLE_HALF_HEIGHT + PUCK_RADIUS:
		return

	# A paddle only clears the puck toward the opponent it defends against.
	var team := int(p["team"])
	if team == 0 and float(puck["vx"]) >= 0.0:
		return
	if team == 1 and float(puck["vx"]) <= 0.0:
		return

	var impact := clampf((float(puck["y"]) - float(p["y"])) / PADDLE_HALF_HEIGHT, -1.0, 1.0)
	var outgoing := 1.0 if team == 0 else -1.0
	var speed := clampf(
		maxf(absf(float(puck["vx"])), PUCK_MIN_SPEED) + absf(impact) * 140.0,
		PUCK_MIN_SPEED,
		PUCK_MAX_SPEED
	)
	var angle := impact * 0.8 + float(p["direction"]) * 0.12
	puck["vx"] = outgoing * speed * cos(angle)
	puck["vy"] = speed * sin(angle)
	puck["x"] = float(p["x"]) + outgoing * (PADDLE_HALF_WIDTH + PUCK_RADIUS + 0.5)
	_hit_timers[index] = PADDLE_HIT_COOLDOWN


func _clamp_puck_speed() -> void:
	var velocity := Vector2(float(puck["vx"]), float(puck["vy"]))
	if velocity.length() < PUCK_MIN_SPEED:
		velocity = Vector2.RIGHT * PUCK_MIN_SPEED
	velocity = velocity.limit_length(PUCK_MAX_SPEED)
	# Keep the puck off a perfectly flat path so rallies cannot stall.
	if absf(velocity.y) < PUCK_MIN_SPEED * 0.08:
		var sign := -1.0 if _rng.randf() < 0.5 else 1.0
		velocity.y = sign * PUCK_MIN_SPEED * 0.08
	puck["vx"] = velocity.x
	puck["vy"] = velocity.y


func _score_goal(team: int) -> void:
	goals[team] = int(goals[team]) + 1
	winner_team = team
	phase = "goal"
	goal_time_left = GOAL_DELAY
	puck["x"] = 576.0
	puck["y"] = 336.0
	puck["vx"] = 0.0
	puck["vy"] = 0.0
	state_updated.emit(to_state_dict())


func _finish() -> void:
	if _finished:
		return
	_finished = true
	phase = "finished"
	time_left = 0.0
	if int(goals[0]) == int(goals[1]):
		winner_team = -1
	else:
		winner_team = 0 if int(goals[0]) > int(goals[1]) else 1

	var results: Array = []
	var team_order := [winner_team, 1 - winner_team] if winner_team >= 0 else [0, 1]
	for team in team_order:
		for i in range(PLAYER_COUNT):
			if int(_team_of[i]) != int(team):
				continue
			var tied := winner_team < 0
			var won := not tied and int(team) == int(winner_team)
			results.append({
				"player_number": i + 1,
				"player_name": str(players[i]["name"]),
				"team": int(team),
				"goals": int(goals[team]),
				"score": int(goals[team]),
				"rank": 2 if tied else (1 if won else 3),
				"coins": 0 if tied else (10 if won else 3),
			})

	state_updated.emit(to_state_dict())
	finished.emit(results)
