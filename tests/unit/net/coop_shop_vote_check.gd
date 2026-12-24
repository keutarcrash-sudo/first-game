## Integration check of the Démocrachie shop (coop 4b): the real main scene three times (host + 2
## guests) over ENet on 127.0.0.1, with an injected host clock and seed; clicks go through the screens'
## own buttons. Also: Dictat pur still buys at once.
## Run with: godot --headless -s res://tests/unit/net/coop_shop_vote_check.gd
## Prints "COOP SHOP VOTE OK" or "COOP SHOP VOTE FAIL: <case>" then quits (exit 1 on failure).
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
var _run_map: WorldRun
var _fake_ms := 1000
var _catalog: ItemCatalog


func _init() -> void:
	_main()


func _main() -> void:
	OS.add_logger(_spy)
	var failed: String = await _run()
	failed = _errors.verdict(failed)
	paused = false
	print("COOP SHOP VOTE %s" % ("OK" if failed.is_empty() else "FAIL: " + failed))
	quit(0 if failed.is_empty() else 1)


func _wait() -> void:
	await create_timer(0.25).timeout


func _expire() -> void:
	_fake_ms += 46_000
	await _wait()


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


func _ready_button(i: int) -> ReadyButton:
	for child: Node in _mains[i].get_children():
		if child is ReadyButton:
			return child
	return null


## A new choosing map at the start of the world, every place of the first column of type [param type].
func _open_map(type: StringName) -> void:
	for place: Dictionary in _run_map.map.columns[0]:
		place["type"] = type
	_run_map.start_world(_run_map.map)
	if _state.phase == GameState.Phase.MAP:
		_state.begin_build()  # A new screen: a new number and countdown.
	_state.begin_map()
	_mains[0].call("_open_map", true)
	_fake_ms += 1000  # A snapshot goes out: the guests' phase follows.
	await _wait()


func _shop(i: int) -> ShopScreen:
	return _mains[i].get("_shop_screen")


## The live children of the box [param box] (a rebuilt row keeps its old ones until freed).
func _live(box: Node) -> Array:
	return box.get_children().filter(func(child: Node) -> bool: return not child.is_queued_for_deletion())


## The card button of the item [param id] on player [param i]'s stall.
func _card(i: int, id: String) -> Button:
	var items: Array[ItemDef] = _shop(i).items()
	var cards: Array = _live(_shop(i).get("_row"))
	for index: int in items.size():
		if items[index].id == id:
			var node: Node = cards[index]
			return node as Button if node is Button else node.get_child(0) as Button
	return null


## The button of [param peer_id] in player [param i]'s « Pour qui ? ».
func _who(i: int, peer_id: int) -> Button:
	var recipients: Array = _shop(i).get("_recipients")
	var buttons: Array = _live((_shop(i).get("_picker") as RecipientPicker).get("_row"))
	for index: int in recipients.size():
		if recipients[index]["peer_id"] == peer_id:
			return buttons[index]
	return null


## Player [param i] clicks the item then « Pour qui ? » [param peer_id].
func _propose(i: int, id: String, peer_id: int) -> void:
	_card(i, id).pressed.emit()
	_who(i, peer_id).pressed.emit()


func _repair(i: int) -> void:
	(_shop(i).get("_repair_button") as Button).pressed.emit()


func _box() -> BallotBox:
	return _host.get("_ballots")


func _owns(peer_id: int, id: String) -> bool:
	var hero: Hero = (_mains[0].get("_roster") as HeroRoster).local() if peer_id == 1 else _host.hero_of(peer_id)
	return hero.modifiers().owns_item(id)


func _price(id: String) -> int:
	return _mains[0].call("_shop_item_price", _catalog.get_item(id))


## Enters a shop with the items [param ids] on the stall and [param gold] in the pot.
func _enter_shop(ids: Array, gold: int) -> void:
	await _open_map(WorldMap.SHOP)
	_state.gold = gold
	_mains[0].call("_on_place_chosen", 0)
	var stall: Array[ItemDef] = []
	for id: String in ids:
		stall.append(_catalog.get_item(id))
	_mains[0].call("_open_shop", stall)
	_fake_ms += 1000
	await _wait()


