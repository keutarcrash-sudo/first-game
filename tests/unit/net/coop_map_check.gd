## Integration check for the guest's world map (coop 4a): host + guest in one SceneTree over ENet on
## 127.0.0.1, with an injected host clock. The guest sees the host's map read only, with the place
## the host hovers circled, also after a resync.
## Run with: godot --headless -s res://tests/unit/net/coop_map_check.gd
## Prints "COOP MAP OK" or "COOP MAP FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const STATS_PATH := "res://assets/data/hero_stats.json"
const DEFENCE_PATH := "res://assets/data/defence_stats.json"
const PROCS_PATH := "res://assets/data/procs.json"
const COOP_PATH := "res://assets/data/coop.json"
const MAP_PATH := "res://assets/data/world_map.json"
const HOST_COLOR := Color("#4aa3ff")

var _stats: HeroStats
var _rules: ProcRules
var _field: Rect2
var _host: CoopHost
var _guest: CoopGuest
var _screen: WorldMapScreen  # The guest's.
var _fake_ms := 1000


func _init() -> void:
	_main()


func _main() -> void:
	var failed: String = await _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("COOP MAP OK")
	else:
		print("COOP MAP FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _wait() -> void:
	await create_timer(0.2).timeout


func _make_hero(parent: Node) -> Hero:
	var bullets := Node2D.new()
	parent.add_child(bullets)
	var hero := Hero.new()
	parent.add_child(hero)
	hero.setup(_stats, _field, bullets, _rules)
	return hero


func _branch(branch_name: String, peer: ENetMultiplayerPeer) -> Node:
	var branch := Node2D.new()
	branch.name = branch_name
	root.add_child(branch)
	var api := SceneMultiplayer.new()
	set_multiplayer(api, NodePath("/root/" + branch_name))
	api.multiplayer_peer = peer
	return branch


func _highlight() -> int:
	return int(_screen.get("_highlight"))


func _run() -> String:
	await process_frame
	_stats = HeroStats.load_from_file(STATS_PATH)
	var defence: DefenceStats = DefenceStats.load_from_file(DEFENCE_PATH)
	_rules = ProcRules.load_from_file(PROCS_PATH)
	var coop_rules: CoopRules = CoopRules.load_from(COOP_PATH)
	var generator: WorldMapGenerator = WorldMapGenerator.load_from_file(MAP_PATH)
	if _stats == null or defence == null or _rules == null or coop_rules == null or generator == null:
		return "load data"
	_field = Rect2(Vector2.ZERO, _stats.arena_size)

	var port := 0
	var server := ENetMultiplayerPeer.new()
	for candidate in range(25000, 25100):
		if server.create_server(candidate, 3) == OK:
			port = candidate
			break
	if port == 0:
		return "no free port"
	var host_branch: Node = _branch("Host", server)
	var client := ENetMultiplayerPeer.new()
	if client.create_client("127.0.0.1", port) != OK:
		return "client create"
	var guest_branch: Node = _branch("Guest", client)
	var waited := 0
	while client.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED and waited < 300:
		await process_frame
		waited += 1
	if client.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return "connect"
	var guest_id: int = client.get_unique_id()
	waited = 0
	while not host_branch.multiplayer.get_peers().has(guest_id) and waited < 300:
		await process_frame
		waited += 1

	var crystal := Crystal.new()
	host_branch.add_child(crystal)
	crystal.setup(defence, 0.0)
	var state := GameState.new(100)
	var roster := HeroRoster.new()
	roster.add(_make_hero(host_branch))
	_host = CoopHost.new()
	_host.name = CoopNetBase.NODE_NAME
	host_branch.add_child(_host)
	_host.set_clock(func() -> int: return _fake_ms)
	var players: Array[Dictionary] = [{"peer_id": 1, "name": "Hôte", "spec_id": "archer"}, {"peer_id": guest_id, "name": "Zoé", "spec_id": "archer"}]
	_host.setup({"roster": roster, "crystal": crystal, "state": state, "rules": coop_rules,
		"hero_factory": func(_spec_id: String) -> Hero: return _make_hero(host_branch)}, players)

	var guest_hero: Hero = _make_hero(guest_branch)
	var guest_crystal := Crystal.new()
	guest_branch.add_child(guest_crystal)
	guest_crystal.setup(defence, 0.0)
	var guest_state := GameState.new(0)
	var view := WorldView.new()
	guest_branch.add_child(view)
	view.setup(null, {}, {}, {}, guest_id)
	view.set_crystal(guest_crystal)
	_screen = WorldMapScreen.new()
	guest_branch.add_child(_screen)
	var banner := GuestBanner.new()
	guest_branch.add_child(banner)  # Added after the map, like in the game.
	banner.setup(guest_state)
	_guest = CoopGuest.new()
	guest_branch.add_child(_guest)
	_guest.setup(view, guest_hero, guest_state, guest_crystal, guest_id)
	_guest.set_banner(banner)
	_guest.set_map_screen(_screen, 8, HOST_COLOR)
	var chosen: Array[int] = []
	_screen.place_chosen.connect(func(index: int) -> void: chosen.append(index))
	_guest.announce_ready()
	await create_timer(0.4).timeout

	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var run := WorldRun.new(8)
	run.start_world(generator.generate(rng))
	run.world = 2

	# The map arrives before the snapshot that changes the phase: the banner stays hidden.
	_host.announce_map(run, "Vague 9 : gobelins", true)
	await _wait()
	if not _screen.visible:
		return "the guest sees the map"
	state.begin_map()
	_host.send_snapshot()
	await _wait()
	if guest_state.phase != GameState.Phase.MAP or banner.visible:
		return "no banner over the guest's map"
	if (_screen.get("_title_label") as Label).text != "Monde 2" or not (_screen.get("_preview_label") as Label).text.ends_with("Vague 9 : gobelins"):
		return "same world and preview as the host"
	var waiting: Label = _screen.get("_waiting_label")
	if not waiting.visible or waiting.text != "L'hôte choisit…":
		return "« L'hôte choisit… » under the title"
	if (_screen.get("_go_button") as Button).visible or (_screen.get("_hint_label") as Label).visible or _screen.is_processing():
		return "read only: no button, no hint, no blinking"

	# A click on a place does nothing.
	var buttons: Array = _screen.get("_buttons")
	var places := 0
	for column: int in run.map.columns.size():
		places += run.map.size_of(column)
	if buttons.size() != places:
		return "all the places: %d" % buttons.size()
	for button: Button in buttons:
		button.pressed.emit()
	if not chosen.is_empty() or not _screen.visible:
		return "a click on the guest's map does nothing"

	# The hover, at most 10 per second, the last value always sent.
	_fake_ms += 1000
	_host.announce_map_hover(2)
	await _wait()
	if _highlight() != 2 or _screen.get("_highlight_color") != HOST_COLOR:
		return "place 2 is circled in the host's colour: %d" % _highlight()
	_fake_ms += 50
	_host.announce_map_hover(3)
	_host.announce_map_hover(-1)
	await _wait()
	if _highlight() != 2:
		return "nothing more within 100 ms: %d" % _highlight()
	_fake_ms += 60
	await _wait()
	if _highlight() != -1:
		return "the last hover (leaving) is sent once 100 ms passed: %d" % _highlight()
	_fake_ms += 1000
	_host.announce_map_hover(1)
	await _wait()

	# Resync with the map open: it comes back, with the hovered place.
	_fake_ms += 2000
	_screen.close()
	_guest.send_resync()
	await _wait()
	if not _screen.visible or _highlight() != 1 or banner.visible:
		return "a resync gives the map back: visible=%s hover=%d" % [_screen.visible, _highlight()]

	# Damaged data: ignored.
	for args: Array in [[], [[], [1, -1, -1, PackedInt32Array()], "x", true], [run.map.to_wire(), [1], "x", true], [run.map.to_wire(), run.to_wire(), 3, true], [run.map.to_wire(), run.to_wire(), "x", "yes"], [5, run.to_wire(), "x", true]]:
		_guest.call("_on_event", &"map_shown", args)
	_guest.call("_on_event", &"map_hover", [])
	_guest.call("_on_event", &"map_hover", ["2"])
	if not _screen.visible or _highlight() != 1:
		return "damaged events are ignored"
	_guest.call("_on_event", &"map_hover", [999])
	if _highlight() != -1:
		return "an unknown place circles nothing"

	# Closed: the screen hides and the banner comes back.
	state.begin_place()
	_host.announce_map_closed()
	_host.send_snapshot()
	await _wait()
	if _screen.visible:
		return "map_closed hides the guest's map"
	if not banner.visible:
		return "the banner comes back after the map"
	_fake_ms += 2000
	_host.announce_map_hover(4)  # No map open: nothing is sent.
	_guest.send_resync()
	await _wait()
	if _screen.visible:
		return "a closed map is not sent again"

	# A guest who arrives (ready) after the map opened gets it.
	_host.announce_map(run, "Vague 9", false)
	await _wait()
	_screen.close()
	(_host.get("_guests") as Dictionary)[guest_id]["ready"] = false
	_guest.call("_set_map_open", false)
	_host.call("_on_guest_ready", guest_id)
	await _wait()
	if not _screen.visible or _highlight() != -1:
		return "a late guest gets the open map"
	_host.announce_run_end(false)
	await _wait()
	if _screen.visible:
		return "the end of the run closes the guest's map"
	return ""
