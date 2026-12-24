## Integration check of the Démocrachie tower plans in BUILD (coop 4b): the real main scene three
## times (host + 2 guests) over ENet on 127.0.0.1, with an injected host clock. Also: Dictat pur never
## opens a plan.
## Run with: godot --headless -s res://tests/unit/net/coop_plan_check.gd
## Prints "COOP PLAN OK" or "COOP PLAN FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.


## Keeps the `[coop]` lines printed, to check the log format and what the guests were told.
class Spy:
	extends Logger

	var lines: PackedStringArray = []

	func _log_message(message: String, _error: bool) -> void:
		if message.begins_with("[coop]"):
			lines.append(message.strip_edges())

	func count(line: String) -> int:
		return lines.count(line)


var _spy := Spy.new()
var _mains: Array[Node] = []  # Host, guest A, guest B.
var _clients: Array[ENetMultiplayerPeer] = []
var _ids: Array[int] = [1]
var _host: CoopHost
var _state: GameState
var _fake_ms := 1000


func _init() -> void:
	_main()


func _main() -> void:
	OS.add_logger(_spy)
	var failed: String = await _run()
	failed = _errors.verdict(failed)
	paused = false
	print("COOP PLAN %s" % ("OK" if failed.is_empty() else "FAIL: " + failed))
	quit(0 if failed.is_empty() else 1)


func _wait() -> void:
	await create_timer(0.25).timeout


func _branch(branch_name: String, peer: ENetMultiplayerPeer) -> Node:
	var branch := Node.new()
	branch.name = branch_name
	root.add_child(branch)
	var api := SceneMultiplayer.new()
	set_multiplayer(api, NodePath("/root/" + branch_name))
	api.multiplayer_peer = peer
	var main: Node = (load("res://src/game/main.tscn") as PackedScene).instantiate()
	main.name = "Main"
	branch.add_child(main)
	_mains.append(main)
	return main


## A new BUILD screen with [param gold] in the pot.
func _enter_build(gold: int) -> void:
	_state.begin_map()
	_state.gold = gold
	_state.begin_build()
	_fake_ms += 1000  # A snapshot goes out.
	await _wait()


