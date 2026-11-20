extends Node

# Client state, turn input and board animation. GameSession owns the rules.
const PATH_ARROW_SCENE = preload("res://scenes/path_arrow.tscn")

var board
var camera: Camera2D
var ui
var request: Callable
var can_roll: Callable
var path_selected: Callable
var waiting_for_custom_dice := false
var _arrows: Array = []

var players: Array = []
var current_player := 0
var current_turn := 1
var max_turns := 20
var dice_roll := 0
var star_space_id := 4
var bank_coins := 0
var online_mode := false
var online_local_player_number := 0
var game_over_state := false
var camera_focus_enabled := true
var _focus_tween: Tween
var _moving_player: Node2D
var state: Dictionary = {}


func setup(board_ref, camera_ref, ui_ref) -> void:
	board = board_ref
	camera = camera_ref
	ui = ui_ref
	ui.custom_dice_confirmed.connect(_on_custom_dice_confirmed)
	path_selected = func(space_id):
		request.call({"type": "choose_path", "spaceId": space_id})


func _process(_delta: float) -> void:
	if camera_focus_enabled and is_instance_valid(_moving_player):
		camera.position = _moving_player.position


func create_players(parent: Node, player_types: Array, player_names: Array, character_ids: Array, bot_difficulties: Array):
	var colors = [
		Color.YELLOW,
		Color.RED,
		Color.DODGER_BLUE,
		Color.GREEN
	]

	var player_scene = preload("res://scenes/player.tscn")

	for i in range(GameProtocol.PLAYER_COUNT):
		var player = player_scene.instantiate()

		player.player_color = colors[i]
		player.player_number = i + 1
		player.character_id = clampi(int(character_ids[i]), 1, 12)
		player.is_bot = player_types[i]
		player.bot_difficulty = clampi(int(bot_difficulties[i]), 0, 2)
		player.player_name = player_names[i]
		parent.add_child(player)
		player.space_id = 0
		player.setup()
		player.queue_redraw()

		players.append(player)


func apply_state(snapshot: Dictionary, local_user_id: String = "") -> void:
	state = snapshot.duplicate(true)
	for remote in state.get("players", []):
		var index := int(remote.get("playerNumber", 0)) - 1
		if index < 0 or index >= players.size():
			continue
		var player = players[index]
		player.player_name = str(remote.get("playerName", player.player_name))
		var character := clampi(int(remote.get("characterId", player.character_id)), 1, 12)
		if player.character_id != character:
			player.character_id = character
			player.setup()
		player.is_bot = bool(remote.get("isBot", false))
		player.bot_difficulty = int(remote.get("botDifficulty", 1))
		player.coins = int(remote.get("coins", 0))
		player.stars = int(remote.get("stars", 0))
		player.space_id = int(remote.get("spaceId", 0))
		player.items.clear()
		for item in remote.get("items", []):
			player.items.append(str(item))
		player.queue_redraw()
		if local_user_id != "" and remote.get("userId", "") == local_user_id:
			online_local_player_number = index + 1
	current_player = clampi(int(state.get("currentPlayer", 0)), 0, players.size() - 1)
	current_turn = int(state.get("currentTurn", 1))
	max_turns = int(state.get("maxTurns", max_turns))
	star_space_id = int(state.get("starSpaceId", star_space_id))
	bank_coins = int(state.get("bankCoins", bank_coins))
	game_over_state = bool(state.get("gameOver", false))


func input_slot_for(player_number: int) -> int:
	return GameInput.slot_for_player(player_number, players, online_local_player_number if online_mode else 0)


func controls_player(player_number: int) -> bool:
	if player_number < 1 or player_number > players.size():
		return false
	if online_mode:
		return player_number == online_local_player_number and NetworkManager.is_online
	return not players[player_number - 1].is_bot


func current_player_state() -> Dictionary:
	var remote: Array = state.get("players", [])
	return remote[current_player] if current_player < remote.size() else {}


