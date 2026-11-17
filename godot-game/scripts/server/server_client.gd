extends RefCounted
class_name ServerClient

# The WebSocket upgrade completes during poll(), not accept_stream(). Requests
# and bounded output queues are processed only after the connection opens.
const MAX_PACKET_BYTES := 16 * 1024
const MAX_MESSAGES_PER_SECOND := 120
const ATTACH_TIMEOUT_MS := 5000
const MAX_OUTBOX_MESSAGES := 64

var id: int
var peer: WebSocketPeer
var opened := false
var user_id := "" # Set exactly once, by the trusted Node gateway.
var is_guest := false # Guest accounts can join rooms but cannot host.
var _created_at := Time.get_ticks_msec()
var _rate_started_at := Time.get_ticks_msec()
var _message_count := 0
var _outbox: Array[String] = []


func _init(p_id: int, p_peer: WebSocketPeer) -> void:
	id = p_id
	peer = p_peer


func get_state() -> int:
	return peer.get_ready_state()


func is_open() -> bool:
	return get_state() == WebSocketPeer.STATE_OPEN


func get_close_info() -> String:
	return "code=%d reason=%s" % [peer.get_close_code(), peer.get_close_reason()]


func poll() -> Array[String]:
	peer.poll()

	if not opened and is_open():
		opened = true

	var packets: Array[String] = []
	var now := Time.get_ticks_msec()
	if user_id.is_empty() and now - _created_at > ATTACH_TIMEOUT_MS:
		peer.close(1008, "Authentication required")
		return packets
	if now - _rate_started_at >= 1000:
		_rate_started_at = now
		_message_count = 0
	while is_open() and peer.get_available_packet_count() > 0:
		var packet := peer.get_packet()
		_message_count += 1
		if not peer.was_string_packet():
			peer.close(1003, "Text JSON frames required")
			return []
		if packet.size() > MAX_PACKET_BYTES:
			peer.close(1009, "Message too large")
			return []
		if _message_count > MAX_MESSAGES_PER_SECOND:
			peer.close(1008, "Too many messages")
			return []
		packets.append(packet.get_string_from_utf8())
	return packets


func send(payload: Dictionary) -> void:
	var text := JSON.stringify(payload)
	if get_state() == WebSocketPeer.STATE_CONNECTING:
		if _outbox.size() >= MAX_OUTBOX_MESSAGES:
			peer.close(1008, "Outgoing queue full")
		else:
			_outbox.append(text)
	elif is_open():
		_write(text)


func flush() -> void:
	if not is_open():
		return

	for text in _outbox:
		if not _write(text):
			break
	_outbox.clear()


func _write(text: String) -> bool:
	if peer.send_text(text) != OK:
		peer.close(1013, "Client cannot keep up")
		return false
	return true
