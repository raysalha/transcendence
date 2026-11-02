class_name ButtonMashSession extends MinigameSession

# Original button-mash rules: players take turns, each gets a short ready
# countdown and then five seconds to press the highlighted button. Scores live
# here; clients only draw snapshots.

const BUTTONS := ["triangle", "circle", "cross", "square"]
const READY_DURATION := 1.0
const TURN_DURATION := 5.0
const STATE_INTERVAL := 0.1
const PLAYER_COUNT := 4

# Rank rewards: 1st, 2nd, 3rd, 4th.
const COIN_REWARDS := [10, 6, 3, 0]

const BOT_INTERVALS := [0.55, 0.38, 0.24]
const BOT_ACCURACY := [0.55, 0.75, 0.92]

var phase := "ready" # "ready" | "playing" | "finished"
var current_player := 0
var time_left := 0.0
var scores = [0, 0, 0, 0]
var sequences: Array = []
var sequence_indexes = [0, 0, 0, 0]
var automated = [false, false, false, false]
var difficulties = [1, 1, 1, 1]
var player_infos: Array = []

var _rng: GameRNG
var _bot_timer := 0.0
var _state_timer := 0.0
var _finished := false


func start(player_configs: Array, rng: GameRNG = null) -> void:
	_rng = rng if rng else GameRNG.new()
	_finished = false
	current_player = 0
	phase = "ready"
	time_left = READY_DURATION
	scores = [0, 0, 0, 0]
	sequence_indexes = [0, 0, 0, 0]
	automated = [false, false, false, false]
	difficulties = [1, 1, 1, 1]
	sequences = []
	player_infos = []
	_bot_timer = 0.0
	_state_timer = 0.0

	for i in range(PLAYER_COUNT):
		var cfg: Dictionary = player_configs[i] if i < player_configs.size() else {}
		sequences.append(BUTTONS.duplicate())
		automated[i] = bool(cfg.get("isBot", false))
		difficulties[i] = clampi(int(cfg.get("botDifficulty", 1)), 0, 2)
		player_infos.append({
			"playerNumber": i + 1,
			"playerName": str(cfg.get("name", "Player %d" % (i + 1))),
			"isBot": automated[i],
		})


func tick(delta: float) -> void:
	if _finished or not is_finite(delta) or delta <= 0.0:
		return

	# Cap a long frame so a paused server cannot skip a whole turn.
	delta = minf(delta, 0.25)

	if phase == "ready":
		time_left -= delta
		if time_left <= 0.0:
			_start_playing()
	elif phase == "playing":
		time_left -= delta
		if time_left <= 0.0:
			time_left = 0.0
			_end_turn()
		elif automated[current_player]:
			_tick_bot(delta)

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
	if player_index != current_player:
		return
	if automated[player_index]:
		return

	_press(player_index, str(input.get("button", "")))


func set_player_automated(player_index: int, is_automated: bool) -> void:
	if player_index < 0 or player_index >= PLAYER_COUNT:
		return
	automated[player_index] = is_automated
	player_infos[player_index]["isBot"] = is_automated
	if player_index == current_player:
		_bot_timer = 0.0


func to_state_dict() -> Dictionary:
	var sequence: Array = []
	var sequence_index := 0
	if current_player >= 0 and current_player < sequences.size():
		sequence = sequences[current_player].duplicate()
		sequence_index = int(sequence_indexes[current_player])

	return {
		"phase": phase,
		"currentPlayer": current_player,
		"timeLeft": maxf(time_left, 0.0),
		"sequence": sequence,
		"sequenceIndex": sequence_index,
		"scores": scores.duplicate(),
		"players": player_infos.duplicate(true),
	}


func _press(player_index: int, button: String) -> void:
	if not BUTTONS.has(button):
		return
	var sequence: Array = sequences[player_index]
	if button != str(sequence[sequence_indexes[player_index]]):
		return

	scores[player_index] = int(scores[player_index]) + 1
	sequence_indexes[player_index] = (int(sequence_indexes[player_index]) + 1) % sequence.size()
	_emit_state()


func _start_playing() -> void:
	phase = "playing"
	time_left = TURN_DURATION
	_bot_timer = 0.0
	_emit_state()


func _end_turn() -> void:
	if current_player + 1 < PLAYER_COUNT:
		current_player += 1
		phase = "ready"
		time_left = READY_DURATION
		_bot_timer = 0.0
		_emit_state()
		return

	_finish()


func _finish() -> void:
	if _finished:
		return
	_finished = true
	phase = "finished"
	time_left = 0.0

	var ranking: Array = []
	for i in range(PLAYER_COUNT):
		ranking.append({
			"player_number": i + 1,
			"player_name": str(player_infos[i].get("playerName", "Player %d" % (i + 1))),
			"score": int(scores[i]),
		})
	ranking.sort_custom(func(a, b):
		if int(a["score"]) == int(b["score"]):
			return int(a["player_number"]) < int(b["player_number"])
		return int(a["score"]) > int(b["score"])
	)

	var results: Array = []
	for rank in range(ranking.size()):
		var entry: Dictionary = ranking[rank]
		results.append({
			"player_number": int(entry.get("player_number", 0)),
			"player_name": str(entry.get("player_name", "")),
			"score": int(entry.get("score", 0)),
			"coins": int(COIN_REWARDS[rank]),
		})

	# Final frame precedes results, matching CoinScrambleSession.
	state_updated.emit(to_state_dict())
	finished.emit(results)


func _tick_bot(delta: float) -> void:
	_bot_timer += delta
	var difficulty: int = clampi(int(difficulties[current_player]), 0, 2)
	if _bot_timer < float(BOT_INTERVALS[difficulty]):
		return

	_bot_timer = 0.0
	if _rng.randf() > float(BOT_ACCURACY[difficulty]):
		return

	var sequence: Array = sequences[current_player]
	_press(current_player, str(sequence[sequence_indexes[current_player]]))


func _emit_state() -> void:
	state_updated.emit(to_state_dict())
