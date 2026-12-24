## Logic check for CoopSession with a fake signaling client and a fake WebRTC
## connection that never connects (desktop Godot has no WebRTC backend; the real
## link is tested in the browser). Covers error mapping and connect timeouts.
## Run with: godot --headless -s res://tests/unit/net/coop_session_check.gd
## Prints "COOP SESSION OK" or "COOP SESSION FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.


## Signaling stand-in: records calls, emits signals by hand.
class FakeSignaling extends SignalingClient:
	var sent: Array[Dictionary] = []
	var created_room: bool = false
	var joined_code: String = ""
	var closed: bool = false

	func connect_to(_url: String) -> void:
		closed = false

	func create_room() -> void:
		created_room = true

	func join_room(code: String) -> void:
		joined_code = code

	func send_signal(to_id: int, data: Dictionary) -> void:
		sent.append({"to": to_id, "data": data})

	func close() -> void:
		closed = true


## A data channel that never opens: just enough for add_peer to accept it.
class FakeChannel extends WebRTCDataChannelExtension:
	func _get_packet(_r_buffer: Variant, _r_buffer_size: Variant) -> Error:
		return ERR_UNAVAILABLE
	func _put_packet(_p_buffer: Variant, _p_buffer_size: int) -> Error:
		return OK
	func _get_available_packet_count() -> int:
		return 0
	func _get_max_packet_size() -> int:
		return 65535
	func _poll() -> Error:
		return OK
	func _close() -> void:
		pass
	func _set_write_mode(_mode: WebRTCDataChannel.WriteMode) -> void:
		pass
	func _get_write_mode() -> WebRTCDataChannel.WriteMode:
		return WebRTCDataChannel.WRITE_MODE_BINARY
	func _was_string_packet() -> bool:
		return false
	func _get_ready_state() -> WebRTCDataChannel.ChannelState:
		return WebRTCDataChannel.STATE_CONNECTING
	func _get_label() -> String:
		return "fake"
	func _is_ordered() -> bool:
		return true
	func _get_id() -> int:
		return 1
	func _get_max_packet_life_time() -> int:
		return 0
	func _get_max_retransmits() -> int:
		return 0
	func _get_protocol() -> String:
		return ""
	func _is_negotiated() -> bool:
		return true
	func _get_buffered_amount() -> int:
		return 0


## A WebRTC connection that records what it is told and never connects.
class FakeConnection extends WebRTCPeerConnectionExtension:
	var offers: int = 0
	var remote: Array = []

	func _get_connection_state() -> WebRTCPeerConnection.ConnectionState:
		return WebRTCPeerConnection.STATE_NEW

	func _get_gathering_state() -> WebRTCPeerConnection.GatheringState:
		return WebRTCPeerConnection.GATHERING_STATE_NEW

	func _get_signaling_state() -> WebRTCPeerConnection.SignalingState:
		return WebRTCPeerConnection.SIGNALING_STATE_STABLE

	func _initialize(_config: Dictionary) -> Error:
		return OK

	func _create_offer() -> Error:
		offers += 1
		return OK

	func _set_remote_description(type: String, sdp: String) -> Error:
		remote = [type, sdp]
		return OK

	func _set_local_description(_type: String, _sdp: String) -> Error:
		return OK

	func _add_ice_candidate(_media: String, _index: int, _name: String) -> Error:
		return OK

	func _create_data_channel(_label: String, _config: Dictionary) -> WebRTCDataChannel:
		return FakeChannel.new()

	func _poll() -> Error:
		return OK

	func _close() -> void:
		pass


var _events: Array[String] = []


func _init() -> void:
	_main()


func _main() -> void:
	var failed: String = await _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("COOP SESSION OK")
	else:
		print("COOP SESSION FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _config() -> NetConfig:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/net.json"))
	(data as Dictionary)["connect_timeout"] = 0.2
	return NetConfig.from_dict(data, "mem")


func _make() -> Array:
	var signaling := FakeSignaling.new()
	var session := CoopSession.new()
	root.add_child(signaling)
	root.add_child(session)
	session.setup(_config(), signaling, func() -> WebRTCPeerConnection: return FakeConnection.new())
	_events.clear()
	session.ended.connect(func(m: String) -> void: _events.append("ended:" + m))
	session.player_connected.connect(func(i: int) -> void: _events.append("connected:%d" % i))
	session.player_disconnected.connect(func(i: int) -> void: _events.append("disconnected:%d" % i))
	session.hosting.connect(func(c: String) -> void: _events.append("hosting:" + c))
	session.joined.connect(func(c: String) -> void: _events.append("joined:" + c))
	return [session, signaling]


func _cleanup(pair: Array) -> void:
	(pair[0] as CoopSession).leave()
	(pair[0] as Node).queue_free()
	(pair[1] as Node).queue_free()


