extends Node2D

# Client-side view for the server-authoritative ButtonMashSession. Every
# player mashes at once; each lane has a ten-segment target that loses one
# block every ten punches. Characters play their attack animation on hits.

signal input_requested(player_number: int, input: Dictionary)

const PLAYER_SCENE = preload("res://scenes/player.tscn")

const COLORS := [Color.YELLOW, Color.RED, Color.DODGER_BLUE, Color.GREEN]
const SKY_TOP := Color(0.55, 0.8, 0.98)
const SKY_BOTTOM := Color(0.3, 0.58, 0.85)
const GRASS := Color(0.33, 0.68, 0.28)
const GRASS_DARK := Color(0.24, 0.54, 0.22)
const DIRT := Color(0.68, 0.53, 0.32)
const DIRT_DARK := Color(0.48, 0.36, 0.21)
const OUTLINE := Color(0.03, 0.12, 0.18)
const BLOCK_BODY := Color(0.38, 0.67, 0.26)
const BLOCK_DARK := Color(0.23, 0.47, 0.19)
const BLOCK_LIGHT := Color(0.54, 0.82, 0.36)

const SCREEN_WIDTH := 1152.0
const SCREEN_HEIGHT := 648.0
const LANE_WIDTH := SCREEN_WIDTH / 4.0
const GROUND_Y := 530.0
const STACK_OFFSET_X := 38.0
const STACK_WIDTH := 64.0
const BLOCK_HEIGHT := 26.0
const PLAYER_OFFSET_X := -72.0
const PLAYER_SCALE := 2.4
const PLAYER_LUNGE := 12.0
const LUNGE_DECAY := 9.0
const DEFAULT_BLOCK_COUNT := 10
const DEFAULT_PRESSES_TO_WIN := 100

@onready var timer_label: Label = $UI/TimerLabel
@onready var turn_label: Label = $UI/TurnLabel
@onready var space_key: Panel = $UI/SpaceKey
@onready var mash_label: Label = $UI/MashLabel
@onready var _player_labels: Array[Label] = [
	$UI/Player1 as Label,
	$UI/Player2 as Label,
	$UI/Player3 as Label,
	$UI/Player4 as Label,
]

var board_players: Array = []
var local_player_number := 0
var state: Dictionary = {}

var _player_nodes: Array[Node2D] = []
var _last_scores: Array[int] = [0, 0, 0, 0]
var _last_blocks: Array[int] = [DEFAULT_BLOCK_COUNT, DEFAULT_BLOCK_COUNT, DEFAULT_BLOCK_COUNT, DEFAULT_BLOCK_COUNT]
var _scores_ready := false
var _blocks_ready := false
var _label_bounce: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _lunge: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _stack_shake: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _effects: Array[Dictionary] = []
var _prompt_pop := 0.0
var _clock := 0.0


func configure_players(players_from_board: Array, online_player_number: int = 0) -> void:
	board_players = players_from_board
	local_player_number = online_player_number


func _ready() -> void:
	$Players.z_index = 2
	space_key.hide()
	for label in _player_labels:
		label.offset_top -= 40
		label.offset_bottom -= 40
	ControlHints.for_minigame(self, board_players, local_player_number, "mash")
	var camera := get_node_or_null("Camera2D") as Camera2D
	if camera != null:
		camera.position = Vector2(SCREEN_WIDTH / 2.0, SCREEN_HEIGHT / 2.0)
		camera.make_current()

	timer_label.text = ""
	turn_label.text = ""


func _process(delta: float) -> void:
	_clock += delta
	_update_player_motion(delta)
	_update_label_motion(delta)
	_update_prompt_pop(delta)
	_update_effects(delta)
	_update_mash_blink()
	queue_redraw()


func apply_state(snapshot: Dictionary) -> void:
	state = snapshot
	_ensure_player_nodes()
	_update_ui_text()
	_detect_score_changes(snapshot.get("scores", []))
	_sync_blocks(snapshot)
	queue_redraw()


