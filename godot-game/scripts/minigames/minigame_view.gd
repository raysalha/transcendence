class_name MinigameView extends Node2D

# Shared client-side plumbing for minigame views: player nodes, control
# ownership and camera setup. Sessions remain authoritative.

signal input_requested(player_number: int, input: Dictionary)

const PLAYER_SCENE = preload("res://scenes/player.tscn")
const COLORS := [Color.YELLOW, Color.RED, Color.DODGER_BLUE, Color.GREEN]

var board_players: Array = []
var local_player_number := 0
var state: Dictionary = {}
var _player_nodes: Array[Node2D] = []


func configure_players(players_from_board: Array, online_player_number: int = 0) -> void:
	board_players = players_from_board
	local_player_number = online_player_number


# Center the fixed-size minigame camera on the 1152x648 playfield.
func _init_minigame_view(hint: String) -> void:
	$Players.z_index = 2
	ControlHints.for_minigame(self, board_players, local_player_number, hint)
	if GameInput.touch_enabled:
		for player in board_players:
			if not player.is_bot and _controls_player(player.player_number) and _slot_for(player.player_number) == 1:
				var pad := MinigameTouchPad.new()
				$UI.add_child(pad)
				pad.setup(hint, _touch_active)
				break
	var camera := get_node_or_null("Camera2D") as Camera2D
	if camera != null:
		camera.position = Vector2(576, 324)
		camera.make_current()


func _touch_active() -> bool:
	return (
		not state.is_empty()
		and not state.get("gameOver", false)
		and state.get("phase", "playing") == "playing"
		and float(state.get("readyTimeLeft", 0.0)) <= 0.0
	)


func _ensure_player_nodes() -> void:
	var entries: Array = state.get("players", [])
	while _player_nodes.size() < entries.size():
		var index := _player_nodes.size()
		var entry: Dictionary = entries[index]
		var player_node = PLAYER_SCENE.instantiate()
		player_node.player_number = int(entry.get("player_number", entry.get("playerNumber", index + 1)))
		player_node.character_id = _character_id_for(index, entry)
		player_node.player_name = ""
		player_node.player_color = COLORS[index % COLORS.size()]
		player_node.is_bot = bool(entry.get("isBot", false))
		$Players.add_child(player_node)
		player_node.setup()
		player_node.z_index = 1
		_place_player_node(player_node, index, entry)
		_player_nodes.append(player_node)

	for i in range(entries.size()):
		var character_id := _character_id_for(i, entries[i])
		if _player_nodes[i].character_id != character_id:
			_player_nodes[i].character_id = character_id
			_player_nodes[i].setup()


# Views override this to position each player once its node is created.
func _place_player_node(_player_node: Node2D, _index: int, _entry: Dictionary) -> void:
	pass


func _character_id_for(index: int, entry: Dictionary) -> int:
	if entry.has("characterId"):
		return clampi(int(entry["characterId"]), 1, 12)
	if index < board_players.size():
		return clampi(int(board_players[index].character_id), 1, 12)
	return clampi(index + 1, 1, 12)


func _controls_player(player_number: int) -> bool:
	if local_player_number != 0:
		return local_player_number == player_number
	if player_number < 1 or player_number > board_players.size():
		return false
	return not board_players[player_number - 1].is_bot


func _slot_for(player_number: int) -> int:
	return GameInput.slot_for_player(player_number, board_players, local_player_number)
