## Check of what the co-op host's game does when a countdown reaches zero (coop 4a): the real main
## scene, host only (no connection), with an injected clock; also a click and the zero together.
## Run with: godot --headless -s res://tests/unit/net/coop_countdown_main_check.gd
## Prints "COOP COUNTDOWN MAIN OK" or "COOP COUNTDOWN MAIN FAIL: <case>" then quits.
extends SceneTree

var _main_node: Node
var _fake_ms := 1000


func _init() -> void:
	_main()


func _main() -> void:
	var failed: String = await _run()
	print("COOP COUNTDOWN MAIN %s" % ("OK" if failed.is_empty() else "FAIL: " + failed))
	quit(0 if failed.is_empty() else 1)


func _frames() -> void:
	for i: int in 3:
		await process_frame


func _expire() -> void:
	_fake_ms += 46_000
	await _frames()


func _run() -> String:
	await process_frame
	_main_node = (load("res://src/game/main.tscn") as PackedScene).instantiate()
	root.add_child(_main_node)
	await _frames()
	var main: Node = _main_node
	var state: GameState = main.get("_state")
	main.set("_progress", SaveProgress.new())  # No web node: no opening card choice.
	main.get("_start_menu").visible = false
	main.call("_on_spec_chosen", (main.get("_specs") as SpecializationCatalog).specs[0])
	var players: Array[Dictionary] = [{"peer_id": 1, "name": "Hôte", "spec_id": (main.get("_specs") as SpecializationCatalog).specs[0].id}]
	var host: CoopHost = main.call("start_coop_host", players, true)
	if host == null:
		return "host"
	host.set_clock(func() -> int: return _fake_ms)
	var map_screen: WorldMapScreen = main.get("_map_screen")
	var shop: ShopScreen = main.get("_shop_screen")
	var rest: RestScreen = main.get("_rest_screen")
	var run: WorldRun = main.get("_world_run")
	# The countdown of the first map started with the host (with the real clock): start it again.
	if state.phase != GameState.Phase.MAP or host.countdown_left() <= 0:
		return "a countdown already runs on the opening map"
	host.begin_countdown(&"map")

	# Map in consultation: « C'est parti ! ».
	await _expire()
	if state.phase != GameState.Phase.BUILD or map_screen.visible:
		return "consultation map: build at zero"
	if host.countdown_left() != 45:
		return "the build phase has its countdown: %d" % host.countdown_left()

	# Build: the wave starts.
	await _expire()
	if state.phase != GameState.Phase.COMBAT:
		return "build: the wave starts at zero"
	if host.countdown_left() != -1:
		return "no countdown in combat"

	# Choosing map: a reachable place is entered. Every place of the column is a shop.
	for place: Dictionary in run.map.columns[0]:
		place["type"] = WorldMap.SHOP
	state.begin_map()
	main.call("_open_map", true)
	await _expire()
	if state.phase != GameState.Phase.PLACE or run.column != 0 or not run.map.size_of(0) > run.node or map_screen.visible:
		return "choosing map: a place at zero"
	if not shop.visible or host.countdown_left() != 45:
		return "the shop has its countdown"
	# Shop: « Partir ».
	await _expire()
	if state.phase != GameState.Phase.BUILD or shop.visible:
		return "shop: left at zero"

	# Rest: the hurt heroes are healed, else the crystal, else it is left.
	var hero: Hero = main.get("_hero")
	var crystal: Crystal = main.get("_crystal")
	for case: int in 3:
		for place: Dictionary in run.map.columns[0]:
			place["type"] = WorldMap.REST
		run.start_world(run.map)
		hero.health().current = hero.health().max_hp - (30.0 if case == 0 else 0.0)
		crystal.current_hp = crystal.max_hp - (30.0 if case < 2 else 0.0)
		state.begin_map()
		main.call("_open_map", true)
		main.call("_on_place_chosen", 0)
		if not rest.visible or host.countdown_left() != 45:
			return "the rest has its countdown (case %d)" % case
		var crystal_before: float = crystal.current_hp
		await _expire()
		if state.phase != GameState.Phase.BUILD or rest.visible:
			return "rest: left at zero (case %d)" % case
		if case == 0 and (hero.health().current <= hero.health().max_hp - 30.0 or crystal.current_hp != crystal_before):
			return "rest: the heroes first"
		if case == 1 and crystal.current_hp <= crystal_before:
			return "rest: then the crystal"

	# Treasure: no countdown.
	for place: Dictionary in run.map.columns[0]:
		place["type"] = WorldMap.TREASURE
	run.start_world(run.map)
	state.begin_map()
	main.call("_open_map", true)
	main.call("_on_place_chosen", 0)
	if state.phase == GameState.Phase.PLACE and host.countdown_left() != -1:
		return "the treasure has no countdown"
	main.call("_end_place")

	# The host's click and the zero in the same frame: one step only.
	for place: Dictionary in run.map.columns[0]:
		place["type"] = WorldMap.SHOP
	run.start_world(run.map)
	(main.get("_treasure_screen") as TreasureScreen).visible = false
	state.begin_map()
	main.call("_open_map", true)
	main.call("_on_place_chosen", 0)
	var phases: Array[int] = []
	state.phase_changed.connect(func(phase: GameState.Phase) -> void: phases.append(int(phase)))
	_fake_ms += 46_000
	shop.visible = false
	shop.left.emit()  # « Partir », then the zero of the shop.
	await _frames()
	if phases != [int(GameState.Phase.BUILD)] or host.countdown_left() != 45:
		return "click then zero: one build only: %s" % str(phases)

	# Defeat: the countdown stops.
	main.call("_lose")
	if host.countdown_left() != -1:
		return "defeat stops the countdown"
	paused = false
	return ""
