extends MinigameView

# Client view for Minesweeper. The session remains authoritative; this only
# interpolates snapshots, sends 2D input and draws the arena.

const MINESWEEPER_PLAYER_SCENE = preload("res://scenes/minigames/minesweeper_player.tscn")

const INPUT_INTERVAL := 1.0 / 30.0
const DISPLAY_SMOOTHING := 24.0
const DISPLAY_SNAP_DISTANCE_SQUARED := 400.0 * 400.0
const SCREEN_SIZE := Vector2(1152.0, 648.0)

const ARENA_LEFT := 180.0
const ARENA_RIGHT := 1020.0
const ARENA_TOP := 210.0
const ARENA_BOTTOM := 520.0
const FALL_X := ARENA_LEFT - 22.0

const SKY_TOP := Color(0.05, 0.11, 0.22)
const SKY_BOTTOM := Color(0.16, 0.34, 0.54)
const MOUNTAIN_FAR := Color(0.12, 0.25, 0.4)
const MOUNTAIN_NEAR := Color(0.08, 0.18, 0.31)
const SNOW := Color(1, 1, 1, 0.5)
const ICE := Color(0.76, 0.92, 0.98)
const ICE_DARK := Color(0.45, 0.72, 0.86)
const ICE_EDGE := Color(0.24, 0.52, 0.68)
const DANGER := Color(0.9, 0.22, 0.27)
const DANGER_DARK := Color(0.45, 0.07, 0.11)
const SHADOW := Color(0.02, 0.06, 0.1, 0.32)
const HEAVY_DEBRIS := Color(0.33, 0.37, 0.46)
const HEAVY_EDGE := Color(0.14, 0.17, 0.23)
const LIGHT_DEBRIS := Color(0.94, 0.97, 1)
const LIGHT_EDGE := Color(0.35, 0.55, 0.68)

var _input_elapsed := 0.0
var _display_positions: Array[Vector2] = []
var _display_ready := false
var _push_players: Array[Node2D] = []
var _death_played: Array[bool] = []


func _ready() -> void:
	_init_minigame_view("move")


func _process(delta: float) -> void:
	_update_display(delta)
	queue_redraw()
	if bool(state.get("gameOver", false)):
		return

	_input_elapsed += delta
	if _input_elapsed < INPUT_INTERVAL:
		return
	_input_elapsed = 0.0

	for player in board_players:
		if player.is_bot or (local_player_number != 0 and player.player_number != local_player_number):
			continue
		var slot := _slot_for(player.player_number)
		var direction := GameInput.direction(slot)
		input_requested.emit(player.player_number, {"x": direction.x, "y": direction.y})


func apply_state(snapshot: Dictionary) -> void:
	state = snapshot
	_ensure_player_nodes()
	_update_ui()
	queue_redraw()


func show_results(results: Array) -> void:
	state["gameOver"] = true
	var status := get_node_or_null("UI/StatusLabel") as Label
	if status != null:
		status.text = ""
	MinigameUI.show_results(self, "Minesweeper", results)


func _ensure_player_nodes() -> void:
	var entries: Array = state.get("players", [])

	while _push_players.size() < entries.size():
		var index := _push_players.size()
		var entry: Dictionary = entries[index]
		var player_node = MINESWEEPER_PLAYER_SCENE.instantiate()
		$Players.add_child(player_node)
		var character_id := _character_id_for(index, entry)
		player_node.setup(character_id)
		player_node.z_index = 1
		_push_players.append(player_node)
		_death_played.append(false)
		_place_player_node(player_node, index, entry)

	for i in range(entries.size()):
		var character_id := _character_id_for(i, entries[i])
		if _push_players[i].character_id != character_id:
			_push_players[i].setup(character_id)
			_death_played[i] = false


func _place_player_node(player_node: Node2D, _index: int, entry: Dictionary) -> void:
	player_node.position = Vector2(float(entry.get("x", ARENA_RIGHT)), float(entry.get("y", 360.0)))


func _update_display(delta: float) -> void:
	var entries: Array = state.get("players", [])
	if entries.is_empty():
		return

	if not _display_ready:
		_snap_display(entries)
		return

	while _display_positions.size() < entries.size():
		_display_positions.append(Vector2.ZERO)

	var weight := 1.0 - exp(-DISPLAY_SMOOTHING * delta)
	for i in range(entries.size()):
		var p: Dictionary = entries[i]
		var target := Vector2(float(p.get("x", ARENA_RIGHT)), float(p.get("y", 360.0)))
		if _display_positions[i].distance_squared_to(target) > DISPLAY_SNAP_DISTANCE_SQUARED:
			_display_positions[i] = target
		else:
			_display_positions[i] = _display_positions[i].lerp(target, weight)

	_sync_player_nodes(entries)


