extends Node2D

# Client-side view for the server-authoritative ButtonMashSession. It only
# draws snapshots and forwards the local player's presses.

signal input_requested(player_number: int, input: Dictionary)

const CELL_WIDTH := 16
const CELL_HEIGHT := 16

@onready var triangle: TextureRect = $Controller/Triangle
@onready var circle: TextureRect = $Controller/Circle
@onready var square: TextureRect = $Controller/Square
@onready var cross: TextureRect = $Controller/Cross

@onready var timer_label: Label = $TimerLabel
@onready var player_label: Label = $PlayerLabel
@onready var score_label: Label = $ScoreLabel
@onready var leaderboard: Label = $Leaderboard

var board_players: Array = []
var local_player_number := 0
var state: Dictionary = {}

# Sprite sheet
var button_texture: Texture2D = preload("res://assets/glyphs/controller_ps.png")

var triangle_normal: AtlasTexture
var triangle_highlight: AtlasTexture

var square_normal: AtlasTexture
var square_highlight: AtlasTexture

var cross_normal: AtlasTexture
var cross_highlight: AtlasTexture

var circle_normal: AtlasTexture
var circle_highlight: AtlasTexture


func configure_players(players_from_board: Array, online_player_number: int = 0) -> void:
	board_players = players_from_board
	local_player_number = online_player_number


func _ready() -> void:
	setup_buttons()

	# Position the buttons around the controller center.
	triangle.position = Vector2(-8, -34)
	square.position = Vector2(-34, -8)
	circle.position = Vector2(18, -8)
	cross.position = Vector2(-8, 18)

	$Controller.position = get_viewport_rect().size / 2

	timer_label.position = Vector2(500, 40)
	player_label.position = Vector2(500, 80)
	score_label.position = Vector2(500, 120)
	leaderboard.position = Vector2(950, 200)

	timer_label.text = ""
	player_label.text = ""
	score_label.text = ""
	leaderboard.text = ""


func setup_buttons() -> void:
	triangle_normal = get_button_sprite(1, 1)
	triangle_highlight = get_button_sprite(1, 4)

	square_normal = get_button_sprite(3, 1)
	square_highlight = get_button_sprite(3, 4)

	cross_normal = get_button_sprite(5, 1)
	cross_highlight = get_button_sprite(5, 4)

	circle_normal = get_button_sprite(7, 1)
	circle_highlight = get_button_sprite(7, 4)

	_clear_button_highlight()


func get_button_sprite(row: int, column: int) -> AtlasTexture:
	var sprite := AtlasTexture.new()
	sprite.atlas = button_texture

	sprite.region = Rect2(
		(column - 1) * CELL_WIDTH,
		(row - 1) * CELL_HEIGHT,
		CELL_WIDTH,
		CELL_HEIGHT
	)

	return sprite


func apply_state(snapshot: Dictionary) -> void:
	state = snapshot

	var phase := str(state.get("phase", ""))
	var current := int(state.get("currentPlayer", 0))
	var current_number := current + 1
	var scores: Array = state.get("scores", [])
	var sequence: Array = state.get("sequence", [])
	var sequence_index := int(state.get("sequenceIndex", 0))
	var time_left := float(state.get("timeLeft", 0.0))

	if phase == "finished":
		timer_label.text = ""
		player_label.text = "Game Over"
		score_label.text = ""
		_clear_button_highlight()
		return

	if phase == "ready":
		timer_label.text = "Ready: %d" % ceili(maxf(time_left, 0.0))
		player_label.text = "%s's Turn" % _player_name(current_number)
		score_label.text = ""
		_clear_button_highlight()
	else:
		timer_label.text = "Time: %.1f" % maxf(time_left, 0.0)
		player_label.text = "Your Turn" if _controls_player(current_number) else "%s's Turn" % _player_name(current_number)
		var score := int(scores[current]) if current >= 0 and current < scores.size() else 0
		score_label.text = "Score: %d" % score
		_show_button(sequence, sequence_index)

	_update_leaderboard(scores)


func show_results(results: Array) -> void:
	timer_label.text = ""
	player_label.text = "Game Over"
	score_label.text = ""
	_clear_button_highlight()

	var lines: PackedStringArray = ["LEADERBOARD", ""]
	var rank := 1
	for result in results:
		var player_number := int(result.get("player_number", 0))
		var name := str(result.get("player_name", _player_name(player_number)))
		var score := int(result.get("score", 0))
		var coins := int(result.get("coins", 0))
		lines.append("%d. %s  -  %d points  (+%d coins)" % [rank, name, score, coins])
		rank += 1
	leaderboard.text = "\n".join(lines)


func _input(event: InputEvent) -> void:
	if str(state.get("phase", "")) != "playing":
		return

	var current_number := int(state.get("currentPlayer", 0)) + 1
	if not _controls_player(current_number):
		return

	var button := ""
	if event.is_action_pressed("move_up") or _is_arrow_key(event, KEY_UP):
		button = "triangle"
	elif event.is_action_pressed("move_right") or _is_arrow_key(event, KEY_RIGHT):
		button = "circle"
	elif event.is_action_pressed("move_down") or _is_arrow_key(event, KEY_DOWN):
		button = "cross"
	elif event.is_action_pressed("move_left") or _is_arrow_key(event, KEY_LEFT):
		button = "square"

	if button != "":
		input_requested.emit(current_number, {"button": button})
		get_viewport().set_input_as_handled()


func _is_arrow_key(event: InputEvent, keycode: int) -> bool:
	return event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == keycode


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


func _update_leaderboard(scores: Array) -> void:
	var infos: Array = state.get("players", [])
	var lines: PackedStringArray = []
	for i in range(infos.size()):
		var name := str(infos[i].get("playerName", "Player %d" % (i + 1)))
		var score := int(scores[i]) if i < scores.size() else 0
		lines.append("%s: %d" % [name, score])
	leaderboard.text = "\n".join(lines)


func _show_button(sequence: Array, index: int) -> void:
	_clear_button_highlight()
	if sequence.is_empty():
		return

	var button := str(sequence[index % sequence.size()])
	match button:
		"triangle":
			triangle.texture = triangle_highlight
		"circle":
			circle.texture = circle_highlight
		"square":
			square.texture = square_highlight
		"cross":
			cross.texture = cross_highlight


func _clear_button_highlight() -> void:
	triangle.texture = triangle_normal
	circle.texture = circle_normal
	square.texture = square_normal
	cross.texture = cross_normal
