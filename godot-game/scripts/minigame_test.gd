extends Node

# Offline minigame harness for testing. Runs an authoritative MinigameSession and
# the matching client scene locally, wiring state/input like main.gd does.

var _session: MinigameSession
var _minigame: Node
var _returning := false
var _return_time_left := -1.0

const BOT_NAMES := ["Easy Bot", "Normal Bot", "Hard Bot"]
const TEST_CHARACTER_IDS := [1, 4, 5, 6]


func _ready() -> void:
	var pause := preload("res://scenes/pause_menu.tscn").instantiate()
	pause.name = "PauseMenu"
	add_child(pause)
	pause.exit_requested.connect(_go_back)
	var minigame_id := str(get_tree().get_meta("test_minigame_id", "")) if get_tree().has_meta("test_minigame_id") else ""
	if minigame_id.is_empty():
		_go_back()
		return

	var script := MinigameCatalog.session_script(minigame_id)
	var scene := MinigameCatalog.scene(minigame_id)
	if script == null or scene == null:
		push_error("Unknown test minigame: %s" % minigame_id)
		_go_back()
		return

	var configs: Array = []
	for i in range(4):
		var is_bot := i >= 1
		var bot_difficulty := clampi(i - 1, 0, 2)
		var player_name: String = BOT_NAMES[bot_difficulty] if is_bot else "Player %d" % (i + 1)
		configs.append({
			"name": player_name,
			"characterId": TEST_CHARACTER_IDS[i],
			"isBot": is_bot,
			"botDifficulty": bot_difficulty,
			"playerNumber": i + 1,
			"playerName": player_name,
		})

	_session = script.new() as MinigameSession
	_session.state_updated.connect(_on_state_updated)
	_session.finished.connect(_on_finished)
	_session.start(configs, GameRNG.new())

	_minigame = scene.instantiate()
	var board_players: Array = []
	for i in range(4):
		var p := PlayerState.new()
		p.player_number = i + 1
		p.player_name = BOT_NAMES[i - 1] if i >= 1 else "Player %d" % (i + 1)
		p.character_id = TEST_CHARACTER_IDS[i]
		p.is_bot = i >= 1
		p.bot_difficulty = clampi(i - 1, 0, 2)
		board_players.append(p)
	if _minigame.has_method("configure_players"):
		_minigame.configure_players(board_players, 1)
	if _minigame.has_signal("input_requested"):
		_minigame.input_requested.connect(_on_input_requested)
	add_child(_minigame)
	if _minigame.has_method("apply_state"):
		_minigame.apply_state(_session.to_state_dict())


func _process(delta: float) -> void:
	if _session != null and not _returning:
		_session.tick(delta)
	if _returning:
		_return_time_left -= delta
		if _return_time_left <= 0.0:
			_go_back()


func _on_state_updated(state: Dictionary) -> void:
	if is_instance_valid(_minigame) and _minigame.has_method("apply_state"):
		_minigame.apply_state(state)


func _on_finished(results: Array) -> void:
	if _returning:
		return
	_returning = true
	_return_time_left = MinigameUI.RESULTS_DURATION
	if is_instance_valid(_minigame) and _minigame.has_method("show_results"):
		_minigame.show_results(results)


func _on_input_requested(player_number: int, input: Dictionary) -> void:
	if _session == null:
		return
	_session.apply_input(player_number - 1, input)


func _go_back() -> void:
	get_tree().change_scene_to_file("res://scenes/minigames.tscn")


func input_controls() -> Array[Control]:
	return []
