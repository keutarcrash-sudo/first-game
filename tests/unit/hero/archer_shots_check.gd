## Logic check for ArcherShotPlan (arbre B2: Rafale, Tempête de flèches). Run with:
## godot --headless -s res://tests/unit/hero/archer_shots_check.gd
## Prints "ARCHER SHOTS OK" or "ARCHER SHOTS FAIL: <name>" then quits.
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const BASE := 0.7  # Radians: any aim angle.
const EXTRA := 3  # Tempête de flèches.
const EXTRA_SPREAD := 10.0
const VOLLEY_EVERY := 5  # Rafale.
const VOLLEY_ARROWS := 3
const VOLLEY_SPREAD := 12.0
const EPSILON := 0.0001


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("ARCHER SHOTS OK")
	else:
		print("ARCHER SHOTS FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _run() -> String:
	var plain: PackedFloat32Array = ArcherShotPlan.angles(BASE, 0, 0.0, 0, 0.0, false)
	if plain.size() != 1 or not is_equal_approx(plain[0], BASE):
		return "no effect: one arrow at the base angle"
	var storm: PackedFloat32Array = ArcherShotPlan.angles(BASE, EXTRA, EXTRA_SPREAD, 0, 0.0, false)
	if storm.size() != EXTRA + 1:
		return "extra 3: four arrows"
	if not is_zero_approx(_offset_sum(storm)):
		return "extra 3: fan symmetric around the base"
	if not _all_distinct(storm):
		return "extra 3: no duplicate angle"
	if not ArcherShotPlan.volley_now(5, VOLLEY_EVERY) or ArcherShotPlan.volley_now(4, VOLLEY_EVERY) or not ArcherShotPlan.volley_now(10, VOLLEY_EVERY):
		return "volley every 5th shot"
	if ArcherShotPlan.volley_now(5, 0) or ArcherShotPlan.volley_now(0, 0):
		return "every 0: never"
	var volley_only: PackedFloat32Array = ArcherShotPlan.angles(BASE, 0, 0.0, VOLLEY_ARROWS, VOLLEY_SPREAD, true)
	if volley_only.size() != VOLLEY_ARROWS or not is_equal_approx(volley_only[0], BASE):
		return "volley alone: three arrows, main first"
	var not_now: PackedFloat32Array = ArcherShotPlan.angles(BASE, 0, 0.0, VOLLEY_ARROWS, VOLLEY_SPREAD, false)
	if not_now.size() != 1:
		return "volley off this shot: one arrow"
	var both: PackedFloat32Array = ArcherShotPlan.angles(BASE, EXTRA, EXTRA_SPREAD, VOLLEY_ARROWS, VOLLEY_SPREAD, ArcherShotPlan.volley_now(5, VOLLEY_EVERY))
	if both.size() > (EXTRA + 1) * VOLLEY_ARROWS or both.size() <= EXTRA + 1:
		return "volley + storm: at most 12 arrows"
	if not _all_distinct(both):
		return "volley + storm: no duplicate angle"
	if not is_equal_approx(both[0], storm[0]):
		return "volley + storm: main arrow first"
	return ""


func _offset_sum(angles: PackedFloat32Array) -> float:
	var total := 0.0
	for angle: float in angles:
		total += angle - BASE
	return snappedf(total, EPSILON)


func _all_distinct(angles: PackedFloat32Array) -> bool:
	for i: int in angles.size():
		for j: int in range(i + 1, angles.size()):
			if absf(angles[i] - angles[j]) < EPSILON:
				return false
	return true