func _run() -> String:
	await process_frame
	var port := 0
	var server := ENetMultiplayerPeer.new()
	for candidate in range(25300, 25400):
		if server.create_server(candidate, 3) == OK:
			port = candidate
			break
	if port == 0:
		return "no free port"
	_branch("Host", server)
	for branch_name: String in ["GuestA", "GuestB"]:
		var client := ENetMultiplayerPeer.new()
		if client.create_client("127.0.0.1", port) != OK:
			return "client create"
		_branch(branch_name, client)
		_clients.append(client)
		var waited := 0
		while client.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED and waited < 300:
			await process_frame
			waited += 1
		if client.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
			return "connect"
		_ids.append(client.get_unique_id())
	await _wait()

	var host_main: Node = _mains[0]
	var spec_id: String = (host_main.get("_specs") as SpecializationCatalog).specs[0].id
	var players: Array[Dictionary] = []
	for peer_id: int in _ids:
		players.append({"peer_id": peer_id, "name": "J%d" % players.size(), "spec_id": spec_id})
	for main: Node in _mains:
		main.set("_progress", SaveProgress.new())
		main.get("_start_menu").visible = false
	host_main.call("_on_spec_chosen", (host_main.get("_specs") as SpecializationCatalog).specs[0])
	_host = host_main.call("start_coop_host", players, false, true)
	if _host == null or not _host.mode_is_democracy():
		return "host in Démocrachie"
	_host.set_clock(func() -> int: return _fake_ms)
	for i: int in [1, 2]:
		if _mains[i].call("start_coop_guest", _ids[i], spec_id, players, true, true) == null:
			return "guest %d" % i
	await create_timer(1.0).timeout
	_state = host_main.get("_state")
	_host.set_countdown(host_main.get("_coop_rules"), true)
	var reserve: TowerReserve = host_main.get("_reserve")
	var stats: TowerStats = host_main.get("_tower_stats")
	var modifiers: PlayerModifiers = host_main.get("_modifiers")
	var branches: Array[StringName] = stats.branch_ids(&"cannon")
	var cannon: TowerRecord = reserve.buy(&"cannon", 100000, 1.0)
	reserve.try_upgrade(cannon, branches[0], 100000, 1.0)
	reserve.add_free(&"frost")
	var a: int = _ids[1]
	var b: int = _ids[2]

	# BUILD: every guest gets the plan screen with a copy of the reserve.
	await _enter_build(300)
	var guest_a: CoopGuest = _mains[1].get("_coop_guest")
	var guest_b: CoopGuest = _mains[2].get("_coop_guest")
	for guest: CoopGuest in [guest_a, guest_b]:
		var data: Dictionary = guest.plan_data()
		if data.is_empty():
			return "plan_open reaches the guests"
		if (data["reserve"] as TowerReserve).to_wire() != reserve.to_wire():
			return "the guest's reserve: %s" % str((data["reserve"] as TowerReserve).to_wire())
		if data["gold"] != 300 or data["cost_factor"] != modifiers.tower_cost_factor() or data["upgrade_factor"] != modifiers.upgrade_cost_factor():
			return "gold and factors: %s" % str(data)
		if Array(data["unlocked"]) != Array(modifiers.unlocked_towers()).map(func(k: StringName) -> String: return String(k)) \
				or not data["evolvable"].is_empty() or not data["fusion_pairs"].is_empty():
			return "unlocked, evolvable, pairs: %s" % str(data)
	if _host.plans().size() != 3 or not _host.plans().has(1) or not (_host.plans()[a] as TowerPlan).ballot().is_empty():
		return "every voter starts with an empty plan"

	var plan := TowerPlan.new()
	plan.buys = {"cannon": 1}
	plan.ups = {TowerPlan.up_article(cannon.id, &""): 1}
	plan.spots = {"Canon 2": Vector2(300, 200)}
	_spy.lines.clear()
	guest_a.send_plan(plan)
	await _wait()
	if (_host.plans()[a] as TowerPlan).to_wire() != plan.to_wire():
		return "the host has the guest's plan: %s" % str(_host.plans())
	if not _spy.lines.has("[coop] plan peer=%d buys=1 spots=1 at=Canon 2:300,200" % a) or not _spy.lines.has("[coop] choice peer=%d kind=plan ok=true" % a):
		return "the log: %s" % str(_spy.lines)
	var second := TowerPlan.new()
	second.buys = {"frost": 2}
	guest_a.send_plan(second)
	if not _host.host_plan(plan):
		return "the host's own plan"
	await _wait()
	if (_host.plans()[a] as TowerPlan).to_wire() != second.to_wire() or (_host.plans()[1] as TowerPlan).to_wire() != plan.to_wire():
		return "a second plan replaces the first"

	# Wrong screen, damaged or not offered: ignored.
	var seq: int = guest_a.plan_data()["seq"]
	var other: Array = plan.to_wire()
	var bad: Array = [[seq - 1, other], ["1", other], [seq], [seq, other, 1], [seq, "plan"], [seq, {}], [seq, [{}, {}, [], []]]]
	for wrong: Dictionary in [{"buys": {"nothing": 1}}, {"buys": {"mortar": 1}}, {"ups": {TowerPlan.up_article(99, &""): 1}},
			{"ups": {TowerPlan.up_article(cannon.id, &"nothing"): 1}}, {"ups": {TowerPlan.up_article(cannon.id, &""): 2}},
			{"evolves": [cannon.id] as Array[int]}, {"fuses": ["fuse:1:2:nothing"] as Array[String]}]:
		var broken := TowerPlan.new()
		for field: String in wrong:
			broken.set(field, wrong[field])
		bad.append([seq, broken.to_wire()])
	for payload: Array in bad:
		guest_a.send_choice(&"plan", payload)
	await _wait()
	if (_host.plans()[a] as TowerPlan).to_wire() != second.to_wire():
		return "a bad plan is ignored: %s" % str((_host.plans()[a] as TowerPlan).to_wire())
	# Damaged plan_open: ignored.
	var before: Array = (guest_a.plan_data()["reserve"] as TowerReserve).to_wire()
	for args: Array in [[], [seq + 1, [], 1, 1.0, 1.0, PackedStringArray(), [], []], [seq + 1, reserve.to_wire(), "1", 1.0, 1.0, PackedStringArray(), [], []],
			[seq + 1, reserve.to_wire(), 1, 1.0, 1.0, PackedStringArray(), ["1"], []], [seq + 1, reserve.to_wire(), 1, 1.0, 1.0, PackedStringArray(), [], [[1]]]]:
		guest_a.call("_on_event", &"plan_open", args)
		if guest_a.plan_data()["seq"] != seq or (guest_a.plan_data()["reserve"] as TowerReserve).to_wire() != before:
			return "damaged plan_open: %s" % str(args)

	# A resync sends it again, same screen.
	guest_a.set("_plan", {})
	_fake_ms += 2000
	guest_a.send_resync()
	await _wait()
	if guest_a.plan_data().get("seq") != seq:
		return "a resync sends plan_open again"

	# A new BUILD screen starts over; the plan of a previous one is refused.
	await _enter_build(200)
	if guest_a.plan_data()["seq"] == seq or not (_host.plans()[a] as TowerPlan).ballot().is_empty():
		return "a new screen, empty plans"
	guest_a.send_choice(&"plan", [seq, second.to_wire()])
	await _wait()
	if not (_host.plans()[a] as TowerPlan).ballot().is_empty():
		return "the previous screen's plan"

	# Evolutions and fusions offered: two towers of the first legendary's pair.
	var def: TowerDef = stats.legendary_defs()[0]
	var sides: Array[TowerRecord] = []
	for side: String in ["a", "b"]:
		var want: Dictionary = def.fusion[side]
		var kind: StringName = want["kind"] if want["kind"] != TowerStats.FUSION_ANY else (&"tesla" if side == "a" else &"cannon")
		var record: TowerRecord = reserve.add_free(kind)
		reserve.try_upgrade(record, want["branch"] if want["branch"] != TowerStats.FUSION_ANY else stats.branch_ids(kind)[0], 100000, 1.0)
		var tower_def: TowerDef = stats.def_of(kind)
		if not tower_def.requirement_item(record.branch).is_empty():
			modifiers.note_team_item(tower_def.requirement_item(record.branch))
		else:
			modifiers.note_team_card(tower_def.requirement_card(record.branch))
		sides.append(record)
	(host_main.get("_hud") as CrystalHud).upgrade_panel().set_hero_spec(stats.def_of(sides[0].kind).requirement_spec(sides[0].branch))
	await _enter_build(200)
	var offered: Dictionary = guest_a.plan_data()
	if not offered["evolvable"].has(sides[0].id):
		return "evolvable: %s" % str(offered["evolvable"])
	var pair: Array = [sides[0].id, sides[1].id, String(def.id)]
	if offered["evolvable"].has(sides[1].id):
		if not offered["fusion_pairs"].has(pair):
			return "fusion pairs: %s" % str(offered["fusion_pairs"])
		var fusing := TowerPlan.new()
		fusing.ups = {TowerPlan.up_article(sides[0].id, &""): 1, TowerPlan.up_article(sides[1].id, &""): 1}
		fusing.evolves = [sides[0].id, sides[1].id]
		fusing.fuses = [TowerPlan.fuse_article(sides[1].id, sides[0].id, def.id)]
		guest_a.send_plan(fusing)
		await _wait()
		if (_host.plans()[a] as TowerPlan).to_wire() != fusing.to_wire():
			return "upgrade, evolve and fuse in one plan"
	else:
		return "setup: the second side cannot evolve"

	# A guest leaves: his plan goes.
	guest_b.send_plan(second)
	await _wait()
	_clients[1].close()
	await create_timer(0.8).timeout
	if _host.plans().has(b) or _host.plans().size() != 2:
		return "the leaver's plan is gone: %s" % str(_host.plans().keys())

	var screens: String = await _plan_screens(guest_a, a)
	if not screens.is_empty():
		return screens

	var reserved: String = _guest_evolution(a, stats)
	if not reserved.is_empty():
		return reserved
	var failed: String = await _resolutions(guest_a, a)
	if not failed.is_empty():
		return failed

	# Out of BUILD there is no plan.
	_state.begin_map()
	await _wait()
	if not _host.plans().is_empty() or _host.host_plan(plan):
		return "no plan out of BUILD"

	# Dictat pur never opens one.
	_host.set_democracy(false)
	guest_a.set("_plan", {})
	_spy.lines.clear()
	await _enter_build(200)
	_fake_ms += 2000
	guest_a.send_resync()
	await _wait()
	if not guest_a.plan_data().is_empty() or not _host.plans().is_empty() or _host.host_plan(TowerPlan.new()):
		return "Dictat pur: no plan"
	var placer: TowerPlacer = _mains[0].get("_placer")
	if _mains[0].get("_plan_controller") != null or not placer.visible or not placer.is_processing_unhandled_input():
		return "Dictat pur: the real placer is untouched"
	# Dictat pur: the countdown starts the wave as before, with nothing resolved.
	_spy.lines.clear()
	var gold: int = _state.gold
	_host.set_countdown(_mains[0].get("_coop_rules"), true)
	await _enter_build(200)
	_fake_ms += 1000000
	await _wait()
	if _state.phase != GameState.Phase.COMBAT or _state.gold != 200 or _resolved_count() != 0:
		return "Dictat pur: the countdown starts the wave (%d, %d)" % [_state.phase, gold]
	return ""


