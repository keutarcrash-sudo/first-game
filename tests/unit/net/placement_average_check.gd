## Logic check for PlacementAverage: mean of the players' spots and nearest valid spot.
## Run with: godot --headless -s res://tests/unit/net/placement_average_check.gd
## Prints "PLACEMENT AVERAGE OK" or "PLACEMENT AVERAGE FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const FIELD := Rect2(0.0, 0.0, 1000.0, 800.0)
const CRYSTAL_AT := Vector2(900.0, 700.0)
const RADIUS := 20.0
const STEP := 20.0
const MAX_DISTANCE := 600.0


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("PLACEMENT AVERAGE OK")
	else:
		print("PLACEMENT AVERAGE FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _is_valid(spot: Vector2, occupied: Array) -> bool:
	return PlacementRules.is_spot_valid(spot, RADIUS, FIELD, CRYSTAL_AT, 40.0, occupied)


func _nearest(target: Vector2, occupied: Array, max_distance: float = MAX_DISTANCE) -> Vector2:
	return PlacementAverage.nearest_valid(target, RADIUS, _is_valid.bind(occupied), STEP, max_distance)


func _run() -> String:
	if PlacementAverage.mean([Vector2(0.0, 0.0), Vector2(100.0, 0.0)]) != Vector2(50.0, 0.0):
		return "mean of two points"
	if PlacementAverage.mean([Vector2(10.0, 20.0)]) != Vector2(10.0, 20.0):
		return "mean of one point"
	if PlacementAverage.mean([]) != Vector2.INF:
		return "mean of no point"
	if PlacementAverage.mean([Vector2.INF, Vector2(10.0, 20.0), Vector2(NAN, 0.0)]) != Vector2(10.0, 20.0):
		return "points that are not finite are ignored"

	var target := Vector2(300.0, 300.0)
	if _nearest(target, []) != target:
		return "a valid target is returned as is"
	var occupied: Array = [[target, 30.0]]
	var near: Vector2 = _nearest(target, occupied)
	if not near.is_finite() or not _is_valid(near, occupied):
		return "an occupied target gives a valid spot: %s" % near
	if target.distance_to(near) - (30.0 + RADIUS) > STEP:
		return "within one step of the obstacle edge: %s" % near
	if near != _nearest(target, occupied):
		return "same input, same spot"

	var placed: Array = []
	for i: int in 3:
		var spot: Vector2 = _nearest(target, placed)
		if not spot.is_finite() or not _is_valid(spot, placed):
			return "tower %d on the same target has a valid spot" % i
		placed.append([spot, RADIUS])
	for i: int in 3:
		for j: int in range(i + 1, 3):
			if (placed[i][0] as Vector2).distance_to(placed[j][0]) < 2.0 * RADIUS - 0.001:
				return "towers %d and %d overlap" % [i, j]

	if _nearest(target, [[target, 1000.0]]) != Vector2.INF:
		return "no valid spot within reach gives INF"
	if _nearest(target, occupied, 40.0) != Vector2.INF:
		return "max distance is respected"
	if _nearest(Vector2.INF, []) != Vector2.INF:
		return "a target that is not finite gives INF"
	var outside: Vector2 = _nearest(Vector2(-100.0, 300.0), [])
	if not outside.is_finite() or not _is_valid(outside, []):
		return "a target outside the field comes back inside: %s" % outside
	return ""
