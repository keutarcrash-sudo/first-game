## Logic check for KillAttribution (towers T2c §4bis: the killing blow decides, a burn
## belongs to its last setter). Run with:
## godot --headless -s res://tests/unit/enemies/kill_attribution_check.gd
## Prints "KILL_ATTRIBUTION OK" or "KILL_ATTRIBUTION FAIL: <reason>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("KILL_ATTRIBUTION OK")
	else:
		print("KILL_ATTRIBUTION FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _run() -> String:
	if not KillAttribution.by_tower(true, false, false):
		return "direct_tower_hit"
	if KillAttribution.by_tower(false, false, true):
		return "hero_hit_on_tower_burn"
	# Hero lit the burn, a tower refreshed it: the burn is the tower's.
	if not KillAttribution.by_tower(false, true, true):
		return "hero_burn_refreshed_by_tower"
	# Tower lit the burn, the hero refreshed it: the burn is the hero's.
	if KillAttribution.by_tower(true, true, false):
		return "tower_burn_refreshed_by_hero"
	return ""
