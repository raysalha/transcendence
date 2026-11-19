extends MinigameView

const Layout = preload("res://scripts/core/minigames/leaf_leap_layout.gd")

const SCREEN_WIDTH := 1152.0
const SCREEN_HEIGHT := 648.0
const LANE_WIDTH := SCREEN_WIDTH / 4.0
const ANCHOR_Y := 470.0
const DISPLAY_SMOOTHING := 18.0
const SIDE_SMOOTHING := 16.0

const SKY_TOP := Color(0.55, 0.8, 0.98)
const SKY_BOTTOM := Color(0.3, 0.58, 0.85)
const LEAF_COLOR := Color(0.28, 0.7, 0.26)
const LEAF_CURRENT := Color(0.45, 0.92, 0.38)

@onready var timer_label: Label = $UI/TimerLabel
@onready var results_backdrop: ColorRect = $UI/ResultsBackdrop
@onready var winner_label: Label = $UI/WinnerLabel
@onready var _lane_labels: Array[Label] = [
	$UI/Lane1 as Label,
	$UI/Lane2 as Label,
	$UI/Lane3 as Label,
	$UI/Lane4 as Label,
]

var _display_heights: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _display_sides: Array[float] = [1.0, 1.0, 1.0, 1.0]
var _last_jump_count: Array[int] = [0, 0, 0, 0]
var _display_ready := false
var _stick_directions: Dictionary = {}


func _ready() -> void:
	_init_minigame_view("jump")
	Input.joy_connection_changed.connect(_on_joy_connection_changed)


func _process(delta: float) -> void:
	_update_display(delta)
	queue_redraw()


func _input(event: InputEvent) -> void:
	for player_number in range(1, 5):
		if not _controls_player(player_number): continue
		var slot := _slot_for(player_number)
		# Track stick edges even during countdown/pause so held input cannot
		# turn into an extra jump when play resumes.
		var direction := _jump_direction(event, slot)
		if direction != 0 and str(state.get("phase", "")) == "playing" and not GameInput.gameplay_blocked():
			input_requested.emit(player_number, {"direction": direction})


func _jump_direction(event: InputEvent, slot: int) -> int:
	if GameInput.matches(event, slot, "left"):
		return -1
	if GameInput.matches(event, slot, "right"):
		return 1
	if event is InputEventJoypadMotion and event.device == GameInput.device_for(slot) and event.axis == JOY_AXIS_LEFT_X:
		if absf(event.axis_value) <= GameInput.DEADZONE:
			_stick_directions.erase(event.device)
		elif absf(event.axis_value) >= 0.55:
			var direction := int(signf(event.axis_value))
			if int(_stick_directions.get(event.device, 0)) != direction:
				_stick_directions[event.device] = direction
				return direction
	return 0


func _on_joy_connection_changed(device: int, _connected: bool) -> void:
	_stick_directions.erase(device)


func apply_state(snapshot: Dictionary) -> void:
	state = snapshot
	_ensure_player_nodes()
	_update_ui()
	queue_redraw()


func show_results(results: Array) -> void:
	state["phase"] = "finished"
	timer_label.text = ""
	for label in _lane_labels:
		label.visible = false
	MinigameUI.show_results(self, "Leaf Leap", results)


func _update_display(delta: float) -> void:
	var entries: Array = state.get("players", [])
	if entries.is_empty():
		return

	if not _display_ready:
		_snap_display(entries)
		return

	var height_weight := 1.0 - exp(-DISPLAY_SMOOTHING * delta)
	var side_weight := 1.0 - exp(-SIDE_SMOOTHING * delta)
	for i in range(mini(entries.size(), Layout.PLAYER_COUNT)):
		var p: Dictionary = entries[i]
		var row := int(p.get("row", 0))
		var target_height := float(row) * Layout.ROW_HEIGHT
		_display_heights[i] = lerpf(_display_heights[i], target_height, height_weight)
		var target_side := float(Layout.side_for_row(row))
		_display_sides[i] = lerpf(_display_sides[i], target_side, side_weight)

	_sync_player_nodes(entries)


func _snap_display(entries: Array) -> void:
	for i in range(mini(entries.size(), Layout.PLAYER_COUNT)):
		var p: Dictionary = entries[i]
		var row := int(p.get("row", 0))
		_display_heights[i] = float(row) * Layout.ROW_HEIGHT
		_display_sides[i] = float(Layout.side_for_row(row))
		_last_jump_count[i] = int(p.get("jumps", 0))
	_display_ready = true
	_sync_player_nodes(entries)


func _sync_player_nodes(entries: Array) -> void:
	for i in range(_player_nodes.size()):
		var player_node := _player_nodes[i]
		if i >= entries.size():
			player_node.visible = false
			continue

		player_node.visible = true
		var p: Dictionary = entries[i]
		var center_x := i * LANE_WIDTH + LANE_WIDTH / 2.0
		var row := int(p.get("row", 0))
		player_node.position = Vector2(
			center_x + _display_sides[i] * Layout.LEAF_OFFSET,
			_row_screen_y(row, _display_heights[i]) - 24.0
		)

		var sprite: AnimatedSprite2D = player_node.get_node("AnimatedSprite2D")
		var jump_count := int(p.get("jumps", 0))
		if jump_count != _last_jump_count[i]:
			_last_jump_count[i] = jump_count
			sprite.play("jump")
		elif bool(p.get("jumping", false)) or bool(p.get("falling", false)):
			if sprite.animation != "jump":
				sprite.play("jump")
		elif sprite.animation != "idle":
			sprite.play("idle")
		sprite.flip_h = _display_sides[i] > 0.0


