extends Node2D

signal input_requested(player_number: int, input: Dictionary)

const COLORS := [Color.YELLOW, Color.RED, Color.DODGER_BLUE, Color.GREEN]
var board_players: Array = []
var local_player_number := 0
var state: Dictionary = {}
var _input_elapsed := 0.0


func configure_players(players_from_board: Array, online_player_number: int = 0):
	board_players = players_from_board
	local_player_number = online_player_number


func _process(delta: float) -> void:
	_input_elapsed += delta
	if _input_elapsed < 0.1 or state.get("gameOver", false): return
	_input_elapsed = 0.0
	for player in board_players:
		if player.is_bot or (local_player_number != 0 and player.player_number != local_player_number): continue
		var control_number: int = 1 if local_player_number != 0 else player.player_number
		var direction := _direction(control_number)
		input_requested.emit(player.player_number, {"x": direction.x, "y": direction.y})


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


func apply_state(snapshot: Dictionary) -> void:
	state = snapshot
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
	for p in state.get("players", []):
		var index := int(p.get("player_number", 1)) - 1
		draw_circle(Vector2(float(p.x), float(p.y)), 16, COLORS[index % COLORS.size()])


func show_results(results: Array) -> void:
	state["gameOver"] = true
	var lines: PackedStringArray = ["Coin Scramble complete!"]
	for result in results:
		lines.append("Player %d: +%d coins" % [result.get("player_number", 0), result.get("coins", 0)])
	$UI/WinnerLabel.text = "\n".join(lines)
	$UI/WinnerLabel.show()