## The plan screens of BUILD: a controller on the host and the guests, the real placer muted, and a
## click on each feeding the host's box; the guest sees the build bar.
func _plan_screens(guest: CoopGuest, guest_id: int) -> String:
	await _enter_build(1000)
	var placer: TowerPlacer = _mains[0].get("_placer")
	if placer.visible or placer.is_processing() or placer.is_processing_unhandled_input():
		return "the host's placer is muted"
	var field: Rect2 = placer.field_rect()
	for i: int in 2:
		var main: Node = _mains[i]
		var controller: PlanController = main.get("_plan_controller")
		if controller == null:
			return "no plan screen on %d" % i
		var hud: CrystalHud = main.get("_hud")
		if not (hud.get("_build_box") as Control).visible or not (hud.get("_reserve_bar") as Control).visible:
			return "the build bar on %d" % i
		var counter: Label = hud.get("_plan_counter")
		controller.select_kind(&"cannon")
		var waiting: int = controller.waiting().size()
		for k: int in waiting + 1:  # The owned cannons first, or a buy.
			controller.select_kind(&"cannon")
			controller.click(field.position + Vector2(100.0 + 60.0 * k, 100.0 + 80.0 * i))
		if counter.text != CrystalHud.PLAN_TEXT % [controller.spent(), 1000] or controller.spent() <= 0:
			return "the counter on %d: %s" % [i, counter.text]
		if (main.get("_plan_view") as PlanView).ghost_count() != controller.ghosts().size():
			return "the ghosts on %d" % i
	await _wait()
	var peers: Array[int] = [1, guest_id]
	for i: int in 2:
		var mine: PlanController = _mains[i].get("_plan_controller")
		if (_host.plans()[peers[i]] as TowerPlan).to_wire() != mine.plan().to_wire():
			return "the plan of %d reaches the box: %s" % [i, str((_host.plans()[peers[i]] as TowerPlan).to_wire())]
	# A click on a ghost opens the panel; « Ramasser » removes it, the panel closes.
	var owner: PlanController = _mains[1].get("_plan_controller")
	var panel: TowerUpgradePanel = (_mains[1].get("_hud") as CrystalHud).upgrade_panel()
	var ghost: Dictionary = owner.ghosts().back()
	var ghosts: int = owner.ghosts().size()
	owner.click(ghost["spot"])
	if not panel.visible:
		return "the ghost's panel opens"
	var pick_up: Button = null
	for child: Node in panel.find_children("*", "Button", true, false):
		if (child as Button).text == "Ramasser":
			pick_up = child
	if pick_up == null:
		return "the panel has « Ramasser »"
	pick_up.pressed.emit()
	await _wait()
	if panel.visible or owner.ghosts().size() != ghosts - 1 or (_host.plans()[guest_id] as TowerPlan).to_wire() != owner.plan().to_wire():
		return "« Ramasser » removes the ghost everywhere"

	# A resync keeps the guest's plan.
	var kept: Array = (_mains[1].get("_plan_controller") as PlanController).plan().to_wire()
	_fake_ms += 2000
	guest.send_resync()
	await _wait()
	if (_mains[1].get("_plan_controller") as PlanController).plan().to_wire() != kept:
		return "a resync keeps the plan"
	var pot: String = await _plan_follows_pot()
	if not pot.is_empty():
		return pot
	_state.begin_map()
	_fake_ms += 1000
	await _wait()
	for i: int in 2:
		if _mains[i].get("_plan_controller") != null:
			return "the plan screen ends with BUILD on %d" % i
	if not placer.is_processing_unhandled_input():
		return "the host's placer comes back"
	var guest_placer: TowerPlacer = _mains[1].get("_placer")
	if guest_placer.visible or guest_placer.is_processing_unhandled_input():
		return "the guest's placer stays off"
	await _enter_build(200)
	return ""