func _update_ui() -> void:
	var phase := str(state.get("phase", "ready"))
	if phase == "finished":
		timer_label.text = "Time!"
	elif phase == "ready":
		timer_label.text = "Ready: %d" % ceili(maxf(float(state.get("readyTimeLeft", 0.0)), 0.0))
	else:
		timer_label.text = "Time: %.1f" % maxf(float(state.get("timeLeft", 0.0)), 0.0)

	var entries: Array = state.get("players", [])
	for i in range(_lane_labels.size()):
		var label := _lane_labels[i]
		if i >= entries.size():
			label.visible = false
			continue
		var p: Dictionary = entries[i]
		label.visible = true
		label.text = "%s\n%d yd" % [
			str(p.get("name", "Player %d" % (i + 1))),
			int(p.get("yards", 0)),
		]


func _draw() -> void:
	for lane in range(Layout.PLAYER_COUNT):
		_draw_lane(lane)


func _draw_lane(lane: int) -> void:
	var lane_left := float(lane) * LANE_WIDTH
	var center_x := lane_left + LANE_WIDTH / 2.0
	var display_height := _display_heights[lane]

	for band in range(4):
		var t := float(band) / 3.0
		draw_rect(
			Rect2(lane_left, float(band) * SCREEN_HEIGHT / 4.0, LANE_WIDTH, SCREEN_HEIGHT / 4.0 + 1.0),
			SKY_TOP.lerp(SKY_BOTTOM, t)
		)

	_draw_cloud(Vector2(lane_left + 74.0, 126.0), 1.0)
	_draw_cloud(Vector2(lane_left + 206.0, 220.0), 0.7)

	if lane > 0:
		draw_line(Vector2(lane_left, 0.0), Vector2(lane_left, SCREEN_HEIGHT), Color(1, 1, 1, 0.18), 2.0)

	draw_line(
		Vector2(center_x, -20.0),
		Vector2(center_x, SCREEN_HEIGHT + 20.0),
		Color(0.16, 0.38, 0.14),
		16.0
	)
	draw_line(
		Vector2(center_x, -20.0),
		Vector2(center_x, SCREEN_HEIGHT + 20.0),
		Color(0.28, 0.6, 0.2),
		9.0
	)

	var low_row := maxi(0, int(floor((display_height - 220.0) / Layout.ROW_HEIGHT)))
	var high_row := maxi(0, int(ceil((display_height + 540.0) / Layout.ROW_HEIGHT)))
	var first_marker := int(ceil(low_row / 10.0)) * 10
	for row in range(first_marker, high_row + 1, 10):
		if row <= 0:
			continue
		var marker_y := _row_screen_y(row, display_height)
		draw_line(
			Vector2(lane_left + 6.0, marker_y),
			Vector2(lane_left + 18.0, marker_y),
			Color(1, 1, 1, 0.45),
			2.0
		)

	var player_row := 0
	var entries: Array = state.get("players", [])
	if lane < entries.size():
		player_row = int(entries[lane].get("row", 0))

	for row in range(low_row, high_row + 1):
		var leaf_y := _row_screen_y(row, display_height)
		if leaf_y < -30.0 or leaf_y > SCREEN_HEIGHT + 30.0:
			continue
		var side := int(Layout.side_for_row(row))
		var leaf_x := center_x + float(side) * Layout.LEAF_OFFSET
		draw_line(Vector2(center_x, leaf_y), Vector2(leaf_x, leaf_y), Color(0.2, 0.48, 0.16), 4.0)
		_draw_leaf(Vector2(leaf_x, leaf_y), side, row == player_row)


func _row_screen_y(row: int, display_height: float) -> float:
	return ANCHOR_Y + display_height - float(row) * Layout.ROW_HEIGHT


func _draw_leaf(center: Vector2, side: int, current: bool) -> void:
	var direction := float(side)
	var leaf_color := LEAF_CURRENT if current else LEAF_COLOR
	var points := PackedVector2Array([
		center + Vector2(-26.0 * direction, 0.0),
		center + Vector2(-10.0 * direction, -12.0),
		center + Vector2(14.0 * direction, -9.0),
		center + Vector2(28.0 * direction, 0.0),
		center + Vector2(14.0 * direction, 9.0),
		center + Vector2(-10.0 * direction, 12.0),
	])
	draw_colored_polygon(points, leaf_color)
	draw_line(
		center + Vector2(-18.0 * direction, 0.0),
		center + Vector2(24.0 * direction, 0.0),
		Color(0.12, 0.38, 0.12),
		2.0
	)


func _draw_cloud(center: Vector2, cloud_scale: float) -> void:
	var color := Color(1, 1, 1, 0.35)
	draw_circle(center, 26.0 * cloud_scale, color)
	draw_circle(center + Vector2(-28.0, 6.0) * cloud_scale, 20.0 * cloud_scale, color)
	draw_circle(center + Vector2(30.0, 6.0) * cloud_scale, 22.0 * cloud_scale, color)
	draw_circle(center + Vector2(2.0, -12.0) * cloud_scale, 20.0 * cloud_scale, color)
