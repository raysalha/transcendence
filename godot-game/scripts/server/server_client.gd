extends RefCounted
class_name ServerClient

# One connected client (a browser, or the Node proxy standing in for one).
#
# `WebSocketPeer.accept_stream()` does NOT finish the WebSocket handshake (for some reasons???).
# The peer stays in STATE_CONNECTING until it is polled and ONLY THEN does it  become STATE_OPEN.
# Sending anything before that fails silently! THANKS GODOT!
# so messages queued while connecting are held in an outbox and flushed once the peer opens.
#
# Everything the client sends arrives as UTF-8 text frames, because the protocol is JSON.

var id: int
var peer: WebSocketPeer

# Set once the handshake completed and the peer reached STATE_OPEN.
var opened := false

var _outbox: Array[String] = []

var user_id: String = "" # Authenticated user id (set by the Node proxy via "attach")


func _init(p_id: int, p_peer: WebSocketPeer) -> void:
	id = p_id
	peer = p_peer


func get_state() -> int:
	return peer.get_ready_state()


func is_open() -> bool:
	return peer.get_ready_state() == WebSocketPeer.STATE_OPEN


func get_close_info() -> String:
	return "code=%d reason=%s" % [peer.get_close_code(), peer.get_close_reason()]


func poll() -> Array[String]:
	peer.poll()

	if not opened and is_open():
		opened = true

	var packets: Array[String] = []
	while peer.get_available_packet_count() > 0:
		packets.append(peer.get_packet().get_string_from_utf8())
	return packets


# If the handshake has not completed yet the message
# is queued and delivered as soon as the peer opens.
func send(payload: Dictionary) -> void:
	var text := JSON.stringify(payload)
	if not is_open():
		_outbox.append(text)
		return
	if not _write(text):
		_outbox.append(text)


# Delivers anything that was queued while the peer was still connecting.
func flush() -> void:
	if not is_open() or _outbox.is_empty():
		return

	var queued := _outbox.duplicate()
	_outbox.clear()
	for text in queued:
		if not _write(text):
			_outbox.append(text)
			return


func _write(text: String) -> bool:
	var err := peer.send_text(text)
	if err != OK:
		push_error("[client %d] send_text failed: %s" % [id, error_string(err)])
		return false
	return true
