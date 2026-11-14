extends Node
class_name LocalTransport

signal event_received(event: Dictionary)
var session: GameSession


func setup(configs: Array, max_turns: int = 20, map_id: String = MapCatalog.DEFAULT_MAP_ID) -> void:
	session = GameSession.new()
	session.set_map(map_id)
	session.max_turns = clampi(max_turns, 1, 99)
	GameProtocol.connect_session(session, func(event): event_received.emit(event))
	session.start_game(configs)


func send_request(message: Dictionary, player_number: int) -> void:
	GameProtocol.dispatch_request(session, player_number, message)


func tick(delta: float) -> void:
	if session:
		session.tick(delta)


func _exit_tree() -> void:
	if is_instance_valid(session):
		session.free()