func show_results(results: Array) -> void:
	state["phase"] = "finished"
	_effects.clear()
	timer_label.text = "FINISH!"
	turn_label.text = "GAME OVER"

	var winner_index := int(state.get("winner", -1))
	if winner_index >= 0 and winner_index < _player_nodes.size():
		var winner_sprite: AnimatedSprite2D = _player_nodes[winner_index].get_node("AnimatedSprite2D")
		winner_sprite.play("jump")
		_lunge[winner_index] = 1.0

	MinigameUI.show_results(self, "Button Mash", results)


func _input(event: InputEvent) -> void:
	if str(state.get("phase", "")) != "playing":
		return
	if GameInput.gameplay_blocked():
		return
	for index in _local_player_indices():
		var slot := GameInput.slot_for(index + 1, local_player_number)
		if GameInput.matches(event, slot, "primary"):
			input_requested.emit(index + 1, {"button": "space"})
			_play_punch(index)
			# Let the autoload observe the device before consuming GUI input.


func _local_player_indices() -> Array[int]:
	var indices: Array[int] = []
	var infos: Array = state.get("players", [])
	for i in range(infos.size()):
		if _controls_player(i + 1):
			indices.append(i)
	return indices


func _controls_player(player_number: int) -> bool:
	if local_player_number != 0:
		return local_player_number == player_number
	if player_number < 1 or player_number > board_players.size():
		return false
	return not board_players[player_number - 1].is_bot


func _player_name(player_number: int) -> String:
	var infos: Array = state.get("players", [])
	for info in infos:
		if int(info.get("playerNumber", 0)) == player_number:
			return str(info.get("playerName", "Player %d" % player_number))
	if player_number >= 1 and player_number <= board_players.size():
		return str(board_players[player_number - 1].player_name)
	return "Player %d" % player_number


func _ensure_player_nodes() -> void:
	var entries: Array = state.get("players", [])
	while _player_nodes.size() < entries.size():
		var index := _player_nodes.size()
		var entry: Dictionary = entries[index]
		var player_node = PLAYER_SCENE.instantiate()
		player_node.player_number = int(entry.get("playerNumber", index + 1))
		player_node.character_id = _character_id_for(index, entry)
		player_node.player_name = ""
		player_node.player_color = COLORS[index % COLORS.size()]
		player_node.is_bot = bool(entry.get("isBot", false))
		$Players.add_child(player_node)
		player_node.setup()
		player_node.z_index = 1
		var lane_center := index * LANE_WIDTH + LANE_WIDTH / 2.0
		player_node.position = Vector2(lane_center + PLAYER_OFFSET_X, GROUND_Y - 24.0 * PLAYER_SCALE)
		player_node.scale = Vector2(PLAYER_SCALE, PLAYER_SCALE)
		var sprite: AnimatedSprite2D = player_node.get_node("AnimatedSprite2D")
		sprite.flip_h = false
		_player_nodes.append(player_node)

	for i in range(entries.size()):
		var character_id := _character_id_for(i, entries[i])
		if _player_nodes[i].character_id != character_id:
			_player_nodes[i].character_id = character_id
			_player_nodes[i].setup()


func _character_id_for(index: int, entry: Dictionary) -> int:
	if entry.has("characterId"):
		return clampi(int(entry["characterId"]), 1, 4)
	if index < board_players.size():
		return clampi(int(board_players[index].character_id), 1, 4)
	return clampi(index + 1, 1, 4)


func _update_player_motion(delta: float) -> void:
	var playing := str(state.get("phase", "")) == "playing"

	for i in range(_player_nodes.size()):
		var player_node := _player_nodes[i]
		_lunge[i] = maxf(0.0, _lunge[i] - delta * LUNGE_DECAY)
		_stack_shake[i] = maxf(0.0, _stack_shake[i] - delta * 6.0)

		var bob := 0.0
		if playing:
			bob = -absf(sin(_clock * 2.8 + float(i) * 0.8)) * 3.0

		var lane_center := i * LANE_WIDTH + LANE_WIDTH / 2.0
		player_node.position = Vector2(
			lane_center + PLAYER_OFFSET_X + PLAYER_LUNGE * _lunge[i],
			GROUND_Y - 24.0 * PLAYER_SCALE + bob
		)

		var sprite: AnimatedSprite2D = player_node.get_node("AnimatedSprite2D")
		if (sprite.animation == "attack" or sprite.animation == "jump") and not sprite.is_playing():
			sprite.play("idle")


