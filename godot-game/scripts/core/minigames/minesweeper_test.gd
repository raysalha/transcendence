extends SceneTree

# Headless checks for the Minesweeper session and its shared tie helper.
# Run with:
#   godot --headless --path godot-game --script res://scripts/core/minigames/minesweeper_test.gd

const MinesweeperSessionScript = preload("res://scripts/core/minigames/minesweeper_session.gd")

const TEST_PLAYER_COUNT := 4


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures: Array[String] = []

	_test_tie_helper(failures)
	_test_free_roam(failures)
	_test_bot_evasion(failures)
	_test_timeout_tie(failures)
	_test_session_lifecycle(failures)
	_test_spawn_ramp(failures)
	_test_character_frames(failures)

	if failures.is_empty():
		print("MINESWEEPER_TEST_OK")
		quit(0)
		return

	for failure in failures:
		push_error(failure)
	quit(1)


func _test_tie_helper(failures: Array[String]) -> void:
	var results: Array = [
		{"player_number": 1},
		{"player_number": 2},
		{"player_number": 3},
		{"player_number": 4},
	]
	var tie_keys := [100, 100, 40, 10]
	MinigameSession.assign_tied_rewards(results, tie_keys, [10, 6, 3, 0])

	_check(int(results[0]["rank"]) == 1, "first tied player should have rank 1", failures)
	_check(int(results[1]["rank"]) == 1, "second tied player should have rank 1", failures)
	_check(int(results[2]["rank"]) == 3, "next distinct score should have rank 3", failures)
	_check(int(results[3]["rank"]) == 4, "last score should have rank 4", failures)
	_check(int(results[0]["coins"]) == 10 and int(results[1]["coins"]) == 10, "tied players should get equal coins", failures)
	_check(int(results[2]["coins"]) == 3 and int(results[3]["coins"]) == 0, "non-tied coins should follow rank", failures)


func _test_free_roam(failures: Array[String]) -> void:
	var session = MinesweeperSessionScript.new()
	var configs: Array = []
	for i in range(TEST_PLAYER_COUNT):
		configs.append({
			"name": "P%d" % (i + 1),
			"isBot": i != 0,
			"botDifficulty": 1,
		})
	session.start(configs, GameRNG.new(777))

	for _i in range(120):
		session.tick(1.0 / 60.0)

	var p: Dictionary = session.players[0]
	var start_y := float(p["y"])
	for _i in range(30):
		session.obstacles.clear()
		session.apply_input(0, {"x": 0.0, "y": 1.0})
		session.tick(1.0 / 60.0)
	var down_y := float(p["y"])
	_check(down_y > start_y + 40.0, "S input should move the player downward", failures)

	for _i in range(30):
		session.obstacles.clear()
		session.apply_input(0, {"x": 0.0, "y": -1.0})
		session.tick(1.0 / 60.0)
	_check(float(p["y"]) < down_y - 40.0, "W input should move the player upward", failures)
	_check(absf(float(p["vx"])) < 1.0, "vertical input should not force horizontal velocity", failures)

	var diagonal_session = MinesweeperSessionScript.new()
	diagonal_session.start(configs, GameRNG.new(778))
	for _i in range(120):
		diagonal_session.tick(1.0 / 60.0)

	var diagonal_player: Dictionary = diagonal_session.players[0]
	for _i in range(30):
		diagonal_session.obstacles.clear()
		diagonal_session.apply_input(0, {"x": 1.0, "y": 1.0})
		diagonal_session.tick(1.0 / 60.0)

	var speed := Vector2(float(diagonal_player["vx"]), float(diagonal_player["vy"])).length()
	_check(speed <= 245.0, "diagonal input should not exceed max movement speed", failures)


func _test_bot_evasion(failures: Array[String]) -> void:
	var session = MinesweeperSessionScript.new()
	var configs: Array = []
	for i in range(TEST_PLAYER_COUNT):
		configs.append({"name": "Bot%d" % (i + 1), "isBot": true, "botDifficulty": 2})
	session.start(configs, GameRNG.new(555))

	var p: Dictionary = session.players[0]
	p["x"] = 860.0
	p["y"] = 360.0
	session.obstacles = [{
		"id": 1,
		"x": 980.0,
		"y": 360.0,
		"radius": 15.0,
		"speed": 180.0,
		"kind": 0,
		"age": 0,
	}]

	var hard_target := session._best_target_y(p, 2, 180.0)
	var normal_target := session._best_target_y(p, 1, 130.0)
	_check(absf(hard_target - 360.0) > 30.0, "hard bot should pick a different lane", failures)
	_check(absf(normal_target - 360.0) > 20.0, "normal bot should pick a different lane", failures)


