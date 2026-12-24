## Integration check for the co-op shop (coop 4a): the host gives a bought item to a player. First host +
## guest in one SceneTree over ENet on 127.0.0.1, then the real main scene (host alone): « Pour qui ? »,
## the banner and F7.
## Run with: godot --headless -s res://tests/unit/net/coop_shop_check.gd
## Prints "COOP SHOP OK" or "COOP SHOP FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const STATS_PATH := "res://assets/data/hero_stats.json"
const DEFENCE_PATH := "res://assets/data/defence_stats.json"
const PROCS_PATH := "res://assets/data/procs.json"
const SPECS_PATH := "res://assets/data/specializations.json"
const ABILITIES_PATH := "res://assets/data/abilities.json"
const RARITIES_PATH := "res://assets/data/card_rarities.json"
const ITEMS_PATH := "res://assets/data/items.json"
const COOP_PATH := "res://assets/data/coop.json"
const SAVE_PATH := "user://coop_shop_check.json"


## Minimal guest: records what the host sends.
class RecordingGuest:
	extends CoopNetBase
	var events: Array = []  # [name, args]

	func _on_event(event_name: StringName, args: Array) -> void:
		events.append([event_name, args])

	func of(event_name: StringName) -> Array:
		var found: Array = []
		for e: Array in events:
			if e[0] == event_name:
				found.append(e[1])
		return found


var _stats: HeroStats
var _rules: ProcRules
var _field: Rect2


func _init() -> void:
	_main()


func _main() -> void:
	var failed: String = await _run()
	if failed.is_empty():
		failed = await _run_main_scene()
	DirAccess.remove_absolute(SAVE_PATH)  # Written by the F7 crystals.
	failed = _errors.verdict(failed)
	print("COOP SHOP %s" % ("OK" if failed.is_empty() else "FAIL: " + failed))
	quit(0 if failed.is_empty() else 1)


func _wait() -> void:
	await create_timer(0.2).timeout