func _update_label_motion(delta: float) -> void:
	var leader := _leader_index()
	for i in range(_player_labels.size()):
		var label := _player_labels[i]
		label.pivot_offset = label.size / 2.0
		_label_bounce[i] = maxf(0.0, _label_bounce[i] - delta * 2.8)
		var base := 1.08 if i == leader else 1.0
		var scale_value := base + _label_bounce[i]
		label.scale = Vector2(scale_value, scale_value)


func _leader_index() -> int:
	var scores: Array = state.get("scores", [])
	var leader := -1
	var best := 0
	for i in range(scores.size()):
		var score := int(scores[i])
		if score > best:
			best = score
			leader = i
	return leader


func _update_prompt_pop(delta: float) -> void:
	_prompt_pop = maxf(0.0, _prompt_pop - delta * 4.0)
	space_key.pivot_offset = space_key.size / 2.0
	var scale_value := 1.0 + 0.16 * _prompt_pop
	space_key.scale = Vector2(scale_value, scale_value)


func _update_mash_blink() -> void:
	var alpha := 0.65
	if str(state.get("phase", "")) == "playing":
		alpha = 0.6 + 0.4 * (0.5 + 0.5 * sin(_clock * 7.0))
	var color := mash_label.modulate
	color.a = alpha
	mash_label.modulate = color


func _update_effects(delta: float) -> void:
	for i in range(_effects.size() - 1, -1, -1):
		var effect := _effects[i]
		effect["age"] = float(effect["age"]) + delta
		if float(effect["age"]) >= float(effect["life"]):
			_effects.remove_at(i)


func _update_ui_text() -> void:
	var phase := str(state.get("phase", "ready"))
	var scores: Array = state.get("scores", [])
	var infos: Array = state.get("players", [])
	var target := int(state.get("pressesToWin", DEFAULT_PRESSES_TO_WIN))

	match phase:
		"finished":
			timer_label.text = "FINISH!"
			var winner_index := int(state.get("winner", -1))
			if winner_index >= 0:
				turn_label.text = "%s wins!" % _player_name(winner_index + 1)
			else:
				turn_label.text = "GAME OVER"
			space_key.modulate = Color(1, 1, 1, 0.55)
		"ready":
			timer_label.text = "Ready: %d" % ceili(maxf(float(state.get("timeLeft", 0.0)), 0.0))
			turn_label.text = "Punch your target!"
			space_key.modulate = Color(1, 1, 1, 0.7)
		_:
			timer_label.text = "First to %d!" % target
			turn_label.text = "Mash your button to punch!"
			space_key.modulate = Color.WHITE

	for i in range(_player_labels.size()):
		var label := _player_labels[i]
		if i >= infos.size():
			label.visible = false
			continue
		label.visible = true
		var score := int(scores[i]) if i < scores.size() else 0
		label.text = "%s\n%d / %d" % [str(infos[i].get("playerName", "Player %d" % (i + 1))), score, target]
		label.modulate = COLORS[i % COLORS.size()]


func _detect_score_changes(scores: Array) -> void:
	if not _scores_ready:
		for i in range(_last_scores.size()):
			_last_scores[i] = int(scores[i]) if i < scores.size() else 0
		_scores_ready = true
		return

	for i in range(mini(_last_scores.size(), scores.size())):
		var score := int(scores[i])
		# Local presses are predicted in _input for responsiveness; remote
		# players and bots react when their authoritative score increases.
		if score > _last_scores[i] and not _controls_player(i + 1):
			_play_punch(i)
		_last_scores[i] = score