func _run() -> String:
	await process_frame
	var port := 0
	var server := ENetMultiplayerPeer.new()
	for candidate in range(25200, 25300):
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
		if _mains[i].call("start_coop_guest", _ids[i], spec_id, players, i == 2, true) == null:  # Guest B: countdown, no « Prêt ».
			return "guest %d" % i
	await create_timer(1.0).timeout
	_state = host_main.get("_state")
	_run_map = host_main.get("_world_run")
	var column: Array = _run_map.map.columns[0]
	while column.size() < 3:
		column.append((column[0] as Dictionary).duplicate(true))
	var rng: RandomNumberGenerator = host_main.get("_rng")
	var rules: CoopRules = host_main.get("_coop_rules")
	_host.set_countdown(rules, true)

	_catalog = host_main.get("_item_catalog")
	var a: int = _ids[1]
	var b: int = _ids[2]
	var crystal: Crystal = host_main.get("_crystal")
	var repair_cost: int = (host_main.get("_modifiers") as PlayerModifiers).shop_price(_catalog.crystal_repair_cost)

	# The majority: aimant for guest B (2 votes), bottes alone, repair asked twice by one and once by another.
	crystal.current_hp = crystal.max_hp - 50.0
	await _enter_shop(["aimant", "bottes"], 500)
	if _host.vote_kind() != &"shop":
		return "the shop is voted"
	for i: int in 3:
		if not _shop(i).visible or not _shop(i).is_voting() or _shop(i).items().size() != 2:
			return "every player has the stall (player %d)" % i
	if (_shop(2).get("_leave_button") as Button).visible or not (_shop(1).get("_leave_button") as Button).visible:
		return "« Partir » only for a player who has a « Prêt »"
	_propose(0, "aimant", b)
	_propose(1, "aimant", b)
	_propose(2, "bottes", 1)
	_propose(2, "aimant", a)
	_propose(2, "aimant", a)  # A second click takes it back.
	_repair(0)
	_repair(0)
	_repair(1)
	await _wait()
	if _state.gold != 500 or _owns(b, "aimant"):
		return "a click only votes"
	var expected: Dictionary = {
		BallotBox.item_article("aimant", b): {1: 1, a: 1},
		BallotBox.item_article("bottes", 1): {b: 1},
		BallotBox.REPAIR: {1: 2, a: 1},
	}
	if _box().tally() != expected:
		return "the tally: %s" % str(_box().tally())
	for i: int in 3:
		var dots: Dictionary = _shop(i).get("_dots")
		if (dots.get(BallotBox.item_article("aimant", b), []) as Array).size() != 2 or ((_shop(i).get("_repair_dots") as VoteDots).colors()).size() != 3:
			return "the dots and totals (player %d): %s" % [i, str(dots)]
	if _shop(2).ballot() != {BallotBox.item_article("bottes", 1): 1} or _shop(0).ballot()[BallotBox.REPAIR] != 2:
		return "each screen marks its own: %s" % str(_shop(2).ballot())
	# A resync gives the shop, the votes and his own ballot back.
	_fake_ms += 2000
	_shop(1).close()
	(_mains[1].get("_coop_guest") as CoopGuest).send_resync()
	await _wait()
	if not _shop(1).visible or _shop(1).ballot() != {BallotBox.item_article("aimant", b): 1, BallotBox.REPAIR: 1}:
		return "a resync gives the shop back: %s" % str(_shop(1).ballot())
	# « −1 » takes a repair back, another click asks it again.
	(_shop(0).get("_remove_repair_button") as Button).pressed.emit()
	await _wait()
	if _box().tally()[BallotBox.REPAIR] != {1: 1, a: 1}:
		return "« −1 »"
	_repair(0)
	await _wait()
	var hp: float = crystal.current_hp
	await _expire()
	if not _owns(b, "aimant") or _owns(1, "bottes") or _owns(a, "aimant"):
		return "guest B gets the aimant, nothing else"
	if not (_mains[2].get("_modifiers") as PlayerModifiers).owns_item("aimant"):
		return "guest B's own hero has it"
	if not is_equal_approx(crystal.current_hp, hp + _catalog.crystal_repair_hp) or _state.gold != 500 - _price("aimant") - repair_cost:
		return "one repair, paid once: %f %d" % [crystal.current_hp - hp, _state.gold]
	if _state.phase != GameState.Phase.BUILD:
		return "the shop is left"
	for i: int in 3:
		if _shop(i).visible:
			return "the shop closes (player %d)" % i
	var line: String = "[coop] vote_resolved kind=shop result=%s,%s tie=false" % [BallotBox.item_article("aimant", b), BallotBox.REPAIR]
	if not _spy.lines.has(line) and not _spy.lines.has("[coop] vote_resolved kind=shop result=%s,%s tie=false" % [BallotBox.REPAIR, BallotBox.item_article("aimant", b)]):
		return "vote_resolved: %s" % str(_spy.lines)

	# A pot for one of two: the most voted one.
	await _enter_shop(["bottes", "coeur_de_neon"], maxi(_price("bottes"), _price("coeur_de_neon")))
	_propose(0, "bottes", 1)
	_propose(1, "bottes", 1)
	for i: int in 3:
		_propose(i, "coeur_de_neon", 1)
	await _wait()
	await _expire()
	if not _owns(1, "coeur_de_neon") or _owns(1, "bottes"):
		return "the most voted is bought first"

	# Equal votes and a pot for one: the seed decides, the same way twice.
	var drawn: Array[bool] = []
	var rng_shop: RandomNumberGenerator = host_main.get("_rng")
	for peer_id: int in [a, b]:
		await _enter_shop(["gachette", "poudre_noire"], maxi(_price("gachette"), _price("poudre_noire")))
		for i: int in 2:
			_propose(i, "gachette", peer_id)
			_propose(i, "poudre_noire", peer_id)
		await _wait()
		_spy.lines.clear()
		rng_shop.seed = 5
		await _expire()
		if _owns(peer_id, "gachette") == _owns(peer_id, "poudre_noire"):
			return "exactly one of the two"
		if not Array(_spy.lines).any(func(l: String) -> bool: return l.begins_with("[coop] vote_resolved kind=shop") and l.ends_with("tie=true")):
			return "the draw is told: %s" % str(_spy.lines)
		drawn.append(_owns(peer_id, "gachette"))
	if drawn[0] != drawn[1]:
		return "same seed, same item: %s" % str(drawn)

	# A team item the team already owns: greyed, and skipped even when voted.
	(host_main.get("_modifiers") as PlayerModifiers).note_team_item("plans_ingenieur")
	await _enter_shop(["plans_ingenieur"], 500)
	_card(1, "plans_ingenieur").pressed.emit()
	if not _who(1, a).disabled:
		return "a team item the team owns is greyed"
	(_shop(1).get("_picker") as RecipientPicker).close()
	var seq: int = (_mains[1].get("_coop_guest") as CoopGuest).get("_vote_seq")
	var team: String = BallotBox.item_article("plans_ingenieur", a)
	for i: int in [1, 2]:
		(_mains[i].get("_coop_guest") as CoopGuest).send_choice(&"vote", [seq, {team: 1}])
	await _wait()
	await _expire()
	if _owns(a, "plans_ingenieur") or _state.gold != 500:
		return "a team item already owned is skipped"

	# Damaged ballots and events: ignored.
	await _enter_shop(["bouclier_cristal"], 500)
	var guest: CoopGuest = _mains[1].get("_coop_guest")
	seq = guest.get("_vote_seq")
	var good: String = BallotBox.item_article("bouclier_cristal", a)
	for payload: Array in [[seq - 1, {good: 1}], ["x", {good: 1}], [seq], [seq, {good: 1}, 1], [seq, [good]], [seq, good],
			[seq, {good: "1"}], [seq, {good: 1.0}], [seq, {good: -1}], [seq, {good: 2}], [seq, {1: 1}], [seq, {"item:bottes:1": 1}],
			[seq, {good: 1, "nothing": 1}], [seq, {BallotBox.REPAIR: 1000}]]:
		guest.send_choice(&"vote", payload)
	await _wait()
	if not _box().tally().is_empty():
		return "bad ballots are ignored: %s" % str(_box().tally())
	for args: Array in [[], [1], [seq, ["bouclier_cristal"], 1, 1.0, false, [], [1], {}], [seq, [3], 1, 1.0, false, [1], [1], {}],
			[seq, ["bouclier_cristal"], 1, 1.0, false, ["x"], [1], {}], [seq, ["bouclier_cristal"], 1, 1.0, false, [1], ["x"], {}]]:
		_shop(1).close()
		guest.call("_on_event", &"shop_shown", args)
		if _shop(1).visible:
			return "damaged shop_shown: %s" % str(args)
	await _expire()

	# A guest leaves: his ballot no longer counts and nothing can be voted to him.
	await _enter_shop(["bouclier_cristal", "pansement_dore", "oeil_de_faucon"], 500)
	_propose(2, "bouclier_cristal", a)
	_propose(1, "bouclier_cristal", a)
	_propose(0, "pansement_dore", 1)
	_propose(1, "pansement_dore", 1)
	_propose(0, "oeil_de_faucon", b)
	_propose(1, "oeil_de_faucon", b)
	await _wait()
	_card(1, "bouclier_cristal").pressed.emit()  # His « Pour qui ? » stays open over the departure.
	_clients[1].close()
	await create_timer(0.8).timeout
	if _box().ballots().size() != 2 or _box().tally().has(BallotBox.item_article("oeil_de_faucon", b)):
		return "the leaver's ballot is gone: %s" % str(_box().tally())
	for i: int in 2:
		if (_shop(i).get("_recipients") as Array).size() != 2:
			return "the leaver is not listed (player %d)" % i
	if _shop(1).ballot() != {BallotBox.item_article("bouclier_cristal", a): 1, BallotBox.item_article("pansement_dore", 1): 1}:
		return "the other ballots stay: %s" % str(_shop(1).ballot())
	var picker: RecipientPicker = _shop(1).get("_picker")
	if not picker.visible or _live(picker.get("_row")).size() != 2:
		return "« Pour qui ? » stays open, without the leaver"
	picker.close()
	# The same shop sent again while a click is still on its way: the ballot stays.
	_propose(1, "oeil_de_faucon", 1)
	(_mains[1].get("_coop_guest") as CoopGuest).call("_on_event", &"shop_shown", _host.get("_shop_args"))
	if not _shop(1).ballot().has(BallotBox.item_article("oeil_de_faucon", 1)):
		return "a shop sent again keeps the ballot"
	_propose(1, "oeil_de_faucon", 1)
	await _wait()
	var gold: int = _state.gold
	await _expire()
	if _owns(a, "bouclier_cristal") or not _owns(1, "pansement_dore") or _state.gold != gold - _price("pansement_dore"):
		return "the majority of those who stay"

	# Without a countdown: « Partir » is « Prêt », and « Forcer » decides.
	_host.set_countdown(rules, false)
	await _enter_shop(["bottes"], 500)
	var leave: Button = _shop(0).get("_leave_button")
	if not leave.visible or not (_shop(1).get("_leave_button") as Button).visible:
		return "« Partir » without a countdown"
	_propose(0, "bottes", a)
	_propose(1, "bottes", a)
	leave.pressed.emit()
	await _wait()
	if _state.phase != GameState.Phase.PLACE or not _ready_button(0).is_ready_pressed() or leave.text != "Partir ✓":
		return "« Partir » says « Prêt » only"
	(_shop(1).get("_leave_button") as Button).pressed.emit()
	await _wait()
	if _state.phase != GameState.Phase.BUILD or not _owns(a, "bottes"):
		return "all ready: the shop is decided"

	# The guest was « Prêt » on the map vote: at the shop that follows he is not, and it says so.
	await _open_map(WorldMap.SHOP)
	_ready_button(1).toggle()
	await _wait()
	if not _ready_button(1).is_ready_pressed():
		return "guest A is ready on the map"
	_mains[0].call("_on_place_chosen", 0)
	_fake_ms += 1000
	await _wait()
	if not _shop(1).visible or _ready_button(1).is_ready_pressed() or (_shop(1).get("_leave_button") as Button).text != "Partir":
		return "the guest's « Partir » at a new shop: %s" % (_shop(1).get("_leave_button") as Button).text

	# « Forcer » is locked at each new vote: a double click cannot decide the next one.
	await _open_map(WorldMap.REST)
	var force: Button = _ready_button(0).get("_force_button")
	if not force.visible or not force.disabled:
		return "« Forcer » locked when a vote opens"
	await create_timer(0.8).timeout
	(host_main.get("_crystal") as Crystal).current_hp = 10.0
	force.pressed.emit()
	await process_frame
	if _host.vote_kind() != &"rest" or not force.disabled:
		return "the map vote opens the rest's, locked again"
	force.pressed.emit()
	if _host.vote_kind() != &"rest":
		return "a double click does not decide the next vote"
	await create_timer(0.8).timeout
	force.pressed.emit()
	if _state.phase != GameState.Phase.BUILD:
		return "« Forcer » once armed"
	await _enter_shop(["coeur_de_neon"], 500)
	if not force.visible:
		return "« Forcer » at the shop"
	await create_timer(0.8).timeout
	force.pressed.emit()
	if _state.phase != GameState.Phase.BUILD:
		return "« Forcer » decides the shop"
	await _wait()

	# Dictat pur: the host's click buys at once, the guests have no shop.
	_host.set_democracy(false)
	_host.set_countdown(rules, true)
	await _open_map(WorldMap.SHOP)
	_state.gold = 500
	_mains[0].call("_on_place_chosen", 0)
	var stall: Array[ItemDef] = [_catalog.get_item("bourse_percee")]
	_mains[0].call("_open_shop", stall)
	await _wait()
	if _host.vote_kind() != &"" or _shop(0).is_voting() or _shop(1).visible:
		return "Dictat pur: no vote"
	_propose(0, "bourse_percee", 1)
	if not _owns(1, "bourse_percee") or _state.gold != 500 - _price("bourse_percee") or not _shop(0).visible:
		return "Dictat pur: bought at once"
	(_shop(0).get("_leave_button") as Button).pressed.emit()
	if _state.phase != GameState.Phase.BUILD:
		return "Dictat pur: « Partir » leaves"
	return ""
