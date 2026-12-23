## Integration check for LobbySync: host + guest in one SceneTree over ENet on 127.0.0.1.
## Run with: godot --headless -s res://tests/unit/net/lobby_sync_check.gd
## Prints "LOBBY SYNC OK" or "LOBBY SYNC FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const MODES := ["dictat", "democrachie"]
const SPECS := ["archer", "mage"]

var _launched: Array[String] = []


func _init() -> void:
	_main()


func _main() -> void:
	var failed: String = await _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("LOBBY SYNC OK")
	else:
		print("LOBBY SYNC FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


## Lets the network deliver: ENet needs real time, not just frames.
func _frames(_count: int = 0) -> void:
	await create_timer(0.25).timeout


func _make_branch(branch_name: String, peer: ENetMultiplayerPeer) -> LobbySync:
	var root_node := Node.new()
	root_node.name = branch_name
	root.add_child(root_node)
	var api := SceneMultiplayer.new()
	set_multiplayer(api, NodePath("/root/" + branch_name))
	api.multiplayer_peer = peer
	var sync := LobbySync.new()
	sync.name = "LobbySync"
	root_node.add_child(sync)
	sync.setup(LobbyState.new(3, PackedStringArray(MODES)), PackedStringArray(SPECS))
	return sync


func _run() -> String:
	var port := 0
	var server := ENetMultiplayerPeer.new()
	for candidate in range(24500, 24600):
		if server.create_server(candidate, 3) == OK:
			port = candidate
			break
	if port == 0:
		return "no free port"
	var host: LobbySync = _make_branch("Host", server)
	var client := ENetMultiplayerPeer.new()
	if client.create_client("127.0.0.1", port) != OK:
		return "client create"
	var guest: LobbySync = _make_branch("Guest", client)
	host.launched.connect(func(_s: LobbyState) -> void: _launched.append("host"))
	guest.launched.connect(func(_s: LobbyState) -> void: _launched.append("guest"))
	var guest_updates: Array[int] = [0]
	guest.state_changed.connect(func(_s: LobbyState) -> void: guest_updates[0] += 1)

	var waited := 0
	while client.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED and waited < 300:
		await process_frame
		waited += 1
	if client.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return "connect"
	var guest_id: int = client.get_unique_id()
	waited = 0
	while not host.multiplayer.get_peers().has(guest_id) and waited < 300:
		await process_frame
		waited += 1
	if not host.multiplayer.get_peers().has(guest_id):
		return "host sees guest peer"

	# Host is itself a player; guest joins.
	if not host.state.add_player(1, "Hôte"):
		return "host adds itself"
	host.host_add_peer(guest_id, "Joueur")
	await _frames()
	if guest.state.players().size() != 2 or guest_updates[0] < 1:
		return "guest sees 2 players after host_add_peer %d %d" % [guest.state.players().size(), guest_updates[0]]

	# Guest-only calls to host_* are ignored.
	guest.host_set_mode("democrachie")
	await _frames()
	if host.state.mode_id != "dictat" or guest.state.mode_id != "dictat":
		return "guest host_set_mode ignored"
	if guest.host_launch():
		return "guest host_launch refused"

	# Name from guest and from host (local path).
	guest.request_name("  Zoé  ")
	host.request_name("Chef")
	await _frames()
	for lobby: LobbyState in [host.state, guest.state]:
		var names: Array = lobby.players().map(func(p: Dictionary) -> String: return p["name"])
		if names != ["Chef", "Zoé"]:
			return "names synced: %s" % str(names)

	# Spec requests.
	guest.request_spec("archer")
	await _frames()
	if _spec_of(host.state, guest_id) != "archer" or _spec_of(guest.state, guest_id) != "archer":
		return "guest spec archer seen by both"
	guest.request_spec("inconnu")
	await _frames()
	if _spec_of(host.state, guest_id) != "archer":
		return "unknown spec ignored"
	if _spec_of(host.state, 1) != "":
		return "guest cannot change host's hero"
	host.request_spec("mage")
	await _frames()
	if _spec_of(guest.state, 1) != "mage" or _spec_of(guest.state, guest_id) != "archer":
		return "host spec through same path, guest entry untouched"

	# Launch gating.
	if host.host_launch():
		return "launch refused while not ready"
	guest.request_ready_flag(true)
	host.request_ready_flag(true)
	await _frames()
	if not host.state.can_start() or not guest.state.can_start():
		return "both ready seen"
	host.host_set_countdown(false)
	host.host_set_mode("democrachie")
	await _frames()
	if guest.state.countdown_enabled or guest.state.mode_id != "democrachie":
		return "mode and countdown synced"
	if not host.host_launch():
		return "launch accepted when ready"
	await _frames()
	if not _launched.has("host") or not _launched.has("guest"):
		return "launched on both sides: %s" % str(_launched)

	# Removal.
	host.host_remove_peer(guest_id)
	await _frames()
	if guest.state.players().size() != 1 or host.state.players().size() != 1:
		return "guest removed"
	return ""


func _spec_of(lobby: LobbyState, peer_id: int) -> String:
	for p: Dictionary in lobby.players():
		if p["peer_id"] == peer_id:
			return p["spec_id"]
	return "<absent>"
