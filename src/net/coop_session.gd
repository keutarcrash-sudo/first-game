## Online co-op connection: uses a [SignalingClient] to find the room, then
## builds the star-shaped WebRTC link (host = peer 1, each guest linked to the
## host only) and installs a [WebRTCMultiplayerPeer] on [member Node.multiplayer].
## Must be inside the scene tree (it uses timers).
class_name CoopSession
extends Node

## Host side: the room exists, guests can join with [param code].
signal hosting(code: String)
## Guest side: the server accepted us; the direct link to the host is still being built.
signal room_joined(code: String)
## Guest side: the direct link to the host is up.
signal joined(code: String)
## Host side: the guest [param peer_id] is directly connected.
signal player_connected(peer_id: int)
## Host side: the guest [param peer_id] left, or never managed to connect.
signal player_disconnected(peer_id: int)
## The session is over; [param message] is the French reason to show.
signal ended(message: String)

const MSG_NOT_FOUND := "Code introuvable"
const MSG_FULL := "Partie pleine"
const MSG_STARTED := "Partie déjà lancée"
const MSG_UNREACHABLE := "Serveur injoignable"
const MSG_NO_DIRECT := "Connexion directe impossible"
const MSG_HOST_LEFT := "L'hôte a quitté la partie"
const MSG_SERVER_LOST := "Connexion au serveur perdue"
const MSG_BUSY := "Serveur occupé, réessaie"
const MSG_SERVER_ERROR := "Erreur du serveur"

var _config: NetConfig = null
var _signaling: SignalingClient = null
var _peer_factory: Callable
var _mp_factory: Callable
var _rtc: MultiplayerPeer = null
var _is_host: bool = false
var _code: String = ""
var _active: bool = false
## The game started: the WebRTC links carry everything, so a signaling loss no longer matters.
var _launched: bool = false
## peer id -> {"conn": WebRTCPeerConnection, "connected": bool}
var _links: Dictionary = {}


## Wires the session. [param peer_factory] returns a new [WebRTCPeerConnection]
## (injected so tests can use a fake: desktop Godot has no WebRTC backend).
## [param multiplayer_factory] (optional) returns the [WebRTCMultiplayerPeer]
## to install; tests may inject another [MultiplayerPeer] with the same
## add_peer/remove_peer surface.
func setup(config: NetConfig, signaling: SignalingClient, peer_factory: Callable, multiplayer_factory: Callable = Callable()) -> void:
	_config = config
	_signaling = signaling
	_peer_factory = peer_factory
	_mp_factory = multiplayer_factory
	_signaling.connect_timeout = config.connect_timeout
	_signaling.room_created.connect(_on_room_created)
	_signaling.room_joined.connect(_on_room_joined)
	_signaling.peer_joined.connect(_on_peer_joined)
	_signaling.peer_left.connect(_on_peer_left)
	_signaling.signal_received.connect(_on_signal_received)
	_signaling.host_left.connect(func() -> void:
		if not _launched:
			_end(MSG_HOST_LEFT))
	_signaling.disconnected.connect(_on_signaling_disconnected)
	_signaling.room_error.connect(_on_room_error)
	_signaling.failed.connect(func() -> void: _end(MSG_UNREACHABLE))
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(func(id: int) -> void: _drop(id))
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.server_disconnected.connect(func() -> void: _end(MSG_HOST_LEFT))


## Creates a room and waits for guests.
func host() -> void:
	_is_host = true
	_active = true
	_signaling.connect_to(_config.signaling_url)
	_signaling.create_room()


## Joins the room [param code] (already validated and normalised).
func join(code: String) -> void:
	_is_host = false
	_active = true
	_signaling.connect_to(_config.signaling_url)
	_signaling.join_room(code)


## Call once the game has launched: from then on a closed signaling socket
## (or the server saying the host left) is only logged; the multiplayer peer stays up.
## A real host departure still ends the session through the peer ([signal Multiplayer.server_disconnected]).
func mark_launched() -> void:
	_launched = true


## Leaves the room and tears the links down. Emits nothing.
func leave() -> void:
	_active = false
	_teardown()


func _make_rtc() -> MultiplayerPeer:
	if _mp_factory.is_valid():
		return _mp_factory.call()
	return WebRTCMultiplayerPeer.new()