func take_turn():
	if not can_roll.call():
		return
	if current_player_state().get("pendingDiceMode", "") == "custom":
		waiting_for_custom_dice = true
		ui.show_custom_dice_prompt(1)
	else:
		request.call({"type": "roll_dice"})


func _on_custom_dice_confirmed(value: int):
	if not waiting_for_custom_dice or not can_roll.call():
		return
	waiting_for_custom_dice = false
	ui.hide_custom_dice_prompt()
	request.call({"type": "roll_dice", "customValue": value})


func move_player_along_spaces(player, space_ids: Array):
	for space_id in space_ids:
		if not await move_player_to_space(player, int(space_id)):
			return


func move_player_to_space(player, space_id: int) -> bool:
	var next_space = board.get_space_by_id(space_id)
	if next_space == null:
		return false
	# Local and remote moves share one camera-following walk implementation.
	_moving_player = player
	await player.move_to_space(board.get_space_position(next_space), 0.35)
	_moving_player = null
	player.space_id = space_id
	dice_roll = max(0, dice_roll - 1)
	ui.set_dice_remaining(dice_roll)
	update_player_positions()
	await focus_on_player(player)
	await get_tree().create_timer(0.05).timeout
	return true


func show_paths(player_number: int, options: Array, interactive: bool) -> void:
	clear_paths()
	var player = players[player_number - 1]
	var space = board.get_space_by_id(player.space_id)
	if space == null:
		return
	var start: Vector2 = board.get_space_position(space)
	for option in options:
		var next_space = board.get_space_by_id(int(option))
		if next_space == null:
			continue
		var end: Vector2 = board.get_space_position(next_space)
		var arrow = PATH_ARROW_SCENE.instantiate()
		arrow.setup(int(option), end - start, interactive)
		board.add_child(arrow)
		arrow.position = (start + end) / 2.0 - arrow.size / 2.0
		if interactive:
			arrow.path_selected.connect(_on_path_selected)
		_arrows.append(arrow)
	if interactive and not _arrows.is_empty():
		_arrows[0].grab_focus()


func _on_path_selected(space_id: int) -> void:
	clear_paths()
	path_selected.call(space_id)


func clear_paths() -> void:
	for arrow in _arrows:
		if is_instance_valid(arrow):
			arrow.queue_free()
	_arrows.clear()


# Spreads players that share a space around the tile center.
func update_player_positions():
	var players_by_space := {}
	for player in players:
		if not players_by_space.has(player.space_id):
			players_by_space[player.space_id] = []
		players_by_space[player.space_id].append(player)

	for space_id in players_by_space:
		var space = board.get_space_by_id(space_id)
		if space == null:
			continue
		var players_here = players_by_space[space_id]
		var position_on_board: Vector2 = board.get_space_position(space)
		for i in range(players_here.size()):
			var offset := get_group_offset(i, players_here.size())
			players_here[i].position = position_on_board + offset


func get_group_offset(index: int, count: int) -> Vector2:
	if count == 1:
		return Vector2.ZERO
	if count == 2:
		return [Vector2(-22, 0), Vector2(22, 0)][index]
	if count == 3:
		return [Vector2(0, -25), Vector2(-22, 18), Vector2(22, 18)][index]
	if count == 4:
		return [Vector2(-22, -22), Vector2(22, -22), Vector2(-22, 22), Vector2(22, 22)][index]
	var angle = (TAU / count) * index
	return Vector2(cos(angle), sin(angle)) * 25.0


func focus_on_player(player):
	if not camera_focus_enabled:
		return
	if _focus_tween != null and _focus_tween.is_valid():
		_focus_tween.kill()
	_focus_tween = create_tween()
	_focus_tween.tween_property(camera, "position", player.position, 0.1)
	await get_tree().create_timer(0.1).timeout


func set_camera_focus_enabled(enabled: bool) -> void:
	camera_focus_enabled = enabled
	if not enabled and _focus_tween != null:
		if _focus_tween.is_valid():
			_focus_tween.kill()
		_focus_tween = null