## The budget of the plan screen follows the pot of BUILD, up and down, on the host and the guest.
## A plan that no longer fits can still be changed and reaches the host.
func _plan_follows_pot() -> String:
	for pot: int in [1050, 1]:
		if pot > _state.gold:
			_state.add_gold(pot - _state.gold)
		else:
			_state.spend_gold(_state.gold - pot)
		_fake_ms += 1000  # A snapshot goes out.
		await _wait()
		for i: int in 2:
			var controller: PlanController = _mains[i].get("_plan_controller")
			var counter: Label = (_mains[i].get("_hud") as CrystalHud).get("_plan_counter")
			if controller.budget() != pot or counter.text != CrystalHud.PLAN_TEXT % [controller.spent(), pot]:
				return "the budget follows the pot of %d on %d: %d, %s" % [pot, i, controller.budget(), counter.text]
	var mine: PlanController = _mains[1].get("_plan_controller")
	if mine.spent() <= mine.budget():
		return "setup: the guest's plan no longer fits"
	var ghost: Dictionary = mine.ghosts().back()
	var count: int = mine.ghosts().size()
	if not mine.act(ghost["label"], PlanController.PICK_UP) or mine.ghosts().size() != count - 1:
		return "an over-budget plan can still be changed"
	await _wait()
	if (_host.plans()[_ids[1]] as TowerPlan).to_wire() != mine.plan().to_wire():
		return "the changed over-budget plan reaches the host"
	return ""