func _sync_blocks(snapshot: Dictionary) -> void:
	var blocks: Array = snapshot.get("blocks", [])
	if blocks.is_empty():
		return

	if not _blocks_ready:
		for i in range(mini(_last_blocks.size(), blocks.size())):
			_last_blocks[i] = int(blocks[i])
		_blocks_ready = true
		return

	for i in range(mini(_last_blocks.size(), blocks.size())):
		var count := int(blocks[i])
		if count < _last_blocks[i]:
			_spawn_block_break(i, _last_blocks[i])
			_stack_shake[i] = 1.0
		_last_blocks[i] = count


func _play_punch(player_index: int) -> void:
	if player_index < 0 or player_index >= _player_nodes.size():
		return

	var sprite: AnimatedSprite2D = _player_nodes[player_index].get_node("AnimatedSprite2D")
	sprite.play("attack")
	_lunge[player_index] = 1.0
	_label_bounce[player_index] = 0.30
	_stack_shake[player_index] = maxf(_stack_shake[player_index], 0.55)
	_prompt_pop = 1.0

	_effects.append({
		"type": "hit",
		"position": _punch_point(player_index),
		"color": COLORS[player_index % COLORS.size()],
		"age": 0.0,
		"life": 0.22,
	})


func _punch_point(player_index: int) -> Vector2:
	var lane_center := player_index * LANE_WIDTH + LANE_WIDTH / 2.0
	return Vector2(
		lane_center + STACK_OFFSET_X - STACK_WIDTH / 2.0 + 2.0,
		GROUND_Y - BLOCK_HEIGHT * 1.6
	)


func _spawn_block_break(player_index: int, old_blocks: int) -> void:
	var stack_x := player_index * LANE_WIDTH + LANE_WIDTH / 2.0 + STACK_OFFSET_X
	var block_top := GROUND_Y - float(old_blocks) * BLOCK_HEIGHT
	var position := Vector2(stack_x, block_top + BLOCK_HEIGHT / 2.0)
	var color: Color = COLORS[player_index % COLORS.size()]

	_effects.append({
		"type": "break",
		"position": position,
		"color": color,
		"age": 0.0,
		"life": 0.45,
	})
	_effects.append({
		"type": "block",
		"position": position,
		"velocity": Vector2(-40.0 + 26.0 * float(player_index), -150.0),
		"color": BLOCK_LIGHT,
		"age": 0.0,
		"life": 0.65,
	})


func _draw() -> void:
	_draw_background()
	_draw_arena_pads()
	_draw_stacks()
	_draw_progress_bars()
	_draw_effects()


func _draw_background() -> void:
	for band in range(8):
		var t := float(band) / 7.0
		draw_rect(
			Rect2(0.0, float(band) * 520.0 / 8.0, SCREEN_WIDTH, 520.0 / 8.0 + 1.0),
			SKY_TOP.lerp(SKY_BOTTOM, t)
		)

	_draw_cloud(Vector2(170.0, 118.0), 1.0)
	_draw_cloud(Vector2(520.0, 84.0), 0.72)
	_draw_cloud(Vector2(860.0, 142.0), 1.15)
	_draw_cloud(Vector2(1060.0, 236.0), 0.65)

	_draw_hill(0.0, 470.0, 360.0, 90.0, Color(0.36, 0.66, 0.32))
	_draw_hill(760.0, 462.0, 470.0, 110.0, Color(0.31, 0.6, 0.29))

	draw_rect(Rect2(0.0, 508.0, SCREEN_WIDTH, SCREEN_HEIGHT - 508.0), GRASS_DARK)
	draw_rect(Rect2(0.0, 508.0, SCREEN_WIDTH, 18.0), GRASS)


func _draw_hill(x: float, y: float, width: float, height: float, color: Color) -> void:
	var points := PackedVector2Array([
		Vector2(x, y + height),
		Vector2(x + width * 0.5, y),
		Vector2(x + width, y + height),
	])
	draw_colored_polygon(points, color)


