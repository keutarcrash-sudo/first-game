## Logic check for TowerReserve.to_wire / from_wire (coop 4b): the copy a guest plans on has the
## same towers and the same prices. Run with:
## godot --headless -s res://tests/unit/towers/tower_reserve_wire_check.gd
## Prints "TOWER RESERVE WIRE OK" or "TOWER RESERVE WIRE FAIL: <case>" then quits.
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const RICH := 100000


func _init() -> void:
	var failed: String = _errors.verdict(_run())
	print("TOWER RESERVE WIRE %s" % ("OK" if failed.is_empty() else "FAIL: " + failed))
	quit(0 if failed.is_empty() else 1)


func _run() -> String:
	var stats: TowerStats = TowerStats.load_from_file("res://assets/data/towers.json")
	var reserve := TowerReserve.new(stats)
	var cannon: TowerRecord = reserve.buy(&"cannon", RICH, 1.0)
	var frost: TowerRecord = reserve.buy(&"frost", RICH, 1.0)
	reserve.buy(&"cannon", RICH, 1.0)
	reserve.add_free(&"frost")
	reserve.try_upgrade(cannon, stats.branch_ids(&"cannon")[0], RICH, 1.0)
	reserve.mark_placed(frost)
	# An evolved tower of each side of the first legendary, fused; then another evolved one.
	var def: TowerDef = stats.legendary_defs()[0]
	var sides: Array[TowerRecord] = []
	for side: String in ["a", "b"]:
		sides.append(_evolved(reserve, stats, def.fusion[side], &"tesla" if side == "a" else &"cannon"))
	var legendary: TowerRecord = reserve.fuse(sides[0], sides[1], def.id)
	if legendary == null:
		return "setup: the fusion %s" % str(def.fusion)
	_evolved(reserve, stats, {"kind": &"cannon", "branch": stats.branch_ids(&"cannon")[1]}, &"cannon")

	var wire: Array = bytes_to_var(var_to_bytes(reserve.to_wire()))
	var copy: TowerReserve = TowerReserve.from_wire(wire, stats)
	if copy == null:
		return "a real reserve is rebuilt"
	if copy.to_wire() != reserve.to_wire() or copy.records().size() != reserve.records().size():
		return "same data"
	for i: int in reserve.records().size():
		var a: TowerRecord = reserve.records()[i]
		var b: TowerRecord = copy.records()[i]
		for field: String in ["id", "kind", "level", "branch", "placed", "is_free", "evolved", "legendary", "fused_from"]:
			if a.get(field) != b.get(field):
				return "field %s of record %d" % [field, a.id]
		for factor: float in [1.0, 0.8]:
			if reserve.upgrade_cost(a, factor) != copy.upgrade_cost(b, factor):
				return "upgrade_cost"
	for towers: TowerDef in stats.defs():
		if reserve.price_of_next(towers.id, 0.8) != copy.price_of_next(towers.id, 0.8):
			return "price_of_next %s" % towers.id
	var next: TowerRecord = copy.copy().add_free(&"cannon")
	if next.id != reserve.add_free(&"cannon").id:
		return "same next id"
	if copy.records().size() == reserve.records().size():
		return "a copy is independent"

	var good: Array = reserve.to_wire()
	for bad: Array in [[], [1, {}], ["1", {}, []], [1, [], []], [1, {}, {}], [9, {"nothing": 1}, []], [9, {"cannon": "1"}, []],
			[9, {"cannon": 0}, []], [9, {}, [1]], [9, {}, [[1, "cannon"]]]]:
		if TowerReserve.from_wire(bad, stats) != null:
			return "damaged: %s" % str(bad)
	var row: Array = [1, "cannon", 1, "", false, false, false, false, {}]
	if TowerReserve.from_wire([2, {}, [row]], stats) == null:
		return "a plain row"
	for change: Array in [[0, 0], [0, 2], [0, "1"], [1, "nothing"], [1, 3], [2, 0], [2, 4], [2, 1.0], [2, 2], [3, "nothing"],
			[3, String(stats.branch_ids(&"cannon")[0])], [4, 1], [6, true], [7, true], [8, []], [8, {"a": ["cannon", ""]}]]:
		var broken: Array = row.duplicate()
		broken[change[0]] = change[1]
		if TowerReserve.from_wire([2, {}, [broken]], stats) != null:
			return "damaged row: %s" % str(change)
	if TowerReserve.from_wire([2, {}, [row, row]], stats) != null:
		return "a repeated id"
	if TowerReserve.from_wire(good, null) != null:
		return "no stats"
	return ""


## A level 3 evolved tower matching the fusion [param side] (a wildcard takes [param any_kind]).
func _evolved(reserve: TowerReserve, stats: TowerStats, side: Dictionary, any_kind: StringName) -> TowerRecord:
	var kind: StringName = side["kind"] if side["kind"] != TowerStats.FUSION_ANY else any_kind
	var branch: StringName = side["branch"] if side["branch"] != TowerStats.FUSION_ANY else stats.branch_ids(kind)[0]
	var record: TowerRecord = reserve.add_free(kind)
	reserve.try_upgrade(record, branch, RICH, 1.0)
	reserve.try_upgrade(record, &"", RICH, 1.0)
	reserve.evolve(record)
	return record
