## Logic check for TowerPlan (coop 4b): cost, wire form and ballot. Run with:
## godot --headless -s res://tests/unit/net/tower_plan_check.gd
## Prints "TOWER PLAN OK" or "TOWER PLAN FAIL: <case>" then quits.
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.


func _init() -> void:
	var failed: String = _errors.verdict(_run())
	print("TOWER PLAN %s" % ("OK" if failed.is_empty() else "FAIL: " + failed))
	quit(0 if failed.is_empty() else 1)


func _run() -> String:
	var stats: TowerStats = TowerStats.load_from_file("res://assets/data/towers.json")
	var reserve := TowerReserve.new(stats)
	var plan := TowerPlan.new()
	plan.buys = {"cannon": 2}
	var base: int = stats.cost_of(&"cannon")
	if plan.cost(reserve, 1.0, 1.0) != base + base + stats.price_step:
		return "two cannons, the price rises: %d" % plan.cost(reserve, 1.0, 1.0)
	if plan.cost(reserve, 0.5, 1.0) != roundi(base * 0.5) + roundi((base + stats.price_step) * 0.5):
		return "the discount"
	if not reserve.records().is_empty() or reserve.price_of_next(&"cannon", 1.0) != base:
		return "cost does not touch the reserve"
	var owned: TowerRecord = reserve.add_free(&"cannon")
	var branches: Array[StringName] = stats.branch_ids(&"cannon")
	# Level 3 listed before the branch: the branch is still tried first.
	plan.buys = {}
	plan.ups = {TowerPlan.up_article(owned.id, &""): 1, TowerPlan.up_article(owned.id, branches[0]): 1}
	if plan.cost(reserve, 1.0, 0.5) != roundi(stats.upgrade_costs[0] * 0.5) + roundi(stats.upgrade_costs[1] * 0.5):
		return "two upgrades: %d" % plan.cost(reserve, 1.0, 0.5)
	if owned.level != 1:
		return "cost does not upgrade the tower"
	for impossible: Dictionary in [{TowerPlan.up_article(owned.id, &""): 1}, {TowerPlan.up_article(99, branches[0]): 1},
			{TowerPlan.up_article(owned.id, branches[0]): 1, TowerPlan.up_article(owned.id, branches[1]): 1},
			{TowerPlan.up_article(owned.id, &"nothing"): 1}]:
		plan.ups = impossible
		if plan.cost(reserve, 1.0, 1.0) != -1:
			return "impossible upgrade: %s" % str(impossible)
	plan.ups = {}
	plan.buys = {"nothing": 1}
	if plan.cost(reserve, 1.0, 1.0) != -1:
		return "impossible purchase"
	plan.buys = {"cannon": 1}
	plan.ups = {TowerPlan.up_article(2, branches[0]): 1}  # The id the planned cannon would get.
	if plan.cost(reserve, 1.0, 1.0) != -1:
		return "a planned tower is not upgraded"

	plan.buys = {"cannon": 2, "frost": 1}
	plan.ups = {"up:1:%s" % branches[0]: 1, "up:1:": 1}
	plan.evolves = [3]
	plan.fuses = ["fuse:5:4:laser"]
	plan.spots = {"Canon 1": Vector2(400, 300), "Glace 1": Vector2(10.5, 20)}
	var expected: Dictionary = {"buy:cannon": 2, "buy:frost": 1, "up:1:%s" % branches[0]: 1, "up:1:": 1, "evolve:3": 1, "fuse:4:5:laser": 1}
	if plan.ballot() != expected:
		return "ballot: %s" % str(plan.ballot())
	if not TowerPlan.new().ballot().is_empty():
		return "empty ballot"
	if TowerPlan.parse_up("up:1:") != {"id": 1, "branch": &""} or not TowerPlan.parse_up("up:x:a").is_empty() \
			or TowerPlan.parse_fuse(TowerPlan.fuse_article(7, 2, &"x")) != {"a": 2, "b": 7, "legendary": &"x"} \
			or not TowerPlan.parse_fuse("fuse:1:1:x").is_empty():
		return "article parsing"

	var wire: Array = bytes_to_var(var_to_bytes(plan.to_wire()))
	var back: TowerPlan = TowerPlan.from_wire(wire)
	if back == null or back.to_wire() != plan.to_wire() or back.ballot() != expected or back.spots != plan.spots:
		return "round trip"
	for bad: Array in [[], [{}, {}, [], []], [[], {}, [], [], {}], [{}, [], [], [], {}], [{}, {}, {}, [], {}], [{}, {}, [], {}, {}],
			[{}, {}, [], [], []],
			[{1: 1}, {}, [], [], {}], [{"cannon": 0}, {}, [], [], {}], [{"cannon": "1"}, {}, [], [], {}], [{"cannon": 1.0}, {}, [], [], {}],
			[{"cannon": 100}, {}, [], [], {}], [{"a:b": 1}, {}, [], [], {}],
			[{}, {"up:1": 1}, [], [], {}], [{}, {"up:0:": 1}, [], [], {}], [{}, {"up:1:": 3}, [], [], {}], [{}, {1: 1}, [], [], {}],
			[{}, {}, ["1"], [], {}], [{}, {}, [0], [], {}], [{}, {}, [1, 1], [], {}],
			[{}, {}, [], [1], {}], [{}, {}, [], ["fuse:1:2"], {}], [{}, {}, [], ["fuse:1:2:x", "fuse:1:2:x"], {}],
			[{}, {}, [], [], {1: Vector2.ZERO}], [{}, {}, [], [], {"Canon 1": [1, 2]}], [{}, {}, [], [], {"Canon 1": Vector2(INF, 0)}],
			[{}, {}, [], [], {"x".repeat(65): Vector2.ZERO}]]:
		if TowerPlan.from_wire(bad) != null:
			return "damaged plan accepted: %s" % str(bad)
	return ""