## An evolution reserved to a specialization is ready when any connected player plays it.
func _guest_evolution(guest_id: int, stats: TowerStats) -> String:
	for def: TowerDef in stats.defs():
		for branch: StringName in def.branch_ids():
			var spec: StringName = def.requirement_spec(branch)
			if spec == &"":
				continue
			var record := TowerRecord.new()
			record.kind = def.id
			record.branch = branch
			record.level = TowerRecord.MAX_LEVEL
			var modifiers: PlayerModifiers = _mains[0].get("_modifiers")
			if not def.requirement_item(branch).is_empty():
				modifiers.note_team_item(def.requirement_item(branch))
			else:
				modifiers.note_team_card(def.requirement_card(branch))
			(_mains[0].get("_hud") as CrystalHud).upgrade_panel().set_hero_spec(&"nobody")
			var guest: Dictionary = (_host.get("_guests") as Dictionary)[guest_id]
			var own: String = guest["spec_id"]
			guest["spec_id"] = "nobody"
			if _host.team_evolution_status(record) != EvolutionRules.OTHER_HERO:
				return "nobody plays %s: %s" % [spec, _host.team_evolution_status(record)]
			guest["spec_id"] = String(spec)
			var status: StringName = _host.team_evolution_status(record)
			guest["spec_id"] = own
			return "" if status == EvolutionRules.READY else "a guest's evolution: %s" % status
	return "setup: no reserved evolution"


func _resolved_count() -> int:
	var count := 0
	for line: String in _spy.lines:
		if line.begins_with("[coop] plan_resolved"):
			count += 1
	return count


