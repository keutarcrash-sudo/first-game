## Client of the signaling server (tools/signaling): finds a room by code and
## relays WebRTC connection messages. It never carries game messages.
## Polls its [WebSocketPeer] in [method Node._process].
class_name SignalingClient
extends Node

## A room was created; [param code] is its join code, [param my_id] is 1.
signal room_created(code: String, my_id: int)
## A room was joined; [param my_id] is the id assigned by the server.
signal room_joined(code: String, my_id: int)
## Host side: a guest entered the room.
signal peer_joined(id: int)
## Host side: a guest left the room.
signal peer_left(id: int)
## A connection message from peer [param from_id] arrived.
signal signal_received(from_id: int, data: Dictionary)
## The host closed the room.
signal host_left()
## The server refused a request ([code]not_found[/code], [code]full[/code],
## [code]started[/code], [code]busy[/code] or [code]bad_request[/code]).
signal room_error(reason: String)
## The server could not be reached, did not answer in time, or the link closed
## before a room existed.
signal failed()
## The link to the server closed after a room existed (not emitted by [method close]).
signal disconnected()

## Seconds to wait for the server to answer before emitting [signal failed].
var connect_timeout: float = 10.0

var _socket: WebSocketPeer = null
var _pending: Dictionary = {}
var _opened: bool = false
var _in_room: bool = false
var _elapsed: float = 0.0


## Opens the WebSocket to [param url]. Messages sent before it is open are
## queued (the last [method create_room] / [method join_room] wins).
func connect_to(url: String) -> void:
	close()
	_socket = WebSocketPeer.new()
	_opened = false
	_in_room = false
	_elapsed = 0.0
	if _socket.connect_to_url(url) != OK:
		_socket = null
		failed.emit.call_deferred()


## Asks the server for a new room (this client becomes the host, id 1).
func create_room() -> void:
	_send({"type": "create"})


## Asks the server to join room [param code] (already normalised).
func join_room(code: String) -> void:
	_send({"type": "join", "code": code})


## Relays [param data] (offer, answer or candidate) to peer [param to_id].
func send_signal(to_id: int, data: Dictionary) -> void:
	_send({"type": "signal", "to": to_id, "data": data})


## Host side: tells the server the game started, so nobody else may join.
func lock_room() -> void:
	_send({"type": "lock"})


## Closes the connection and forgets any state. Emits nothing.
func close() -> void:
	if _socket != null:
		_socket.close()
	_socket = null
	_pending = {}
	_opened = false
	_in_room = false


func _send(message: Dictionary) -> void:
	if _socket == null:
		return
	if _opened:
		_socket.send_text(JSON.stringify(message))
	else:
		_pending[message["type"]] = message


func _process(delta: float) -> void:
	if _socket == null:
		return
	_socket.poll()
	match _socket.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			if not _opened:
				_opened = true
				for message: Dictionary in _pending.values():
					_socket.send_text(JSON.stringify(message))
				_pending = {}
			while _socket != null and _socket.get_available_packet_count() > 0:
				_handle(_socket.get_packet().get_string_from_utf8())
		WebSocketPeer.STATE_CLOSED:
			var was_in_room: bool = _in_room
			close()
			if was_in_room:
				disconnected.emit()
			else:
				failed.emit()
			return
	if _socket != null and not _in_room:
		_elapsed += delta
		if _elapsed >= connect_timeout:
			close()
			failed.emit()


func _handle(text: String) -> void:
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		return
	var msg: Dictionary = parsed
	match msg.get("type", ""):
		"created":
			_in_room = true
			room_created.emit(str(msg.get("code", "")), int(msg.get("id", 1)))
		"joined":
			_in_room = true
			room_joined.emit(str(msg.get("code", "")), int(msg.get("id", 0)))
		"peer_joined":
			peer_joined.emit(int(msg.get("id", 0)))
		"peer_left":
			peer_left.emit(int(msg.get("id", 0)))
		"signal":
			var data: Variant = msg.get("data")
			if data is Dictionary:
				signal_received.emit(int(msg.get("from", 0)), data)
		"host_left":
			host_left.emit()
		"error":
			room_error.emit(str(msg.get("reason", "bad_request")))