func _install(rtc: MultiplayerPeer) -> void:
	_rtc = rtc
	multiplayer.multiplayer_peer = rtc


func _on_room_created(code: String, _my_id: int) -> void:
	if not _active:
		return
	_code = code
	var rtc := _make_rtc()
	rtc.call("create_server")
	_install(rtc)
	hosting.emit(code)


func _on_room_joined(code: String, my_id: int) -> void:
	if not _active:
		return
	_code = code
	var rtc := _make_rtc()
	rtc.call("create_client", my_id)
	_install(rtc)
	_add_link(1)
	room_joined.emit(code)


func _on_peer_joined(id: int) -> void:
	if not _active or not _is_host or _rtc == null:
		return
	var conn: Object = _add_link(id)
	conn.call("create_offer")


## Creates the connection to [param id], registers it, starts its timeout.
func _add_link(id: int) -> Object:
	var conn: Object = _peer_factory.call()
	conn.call("initialize", {"iceServers": _config.ice_servers})
	conn.connect("session_description_created", _on_description_created.bind(id, conn))
	conn.connect("ice_candidate_created", _on_candidate_created.bind(id))
	_rtc.call("add_peer", conn, id)
	_links[id] = {"conn": conn, "connected": false}
	get_tree().create_timer(_config.connect_timeout).timeout.connect(_on_link_timeout.bind(id, conn))
	return conn


func _on_description_created(type: String, sdp: String, id: int, conn: Object) -> void:
	conn.call("set_local_description", type, sdp)
	_signaling.send_signal(id, {"kind": type, "sdp": sdp})


func _on_candidate_created(media: String, index: int, candidate: String, id: int) -> void:
	_signaling.send_signal(id, {"kind": "candidate", "media": media, "index": index, "name": candidate})


func _on_signal_received(from_id: int, data: Dictionary) -> void:
	if not _links.has(from_id):
		return
	var conn: Object = _links[from_id]["conn"]
	match data.get("kind", ""):
		"offer", "answer":
			conn.call("set_remote_description", str(data["kind"]), str(data.get("sdp", "")))
		"candidate":
			conn.call("add_ice_candidate", str(data.get("media", "")), int(data.get("index", 0)), str(data.get("name", "")))


func _on_peer_left(id: int) -> void:
	if _launched:
		return  # The game runs on the WebRTC links: their own peer_disconnected tells who left.
	_drop(id)


func _on_peer_connected(id: int) -> void:
	if not _is_host or not _links.has(id):
		return
	_links[id]["connected"] = true
	player_connected.emit(id)


func _on_connected_to_server() -> void:
	if _links.has(1):
		_links[1]["connected"] = true
	joined.emit(_code)


func _on_link_timeout(id: int, conn: Object) -> void:
	if not _active or not _links.has(id):
		return
	var link: Dictionary = _links[id]
	if link["conn"] != conn or link["connected"]:
		return
	if _is_host:
		_drop(id)
	else:
		_end(MSG_NO_DIRECT)


## Host side: forgets guest [param id]; emits [signal player_disconnected] once.
func _drop(id: int) -> void:
	if not _is_host or not _links.has(id):
		return
	_links.erase(id)
	if _rtc != null and _rtc.call("has_peer", id):
		_rtc.call("remove_peer", id)
	player_disconnected.emit(id)


## The signaling socket closed after the room existed. The host's room is gone
## for newcomers, so the session ends; a guest keeps its direct link to the host.
func _on_signaling_disconnected() -> void:
	if _launched:
		print("[coop] signaling closed after launch")
		return
	if _is_host:
		_end(MSG_SERVER_LOST)


func _on_room_error(reason: String) -> void:
	match reason:
		"not_found": _end(MSG_NOT_FOUND)
		"full": _end(MSG_FULL)
		"started": _end(MSG_STARTED)
		"busy": _end(MSG_BUSY)
		_: _end(MSG_SERVER_ERROR)


func _end(message: String) -> void:
	if not _active:
		return
	_active = false
	_teardown()
	ended.emit(message)


func _teardown() -> void:
	_links.clear()
	_signaling.close()
	if _rtc != null:
		_rtc.close()
		_rtc = null
	multiplayer.multiplayer_peer = null
