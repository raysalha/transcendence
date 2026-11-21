extends MinigameView

# Client view for the server-authoritative Speed Hockey session. The session
# owns puck physics and goals; this script only renders snapshots and forwards
# vertical input changes.

const INPUT_INTERVAL := 1.0 / 30.0
const DISPLAY_SMOOTHING := 26.0
const SNAP_DISTANCE_SQUARED := 250.0 * 250.0
const RINK_TOP := 96.0
const RINK_BOTTOM := 576.0
const GOAL_LEFT := 96.0
const GOAL_RIGHT := 1056.0
const PADDLE_HALF_WIDTH := 10.0
const PADDLE_HALF_HEIGHT := 52.0
const PUCK_RADIUS := 11.0
const TEAM_COLORS := [Color.YELLOW, Color.DODGER_BLUE]
const ICE := Color(0.86, 0.94, 1.0)
const RINK_FRAME := Color(0.12, 0.24, 0.36)

@onready var timer_label: Label = $UI/TimerLabel
@onready var score_label: Label = $UI/ScoreLabel
@onready var banner_label: Label = $UI/BannerLabel
@onready var results_backdrop: ColorRect = $UI/ResultsBackdrop
@onready var winner_label: Label = $UI/WinnerLabel

var _input_elapsed := 0.0
var _display_positions: Array[Vector2] = []
var _display_puck := Vector2(576.0, 336.0)
var _display_ready := false


func _ready() -> void:
	_init_minigame_view("updown")


func _process(delta: float) -> void:
	_update_display(delta)
	_send_input(delta)
	queue_redraw()


func _send_input(delta: float) -> void:
	_input_elapsed += delta
	if _input_elapsed < INPUT_INTERVAL:
		return
	_input_elapsed = 0.0

	# Resend held direction every tick so a held key keeps the paddle moving.
	var active := str(state.get("phase", "")) == "playing" and not GameInput.gameplay_blocked()
	for player_number in range(1, 5):
		if not _controls_player(player_number):
			continue
		var direction := 0
		if active:
			var value := GameInput.direction(_slot_for(player_number)).y
			direction = 0 if absf(value) < 0.3 else (1 if value > 0.0 else -1)
		input_requested.emit(player_number, {"direction": direction})


func apply_state(snapshot: Dictionary) -> void:
	state = snapshot
	_ensure_player_nodes()
	_update_ui()
	queue_redraw()


func show_results(results: Array) -> void:
	state["phase"] = "finished"
	timer_label.text = "Time!"
	banner_label.text = ""
	MinigameUI.show_results(self, "Speed Hockey", results)


func _place_player_node(player_node: Node2D, _index: int, entry: Dictionary) -> void:
	player_node.position = Vector2(float(entry.get("x", 0.0)), float(entry.get("y", 0.0)))


func _update_display(delta: float) -> void:
	var entries: Array = state.get("players", [])
	if entries.is_empty():
		return

	var puck_state: Dictionary = state.get("puck", {})
	var target_puck := Vector2(float(puck_state.get("x", 576.0)), float(puck_state.get("y", 336.0)))
	if not _display_ready:
		_display_positions.clear()
		for entry in entries:
			_display_positions.append(Vector2(float(entry.get("x", 0.0)), float(entry.get("y", 0.0))))
		_display_puck = target_puck
		_display_ready = true
		_sync_player_nodes(entries)
		return

	while _display_positions.size() < entries.size():
		_display_positions.append(Vector2.ZERO)

	var weight := 1.0 - exp(-DISPLAY_SMOOTHING * delta)
	for i in range(entries.size()):
		var entry: Dictionary = entries[i]
		var target := Vector2(float(entry.get("x", 0.0)), float(entry.get("y", 0.0)))
		if _display_positions[i].distance_squared_to(target) > SNAP_DISTANCE_SQUARED:
			_display_positions[i] = target
		else:
			_display_positions[i] = _display_positions[i].lerp(target, weight)

	if _display_puck.distance_squared_to(target_puck) > SNAP_DISTANCE_SQUARED:
		_display_puck = target_puck
	else:
		_display_puck = _display_puck.lerp(target_puck, weight)
	_sync_player_nodes(entries)


func _sync_player_nodes(entries: Array) -> void:
	for i in range(_player_nodes.size()):
		var player_node := _player_nodes[i]
		if i >= entries.size():
			player_node.visible = false
			continue

		player_node.visible = true
		player_node.position = _display_positions[i]
		var entry: Dictionary = entries[i]
		var sprite: AnimatedSprite2D = player_node.get_node("AnimatedSprite2D")
		if int(entry.get("direction", 0)) != 0:
			if sprite.animation != "walk":
				sprite.play("walk")
		elif sprite.animation != "idle":
			sprite.play("idle")
		sprite.flip_h = int(entry.get("team", 0)) == 0


