extends Node
class_name LocalTransport

signal event_received(event: Dictionary)

var session: GameSession
var _player_configs: Array = []


func setup(configs: Array) -> void:
	_player_configs = configs
	session = GameSession.new()
	session.start_game(configs)

	session.state_changed.connect(func(): event_received.emit({"type": "state_changed", "state": session.to_state_dict()}))
	session.dice_rolled.connect(func(pn, result, kind, parts): event_received.emit({"type": "dice_rolled", "playerNumber": pn, "result": result, "kind": kind, "parts": parts}))
	session.player_moved.connect(func(pn, spaces, finished): event_received.emit({"type": "player_moved", "playerNumber": pn, "spacesVisited": spaces, "finished": finished}))
	session.path_choice_required.connect(func(pn, options): event_received.emit({"type": "path_choice_required", "playerNumber": pn, "options": options}))
	session.encounter_required.connect(func(pn, encounter): event_received.emit({"type": "encounter_required", "playerNumber": pn, "encounter": encounter}))
	session.event_message.connect(func(msg): event_received.emit({"type": "event_message", "message": msg}))
	session.turn_changed.connect(func(pn, turn): event_received.emit({"type": "turn_changed", "currentPlayer": pn, "currentTurn": turn}))
	session.game_over.connect(func(players): event_received.emit({"type": "game_over", "players": players}))
	session.players_updated.connect(func(): event_received.emit({"type": "players_updated"}))
	session.minigame_started.connect(func(name, state): event_received.emit({"type": "minigame_started", "minigame": name, "state": state}))
	session.minigame_state_updated.connect(func(state): event_received.emit({"type": "minigame_state_updated", "state": state}))
	session.minigame_finished.connect(func(results): event_received.emit({"type": "minigame_finished", "results": results}))


func request_roll(player_number: int) -> void:
	session.request_roll(player_number)


func request_move(player_number: int) -> void:
	session.request_move(player_number)


func request_choose_path(player_number: int, space_id: int) -> void:
	session.request_choose_path(player_number, space_id)


func request_use_item(player_number: int, item_name: String) -> void:
	session.request_use_item(player_number, item_name)


func request_buy_item(player_number: int, item_name: String) -> void:
	session.request_buy_item(player_number, item_name)


func request_leave_shop(player_number: int) -> void:
	session.request_leave_shop(player_number)


func request_buy_star(player_number: int) -> void:
	session.request_buy_star(player_number)


func request_leave_star(player_number: int) -> void:
	session.request_leave_star(player_number)


func request_end_turn(player_number: int) -> void:
	session.request_end_turn(player_number)


func start_minigame(name: String = "coin_scramble") -> void:
	if session and session.has_method("start_minigame"):
		session.start_minigame(name)


func request_minigame_input(player_number: int, input: Dictionary) -> void:
	if session and session.has_method("request_minigame_input"):
		session.request_minigame_input(player_number, input)


func tick(delta: float) -> void:
	if session:
		session.tick(delta)
