## Logic check for SpawnPoint. Run with:
## godot --headless -s res://tests/unit/waves/spawn_point_check.gd
## Prints "SPAWN POINT OK" or "FAIL: <case>" then quits.
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("SPAWN POINT OK")
	else:
		print("FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	return rng


## Returns the name of the first failing case, or "" if all pass.
func _run() -> String:
	var field := Rect2(0, 0, 2000, 1400)
	var middle := Vector2(1000, 700)
	var p: Vector2 = SpawnPoint.pick(middle, 450.0, 350.0, 12, field, _rng())
	if absf(p.distance_to(middle) - 450.0) > 0.01:
		return "centre: point not at spawn distance"
	var corner := Vector2(20, 20)
	p = SpawnPoint.pick(corner, 450.0, 350.0, 12, field, _rng())
	if not field.has_point(p):
		return "corner: point outside the field"
	if p.distance_to(corner) < 350.0:
		return "corner: point closer than the minimum"
	var small := Rect2(0, 0, 300, 300)
	var small_centre := Vector2(150, 150)
	p = SpawnPoint.pick(small_centre, 450.0, 350.0, 12, small, _rng())
	if not small.has_point(p):
		return "small field: point outside the field"
	if p.is_equal_approx(small_centre):
		return "small field: point on the centre"
	p = SpawnPoint.pick(corner, 450.0, 350.0, 1, field, _rng())
	if not field.has_point(p):
		return "one attempt: point outside the field"
	return ""
