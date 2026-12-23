## Logic check for BattleGrid (co-op build grid): cell names, cells of a point, visibility by phase.
## Run with: godot --headless -s res://tests/unit/world/battle_grid_check.gd
## Prints "BATTLE GRID OK" or "BATTLE GRID FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("BATTLE GRID OK")
	else:
		print("BATTLE GRID FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _run() -> String:
	var names: Dictionary = {0: "A", 11: "L", 25: "Z", 26: "AA", 27: "AB", 51: "AZ", 52: "BA"}
	for index: int in names:
		if BattleGrid.column_name(index) != names[index]:
			return "column_name(%d) is %s" % [index, names[index]]
	if BattleGrid.cell_name(1, 2) != "B3" or BattleGrid.cell_name(0, 0) != "A1" or BattleGrid.cell_name(11, 7) != "L8":
		return "cell_name"
	var state := GameState.new(0)
	var grid := BattleGrid.new()
	var failed: String = _grid_cases(grid, state)
	grid.free()
	return failed


func _grid_cases(grid: BattleGrid, state: GameState) -> String:
	grid.setup(Rect2(0.0, 0.0, 2400.0, 1600.0), 200.0, state)
	if grid.columns() != 12 or grid.rows() != 8:
		return "2400x1600 gives 12x8"
	if grid.cell_at(Vector2(250.0, 650.0)) != Vector2i(1, 3):
		return "(250, 650) is B4"
	if grid.cell_at(Vector2.ZERO) != Vector2i.ZERO or grid.cell_at(Vector2(2399.0, 1599.0)) != Vector2i(11, 7):
		return "corner cells"
	for outside: Vector2 in [Vector2(-5.0, 10.0), Vector2(10.0, -5.0), Vector2(2400.0, 10.0), Vector2(10.0, 1600.0)]:
		if grid.cell_at(outside) != Vector2i(-1, -1):
			return "%s is outside" % outside
	if grid.visible:
		return "hidden in the opening COMBAT"
	state.begin_build()
	if not grid.visible:
		return "visible in BUILD"
	state.begin_combat(2)
	if grid.visible:
		return "hidden in COMBAT"
	state.begin_build()
	state.begin_map()
	if grid.visible:
		return "hidden in MAP"
	state.begin_build()
	grid.setup(Rect2(0.0, 0.0, 2500.0, 1600.0), 200.0, state)
	if grid.columns() != 13 or grid.rows() != 8:
		return "a partial cell counts"
	if grid.cell_at(Vector2(2450.0, 10.0)) != Vector2i(12, 0):
		return "cell of the partial column"
	if not grid.visible:
		return "set up during BUILD is visible"
	return ""
