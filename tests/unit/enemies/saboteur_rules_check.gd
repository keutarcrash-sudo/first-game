## Logic check for SaboteurBehaviour.nearest_standing (towers T3: the saboteur picks the
## nearest standing tower, wrecks are ignored). Run with:
## godot --headless -s res://tests/unit/enemies/saboteur_rules_check.gd
## Prints "SABOTEUR RULES OK" or "SABOTEUR RULES FAIL: <reason>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const FROM := Vector2.ZERO


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("SABOTEUR RULES OK")
	else:
		print("SABOTEUR RULES FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _run() -> String:
	var empty: Array[Dictionary] = []
	if SaboteurBehaviour.nearest_standing(FROM, empty) != -1:
		return "empty list gives -1"
	var all_wrecked: Array[Dictionary] = [_tower(Vector2(10, 0), true), _tower(Vector2(50, 0), true)]
	if SaboteurBehaviour.nearest_standing(FROM, all_wrecked) != -1:
		return "every tower wrecked gives -1"
	# The nearest (index 1) is a wreck: the second nearest (index 2) is chosen, not the farthest (index 0).
	var three: Array[Dictionary] = [_tower(Vector2(300, 0), false), _tower(Vector2(20, 0), true), _tower(Vector2(0, 100), false)]
	var got: int = SaboteurBehaviour.nearest_standing(FROM, three)
	if got != 2:
		return "nearest is a wreck: expected 2, got %d" % got
	var tie: Array[Dictionary] = [_tower(Vector2(0, 80), false), _tower(Vector2(80, 0), false)]
	got = SaboteurBehaviour.nearest_standing(FROM, tie)
	if got != 0:
		return "tie keeps the first of the list: got %d" % got
	return ""


func _tower(at: Vector2, wrecked: bool) -> Dictionary:
	return {"position": at, "wrecked": wrecked}
