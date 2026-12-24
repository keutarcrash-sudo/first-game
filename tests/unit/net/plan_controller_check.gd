## Logic check for PlanController (coop 4b): simulated clicks and panel actions, no network. Run with:
## godot --headless -s res://tests/unit/net/plan_controller_check.gd
## Prints "PLAN CONTROLLER OK" or "PLAN CONTROLLER FAIL: <case>" then quits.
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const FIELD := Rect2(0, 0, 1000, 600)
const CRYSTAL := Vector2(500, 300)

var _stats: TowerStats
var _changes := 0
var _refusals := 0
var _clicked: Array[String] = []
var _dismissed := 0


func _init() -> void:
	var failed: String = _errors.verdict(_run())
	print("PLAN CONTROLLER %s" % ("OK" if failed.is_empty() else "FAIL: " + failed))
	quit(0 if failed.is_empty() else 1)


func _placement(spot: Vector2, radius: float, occupied: Array) -> bool:
	return PlacementRules.is_spot_valid(spot, radius, FIELD, CRYSTAL, 40.0, occupied)


func _make(reserve: TowerReserve, budget: int, extra: Dictionary = {}) -> PlanController:
	var data: Dictionary = {"cost_factor": 1.0, "upgrade_factor": 1.0, "unlocked": PackedStringArray(["cannon", "frost"]),
			"evolvable": [], "fusion_pairs": []}
	data.merge(extra, true)
	var controller := PlanController.new()
	controller.setup(reserve, budget, data, _placement, TowerLabels.names_of(_stats))
	controller.plan_changed.connect(func(_plan: TowerPlan) -> void: _changes += 1)
	controller.not_enough_gold.connect(func() -> void: _refusals += 1)
	controller.ghost_clicked.connect(func(label: String, _at: Vector2) -> void: _clicked.append(label))
	controller.dismiss_requested.connect(func() -> void: _dismissed += 1)
	root.add_child(controller)
	return controller


func _row(controller: PlanController, label: String, action: String) -> Dictionary:
	for row: Dictionary in controller.panel_model(label).get("rows", []):
		if row["action"] == action:
			return row
	return {}