func _update_ui() -> void:
	var phase := str(state.get("phase", "ready"))
	var first_to := maxi(1, int(state.get("winGoals", 3)))

	if phase == "ready":
		timer_label.text = "Ready: %d" % ceili(maxf(float(state.get("readyTimeLeft", 0.0)), 0.0))
	elif phase == "goal":
		timer_label.text = "Goal!"
	elif phase == "finished":
		timer_label.text = "Time!"
	else:
		timer_label.text = "Time: %02d" % ceili(maxf(float(state.get("timeLeft", 0.0)), 0.0))

	score_label.text = "%s  vs  %s   (first to %d)" % [_team_label(0), _team_label(1), first_to]

	if phase == "goal":
		var scoring_team := int(state.get("winnerTeam", -1))
		banner_label.text = "GOAL - %s!" % _team_label(scoring_team)
	elif phase == "ready":
		banner_label.text = "Move up and down to block the puck"
	else:
		banner_label.text = ""


func _team_label(team: int) -> String:
	var teams: Array = state.get("teams", [[1, 4], [2, 3]])
	if team < 0 or team >= teams.size():
		return "Team %d" % (team + 1)
	var members: Array = teams[team]
	var labels: Array = []
	for number in members:
		labels.append("P%d" % int(number))
	return "+".join(labels)


func _draw() -> void:
	draw_rect(Rect2(0.0, 0.0, 1152.0, 648.0), Color(0.04, 0.10, 0.16))
	draw_rect(Rect2(24.0, RINK_TOP - 24.0, 1104.0, RINK_BOTTOM - RINK_TOP + 48.0), RINK_FRAME)
	draw_rect(Rect2(32.0, RINK_TOP - 16.0, 1088.0, RINK_BOTTOM - RINK_TOP + 32.0), ICE)

	var middle_y := (RINK_TOP + RINK_BOTTOM) / 2.0
	draw_line(Vector2(576.0, RINK_TOP - 16.0), Vector2(576.0, RINK_BOTTOM + 16.0), Color(0.75, 0.25, 0.25, 0.6), 5.0)
	draw_circle(Vector2(576.0, middle_y), 64.0, Color(0, 0, 0, 0))
	draw_arc(Vector2(576.0, middle_y), 64.0, 0.0, TAU, 48, Color(0.75, 0.25, 0.25, 0.6), 4.0)
	# Each goal spans the full rink wall, matching the goal collision area.
	var goal_width := 36.0
	var rink_height := RINK_BOTTOM - RINK_TOP
	var left_goal := Rect2(GOAL_LEFT - goal_width, RINK_TOP, goal_width, rink_height)
	var right_goal := Rect2(GOAL_RIGHT, RINK_TOP, goal_width, rink_height)
	var left_color: Color = TEAM_COLORS[0]
	var right_color: Color = TEAM_COLORS[1]
	draw_rect(left_goal, left_color.darkened(0.12))
	draw_rect(right_goal, right_color.darkened(0.12))
	draw_rect(left_goal, RINK_FRAME, false, 3.0)
	draw_rect(right_goal, RINK_FRAME, false, 3.0)
	for y in range(int(RINK_TOP) + 24, int(RINK_BOTTOM), 24):
		var net_color := Color(0.03, 0.12, 0.18, 0.35)
		draw_line(Vector2(GOAL_LEFT - goal_width, y), Vector2(GOAL_LEFT, y), net_color, 1.0)
		draw_line(Vector2(GOAL_RIGHT, y), Vector2(GOAL_RIGHT + goal_width, y), net_color, 1.0)
	_draw_score_circles()

	var entries: Array = state.get("players", [])
	for i in range(mini(entries.size(), _display_positions.size())):
		var entry: Dictionary = entries[i]
		var color: Color = TEAM_COLORS[int(entry.get("team", 0)) % TEAM_COLORS.size()]
		var center := _display_positions[i]
		var rect := Rect2(
			center - Vector2(PADDLE_HALF_WIDTH, PADDLE_HALF_HEIGHT),
			Vector2(PADDLE_HALF_WIDTH * 2.0, PADDLE_HALF_HEIGHT * 2.0)
		)
		draw_rect(rect, color.darkened(0.25))
		draw_rect(rect, Color(0.03, 0.12, 0.18), false, 3.0)

	draw_circle(_display_puck + Vector2(2.0, 4.0), PUCK_RADIUS, Color(0, 0, 0, 0.25))
	draw_circle(_display_puck, PUCK_RADIUS, Color(0.08, 0.10, 0.14))
	draw_circle(_display_puck - Vector2(3.0, 3.0), PUCK_RADIUS * 0.35, Color(0.85, 0.88, 0.92, 0.7))


func _draw_score_circles() -> void:
	var goals: Array = state.get("goals", [0, 0])
	var starts := [420.0, 668.0]
	for team in range(2):
		for i in range(3):
			var center := Vector2(starts[team] + float(i) * 32.0, 82.0)
			var scored := team < goals.size() and i < int(goals[team])
			var fill: Color = TEAM_COLORS[team] if scored else Color(0.35, 0.42, 0.50)
			draw_circle(center, 10.0, Color(0.03, 0.12, 0.18))
			draw_circle(center, 8.0, fill)