func _snap_display(entries: Array) -> void:
	_display_positions.clear()
	for p in entries:
		_display_positions.append(Vector2(float(p.get("x", ARENA_RIGHT)), float(p.get("y", 360.0))))
	_display_ready = true
	_sync_player_nodes(entries)


func _sync_player_nodes(entries: Array) -> void:
	for i in range(_push_players.size()):
		var node := _push_players[i]
		if i >= entries.size():
			node.visible = false
			continue

		node.visible = true
		var p: Dictionary = entries[i]
		if i < _display_positions.size():
			node.position = _display_positions[i]
		else:
			node.position = Vector2(float(p.get("x", ARENA_RIGHT)), float(p.get("y", 360.0)))

		var sprite := node.get_node("AnimatedSprite2D") as AnimatedSprite2D
		var alive := bool(p.get("alive", true))
		if alive:
			_death_played[i] = false
			var vx := float(p.get("vx", 0.0))
			var vy := float(p.get("vy", 0.0))
			if absf(vx) > 8.0 or absf(vy) > 8.0:
				node.play_run()
				if absf(vx) > 8.0:
					sprite.flip_h = vx < 0.0
			else:
				node.play_idle()
		elif not _death_played[i]:
			_death_played[i] = true
			node.play_death()
			sprite.flip_h = false


func _update_ui() -> void:
	var status := get_node_or_null("UI/StatusLabel") as Label
	if status == null:
		return

	if bool(state.get("gameOver", false)):
		status.text = ""
		return

	if str(state.get("phase", "")) == "ready":
		status.text = "Get ready!"
		return

	var alive := 0
	for p in state.get("players", []):
		if bool(p.get("alive", true)):
			alive += 1
	var intensity := int(roundf(float(state.get("intensity", 0.0)) * 100.0))
	status.text = "Alive: %d    Intensity: %d%%" % [alive, intensity]


func _draw() -> void:
	_draw_background()
	_draw_snow()
	_draw_arena()
	_draw_player_shadows()
	_draw_debris()
	_draw_spawn_arrows()


func _draw_background() -> void:
	draw_rect(Rect2(Vector2.ZERO, SCREEN_SIZE), SKY_TOP)
	draw_rect(Rect2(0.0, 280.0, SCREEN_SIZE.x, SCREEN_SIZE.y - 280.0), SKY_BOTTOM)

	var far_mountains := PackedVector2Array([
		Vector2(0, 330), Vector2(130, 190), Vector2(250, 300),
		Vector2(420, 150), Vector2(600, 310), Vector2(790, 175),
		Vector2(960, 320), Vector2(1152, 205), Vector2(1152, 648), Vector2(0, 648),
	])
	draw_polygon(far_mountains, _fill_colors(far_mountains.size(), MOUNTAIN_FAR))

	var near_mountains := PackedVector2Array([
		Vector2(0, 410), Vector2(180, 285), Vector2(340, 400),
		Vector2(540, 260), Vector2(720, 410), Vector2(910, 280),
		Vector2(1152, 430), Vector2(1152, 648), Vector2(0, 648),
	])
	draw_polygon(near_mountains, _fill_colors(near_mountains.size(), MOUNTAIN_NEAR))


func _draw_snow() -> void:
	var t := float(state.get("elapsedSteps", 0)) / 60.0
	for i in range(54):
		var x := fmod(float(i) * 149.0 + t * (14.0 + float(i % 4) * 7.0), 1200.0) - 24.0
		var y := fmod(float(i) * 97.0 + t * (10.0 + float(i % 3) * 5.0), 700.0) - 26.0
		draw_circle(Vector2(x, y), 1.4 + float(i % 3) * 0.55, SNOW)


