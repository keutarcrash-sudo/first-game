## Logic check for PlacementRules and for the placer methods that use it (occupied_spots,
## place_record_at). Run with: godot --headless -s res://tests/unit/towers/placement_rules_check.gd
## Prints "PLACEMENT RULES OK" or "PLACEMENT RULES FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const DEFENCE_PATH := "res://assets/data/defence_stats.json"
const PROCS_PATH := "res://assets/data/procs.json"
const TOWERS_PATH := "res://assets/data/towers.json"
const FIELD := Rect2(0.0, 0.0, 1000.0, 800.0)
const CRYSTAL_AT := Vector2(500.0, 400.0)


func _init() -> void:
	_main()


func _main() -> void:
	var failed: String = _run_rules()
	if failed.is_empty():
		failed = await _run_placer()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("PLACEMENT RULES OK")
	else:
		print("PLACEMENT RULES FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _valid(spot: Vector2, occupied: Array = []) -> bool:
	return PlacementRules.is_spot_valid(spot, 20.0, FIELD, CRYSTAL_AT, 40.0, occupied)


func _run_rules() -> String:
	if not _valid(Vector2(200.0, 200.0)):
		return "a free spot is accepted"
	if _valid(Vector2(-50.0, 200.0)) or _valid(Vector2(200.0, 900.0)):
		return "outside the field is refused"
	if _valid(Vector2(10.0, 200.0)) or _valid(Vector2(200.0, 790.0)):
		return "a body over the edge is refused"
	if not _valid(Vector2(20.0, 20.0)) or _valid(Vector2(980.0, 200.0)):
		return "edges: top left inside, bottom right outside (as Rect2.has_point)"
	if _valid(CRYSTAL_AT) or _valid(CRYSTAL_AT + Vector2(59.0, 0.0)):
		return "on the crystal is refused"
	if not _valid(CRYSTAL_AT + Vector2(60.0, 0.0)):
		return "touching the crystal is accepted"
	var occupied: Array = [[Vector2(200.0, 200.0), 30.0]]
	if _valid(Vector2(200.0, 200.0), occupied) or _valid(Vector2(249.0, 200.0), occupied):
		return "on a tower is refused"
	if not _valid(Vector2(250.0, 200.0), occupied):
		return "touching a tower is accepted"
	return ""


func _run_placer() -> String:
	await process_frame  # Let the tree start, so nodes added later are ready at once.
	var towers_stats: TowerStats = TowerStats.load_from_file(TOWERS_PATH)
	var defence: DefenceStats = DefenceStats.load_from_file(DEFENCE_PATH)
	var procs: ProcRules = ProcRules.load_from_file(PROCS_PATH)
	if towers_stats == null or defence == null or procs == null:
		return "load data"
	var enemies := Node2D.new()
	var bullets := Node2D.new()
	var towers := Node2D.new()
	var crystal := Crystal.new()
	var designator := TargetDesignator.new()
	var placer := TowerPlacer.new()
	for node: Node in [enemies, bullets, towers, crystal, designator, placer]:
		root.add_child(node)
	crystal.setup(defence, 0.0)
	crystal.global_position = CRYSTAL_AT
	var state := GameState.new(100)
	designator.setup(state, enemies, towers_stats)
	var reserve := TowerReserve.new(towers_stats)
	placer.setup(towers_stats, state, FIELD, crystal, towers, enemies, bullets, procs, PlayerModifiers.new(procs), designator, reserve)
	if not placer.occupied_spots().is_empty():
		return "no tower, no occupied spot"
	var first: TowerRecord = reserve.add_free(&"cannon")
	var second: TowerRecord = reserve.add_free(&"cannon")
	var radius: float = towers_stats.radius_of(&"cannon")
	var spot := Vector2(200.0, 200.0)
	if placer.place_record_at(first, CRYSTAL_AT) or first.placed:
		return "place_record_at refuses an invalid spot"
	if not placer.place_record_at(first, spot) or not first.placed:
		return "place_record_at places a reserve record"
	if state.gold != 100:
		return "place_record_at does not pay"
	if placer.occupied_spots() != [[spot, radius]]:
		return "occupied_spots: %s" % str(placer.occupied_spots())
	if placer.place_record_at(first, Vector2(600.0, 200.0)):
		return "an already placed record is refused"
	if placer.place_record_at(second, spot) or second.placed:
		return "a spot on a tower is refused"
	if placer.place_record_at(TowerRecord.new(), Vector2(600.0, 200.0)):
		return "a record outside the reserve is refused"
	if placer.occupied_spots().size() != 1:
		return "refusals place nothing"
	return ""