func _make_hero(parent: Node) -> Hero:
	var bullets := Node2D.new()
	parent.add_child(bullets)
	var hero := Hero.new()
	parent.add_child(hero)
	hero.setup(_stats, _field, bullets, _rules)
	var specs: SpecializationCatalog = SpecializationCatalog.load_from_file(SPECS_PATH, _rules)
	hero.equip(specs.specs[0], PlayerModifiers.new(_rules), RandomNumberGenerator.new())
	hero.set_physics_process(false)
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
	var rarities: CardRarities = CardRarities.load_from_file(RARITIES_PATH)
	var specs: SpecializationCatalog = SpecializationCatalog.load_from_file(SPECS_PATH, _rules)
	var abilities: AbilityCatalog = AbilityCatalog.load_from_file(ABILITIES_PATH, specs)
	var items: ItemCatalog = ItemCatalog.load_from_file(ITEMS_PATH, rarities, specs, _rules, abilities)
	if items == null or defence == null:
		return "load data"
	var coop: CoopRules = CoopRules.load_from(COOP_PATH)
	if coop == null:
		return "load coop rules"
	_field = Rect2(Vector2.ZERO, _stats.arena_size)
	var team_item: ItemDef = items.get_item("plans_ingenieur")
	if team_item == null or not coop.all_team_effects(team_item.effects):
		return "plans_ingenieur is a team item"
	var generic: Array[ItemDef] = []
	var reserved: ItemDef = null
	for item: ItemDef in items.all():
		if item.requires_spec.is_empty() and not coop.all_team_effects(item.effects):
			generic.append(item)
		elif item.requires_spec == specs.specs[0].id and reserved == null:
			reserved = item
	if generic.size() < 2 or reserved == null:
		return "two generic items and a reserved one"

	var port := 0
	var server := ENetMultiplayerPeer.new()
	for candidate in range(25100, 25200):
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
	var guest := RecordingGuest.new()
	guest.name = CoopNetBase.NODE_NAME
	guest_branch.add_child(guest)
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

	var client2 := ENetMultiplayerPeer.new()
	if client2.create_client("127.0.0.1", port) != OK:
		return "second client create"
	var guest2_branch: Node = _branch("Guest2", client2)
	var guest2 := RecordingGuest.new()
	guest2.name = CoopNetBase.NODE_NAME
	guest2_branch.add_child(guest2)
	waited = 0
	while (client2.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED or host_branch.multiplayer.get_peers().size() < 2) and waited < 300:
		await process_frame
		waited += 1
	var guest2_id: int = client2.get_unique_id()

	var crystal := Crystal.new()
	host_branch.add_child(crystal)
	crystal.setup(defence, 0.0)
	var state := GameState.new(100)
	state.begin_map()
	state.begin_place()
	var roster := HeroRoster.new()
	var host_hero: Hero = _make_hero(host_branch)
	roster.add(host_hero)
	var host := CoopHost.new()
	host.name = CoopNetBase.NODE_NAME
	host_branch.add_child(host)
	var spec_id: String = specs.specs[0].id
	var players: Array[Dictionary] = [{"peer_id": 1, "name": "Hôte", "spec_id": spec_id}, {"peer_id": guest_id, "name": "Zoé", "spec_id": "maitre_feu"},
		{"peer_id": guest2_id, "name": "Max", "spec_id": "maitre_eau"}]
	var team_modifiers: PlayerModifiers = host_hero.modifiers()  # The host's: the team's.
	var main_stub: Node = (load("res://src/game/main.gd") as GDScript).new()  # For its real team share.
	main_stub.set("_coop_rules", coop)
	main_stub.set("_modifiers", team_modifiers)
	host.setup({
		"rules": coop,
		"roster": roster, "crystal": crystal, "state": state,
		"hero_factory": func(_spec: String) -> Hero: return _make_hero(host_branch),
		"item_catalog": items,
		"shop_price": func(item: ItemDef) -> int: return items.price_of(item) - 1,
		"apply_item": Callable(main_stub, "apply_guest_item"),
	}, players)
	guest.send_ready()
	guest2.send_ready()
	await create_timer(0.4).timeout
	var guest_hero: Hero = host.hero_of(guest_id)

	var recipients: Array[Dictionary] = host.shop_recipients()
	var zoe: Dictionary = {}
	for player: Dictionary in recipients:
		if player["peer_id"] == guest_id:
			zoe = player
	if recipients.size() != 3 or recipients[0]["peer_id"] != 1 or zoe.get("name") != "Zoé" or zoe.get("spec_id") != "maitre_feu":
		return "recipients: %s" % str(recipients)
	if recipients[0]["color"] == recipients[1]["color"]:
		return "team colours"

	# Refused: nothing is spent or given.
	state.gold = 0
	if host.give_shop_item(guest_id, generic[0].id) or guest_hero.modifiers().owns_item(generic[0].id):
		return "not enough gold"
	state.gold = 1000
	if host.can_receive(guest_id, reserved) or host.give_shop_item(guest_id, reserved.id) or state.gold != 1000:
		return "an archer item is refused to the fire hero"
	if not host.can_receive(1, reserved):
		return "the archer host may receive it"
	if host.give_shop_item(guest_id, "nothing") or host.give_shop_item(4242, generic[0].id) or state.gold != 1000:
		return "unknown item or peer"

	# The gift to the guest.
	var item: ItemDef = generic[0]
	if not host.can_receive(guest_id, item) or not host.give_shop_item(guest_id, item.id):
		return "the gift"
	await _wait()
	if state.gold != 1000 - (items.price_of(item) - 1):
		return "the pot pays the shop price: %d" % state.gold
	if not guest_hero.modifiers().owns_item(item.id) or host_hero.modifiers().owns_item(item.id):
		return "the item goes to the guest's hero"
	if guest.of(&"item_taken") != [[guest_id, item.id]] or guest.of(&"shop_given") != [[guest_id, item.id]]:
		return "item_taken and shop_given: %s %s" % [str(guest.of(&"item_taken")), str(guest.of(&"shop_given"))]
	var gold: int = state.gold
	if host.can_receive(guest_id, item) or host.give_shop_item(guest_id, item.id) or state.gold != gold:
		return "the same item is not given twice"

	# For the host's own hero.
	if not host.give_shop_item(1, generic[1].id) or not host_hero.modifiers().owns_item(generic[1].id):
		return "the host's gift"
	await _wait()
	if guest.of(&"item_taken").size() != 1 or guest.of(&"shop_given").size() != 2:
		return "a host's gift: shop_given only"

	# A team item: once given, the team has it, nobody else may get it.
	main_stub.set("_item_catalog", items)
	main_stub.set("_rng", RandomNumberGenerator.new())
	main_stub.set("_rarities", rarities)
	var guest2_pool: ItemPool = main_stub.call("_make_guest_item_pool", host.hero_of(guest2_id), "maitre_eau")
	if not guest2_pool.draw(items.all().size(), 1).has(team_item):
		return "the team item can be drawn before anybody has it"
	if not host.give_shop_item(guest_id, team_item.id):
		return "the team item to a guest"
	await _wait()
	gold = state.gold
	var cost_factor: float = team_modifiers.upgrade_cost_factor()
	for peer_id: int in [1, guest_id, guest2_id]:
		if host.can_receive(peer_id, team_item) or host.give_shop_item(peer_id, team_item.id):
			return "a team item is not given twice (peer %d)" % peer_id
	if state.gold != gold:
		return "the refused team item costs nothing"
	if not is_equal_approx(cost_factor, 0.8) or team_modifiers.upgrade_cost_factor() != cost_factor:
		return "the tower discount applies once: %f" % team_modifiers.upgrade_cost_factor()
	if not host.can_receive(guest2_id, generic[0]):
		return "a hero item another player has is still allowed"
	var drawn: Array[ItemDef] = guest2_pool.draw(items.all().size(), 1)
	if drawn.has(team_item):
		return "a team item the team owns is not offered to another player's treasure"
	if not drawn.has(generic[0]):
		return "a hero item another player has is still offered"
	main_stub.free()

	# The guest's banner.
	var coop_guest := CoopGuest.new()
	root.add_child(coop_guest)
	var treasure := TreasureScreen.new()
	root.add_child(treasure)
	coop_guest.set_treasure_screen(treasure, items, null)
	coop_guest.set_players(players)
	var said: Array[String] = []
	coop_guest.shop_announced.connect(func(text: String) -> void: said.append(text))
	for args: Array in [[], [guest_id], ["x", item.id], [guest_id, "nothing"], [guest_id, 3]]:
		coop_guest.call("_on_event", &"shop_given", args)
	coop_guest.call("_on_event", &"shop_given", [guest_id, item.id])
	if said != ["Zoé reçoit %s" % item.display_name]:
		return "banner text: %s" % str(said)
	coop_guest.queue_free()

	# The guest left: nothing paid, nothing given.
	gold = state.gold
	client.close()
	waited = 0
	while host_branch.multiplayer.get_peers().has(guest_id) and waited < 300:
		await process_frame
		waited += 1
	await _wait()
	gold = state.gold
	if host.give_shop_item(guest_id, generic[1].id) or state.gold != gold:
		return "a departed guest gets nothing and costs nothing"
	if host.shop_recipients().size() != 2:
		return "a departed guest has no button"
	host_branch.queue_free()
	guest_branch.queue_free()
	client2.close()
	guest2_branch.queue_free()
	await _wait()
	return ""


