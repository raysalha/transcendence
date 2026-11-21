class_name ButtonMashSession extends MinigameSession

# Server-authoritative Pokey Pummel-style minigame. Every player mashes at the
# same time; the first to WIN_PRESSES punches wins. Each target is a stack of
# BLOCK_COUNT segments, and every PRESSES_PER_BLOCK punches knocks one off.

const PLAYER_COUNT := 4
const READY_DURATION := 3.0
const WIN_PRESSES := 100
const BLOCK_COUNT := 10
const PRESSES_PER_BLOCK := WIN_PRESSES / BLOCK_COUNT
const STATE_INTERVAL := 0.05
# Cap presses well above human mashing speed but low enough to reject macros
# that would otherwise win in a single frame.
const MIN_PRESS_INTERVAL := 0.04

# Rank rewards: 1st, 2nd, 3rd, 4th.
const COIN_REWARDS := [10, 6, 3, 0]

# Bot cadence and hit chance. Higher difficulties punch faster and miss less.
const BOT_INTERVALS := [0.20, 0.14, 0.10]
const BOT_ACCURACY := [0.65, 0.82, 0.95]

var phase := "ready" # "ready" | "playing" | "finished"
var time_left := READY_DURATION
var presses = [0, 0, 0, 0]
var finish_time_ms = [0, 0, 0, 0]
var automated = [false, false, false, false]
var difficulties = [1, 1, 1, 1]
var player_infos: Array = []
var winner := -1

var _rng: GameRNG
var _bot_timers = [0.0, 0.0, 0.0, 0.0]
var _press_cooldowns = [0.0, 0.0, 0.0, 0.0]
var _state_timer := 0.0
var _finished := false
var _play_elapsed := 0.0


func start(player_configs: Array, rng: GameRNG = null) -> void:
	_rng = rng if rng else GameRNG.new()
	_finished = false
	winner = -1
	phase = "ready"
	time_left = READY_DURATION
	presses = [0, 0, 0, 0]
	finish_time_ms = [0, 0, 0, 0]
	automated = [false, false, false, false]
	difficulties = [1, 1, 1, 1]
	player_infos = []
	_bot_timers = [0.0, 0.0, 0.0, 0.0]
	_press_cooldowns = [0.0, 0.0, 0.0, 0.0]
	_state_timer = 0.0
	_play_elapsed = 0.0

	for i in range(PLAYER_COUNT):
		var cfg: Dictionary = player_configs[i] if i < player_configs.size() else {}
		automated[i] = bool(cfg.get("isBot", false))
		difficulties[i] = clampi(int(cfg.get("botDifficulty", 1)), 0, 2)
		player_infos.append({
			"playerNumber": i + 1,
			"playerName": str(cfg.get("name", "Player %d" % (i + 1))),
			"characterId": clampi(int(cfg.get("characterId", i + 1)), 1, 12),
			"isBot": automated[i],
		})


func tick(delta: float) -> void:
	if _finished or not is_finite(delta) or delta <= 0.0:
		return

	# Cap a long frame so a paused server cannot skip the ready countdown.
	delta = minf(delta, 0.25)

	for i in range(PLAYER_COUNT):
		if _press_cooldowns[i] > 0.0:
			_press_cooldowns[i] = maxf(0.0, _press_cooldowns[i] - delta)

	if phase == "ready":
		time_left = maxf(0.0, time_left - delta)
		if time_left <= 0.0:
			phase = "playing"
			_state_timer = 0.0
			_emit_state()
			return
	elif phase == "playing":
		_play_elapsed += delta
		_tick_bots(delta)
		if _finished:
			return

	_state_timer += delta
	if _state_timer >= STATE_INTERVAL:
		_state_timer = fmod(_state_timer, STATE_INTERVAL)
		_emit_state()


func apply_input(player_index: int, input: Dictionary) -> void:
	if _finished or phase != "playing":
		return
	if player_index < 0 or player_index >= PLAYER_COUNT:
		return
	if automated[player_index]:
		return
	if input.has("button") and str(input.get("button", "")) != "space":
		return

	_press(player_index)