func _test_timeout_tie(failures: Array[String]) -> void:
	var session = MinesweeperSessionScript.new()
	var configs: Array = []
	for i in range(TEST_PLAYER_COUNT):
		configs.append({"name": "P%d" % (i + 1), "isBot": false, "botDifficulty": 1})
	session.start(configs, GameRNG.new(1234))

	session.ready_time_left = 0.0
	session.elapsed_steps = session.MAX_DURATION_STEPS - 1
	session.obstacles.clear()
	for i in range(session.players.size()):
		var p: Dictionary = session.players[i]
		p["alive"] = true
		p["x"] = 300.0 + float(i) * 170.0
		p["y"] = 250.0 + float(i) * 80.0
		p["vx"] = 0.0
		p["vy"] = 0.0

	var result_events: Array = []
	session.finished.connect(func(results): result_events.append(results))
	session.tick(1.0 / 60.0)

	_check(session.game_over, "session should finish at the 90 second cap", failures)
	_check(result_events.size() == 1, "timeout should emit finished once", failures)
	if result_events.is_empty():
		return

	var all_ranks_one := true
	var all_coins_max := true
	for result in result_events[0]:
		if int(result.get("rank", 0)) != 1:
			all_ranks_one = false
		if int(result.get("coins", 0)) != 10:
			all_coins_max = false
	_check(all_ranks_one, "all survivors should share rank 1 at timeout", failures)
	_check(all_coins_max, "all survivors should get winner coins at timeout", failures)


func _test_session_lifecycle(failures: Array[String]) -> void:
	var session = MinesweeperSessionScript.new()
	var result_events: Array = []
	var state_events: Array = []
	session.state_updated.connect(func(state): state_events.append(state))
	session.finished.connect(func(finished_results): result_events.append(finished_results))

	var configs: Array = []
	for i in range(TEST_PLAYER_COUNT):
		configs.append({
			"name": "Player %d" % (i + 1),
			"characterId": i + 1,
			"isBot": true,
			"botDifficulty": 1,
		})

	session.start(configs, GameRNG.new(4242))

	var max_steps := 60 * 90
	for _i in range(max_steps):
		session.tick(1.0 / 60.0)
		if session.game_over:
			break

	_check(session.game_over, "session should finish before the 180 second cap", failures)
	_check(result_events.size() == 1, "session should emit finished once", failures)
	var results: Array = result_events[0] if result_events.size() > 0 else []
	_check(results.size() == TEST_PLAYER_COUNT, "session should return one result per player", failures)

	var alive := 0
	for p in session.to_state_dict().get("players", []):
		if bool(p.get("alive", false)):
			alive += 1
	_check(alive <= 1, "session should finish with at most one player alive", failures)

	var ranks: Array = []
	for result in results:
		ranks.append(int(result.get("rank", 0)))
		_check(result.has("coins"), "result should include coins", failures)
		_check(int(result.get("score", 0)) > 0, "result should include a positive finish score", failures)
	_check(ranks.has(1), "session should produce a winner", failures)
	_check(not state_events.is_empty(), "session should emit a final state snapshot", failures)


func _test_spawn_ramp(failures: Array[String]) -> void:
	var session = MinesweeperSessionScript.new()
	var configs: Array = []
	for i in range(TEST_PLAYER_COUNT):
		configs.append({"name": "P%d" % (i + 1), "isBot": true, "botDifficulty": 1})
	session.start(configs, GameRNG.new(99))
	_check(absf(session.intensity() - 0.5) < 0.001, "session should start around 50% intensity", failures)

	session.elapsed_steps = 1
	var early_interval := session.spawn_interval()
	var early_speed := session.obstacle_speed()

	session.elapsed_steps = 2700
	var late_interval := session.spawn_interval()
	var late_speed := session.obstacle_speed()

	_check(late_interval < early_interval, "spawn interval should shrink over time", failures)
	_check(late_speed > early_speed, "obstacle speed should increase over time", failures)

	session.elapsed_steps = 6200
	_check(session.intensity() > 2.0, "intensity should keep rising past 100%", failures)
	_check(session.spawn_interval() < late_interval, "spawn interval should keep shrinking past 100%", failures)
	_check(session.obstacle_speed() > late_speed, "obstacle speed should keep rising past 100%", failures)


func _test_character_frames(failures: Array[String]) -> void:
	for id in range(1, 13):
		for file_name in ["Idle_4.png", "Run_6.png", "Death_8.png"]:
			var path := "res://assets/characters/%d/%s" % [id, file_name]
			_check(ResourceLoader.exists(path), "missing asset: %s" % path, failures)

	var scene := load("res://scenes/minigames/minesweeper_player.tscn") as PackedScene
	if scene == null:
		failures.append("missing pushy penguins player scene")
		return

	var node = scene.instantiate()
	root.add_child(node)
	node.setup(7)

	var sprite := node.get_node("AnimatedSprite2D") as AnimatedSprite2D
	_check(sprite != null, "player scene should contain AnimatedSprite2D", failures)
	if sprite != null and sprite.sprite_frames != null:
		_check(sprite.sprite_frames.has_animation("idle"), "player should have an idle animation", failures)
		_check(sprite.sprite_frames.has_animation("run"), "player should have a run animation", failures)
		_check(sprite.sprite_frames.has_animation("death"), "player should have a death animation", failures)
		_check(int(sprite.sprite_frames.get_frame_count("idle")) == 4, "idle animation should have 4 frames", failures)
		_check(int(sprite.sprite_frames.get_frame_count("run")) == 6, "run animation should have 6 frames", failures)
		_check(int(sprite.sprite_frames.get_frame_count("death")) == 8, "death animation should have 8 frames", failures)
		_check(sprite.sprite_frames.get_animation_speed("run") <= 9.0, "run animation should be slower than 9 fps", failures)

	node.queue_free()


func _check(condition: bool, message: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(message)