func _draw_arena() -> void:
	var arena_size := Vector2(ARENA_RIGHT - ARENA_LEFT, ARENA_BOTTOM - ARENA_TOP)
	draw_rect(Rect2(ARENA_LEFT + 8.0, ARENA_TOP + 16.0, arena_size.x, arena_size.y), SHADOW)

	draw_rect(Rect2(ARENA_LEFT - 4.0, ARENA_TOP - 4.0, arena_size.x + 8.0, arena_size.y + 8.0), ICE_EDGE)
	draw_rect(Rect2(ARENA_LEFT, ARENA_TOP, arena_size.x, arena_size.y), ICE)
	draw_rect(Rect2(ARENA_LEFT, ARENA_TOP, arena_size.x, 10.0), Color(0.93, 0.99, 1.0))
	draw_rect(Rect2(ARENA_LEFT, ARENA_BOTTOM - 8.0, arena_size.x, 8.0), ICE_DARK)

	for row in [250.0, 330.0, 410.0, 490.0]:
		draw_line(Vector2(ARENA_LEFT + 14.0, row), Vector2(ARENA_RIGHT - 14.0, row), Color(1, 1, 1, 0.45), 2.0)
		draw_line(Vector2(ARENA_LEFT + 14.0, row + 3.0), Vector2(ARENA_RIGHT - 14.0, row + 3.0), ICE_DARK, 1.0)

	for i in range(9):
		var y := ARENA_TOP + float(i) * 34.0 + float(i % 2) * 9.0
		draw_line(
			Vector2(ARENA_LEFT + 220.0 + float(i % 3) * 130.0, y),
			Vector2(ARENA_LEFT + 270.0 + float(i % 3) * 130.0, y + 12.0),
			Color(1, 1, 1, 0.35),
			1.0
		)

	draw_rect(Rect2(FALL_X - 26.0, ARENA_TOP - 4.0, 26.0, arena_size.y + 8.0), DANGER_DARK)
	for i in range(10):
		var y := ARENA_TOP + float(i) * 32.0
		draw_line(Vector2(FALL_X - 24.0, y + 22.0), Vector2(ARENA_LEFT + 8.0, y), DANGER, 5.0)
	draw_rect(Rect2(ARENA_LEFT - 6.0, ARENA_TOP - 4.0, 6.0, arena_size.y + 8.0), DANGER)


func _draw_player_shadows() -> void:
	if _display_positions.is_empty():
		for p in state.get("players", []):
			_draw_shadow(Vector2(float(p.get("x", 0.0)), float(p.get("y", 0.0))))
		return
	for position in _display_positions:
		_draw_shadow(position)


func _fill_colors(count: int, color: Color) -> PackedColorArray:
	var colors := PackedColorArray()
	for _i in range(count):
		colors.append(color)
	return colors


func _draw_shadow(position: Vector2) -> void:
	draw_circle(position + Vector2(2.0, 19.0), 17.0, SHADOW)


func _draw_debris() -> void:
	for obstacle in state.get("obstacles", []):
		var o: Dictionary = obstacle
		var center := Vector2(float(o.get("x", 0.0)), float(o.get("y", 0.0)))
		var radius := float(o.get("radius", 15.0))
		var heavy := int(o.get("kind", 0)) == 1
		var body := HEAVY_DEBRIS if heavy else LIGHT_DEBRIS
		var edge := HEAVY_EDGE if heavy else LIGHT_EDGE

		draw_circle(center + Vector2(3.0, 5.0), radius, SHADOW)
		draw_circle(center, radius, body)

		if heavy:
			for spike in range(7):
				var angle := TAU * float(spike) / 7.0
				var direction := Vector2(cos(angle), sin(angle))
				draw_line(center + direction * radius * 0.75, center + direction * radius * 1.35, edge, 3.0)
		else:
			draw_circle(center + Vector2(-radius * 0.32, -radius * 0.36), radius * 0.32, Color(1, 1, 1, 0.9))

		draw_arc(center, radius, 0.0, TAU, 20, edge, 2.0)


func _draw_spawn_arrows() -> void:
	var pulse := 0.35 + 0.15 * sin(float(state.get("elapsedSteps", 0)) * 0.05)
	var arrow_color := Color(1, 1, 1, pulse)
	for arrow in range(4):
		var y := 246.0 + float(arrow) * 82.0
		draw_line(Vector2(ARENA_RIGHT + 118.0, y), Vector2(ARENA_RIGHT + 24.0, y), arrow_color, 4.0)
		draw_line(Vector2(ARENA_RIGHT + 24.0, y), Vector2(ARENA_RIGHT + 46.0, y - 13.0), arrow_color, 4.0)
		draw_line(Vector2(ARENA_RIGHT + 24.0, y), Vector2(ARENA_RIGHT + 46.0, y + 13.0), arrow_color, 4.0)
