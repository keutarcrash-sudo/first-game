## Logic check for UltBoostRules and the ult_boost section of TowerStats (towers T2d, Task 4).
## Run with:
## godot --headless -s res://tests/unit/towers/ult_boost_check.gd
## Prints "ULT_BOOST OK" or "ULT_BOOST FAIL: <reason>" then quits.
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const PATH := "res://assets/data/towers.json"
const NEAR := 250.0  # Boundary values of spec §3: inside and outside the 300 px radius.
const FAR := 350.0
const CRIT_ROLL := 0.2  # Below the Archer's 25 % chance.
const MISS_ROLL := 0.3  # Above it.


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("ULT_BOOST OK")
	else:
		print("ULT_BOOST FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _run() -> String:
	var stats: TowerStats = TowerStats.load_from_file(PATH)
	if stats == null:
		return "real file loads"
	if not is_equal_approx(stats.ult_boost_radius, 300.0) or not is_equal_approx(stats.ult_boost_duration, 5.0):
		return "ult_boost radius 300 and duration 5 read"
	var hero := Vector2(100.0, 100.0)
	var positions: Dictionary = {1: hero + Vector2(NEAR, 0.0), 2: hero + Vector2(0.0, FAR)}
	var reached: Array[int] = UltBoostRules.boosted(positions, hero, stats.ult_boost_radius)
	if reached != [1] as Array[int]:
		return "only the tower at 250 px is boosted (got %s)" % [reached]
	if not UltBoostRules.boosted({}, hero, stats.ult_boost_radius).is_empty():
		return "no tower, no boost"
	var archer: Dictionary = stats.ult_boost_values(UltBoostRules.ARCHER)
	var crit: Dictionary = UltBoostRules.hit_effect(UltBoostRules.ARCHER, archer, CRIT_ROLL)
	if not bool(crit["crit"]) or not is_equal_approx(float(crit["crit_mult"]), 2.0):
		return "archer roll 0.2 is a x2 crit"
	var miss: Dictionary = UltBoostRules.hit_effect(UltBoostRules.ARCHER, archer, MISS_ROLL)
	if bool(miss["crit"]) or not is_equal_approx(float(miss["crit_mult"]), 1.0):
		return "archer roll 0.3 is no crit"
	if (miss["burn"] as Vector2).y > 0.0 or float(miss["wet"]) > 0.0:
		return "archer sets no burn nor wet"
	var fire: Dictionary = UltBoostRules.hit_effect(UltBoostRules.FIRE, stats.ult_boost_values(UltBoostRules.FIRE), MISS_ROLL)
	if not (fire["burn"] as Vector2).is_equal_approx(Vector2(6.0, 3.0)) or bool(fire["crit"]):
		return "fire burns (6, 3) (got %s)" % [fire["burn"]]
	var water: Dictionary = UltBoostRules.hit_effect(UltBoostRules.WATER, stats.ult_boost_values(UltBoostRules.WATER), MISS_ROLL)
	if not is_equal_approx(float(water["wet"]), 2.0) or not (water["slow"] as Vector2).is_equal_approx(Vector2(0.7, 1.0)):
		return "water soaks 2 s and slows (0.7, 1) (got %s, %s)" % [water["wet"], water["slow"]]
	if not stats.ult_boost_color(UltBoostRules.WATER).a > 0.0:
		return "water outline colour read"
	if not stats.ult_boost_values(&"unknown_hero").is_empty():
		return "unknown hero has no boost"
	var unknown: Dictionary = UltBoostRules.hit_effect(&"unknown_hero", {}, CRIT_ROLL)
	if bool(unknown["crit"]) or (unknown["burn"] as Vector2).y > 0.0:
		return "unknown hero effect is neutral"
	return _run_invalid()


func _run_invalid() -> String:
	var raw: String = FileAccess.get_file_as_string(PATH)
	var data: Variant = JSON.parse_string(raw)
	if not data is Dictionary:
		return "real file parses"
	var broken: Dictionary = (data as Dictionary).duplicate(true)
	(broken["ult_boost"] as Dictionary).erase("radius")
	if TowerStats.from_data(broken, "broken.json") != null:
		return "a missing ult_boost.radius is refused"
	broken = (data as Dictionary).duplicate(true)
	((broken["ult_boost"] as Dictionary)["maitre_eau"] as Dictionary).erase("slow")
	if TowerStats.from_data(broken, "broken.json") != null:
		return "a missing ult_boost.maitre_eau.slow is refused"
	broken = (data as Dictionary).duplicate(true)
	broken.erase("ult_boost")
	if TowerStats.from_data(broken, "broken.json") != null:
		return "a missing ult_boost section is refused"
	return ""