func _run_main_scene() -> String:
	var main: Node = (load("res://src/game/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await _wait()
	var state: GameState = main.get("_state")
	var specs: SpecializationCatalog = main.get("_specs")
	main.set("_progress", SaveProgress.new())  # No web node: no opening card choice.
	main.get("_start_menu").visible = false
	main.call("_on_spec_chosen", specs.specs[0])
	var players: Array[Dictionary] = [{"peer_id": 1, "name": "Hôte", "spec_id": specs.specs[0].id}]
	if main.call("start_coop_host", players, false) == null:
		return "main: host"
	var run: WorldRun = main.get("_world_run")
	var shop: ShopScreen = main.get("_shop_screen")
	var map_screen: WorldMapScreen = main.get("_map_screen")
	var cheats: DebugCheats = main.get("_cheats")
	var modifiers: PlayerModifiers = main.get("_modifiers")
	for place: Dictionary in run.map.columns[0]:
		place["type"] = WorldMap.REST
	(run.map.columns[0][run.map.size_of(0) - 1] as Dictionary)["type"] = WorldMap.SHOP
	var f7 := InputEventAction.new()
	f7.action = &"debug_crystals"
	f7.pressed = true

	# The consulted map: F7 keeps giving crystals.
	cheats.set("_save_path", SAVE_PATH)
	var progress: SaveProgress = cheats.get("_progress")
	var saved_before: String = JSON.stringify(progress.to_data())
	cheats.call("_input", f7)
	if state.phase != GameState.Phase.MAP or shop.visible:
		return "main: F7 on a consulted map enters nothing"
	if JSON.stringify(progress.to_data()) == saved_before or ((main.get("_hud") as CrystalHud).get("_banner_label") as Label).text != DebugCheats.BANNER_CRYSTALS % DebugCheats.CRYSTAL_AMOUNT:
		return "main: F7 on a consulted map gives crystals"
	# Choosing map: F7 enters the shop.
	main.call("_open_map", true)
	cheats.call("_input", f7)
	if state.phase != GameState.Phase.PLACE or not shop.visible or map_screen.visible or run.node != run.map.size_of(0) - 1:
		return "main: F7 enters the reachable shop"

	# Dictat pur without a countdown: « Prêt » does not turn « Partir » into the Démocrachie mark.
	var ready: ReadyButton = (main.get("_coop_host") as CoopHost).ready_button()
	var leave: Button = shop.get("_leave_button")
	var leave_text: String = leave.text
	(ready.get("_button") as Button).button_pressed = true
	if leave.text != leave_text:
		return "main: Dictat, « Prêt » changes « Partir » into « %s »" % leave.text
	run.start_world(run.map)
	state.begin_map()
	main.call("_open_map", true)
	cheats.call("_input", f7)
	if state.phase != GameState.Phase.PLACE or not shop.visible:
		return "main: the shop again (phase %d)" % state.phase

	state.gold = 1000
	shop.refresh(state.gold, true)  # The stall only lets a click buy what it was last told the team can pay.
	var item: ItemDef = (shop.get("_items") as Array)[0]
	var stall_size: int = (shop.get("_items") as Array).size()
	shop.call("_on_item_pressed", item)
	var picker: RecipientPicker = shop.get("_picker")
	if not picker.visible or state.gold != 1000 or modifiers.owns_item(item.id):
		return "main: « Pour qui ? » first"
	picker.cancelled.emit()
	picker.close()
	if (shop.get("_items") as Array).size() != stall_size or state.gold != 1000:
		return "main: cancelled, nothing moves"
	shop.call("_on_item_pressed", item)
	picker.close()
	picker.chosen.emit(1)
	if not modifiers.owns_item(item.id) or state.gold >= 1000 or (shop.get("_items") as Array).size() != stall_size - 1:
		return "main: given, paid, off the stall"
	var line: String = "Hôte reçoit %s" % item.display_name
	var hud: CrystalHud = main.get("_hud")
	if (hud.get("_banner_label") as Label).text != line or (shop.get("_notice") as Label).text != line:
		return "main: the host sees « %s »" % line

	# A guest's departure closes the choice.
	shop.call("_on_item_pressed", (shop.get("_items") as Array)[0])
	(main.get("_coop_host") as CoopHost).guest_left.emit(main.get("_hero"))
	if picker.visible:
		return "main: a departure closes the choice"

	# A team item a guest got: neither the host's treasure nor his stall draws it any more.
	var host_pool: ItemPool = main.get("_item_pool")
	var catalog: ItemCatalog = main.get("_item_catalog")
	var team_item: ItemDef = catalog.get_item("plans_ingenieur")
	if not modifiers.owns_item(team_item.id) and not host_pool.draw(catalog.all().size(), 1).has(team_item):
		return "main: the team item is drawable"
	modifiers.note_team_item(team_item.id)
	if host_pool.draw(catalog.all().size(), 1).has(team_item):
		return "main: a team item the team owns is not drawn again"
	main.queue_free()
	return ""
