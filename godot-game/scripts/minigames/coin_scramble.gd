extends Node2D

signal input_requested(player_number: int, input: Dictionary)

const COLORS := [Color.YELLOW, Color.RED, Color.DODGER_BLUE, Color.GREEN]
const PLAYER_SCENE = preload("res://scenes/player.tscn")
const INPUT_INTERVAL := 1.0 / 30.0
const DISPLAY_SMOOTHING := 30.0
const DISPLAY_SNAP_DISTANCE_SQUARED := 400.0 * 400.0
const PLAYER_MOVING_THRESHOLD_SQUARED := 1.0
var board_players: Array = []
var local_player_number := 0
var state: Dictionary = {}
var _input_elapsed := 0.0
var _display_positions: Array[Vector2] = []
var _display_ready := false
var _player_nodes: Array[Node2D] = []


func configure_players(players_from_board: Array, online_player_number: int = 0):
	board_players = players_from_board
	local_player_number = online_player_number


func _ready() -> void:
	$Players.z_index = 2


func _process(delta: float) -> void:
	_update_display_positions(delta)
	if state.get("gameOver", false):
		return

	_input_elapsed += delta
	if _input_elapsed < INPUT_INTERVAL:
		return
	_input_elapsed = 0.0
	for player in board_players:
		if player.is_bot or (local_player_number != 0 and player.player_number != local_player_number): continue
		var control_number: int = 1 if local_player_number != 0 else player.player_number
		var direction := _direction(control_number)
		input_requested.emit(player.player_number, {"x": direction.x, "y": direction.y})


func _update_display_positions(delta: float) -> void:
	var entries: Array = state.get("players", [])
	if entries.is_empty():
		return

	if not _display_ready:
		_snap_display_positions(entries)
		return

	while _display_positions.size() < entries.size():
		_display_positions.append(Vector2.ZERO)

	var weight := 1.0 - exp(-DISPLAY_SMOOTHING * delta)
	for i in range(entries.size()):
		var p: Dictionary = entries[i]
		var target := Vector2(float(p.get("x", 0.0)), float(p.get("y", 0.0)))
		if _display_positions[i].distance_squared_to(target) > DISPLAY_SNAP_DISTANCE_SQUARED:
			_display_positions[i] = target
		else:
			_display_positions[i] = _display_positions[i].lerp(target, weight)

	_sync_player_nodes(entries)


func _sync_player_nodes(entries: Array) -> void:
	for i in range(_player_nodes.size()):
		var player_node := _player_nodes[i]
		if i >= entries.size():
			player_node.visible = false
			continue

		player_node.visible = true
		var p: Dictionary = entries[i]
		if i < _display_positions.size():
			player_node.position = _display_positions[i]
		else:
			player_node.position = Vector2(float(p.get("x", 0.0)), float(p.get("y", 0.0)))

		var velocity := Vector2(float(p.get("vx", 0.0)), float(p.get("vy", 0.0)))
		var sprite: AnimatedSprite2D = player_node.get_node("AnimatedSprite2D")
		if velocity.length_squared() > PLAYER_MOVING_THRESHOLD_SQUARED:
			if sprite.animation != "walk":
				sprite.play("walk")
			if absf(velocity.x) > 0.1:
				sprite.flip_h = velocity.x < 0.0
		elif sprite.animation != "idle":
			sprite.play("idle")


func _snap_display_positions(entries: Array) -> void:
	_display_positions.clear()
	for p in entries:
		_display_positions.append(Vector2(float(p.get("x", 0.0)), float(p.get("y", 0.0))))
	_display_ready = true


func _direction(control: int) -> Vector2:
	var keys: Array = [
		[KEY_A, KEY_D, KEY_W, KEY_S],
		[KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN],
		[KEY_F, KEY_H, KEY_T, KEY_G],
		[KEY_J, KEY_L, KEY_I, KEY_K],
	][control - 1]
	var direction := Vector2(float(Input.is_key_pressed(keys[1])) - float(Input.is_key_pressed(keys[0])), float(Input.is_key_pressed(keys[3])) - float(Input.is_key_pressed(keys[2])))
	var devices := Input.get_connected_joypads()
	if control - 1 < devices.size():
		var device := devices[control - 1]
		var stick := Vector2(Input.get_joy_axis(device, JOY_AXIS_LEFT_X), Input.get_joy_axis(device, JOY_AXIS_LEFT_Y))
		if stick.length() > 0.2: direction = stick
	return direction.limit_length()


func _ensure_player_nodes() -> void:
	var entries: Array = state.get("players", [])
	while _player_nodes.size() < entries.size():
		var index := _player_nodes.size()
		var p: Dictionary = entries[index]
		var player_node = PLAYER_SCENE.instantiate()
		player_node.player_number = int(p.get("player_number", index + 1))
		player_node.character_id = _character_id_for(index, p)
		player_node.player_name = ""
		player_node.player_color = COLORS[index % COLORS.size()]
		player_node.is_bot = bool(p.get("isBot", false))
		$Players.add_child(player_node)
		player_node.setup()
		player_node.position = Vector2(float(p.get("x", 0.0)), float(p.get("y", 0.0)))
		player_node.z_index = 1
		_player_nodes.append(player_node)

	for i in range(entries.size()):
		var p: Dictionary = entries[i]
		var character_id := _character_id_for(i, p)
		if _player_nodes[i].character_id != character_id:
			_player_nodes[i].character_id = character_id
			_player_nodes[i].setup()


func _character_id_for(index: int, entry: Dictionary) -> int:
	if entry.has("characterId"):
		return clampi(int(entry["characterId"]), 1, 4)
	if index < board_players.size():
		return clampi(int(board_players[index].character_id), 1, 4)
	return clampi(index + 1, 1, 4)


func apply_state(snapshot: Dictionary) -> void:
	state = snapshot
	_ensure_player_nodes()
	var ready := float(state.get("readyTimeLeft", 0.0))
	$UI/TimerLabel.text = "Ready: %d" % ceili(ready) if ready > 0 else "Time: %02d" % ceili(float(state.get("timeLeft", 0)))
	var entries: Array = state.get("players", [])
	while $UI/Scoreboard.get_child_count() < entries.size():
		$UI/Scoreboard.add_child(Label.new())
	for i in range(entries.size()):
		var p: Dictionary = entries[i]
		var label: Label = $UI/Scoreboard.get_child(i)
		label.text = "%s: %d coins" % [p.get("name", "Player %d" % (i + 1)), p.get("coins", 0)]
		label.modulate = COLORS[i % COLORS.size()]
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(176, 24, 800, 600), Color(0.15, 0.45, 0.2))
	draw_rect(Rect2(176, 24, 800, 600), Color.WHITE, false, 8.0)
	for coin in state.get("coins", []):
		draw_circle(Vector2(float(coin.x), float(coin.y)), 9, Color.GOLD)


func show_results(results: Array) -> void:
	state["gameOver"] = true
	var lines: PackedStringArray = ["Coin Scramble complete!"]
	for result in results:
		lines.append("Player %d: +%d coins" % [result.get("player_number", 0), result.get("coins", 0)])
	$UI/WinnerLabel.text = "\n".join(lines)
	$UI/WinnerLabel.show()