## The crystal arrives at once: the wave is over.
func _end_wave() -> void:
	(_mains[0].get("_spawner") as WaveSpawner).call("_on_crystal_arrived")
	await _wait()


## One BUILD screen where the host and the guest both plan one cannon.
func _plan_one_cannon(guest: CoopGuest) -> int:
	var reserve: TowerReserve = _mains[0].get("_reserve")
	var modifiers: PlayerModifiers = _mains[0].get("_modifiers")
	await _enter_build(1000)
	var plan := TowerPlan.new()
	plan.buys = {"cannon": 1}
	_host.host_plan(plan)
	guest.send_plan(plan)
	await _wait()
	_spy.lines.clear()
	return 1000 - reserve.price_of_next(&"cannon", modifiers.tower_cost_factor())


## Empty when the wave started after exactly one resolution buying one cannon.
func _check_resolved(how: String, gold_left: int, owned: int) -> String:
	await _wait()
	var reserve: TowerReserve = _mains[0].get("_reserve")
	if _state.phase != GameState.Phase.COMBAT or _state.gold != gold_left or reserve.records().size() != owned + 1:
		return "%s: phase %d, gold %d (%d), towers %d" % [how, _state.phase, _state.gold, gold_left, reserve.records().size()]
	if _resolved_count() != 1 or _spy.count("[coop] got plan_resolved") != 1 or not _host.plans().is_empty():
		return "%s: resolved once and told: %s" % [how, str(_spy.lines)]
	if not reserve.available().is_empty():
		return "%s: every tower is placed" % how
	await _end_wave()
	return ""


func _resolutions(guest: CoopGuest, guest_id: int) -> String:
	var reserve: TowerReserve = _mains[0].get("_reserve")
	var rules: CoopRules = _mains[0].get("_coop_rules")
	var failed := ""

	# The countdown reaches zero.
	var gold_left: int = await _plan_one_cannon(guest)
	var owned: int = reserve.records().size()
	_fake_ms += 1000000
	failed = await _check_resolved("countdown", gold_left, owned)
	if not failed.is_empty():
		return failed

	# « Forcer » (countdown off), pressed twice.
	_host.set_countdown(rules, false)
	gold_left = await _plan_one_cannon(guest)
	owned = reserve.records().size()
	var force: Button = _host.ready_button().get("_force_button")
	if not force.visible or not force.disabled:
		return "« Forcer » is shown in BUILD, locked at first"
	await create_timer(0.8).timeout
	if force.disabled:
		return "« Forcer » unlocks"
	force.pressed.emit()
	_host.host_force()
	if force.visible:
		return "« Forcer » goes after the resolution"
	failed = await _check_resolved("Forcer", gold_left, owned)
	if not failed.is_empty():
		return failed

	# Space is « Forcer », behind the same lock.
	gold_left = await _plan_one_cannon(guest)
	owned = reserve.records().size()
	var space := InputEventAction.new()
	space.action = &"start_wave"
	space.pressed = true
	_host.ready_button().set_force_visible(true)  # Locked again, as on a screen just opened.
	_mains[0].call("_unhandled_input", space)
	await _wait()
	if _state.phase != GameState.Phase.BUILD or _resolved_count() != 0:
		return "Space does nothing while « Forcer » is locked"
	await create_timer(0.8).timeout
	_mains[0].call("_unhandled_input", space)
	_mains[0].call("_unhandled_input", space)
	failed = await _check_resolved("space", gold_left, owned)
	if not failed.is_empty():
		return failed

	# Everybody « Prêt », then a zero in the same frame.
	gold_left = await _plan_one_cannon(guest)
	owned = reserve.records().size()
	_host.host_set_ready(true)
	_host.call("_set_ready", guest_id, true)
	_host.countdown_expired.emit(&"build")
	failed = await _check_resolved("all ready", gold_left, owned)
	if not failed.is_empty():
		return failed

	# With the countdown on, Space is « Forcer » too: it does not skip the plans.
	_host.set_countdown(rules, true)
	await _plan_one_cannon(guest)
	_mains[0].call("_unhandled_input", space)
	await _wait()
	if _state.phase != GameState.Phase.BUILD or _resolved_count() != 0:
		return "countdown on: Space does nothing"
	return ""