func _draw_arena_pads() -> void:
	for i in range(4):
		var lane_center := i * LANE_WIDTH + LANE_WIDTH / 2.0
		var center := Vector2(lane_center + 14.0, GROUND_Y + 12.0)
		_draw_ellipse(center, 130.0, 22.0, Color(DIRT.r, DIRT.g, DIRT.b, 0.5))
		_draw_ellipse_ring(center, 130.0, 22.0, Color(OUTLINE.r, OUTLINE.g, OUTLINE.b, 0.2), 2.0)


func _draw_stacks() -> void:
	for i in range(4):
		var lane_center := i * LANE_WIDTH + LANE_WIDTH / 2.0
		var stack_x := lane_center + STACK_OFFSET_X
		var shake := _stack_shake[i]
		if shake > 0.0:
			stack_x += sin(_clock * 90.0 + float(i)) * shake * 3.0

		var color: Color = COLORS[i % COLORS.size()]
		var blocks := _last_blocks[i]

		_draw_ellipse(Vector2(stack_x, GROUND_Y + 6.0), 44.0, 9.0, Color(0.0, 0.0, 0.0, 0.18))
		draw_rect(Rect2(stack_x - 42.0, GROUND_Y - 4.0, 84.0, 12.0), DIRT_DARK)
		draw_rect(Rect2(stack_x - 36.0, GROUND_Y - 2.0, 72.0, 5.0), Color(color.r, color.g, color.b, 0.9))
		draw_rect(Rect2(stack_x - 42.0, GROUND_Y - 4.0, 84.0, 12.0), OUTLINE, false, 2.0)

		for block in range(blocks):
			var y := GROUND_Y - float(block + 1) * BLOCK_HEIGHT
			var rect := Rect2(stack_x - STACK_WIDTH / 2.0, y, STACK_WIDTH, BLOCK_HEIGHT - 2.0)
			draw_rect(rect, BLOCK_BODY)
			draw_rect(Rect2(rect.position.x + 4.0, rect.position.y + 3.0, rect.size.x - 8.0, 4.0), BLOCK_LIGHT)
			draw_rect(
				Rect2(rect.position.x + 6.0, rect.position.y + rect.size.y - 6.0, rect.size.x - 12.0, 3.0),
				Color(color.r, color.g, color.b, 0.85)
			)
			draw_rect(rect, OUTLINE, false, 2.0)
			# Small cactus spines on both sides.
			var spine_y := rect.position.y + rect.size.y * 0.5
			draw_line(Vector2(rect.position.x, spine_y), Vector2(rect.position.x - 6.0, spine_y + 3.0), BLOCK_DARK, 2.0)
			draw_line(
				Vector2(rect.position.x + rect.size.x, spine_y),
				Vector2(rect.position.x + rect.size.x + 6.0, spine_y + 3.0),
				BLOCK_DARK,
				2.0
			)

		if blocks > 0:
			_draw_stack_face(Vector2(stack_x, GROUND_Y - float(blocks) * BLOCK_HEIGHT))


func _draw_stack_face(position: Vector2) -> void:
	var eye_y := position.y + BLOCK_HEIGHT * 0.45
	var eye_offset := 11.0
	for side in [-1.0, 1.0]:
		var eye := Vector2(position.x + side * eye_offset, eye_y)
		draw_circle(eye, 4.5, Color(1.0, 1.0, 1.0, 0.95))
		draw_circle(eye, 2.0, OUTLINE)
		draw_line(
			Vector2(position.x + side * 18.0, eye_y - 8.0),
			Vector2(position.x + side * 5.0, eye_y - 4.0),
			OUTLINE,
			2.0
		)
	draw_line(Vector2(position.x - 7.0, eye_y + 10.0), Vector2(position.x + 7.0, eye_y + 10.0), OUTLINE, 2.0)


func _draw_progress_bars() -> void:
	var scores: Array = state.get("scores", [])
	var target := maxi(int(state.get("pressesToWin", DEFAULT_PRESSES_TO_WIN)), 1)

	for i in range(4):
		var lane_center := i * LANE_WIDTH + LANE_WIDTH / 2.0
		var width := 200.0
		var x := lane_center - width / 2.0
		var y := GROUND_Y + 28.0
		draw_rect(Rect2(x, y, width, 10.0), Color(OUTLINE.r, OUTLINE.g, OUTLINE.b, 0.35))

		var score := int(scores[i]) if i < scores.size() else 0
		var fill := clampf(float(score) / float(target), 0.0, 1.0)
		if fill > 0.0:
			draw_rect(Rect2(x, y, width * fill, 10.0), COLORS[i % COLORS.size()])
		draw_rect(Rect2(x, y, width, 10.0), OUTLINE, false, 2.0)


