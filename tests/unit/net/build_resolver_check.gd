## Logic check of BuildResolver (coop 4b): a real reserve, placer and state, no network.
## Run with: godot --headless -s res://tests/unit/net/build_resolver_check.gd
## Prints "BUILD RESOLVER OK" or "BUILD RESOLVER FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const DEFENCE_PATH := "res://assets/data/defence_stats.json"
const PROCS_PATH := "res://assets/data/procs.json"
const TOWERS_PATH := "res://assets/data/towers.json"
const COOP_PATH := "res://assets/data/coop.json"
const FIELD := Rect2(0.0, 0.0, 1600.0, 1200.0)
const CRYSTAL_AT := Vector2(800.0, 600.0)

var _stats: TowerStats
var _defence: DefenceStats
var _procs: ProcRules
var _rules: CoopRules
var _nodes: Array[Node] = []
var _reserve: TowerReserve
var _placer: TowerPlacer
var _state: GameState
var _modifiers: PlayerModifiers
var _crystal: Crystal
var _rng: RandomNumberGenerator


func _init() -> void:
	_main()


func _main() -> void:
	await process_frame  # Let the tree start, so nodes added later are ready at once.
	var failed: String = _run()
	failed = _errors.verdict(failed)
	print("BUILD RESOLVER %s" % ("OK" if failed.is_empty() else "FAIL: " + failed))
	quit(0 if failed.is_empty() else 1)


## A new empty world with [param gold] in the pot.
func _world(gold: int) -> void:
	for node: Node in _nodes:
		node.free()
	var enemies := Node2D.new()
	var bullets := Node2D.new()
	var towers := Node2D.new()
	_crystal = Crystal.new()
	var designator := TargetDesignator.new()
	_placer = TowerPlacer.new()
	_nodes = [enemies, bullets, towers, _crystal, designator, _placer]
	for node: Node in _nodes:
		root.add_child(node)
	_crystal.setup(_defence, 0.0)
	_crystal.global_position = CRYSTAL_AT
	_state = GameState.new(gold)
	designator.setup(_state, enemies, _stats)
	_modifiers = PlayerModifiers.new(_procs)
	var unlocked: Array[StringName] = [&"cannon", &"frost", &"mortar", &"tesla"]
	_modifiers.set_starting_towers(unlocked)
	_reserve = TowerReserve.new(_stats)
	_placer.setup(_stats, _state, FIELD, _crystal, towers, enemies, bullets, _procs, _modifiers, designator, _reserve)
	_rng = RandomNumberGenerator.new()
	_rng.seed = 7


func _plan(buys: Dictionary = {}, spots: Dictionary = {}, ups: Dictionary = {}) -> TowerPlan:
	var plan := TowerPlan.new()
	plan.buys = buys
	plan.spots = spots
	plan.ups = ups
	return plan


func _resolve(plans: Array, evolution_status: Callable = Callable()) -> Dictionary:
	var by_peer: Dictionary = {}
	for i: int in plans.size():
		by_peer[i + 1] = plans[i]
	return BuildResolver.resolve(by_peer, _reserve, _placer, _state, _modifiers, _crystal, _rules, _rng, evolution_status)


func _at(record: TowerRecord) -> Vector2:
	var tower: Tower = _placer.tower_of(record.id)
	return Vector2.INF if tower == null else tower.position


func _overlap() -> bool:
	var spots: Array = _placer.occupied_spots()
	for i: int in spots.size():
		for j: int in range(i + 1, spots.size()):
			if (spots[i][0] as Vector2).distance_to(spots[j][0]) < float(spots[i][1]) + float(spots[j][1]) - 0.01:
				return true
	return false


