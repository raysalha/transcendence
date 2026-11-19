extends MinigameView

const INPUT_INTERVAL := 1.0 / 30.0
const DISPLAY_SMOOTHING := 30.0
const DISPLAY_SNAP_DISTANCE_SQUARED := 400.0 * 400.0
const PLAYER_MOVING_THRESHOLD_SQUARED := 1.0
const COIN_TEXTURE = preload("res://assets/iconpack/coin.png")
const COIN_SIZE := Vector2(24, 24)
var _input_elapsed := 0.0
var _display_positions: Array[Vector2] = []
var _display_ready := false


func _ready() -> void:
	_init_minigame_view("move")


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
		var control_number := _slot_for(player.player_number)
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
	return GameInput.direction(control)


func _place_player_node(player_node: Node2D, _index: int, entry: Dictionary) -> void:
	player_node.position = Vector2(float(entry.get("x", 0.0)), float(entry.get("y", 0.0)))


func apply_state(snapshot: Dictionary) -> void:
	state = snapshot
	_ensure_player_nodes()
	var ready := float(state.get("readyTimeLeft", 0.0))
	$UI/TimerLabel.text = "Ready: %d" % ceili(ready) if ready > 0 else "Time: %02d" % ceili(float(state.get("timeLeft", 0)))
	var entries: Array = state.get("players", [])
	while $UI/Scoreboard.get_child_count() < entries.size():
		var score_label := Label.new()
		score_label.add_theme_color_override("font_outline_color", Color(0.04, 0.08, 0.04))
		score_label.add_theme_constant_override("outline_size", 5)
		$UI/Scoreboard.add_child(score_label)
	for i in range(entries.size()):
		var p: Dictionary = entries[i]
		var label: Label = $UI/Scoreboard.get_child(i)
		label.text = "%s: %d coins" % [p.get("name", "Player %d" % (i + 1)), p.get("coins", 0)]
		label.modulate = COLORS[i % COLORS.size()]
	queue_redraw()


func _draw() -> void:
	for coin in state.get("coins", []):
		var center := Vector2(float(coin.x), float(coin.y))
		draw_texture_rect(COIN_TEXTURE, Rect2(center - COIN_SIZE / 2.0, COIN_SIZE), false)


func show_results(results: Array) -> void:
	state["gameOver"] = true
	MinigameUI.show_results(self, "Coin Scramble", results)