func _draw_effects() -> void:
	for effect in _effects:
		var age := float(effect["age"])
		var life := float(effect["life"])
		var t := clampf(age / life, 0.0, 1.0)
		var kind := str(effect.get("type", ""))

		match kind:
			"hit":
				_draw_hit_effect(effect, t)
			"break":
				_draw_break_effect(effect, t)
			"block":
				_draw_block_effect(effect, age, t)
			_:
				pass


func _draw_hit_effect(effect: Dictionary, t: float) -> void:
	var origin: Vector2 = effect["position"]
	var color: Color = effect["color"]
	var alpha := 1.0 - t
	var radius := 10.0 + 34.0 * t
	for i in range(8):
		var angle := TAU * float(i) / 8.0 + t * 1.5
		var direction := Vector2(cos(angle), sin(angle))
		draw_line(
			origin + direction * 8.0,
			origin + direction * radius,
			Color(color.r, color.g, color.b, alpha),
			3.0,
			true
		)
	draw_arc(origin, radius, 0.0, TAU, 20, Color(1.0, 1.0, 1.0, alpha * 0.7), 2.0, true)


func _draw_break_effect(effect: Dictionary, t: float) -> void:
	var origin: Vector2 = effect["position"]
	var color: Color = effect["color"]
	var alpha := 1.0 - t
	draw_arc(origin, 18.0 + 72.0 * t, 0.0, TAU, 32, Color(color.r, color.g, color.b, alpha), 4.0 * alpha + 1.0, true)
	draw_arc(origin, 10.0 + 40.0 * t, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, alpha * 0.8), 2.0, true)


func _draw_block_effect(effect: Dictionary, age: float, t: float) -> void:
	var origin: Vector2 = effect["position"]
	var velocity: Vector2 = effect["velocity"]
	var color: Color = effect["color"]
	var position := origin + velocity * age + Vector2(0.0, 260.0 * age * age)
	var size := lerpf(22.0, 10.0, t)
	draw_set_transform(position, t * 7.0, Vector2.ONE)
	draw_rect(Rect2(-size / 2.0, -size / 2.0, size, size), Color(color.r, color.g, color.b, 1.0 - t))
	draw_rect(Rect2(-size / 2.0, -size / 2.0, size, size), Color(OUTLINE.r, OUTLINE.g, OUTLINE.b, 1.0 - t), false, 2.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_ellipse(center: Vector2, radius_x: float, radius_y: float, color: Color) -> void:
	draw_colored_polygon(_ellipse_points(center, radius_x, radius_y), color)


func _draw_ellipse_ring(center: Vector2, radius_x: float, radius_y: float, color: Color, width: float) -> void:
	var points := _ellipse_points(center, radius_x, radius_y)
	points.append(points[0])
	draw_polyline(points, color, width)


func _ellipse_points(center: Vector2, radius_x: float, radius_y: float, segments: int = 32) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(segments):
		var angle := TAU * float(i) / float(segments)
		points.append(center + Vector2(cos(angle) * radius_x, sin(angle) * radius_y))
	return points


func _draw_cloud(center: Vector2, cloud_scale: float) -> void:
	var color := Color(1, 1, 1, 0.35)
	draw_circle(center, 26.0 * cloud_scale, color)
	draw_circle(center + Vector2(-28.0, 6.0) * cloud_scale, 20.0 * cloud_scale, color)
	draw_circle(center + Vector2(30.0, 6.0) * cloud_scale, 22.0 * cloud_scale, color)
	draw_circle(center + Vector2(2.0, -12.0) * cloud_scale, 20.0 * cloud_scale, color)