func _run() -> String:
	await process_frame # the tree's multiplayer API exists only once the tree runs
	# Guest: refusals map to French messages.
	for case: Array in [["not_found", "Code introuvable"], ["full", "Partie pleine"], ["started", "Partie déjà lancée"]]:
		var pair := _make()
		(pair[0] as CoopSession).join("KX7Q")
		if (pair[1] as FakeSignaling).joined_code != "KX7Q":
			return "join sends the code"
		(pair[1] as SignalingClient).room_error.emit(case[0])
		if _events != ["ended:" + case[1]]:
			return "error %s -> %s (got %s)" % [case[0], case[1], _events]
		_cleanup(pair)

	# Signaling failure -> Serveur injoignable.
	var pair := _make()
	(pair[0] as CoopSession).host()
	(pair[1] as SignalingClient).failed.emit()
	if _events != ["ended:Serveur injoignable"]:
		return "failed -> Serveur injoignable (got %s)" % [_events]
	_cleanup(pair)

	# Host: guest whose link never connects is dropped after connect_timeout.
	pair = _make()
	var session: CoopSession = pair[0]
	var signaling: FakeSignaling = pair[1]
	session.host()
	if not signaling.created_room:
		return "host asks for a room"
	signaling.room_created.emit("KX7Q", 1)
	if _events != ["hosting:KX7Q"]:
		return "hosting emitted (got %s)" % [_events]
	if not session.multiplayer.multiplayer_peer is WebRTCMultiplayerPeer:
		return "WebRTCMultiplayerPeer installed (got %s)" % [session.multiplayer.multiplayer_peer]
	signaling.peer_joined.emit(2)
	await create_timer(0.1).timeout
	if _events.has("disconnected:2"):
		return "guest not dropped before timeout"
	await create_timer(0.3).timeout
	if _events != ["hosting:KX7Q", "disconnected:2"]:
		return "unconnected guest dropped once (got %s)" % [_events]
	# peer_left for a guest already dropped must not double-emit.
	signaling.peer_left.emit(2)
	if _events.size() != 2:
		return "no double disconnect (got %s)" % [_events]
	signaling.host_left.emit()
	_cleanup(pair)

	# Guest: host_left, then direct-link timeout.
	pair = _make()
	session = pair[0]
	signaling = pair[1]
	session.join("KX7Q")
	signaling.room_joined.emit("KX7Q", 2)
	signaling.host_left.emit()
	if _events != ["ended:L'hôte a quitté la partie"]:
		return "host_left message (got %s)" % [_events]
	_cleanup(pair)

	pair = _make()
	session = pair[0]
	signaling = pair[1]
	session.join("KX7Q")
	signaling.room_joined.emit("KX7Q", 2)
	await create_timer(0.1).timeout
	if not _events.is_empty():
		return "guest waits before timeout (got %s)" % [_events]
	await create_timer(0.3).timeout
	if _events != ["ended:Connexion directe impossible"]:
		return "guest timeout message (got %s)" % [_events]
	_cleanup(pair)

	# Host loses only its signaling socket after the room exists -> ends.
	pair = _make()
	session = pair[0]
	signaling = pair[1]
	session.host()
	signaling.room_created.emit("KX7Q", 1)
	signaling.disconnected.emit()
	if _events != ["hosting:KX7Q", "ended:Connexion au serveur perdue"]:
		return "host signaling lost message (got %s)" % [_events]
	_cleanup(pair)

	# After launch the host ignores a signaling loss: no end, peer still installed.
	pair = _make()
	session = pair[0]
	signaling = pair[1]
	session.host()
	signaling.room_created.emit("KX7Q", 1)
	session.mark_launched()
	signaling.disconnected.emit()
	if _events != ["hosting:KX7Q"]:
		return "launched host ignores signaling loss (got %s)" % [_events]
	if session.multiplayer.multiplayer_peer == null:
		return "launched host keeps its peer"
	_cleanup(pair)

	# After launch the host ignores peer_left from signaling (the WebRTC link tells who left).
	pair = _make()
	session = pair[0]
	signaling = pair[1]
	session.host()
	signaling.room_created.emit("KX7Q", 1)
	signaling.peer_joined.emit(2)
	session.mark_launched()
	signaling.peer_left.emit(2)
	if _events != ["hosting:KX7Q"]:
		return "launched host ignores peer_left (got %s)" % [_events]
	_cleanup(pair)

	# A guest keeps going when only its signaling socket drops.
	pair = _make()
	session = pair[0]
	signaling = pair[1]
	session.join("KX7Q")
	signaling.room_joined.emit("KX7Q", 2)
	signaling.disconnected.emit()
	if not _events.is_empty():
		return "guest ignores signaling loss (got %s)" % [_events]
	_cleanup(pair)

	# Server answers busy -> French message.
	pair = _make()
	(pair[0] as CoopSession).host()
	(pair[1] as SignalingClient).room_error.emit("busy")
	if _events != ["ended:Serveur occupé, réessaie"]:
		return "busy message (got %s)" % [_events]
	_cleanup(pair)
	return ""