func set_player_automated(player_index: int, is_automated: bool) -> void:
	if player_index < 0 or player_index >= PLAYER_COUNT:
		return
	automated[player_index] = is_automated
	if player_index < player_infos.size():
		player_infos[player_index]["isBot"] = is_automated
	_bot_timers[player_index] = 0.0


func to_state_dict() -> Dictionary:
	var blocks: Array = []
	for i in range(PLAYER_COUNT):
		blocks.append(_blocks_left(i))

	return {
		"phase": phase,
		"timeLeft": maxf(time_left, 0.0),
		"winner": winner,
		"scores": presses.duplicate(),
		"blocks": blocks,
		"blockCount": BLOCK_COUNT,
		"pressesToWin": WIN_PRESSES,
		"players": player_infos.duplicate(true),
	}


func _press(player_index: int) -> void:
	if _finished or phase != "playing":
		return
	if _press_cooldowns[player_index] > 0.0:
		return

	_press_cooldowns[player_index] = MIN_PRESS_INTERVAL
	presses[player_index] = int(presses[player_index]) + 1

	if int(presses[player_index]) >= WIN_PRESSES and int(finish_time_ms[player_index]) <= 0:
		finish_time_ms[player_index] = maxi(int(round(_play_elapsed * 1000.0)), 1)
		_finish(player_index)


func _tick_bots(delta: float) -> void:
	for i in range(PLAYER_COUNT):
		if not automated[i]:
			continue

		var difficulty: int = clampi(int(difficulties[i]), 0, 2)
		_bot_timers[i] += delta
		if _bot_timers[i] < float(BOT_INTERVALS[difficulty]):
			continue

		_bot_timers[i] = 0.0
		if _rng.randf() > float(BOT_ACCURACY[difficulty]):
			continue

		_press(i)
		if _finished:
			return


func _blocks_left(player_index: int) -> int:
	var completed := int(floor(float(presses[player_index]) / float(PRESSES_PER_BLOCK)))
	return clampi(BLOCK_COUNT - completed, 0, BLOCK_COUNT)


func _finish(winner_index: int) -> void:
	if _finished:
		return
	_finished = true
	winner = winner_index
	phase = "finished"
	time_left = 0.0

	var ranking: Array = []
	for i in range(PLAYER_COUNT):
		ranking.append({
			"player_number": i + 1,
			"player_name": str(player_infos[i].get("playerName", "Player %d" % (i + 1))),
			"presses": int(presses[i]),
			"time_ms": int(finish_time_ms[i]),
		})
	ranking.sort_custom(func(a, b):
		var a_time := int(a.get("time_ms", 0))
		var b_time := int(b.get("time_ms", 0))
		var a_done := a_time > 0
		var b_done := b_time > 0
		if a_done != b_done:
			return a_done
		if a_done and b_done and a_time != b_time:
			return a_time < b_time
		if int(a["presses"]) == int(b["presses"]):
			return int(a["player_number"]) < int(b["player_number"])
		return int(a["presses"]) > int(b["presses"])
	)

	var results: Array = []
	var tie_keys: Array = []
	for entry in ranking:
		var time_ms := int(entry.get("time_ms", 0))
		# Finishers tie on time; the others tie on presses.
		tie_keys.append(time_ms if time_ms > 0 else -int(entry.get("presses", 0)))
		var result_entry := {
			"player_number": int(entry.get("player_number", 0)),
			"player_name": str(entry.get("player_name", "")),
			# Persisted/display score for Button Mash is finish time in milliseconds.
			"score": time_ms,
			"presses": int(entry.get("presses", 0)),
		}
		if time_ms > 0:
			result_entry["time"] = float(time_ms) / 1000.0
		results.append(result_entry)
	assign_tied_rewards(results, tie_keys, COIN_REWARDS)

	# Final frame precedes results, matching CoinScrambleSession.
	state_updated.emit(to_state_dict())
	finished.emit(results)


func _emit_state() -> void:
	state_updated.emit(to_state_dict())
