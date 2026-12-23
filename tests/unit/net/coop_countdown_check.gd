## Integration check for the countdown of the co-op decision screens (coop 4a): host + guest in one
## SceneTree over ENet on 127.0.0.1, with an injected host clock. The guest reads the seconds of the
## snapshot, the host is told once when the time is up.
## Run with: godot --headless -s res://tests/unit/net/coop_countdown_check.gd
## Prints "COOP COUNTDOWN OK" or "COOP COUNTDOWN FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const STATS_PATH := "res://assets/data/hero_stats.json"
const DEFENCE_PATH := "res://assets/data/defence_stats.json"
const PROCS_PATH := "res://assets/data/procs.json"
const COOP_PATH := "res://assets/data/coop.json"

var _stats: HeroStats
var _rules: ProcRules
var _field: Rect2
var _host: CoopHost
var _host_label: CountdownLabel
var _guest_label: CountdownLabel
var _fake_ms := 1000


func _init() -> void:
	_main()


func _main() -> void:
	var failed: String = await _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("COOP COUNTDOWN OK")
	else:
		print("COOP COUNTDOWN FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


## Sends the host's snapshot and waits until the guest had time to apply it.
func _sync() -> void:
	_host.send_snapshot()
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


func _run() -> String:
	await process_frame
	_stats = HeroStats.load_from_file(STATS_PATH)
	var defence: DefenceStats = DefenceStats.load_from_file(DEFENCE_PATH)
	_rules = ProcRules.load_from_file(PROCS_PATH)
	var coop_rules: CoopRules = CoopRules.load_from(COOP_PATH)
	if _stats == null or defence == null or _rules == null or coop_rules == null:
		return "load data"
	_field = Rect2(Vector2.ZERO, _stats.arena_size)

	var port := 0
	var server := ENetMultiplayerPeer.new()
	for candidate in range(24900, 25000):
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
	_host_label = CountdownLabel.new()
	host_branch.add_child(_host_label)
	_host.set_countdown_label(_host_label)
	var expired: Array[StringName] = []
	_host.countdown_expired.connect(func(kind: StringName) -> void: expired.append(kind))

	var guest_hero: Hero = _make_hero(guest_branch)
	var guest_crystal := Crystal.new()
	guest_branch.add_child(guest_crystal)
	guest_crystal.setup(defence, 0.0)
	var guest_state := GameState.new(0)
	var view := WorldView.new()
	guest_branch.add_child(view)
	view.setup(null, {}, {}, {}, guest_id)
	view.set_crystal(guest_crystal)
	var guest := CoopGuest.new()
	guest_branch.add_child(guest)
	guest.setup(view, guest_hero, guest_state, guest_crystal, guest_id)
	_guest_label = CountdownLabel.new()
	guest_branch.add_child(_guest_label)
	guest.set_countdown_label(_guest_label)
	guest.announce_ready()
	await create_timer(0.4).timeout

	if _host_label.visible or _guest_label.visible or _host_label.seconds() != -1:
		return "nothing shown before a countdown"
	if _host_label.layer <= ItemCard.SCREEN_LAYER:
		return "the number is above the map and the shop"

	_host.set_countdown(coop_rules, true)
	state.begin_map()
	_host.begin_countdown(&"map")
	await _sync()
	if guest_state.phase != GameState.Phase.MAP or _guest_label.seconds() != 45 or not _guest_label.visible:
		return "the guest reads 45: %d" % _guest_label.seconds()
	if _host_label.seconds() != 45 or not _host_label.visible:
		return "the host shows 45: %d" % _host_label.seconds()
	_fake_ms += 1000
	await _sync()
	if _guest_label.seconds() != 44 or _host_label.seconds() != 44:
		return "44 after one second: %d / %d" % [_guest_label.seconds(), _host_label.seconds()]
	if not expired.is_empty():
		return "not expired yet"
	_fake_ms += 44_000
	await _sync()
	if expired != [&"map"]:
		return "expired once at 45 s: %s" % str(expired)
	_fake_ms += 10_000
	await _sync()
	if expired != [&"map"]:
		return "never a second time: %s" % str(expired)
	if _guest_label.visible or _host_label.visible or _host.countdown_left() != -1:
		return "hidden once it expired"

	state.begin_build()
	_host.begin_countdown(&"build")
	_fake_ms += 44_900
	await _sync()
	if _guest_label.seconds() != 1:
		return "1 just before the end: %d" % _guest_label.seconds()
	_host.stop_countdown()
	if _host_label.visible:
		return "stop hides the host's number at once"
	_fake_ms += 1000
	await _sync()
	if expired.size() != 1 or _guest_label.seconds() != -1:
		return "stopped just before zero: nothing expires"

	_host.set_countdown(coop_rules, false)
	_host.begin_countdown(&"map")
	await _sync()
	if _host.countdown_left() != -1 or _host_label.visible or _guest_label.seconds() != -1:
		return "countdown off: -1 everywhere"
	_fake_ms += 100_000
	await _sync()
	if expired.size() != 1:
		return "countdown off: nothing expires"

	_host.set_countdown(coop_rules, true)
	_host.begin_countdown(&"build")
	await _sync()
	if not _guest_label.visible:
		return "the guest reads a countdown before the end"
	_host.announce_run_end(false)
	await create_timer(0.2).timeout
	if _host.countdown_left() != -1 or _host_label.visible or _guest_label.visible:
		return "the end of the run stops and hides the countdown"
	_fake_ms += 100_000
	await create_timer(0.1).timeout
	if expired.size() != 1:
		return "nothing expires after the end of the run"
	_host.set("_ended", false)  # For the cases below: the same game goes on.

	# « Prêt » (countdown off).
	var all: Array[StringName] = []
	_host.all_ready.connect(func(kind: StringName) -> void:
		all.append(kind)
		if kind == &"build":
			state.begin_combat(1)
			_host.stop_countdown())
	var host_button := ReadyButton.new()
	host_branch.add_child(host_button)
	var guest_button := ReadyButton.new()
	guest_branch.add_child(guest_button)
	_host.set_ready_button(host_button)
	guest.set_ready_button(guest_button)
	_host.set_countdown(coop_rules, false)
	if host_button.layer <= ItemCard.SCREEN_LAYER:
		return "the button is above the map and the shop"
	state.begin_map()
	_host.begin_countdown(&"map")
	await _sync()
	if not guest_button.visible or not host_button.visible or guest_button.text_shown() != "Prêts : 0/2":
		return "both see the button on the map: %s" % guest_button.text_shown()
	state.begin_build()
	_host.begin_countdown(&"build")
	await _sync()
	(guest_button.get("_button") as Button).button_pressed = true
	await create_timer(0.2).timeout
	if guest_button.text_shown() != "Prêts : 1/2" or host_button.text_shown() != "Prêts : 1/2" or not all.is_empty():
		return "ready_count 1/2: %s / %s" % [guest_button.text_shown(), host_button.text_shown()]
	(guest_button.get("_button") as Button).button_pressed = false
	await create_timer(0.2).timeout
	if guest_button.text_shown() != "Prêts : 0/2":
		return "a second click unsubscribes: %s" % guest_button.text_shown()
	(guest_button.get("_button") as Button).button_pressed = true
	await create_timer(0.2).timeout
	var counts: Array[String] = []
	guest_button.count_changed.connect(func() -> void: counts.append(guest_button.text_shown()))
	(host_button.get("_button") as Button).button_pressed = true
	if all != [&"build"] or state.phase != GameState.Phase.COMBAT:
		return "everybody ready: the wave starts: %s" % str(all)
	await _sync()
	if not counts.has("Prêts : 2/2"):
		return "the guest reads 2/2: %s" % str(counts)
	if guest_button.visible or host_button.visible:
		return "hidden in combat"

	# A « Prêt » clicked on the previous screen, arriving after the host moved on, does not count.
	state.begin_build()
	_host.begin_countdown(&"build")
	await _sync()
	var old_seq: int = _host.get("_ready_seq")
	state.begin_map()
	_host.begin_countdown(&"map")
	_host.host_set_ready(true)
	(guest_button.get("_button") as Button).button_pressed = true  # The guest still sees the build screen.
	await create_timer(0.2).timeout
	if all.size() != 1 or host_button.text_shown() != "Prêts : 1/2":
		return "a stale click does not advance the next screen: %s %s" % [str(all), host_button.text_shown()]
	if guest_button.visible:
		return "no button before the guest sees the new screen"
	await _sync()
	if not guest_button.visible or (guest_button.get("_button") as Button).button_pressed:
		return "the new screen opens « not ready »"
	guest.send_choice(&"ready", [true, old_seq])
	await create_timer(0.2).timeout
	if all.size() != 1 or host_button.text_shown() != "Prêts : 1/2":
		return "the previous screen's number is refused: %s" % str(all)
	state.begin_combat(1)
	_host.stop_countdown()

	# Outside MAP, PLACE and BUILD: ignored. A malformed payload too.
	guest.send_choice(&"ready", [true, _host.get("_ready_seq")])
	await create_timer(0.2).timeout
	_host.host_set_ready(true)
	if all.size() != 1:
		return "ready in combat ignored"
	state.begin_card_choice()
	guest.send_choice(&"ready", [true, _host.get("_ready_seq")])
	await create_timer(0.2).timeout
	_host.host_set_ready(true)
	if all.size() != 1:
		return "ready during the cards ignored"
	state.begin_map()
	_host.begin_countdown(&"map")
	await _sync()
	var seq: int = _host.get("_ready_seq")
	for payload: Array in [[], [true], [1, seq], [true, str(seq)], [true, float(seq)], [true, seq, 0], [true, seq + 1]]:
		guest.send_choice(&"ready", payload)
	await create_timer(0.2).timeout
	if host_button.text_shown() != "Prêts : 0/2":
		return "a malformed payload is ignored: %s" % host_button.text_shown()

	# A treasure: no button. The next screen has it again.
	state.begin_place()
	_host.stop_countdown()
	await _sync()
	if guest_button.visible or host_button.visible:
		return "no button at the treasure"
	state.begin_build()
	_host.begin_countdown(&"build")
	await _sync()
	if not guest_button.visible or guest_button.text_shown() != "Prêts : 0/2":
		return "the button comes back after the treasure: %s" % guest_button.text_shown()

	# With a countdown there is no « Prêt ».
	_host.set_countdown(coop_rules, true)
	_host.begin_countdown(&"build")
	_host.host_set_ready(true)
	guest.send_choice(&"ready", [true, _host.get("_ready_seq")])
	await create_timer(0.2).timeout
	if host_button.visible or all.size() != 1:
		return "countdown on: no button, ready ignored"

	# The end of the run hides the « Prêt » button too.
	_host.set_countdown(coop_rules, false)
	state.begin_map()
	_host.begin_countdown(&"map")
	await _sync()
	if not guest_button.visible or not host_button.visible:
		return "the button before the end of the run"
	_host.announce_run_end(false)
	await create_timer(0.2).timeout
	if guest_button.visible or host_button.visible or _guest_label.visible:
		return "the end of the run hides the « Prêt » button"
	_host.set("_ended", false)

	# The guest who is not ready leaves: the host was, so it goes on.
	_host.set_countdown(coop_rules, false)
	_host.begin_countdown(&"map")
	_host.host_set_ready(true)
	if all.size() != 1:
		return "waiting for the guest"
	await create_timer(0.2).timeout
	client.close()
	waited = 0
	while _host.guest_peers().size() > 0 and waited < 300:
		await process_frame
		waited += 1
	if all != [&"build", &"map"] or host_button.text_shown() != "Prêts : 1/1":
		return "the departure completes the team: %s %s" % [str(all), host_button.text_shown()]

	return ""