func _run() -> String:
	_stats = TowerStats.load_from_file("res://assets/data/towers.json")
	var reserve := TowerReserve.new(_stats)
	var first: TowerRecord = reserve.add_free(&"cannon")
	var second: TowerRecord = reserve.add_free(&"cannon")
	var before: Array = reserve.to_wire()
	var price: int = reserve.price_of_next(&"cannon", 1.0)
	var controller: PlanController = _make(reserve, price + 10)
	if controller.selected_record() != first or controller.waiting().size() != 2:
		return "the first waiting tower is selected"
	if controller.spent() != 0 or controller.budget() != price + 10:
		return "an empty plan costs nothing"

	# Owned towers: placed for free, one after the other.
	controller.click(Vector2(100, 100))
	if controller.plan().spots != {"Canon 1": Vector2(100, 100)} or controller.spent() != 0 or _changes != 1:
		return "placing Canon 1: %s" % str(controller.plan().spots)
	if controller.selected_record() != second or controller.waiting() != [second]:
		return "then Canon 2"
	controller.click(Vector2(200, 100))
	if controller.selected_record() != null or controller.selected_kind() != &"cannon" or _changes != 2:
		return "then buying a cannon"

	# A purchase.
	controller.click(Vector2(300, 100))
	if controller.plan().buys != {"cannon": 1} or controller.plan().spots.get("Canon 3") != Vector2(300, 100) \
			or controller.spent() != price or _changes != 3:
		return "buying Canon 3: %s %s %d" % [str(controller.plan().buys), str(controller.plan().spots), controller.spent()]
	if controller.ghosts().size() != 3:
		return "three ghosts"
	# On a ghost: its panel, nothing bought.
	controller.click(Vector2(302, 101))
	if _clicked != ["Canon 3"] or _changes != 3:
		return "a ghost click: %s" % str(_clicked)
	# Overlapping, on the crystal, outside, on the edges: refused.
	for spot: Vector2 in [Vector2(320, 100), CRYSTAL, Vector2(-5, 100), Vector2(1000, 400), Vector2(999, 400),
			Vector2(700, 600), Vector2(700, 599), Vector2(1000, 600), Vector2(983, 400), Vector2(700, 583), Vector2.INF]:
		controller.select_kind(&"frost")
		controller.click(spot)
	if controller.plan().buys != {"cannon": 1} or _changes != 3 or _refusals != 0:
		return "refused spots: %s %s" % [str(controller.plan().buys), str(controller.plan().spots)]
	# Above the budget: refused, the plan does not change.
	controller.select_kind(&"cannon")
	controller.click(Vector2(700, 100))
	if controller.plan().buys != {"cannon": 1} or controller.spent() != price or _changes != 3 or _refusals != 1:
		return "above the budget"
	if controller.price_of_next(&"cannon") != price + _stats.price_step:
		return "the next price counts the planned one: %d" % controller.price_of_next(&"cannon")

	# A branch above what is left is greyed and refused; with more gold it is bought.
	var branches: Array[StringName] = _stats.branch_ids(&"cannon")
	var up: String = TowerPlan.up_article(first.id, branches[0])
	if not _row(controller, "Canon 1", up)["disabled"] or controller.act("Canon 1", up) or not controller.plan().ups.is_empty():
		return "an upgrade above the budget"
	controller.refresh(reserve, 1000, {"cost_factor": 1.0, "upgrade_factor": 1.0, "unlocked": PackedStringArray(["cannon", "frost"]),
			"evolvable": [first.id, second.id], "fusion_pairs": [[first.id, second.id, "laser"]]})
	if controller.plan().buys != {"cannon": 1}:
		return "refresh keeps the plan"
	_changes = 0
	if not controller.act("Canon 1", up) or controller.plan().ups != {up: 1} or _changes != 1 \
			or controller.spent() != price + _stats.upgrade_costs[0]:
		return "branch upgrade: %s %d" % [str(controller.plan().ups), controller.spent()]
	if not _row(controller, "Canon 1", up).is_empty():
		return "one branch per tower"
	var level3: String = TowerPlan.up_article(first.id, &"")
	if not controller.act("Canon 1", level3) or controller.spent() != price + _stats.upgrade_costs[0] + _stats.upgrade_costs[1]:
		return "level 3 in the same plan"
	var evolve: String = "evolve:%d" % first.id
	if not controller.act("Canon 1", evolve) or not controller.plan().evolves.has(first.id):
		return "evolve"
	# Fusion once both are evolved in the plan.
	var fuse: String = TowerPlan.fuse_article(first.id, second.id, &"laser")
	if not _row(controller, "Canon 1", fuse).is_empty():
		return "no fusion with a partner not evolved"
	for action: String in [TowerPlan.up_article(second.id, branches[1]), TowerPlan.up_article(second.id, &""), "evolve:%d" % second.id, fuse]:
		if not controller.act("Canon 2", action):
			return "second tower: %s" % action
	if controller.plan().fuses != ([fuse] as Array[String]) or not _row(controller, "Canon 1", fuse).is_empty():
		return "one planned fusion"
	if controller.plan().cost(reserve, 1.0, 1.0) != controller.spent():
		return "the plan the host checks"
	if not controller.act("Canon 1", PlanController.CANCEL) or controller.plan().evolves != ([second.id] as Array[int]) \
			or not controller.plan().fuses.is_empty() or controller.plan().ups.size() != 2:
		return "cancel the upgrades of Canon 1: %s" % str(controller.plan().to_wire())
	controller.act("Canon 2", PlanController.CANCEL)

	# « Ramasser ».
	if not controller.act("Canon 1", PlanController.PICK_UP) or controller.plan().spots.has("Canon 1") \
			or controller.selected_record() != first:
		return "pick up an owned tower"
	controller.select_kind(&"cannon")
	controller.click(Vector2(400, 100))
	if controller.plan().spots.get("Canon 4") != Vector2(400, 100):
		return "Canon 4: %s" % str(controller.plan().spots)
	var spent_two: int = controller.spent()
	_changes = 0
	if not controller.act("Canon 3", PlanController.PICK_UP) or controller.plan().buys != {"cannon": 1} or _changes != 1:
		return "pick up a purchase"
	if controller.plan().spots.get("Canon 3") != Vector2(400, 100) or controller.plan().spots.has("Canon 4") \
			or controller.spent() != price or spent_two <= price:
		return "the later purchase takes its number, the gold comes back: %s" % str(controller.plan().spots)
	controller.act("Canon 3", PlanController.PICK_UP)
	if not controller.plan().buys.is_empty() or controller.spent() != 0:
		return "no purchase left"
	if controller.act("Canon 9", PlanController.PICK_UP) or controller.act("Canon 2", "up:99:"):
		return "an action not offered"

	# The open panel: a click on the field only closes it.
	controller.set_panel_open(true)
	_changes = 0
	controller.click(Vector2(800, 500))
	if _dismissed != 1 or _changes != 0:
		return "the panel is dismissed first"
	controller.set_panel_open(false)
	# Just inside the edges: accepted, and every stored spot is inside the arena.
	controller.select_kind(&"cannon")
	controller.click(Vector2(1000 - 19, 600 - 19))
	if controller.plan().buys != {"cannon": 1}:
		return "a spot just inside the right and bottom edges"
	for spot: Vector2 in controller.plan().spots.values():
		if not FIELD.has_point(spot):
			return "a stored spot outside the arena"
	if reserve.to_wire() != before:
		return "the reserve copy never changes"
	controller.queue_free()
	return ""