func _run() -> String:
	_stats = TowerStats.load_from_file(TOWERS_PATH)
	_defence = DefenceStats.load_from_file(DEFENCE_PATH)
	_procs = ProcRules.load_from_file(PROCS_PATH)
	_rules = CoopRules.load_from(COOP_PATH)
	if _stats == null or _defence == null or _procs == null or _rules == null:
		return "load data"

	# The example of the spec: one cannon and one frost.
	_world(300)
	var price: int = _reserve.price_of_next(&"cannon", 1.0) + _reserve.price_of_next(&"frost", 1.0)
	var result: Dictionary = _resolve([_plan({"cannon": 2, "frost": 1}), _plan({"cannon": 1, "frost": 1}), _plan({"mortar": 1})])
	if _reserve.records().size() != 2 or _state.gold != 300 - price or result["placed"] != 2 or result["left_in_reserve"] != 0:
		return "the spec's example: %s, gold %d" % [result, _state.gold]
	var names: Array = result["bought"].duplicate()
	names.sort()
	var label_of: Dictionary = TowerLabels.names_of(_stats)
	var expected: Array = ["%s 1" % label_of[&"cannon"], "%s 1" % label_of[&"frost"]]
	expected.sort()
	if names != expected or not (result["summary"] as String).begins_with("Achetés : "):
		return "the summary: %s" % result["summary"]
	if _overlap():
		return "towers nobody placed overlap"

	# Placed by two players: the mean. The second copy bought is « Canon 3 » (one already owned).
	_world(300)
	var first: TowerRecord = _reserve.add_free(&"cannon")
	var one := "%s 1" % label_of[&"cannon"]
	var two := "%s 2" % label_of[&"cannon"]
	var three := "%s 3" % label_of[&"cannon"]
	_reserve.add_free(&"cannon")
	_resolve([_plan({"cannon": 1}, {one: Vector2(300, 300), three: Vector2(1200, 300)}), _plan({"cannon": 1}, {one: Vector2(500, 300)})])
	if _at(first) != Vector2(400, 300):
		return "the mean of two spots: %s" % _at(first)
	if _at(_reserve.records()[2]) != Vector2(1200, 300):
		return "the bought copy's label: %s" % _at(_reserve.records()[2])
	if not _reserve.records()[1].placed or _at(_reserve.records()[1]).distance_to(CRYSTAL_AT) > 120.0:
		return "nobody placed %s: near the crystal, got %s" % [two, _at(_reserve.records()[1])]

	# The same mean twice: the second goes to the nearest valid spot.
	_world(0)
	first = _reserve.add_free(&"cannon")
	var second: TowerRecord = _reserve.add_free(&"cannon")
	_resolve([_plan({}, {one: Vector2(300, 300), two: Vector2(300, 300)})])
	if _at(first) != Vector2(300, 300) or not second.placed or _overlap() or _at(second).distance_to(Vector2(300, 300)) > 60.0:
		return "same spot twice: %s and %s" % [_at(first), _at(second)]

	# Upgrades: 2 of 3 yes, 1 of 3 no.
	_world(300)
	first = _reserve.add_free(&"cannon")
	second = _reserve.add_free(&"cannon")
	var branch: StringName = _stats.branch_ids(&"cannon")[0]
	var upgrade: int = _reserve.upgrade_cost(first, 1.0)
	var up_first: String = TowerPlan.up_article(first.id, branch)
	result = _resolve([_plan({}, {}, {up_first: 1}), _plan({}, {}, {up_first: 1, TowerPlan.up_article(second.id, branch): 1}), _plan()])
	if first.level != 2 or first.branch != branch or second.level != 1 or _state.gold != 300 - upgrade or result["upgraded"].size() != 1:
		return "upgrades: %s, gold %d" % [result, _state.gold]

	# Two levels and the evolution in one plan: the branch first, then level 3, then the evolution.
	_world(1000)
	first = _reserve.add_free(&"cannon")
	var plan: TowerPlan = _plan({}, {}, {TowerPlan.up_article(first.id, &""): 1, TowerPlan.up_article(first.id, branch): 1})
	plan.evolves = [first.id]
	var ready: Callable = func(record: TowerRecord) -> StringName:
		return EvolutionRules.READY if record.level == TowerRecord.MAX_LEVEL else EvolutionRules.NEEDS_LEVEL
	result = _resolve([plan], ready)
	if first.level != 3 or not first.evolved or result["evolved"].size() != 1 or result["evolutions_refused"] != 0:
		return "upgrade then evolve: %s" % result
	_world(1000)
	first = _reserve.add_free(&"cannon")
	plan = _plan()
	plan.evolves = [first.id]
	result = _resolve([plan], ready)
	if first.evolved or result["evolutions_refused"] != 1:
		return "an evolution not allowed is refused: %s" % result

	# A level 1 tower is offered to evolve when one of its branches could (two levels in one plan).
	_world(1000)
	first = _reserve.add_free(&"cannon")
	var box := PlanBox.new()
	box.setup(_reserve, _modifiers, _stats, func(record: TowerRecord) -> StringName:
		return EvolutionRules.READY if record.branch == branch else EvolutionRules.MISSING)
	box.begin([1] as Array[int])
	var offered: Array = box.args(1, 1000)
	plan = _plan({}, {}, {TowerPlan.up_article(first.id, branch): 1, TowerPlan.up_article(first.id, &""): 1})
	plan.evolves = [first.id]
	if offered[6] != [first.id] or not box.cast(1, plan.to_wire()):
		return "a level 1 tower may be upgraded and evolved in one plan: %s" % str(offered[6])

	# Fusions after the placement: too far, then close enough.
	var def: TowerDef = _stats.legendary_defs()[0]
	for close: bool in [false, true]:
		_world(1000)
		var sides: Array[TowerRecord] = []
		for side: String in ["a", "b"]:
			var want: Dictionary = def.fusion[side]
			var kind: StringName = want["kind"] if want["kind"] != TowerStats.FUSION_ANY else (&"tesla" if side == "a" else &"cannon")
			var record: TowerRecord = _reserve.add_free(kind)
			_reserve.try_upgrade(record, want["branch"] if want["branch"] != TowerStats.FUSION_ANY else _stats.branch_ids(kind)[0], 100000, 1.0)
			_reserve.try_upgrade(record, &"", 100000, 1.0)
			if not _reserve.evolve(record):
				return "setup: evolve %s" % kind
			sides.append(record)
		var labels: Dictionary = TowerLabels.labels(_reserve.records(), label_of)
		plan = _plan({}, {labels[sides[0].id]: Vector2(200, 200),
				labels[sides[1].id]: Vector2(240, 200) if close else Vector2(1400, 1000)})
		plan.fuses = [TowerPlan.fuse_article(sides[0].id, sides[1].id, def.id)]
		result = _resolve([plan])
		if close:
			if result["fusions_refused"] != 0 or _reserve.records().size() != 1 or _reserve.records()[0].kind != def.id \
					or not _reserve.records()[0].placed:
				return "fusion of neighbours: %s" % result
		elif result["fusions_refused"] != 1 or _reserve.records().size() != 2 or not sides[0].placed or not sides[1].placed \
				or not (result["summary"] as String).contains("Fusion impossible : tours trop loin"):
			return "fusion too far: %s" % result

	# More than the pot: never below zero, the copies too expensive are skipped.
	_world(60)
	var greedy: TowerPlan = _plan({"cannon": 99, "frost": 99}, {}, {})
	result = _resolve([greedy])
	if _state.gold < 0 or _state.gold != 10 or _reserve.records().size() != 1:
		return "a greedy plan: gold %d, %s" % [_state.gold, result]
	_world(0)
	first = _reserve.add_free(&"cannon")
	result = _resolve([_plan({"cannon": 1}, {}, {TowerPlan.up_article(first.id, branch): 1})])
	if _state.gold != 0 or _reserve.records().size() != 1 or first.level != 1 or not first.placed:
		return "an empty pot: %s" % result

	# A spot off the field: the plan is refused when it arrives; resolved anyway, the tower is placed.
	_world(100)
	first = _reserve.add_free(&"cannon")
	var guard := PlanBox.new()
	guard.setup(_reserve, _modifiers, _stats, Callable(), FIELD)
	guard.begin([1] as Array[int])
	guard.args(1, 100)
	for away: Vector2 in [Vector2(1e30, 0), Vector2(-5000, 300)]:
		if guard.cast(1, _plan({}, {one: away}).to_wire()):
			return "a spot off the field is refused: %s" % away
		_placer.return_all_towers()
		result = _resolve([_plan({}, {one: away})])
		if not first.placed or not FIELD.has_point(_at(first)):
			return "a spot off the field still places the tower: %s at %s" % [result, _at(first)]

	# One branch per tower, one level per article, level 3 written « up:<id>: » only.
	var other: StringName = _stats.branch_ids(&"cannon")[1]
	for ups: Dictionary in [{TowerPlan.up_article(first.id, branch): 2}, {TowerPlan.up_article(first.id, &""): 2},
			{TowerPlan.up_article(first.id, branch): 1, TowerPlan.up_article(first.id, other): 1}]:
		if TowerPlan.from_wire(_plan({}, {}, ups).to_wire()) != null:
			return "too many upgrades in one plan: %s" % ups
	_reserve.try_upgrade(first, branch, 100000, 1.0)
	guard.args(2, 100000)
	if guard.cast(1, _plan({}, {}, {TowerPlan.up_article(first.id, branch): 1}).to_wire()) \
			or not guard.cast(1, _plan({}, {}, {TowerPlan.up_article(first.id, &""): 1}).to_wire()):
		return "level 3 is written without a branch"

	# A locked kind is never bought, an empty plan set buys nothing.
	_world(500)
	result = _resolve([_plan({"flamethrower": 1})])
	if not _reserve.records().is_empty() or _state.gold != 500 or result["summary"] != BuildResolver.NOTHING_TEXT:
		return "a locked kind: %s" % result
	return ""
