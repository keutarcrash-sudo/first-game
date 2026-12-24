## Logic check for TowerHealth and the durability block of TowerStats (towers T3).
## Run with:
## godot --headless -s res://tests/unit/towers/tower_health_check.gd
## Prints "TOWER HEALTH OK" or "TOWER HEALTH FAIL: <reason>" then quits.
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const PATH := "res://assets/data/towers.json"
const REVIVE_TIME := 2.0
const REVIVE_FRACTION := 0.5


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("TOWER HEALTH OK")
	else:
		print("TOWER HEALTH FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _run() -> String:
	var failed: String = _run_stats()
	if failed.is_empty():
		failed = _run_hits()
	if failed.is_empty():
		failed = _run_revive()
	if failed.is_empty():
		failed = _run_max_hp()
	if failed.is_empty():
		failed = _run_invalid()
	return failed


func _run_stats() -> String:
	var stats: TowerStats = TowerStats.load_from_file(PATH)
	if stats == null:
		return "real file loads"
	var record := TowerRecord.new()
	record.kind = &"cannon"
	if not is_equal_approx(stats.max_hp_for(record), 80.0):
		return "max_hp_for a basic tower is 80 (got %s)" % stats.max_hp_for(record)
	record.evolved = true
	if not is_equal_approx(stats.max_hp_for(record), 120.0):
		return "max_hp_for an evolved tower is 120 (got %s)" % stats.max_hp_for(record)
	record.legendary = true
	if not is_equal_approx(stats.max_hp_for(record), 200.0):
		return "max_hp_for a legendary tower is 200 (got %s)" % stats.max_hp_for(record)
	if not is_equal_approx(stats.revive_radius, 60.0) or not is_equal_approx(stats.revive_time, 2.0) or not is_equal_approx(stats.revive_fraction, 0.5):
		return "durability revive values read"
	if not is_equal_approx(stats.hit_flash, 0.15) or not is_equal_approx(stats.alert_window, 1.5):
		return "durability hit_flash / alert_window read"
	return ""


func _run_hits() -> String:
	var health := TowerHealth.new(80.0)
	if not is_equal_approx(health.hp, 80.0) or not is_equal_approx(health.max_hp(), 80.0) or not is_equal_approx(health.fraction(), 1.0):
		return "new health is full"
	if health.is_damaged() or health.is_wrecked():
		return "full health is neither damaged nor wrecked"
	for i: int in 7:
		if health.take_hit(10.0):
			return "hit %d of 10 on 80 does not wreck" % (i + 1)
		if not health.is_damaged():
			return "hit %d leaves the tower damaged" % (i + 1)
	if not health.take_hit(10.0):
		return "8th hit of 10 on 80 wrecks"
	if not health.is_wrecked() or health.is_damaged() or health.hp != 0.0:
		return "wreck at 0 HP, not damaged"
	if health.take_hit(10.0):
		return "hit on a wreck returns false"
	if health.hp != 0.0:
		return "hit on a wreck keeps hp at 0"
	var big := TowerHealth.new(80.0)
	if not big.take_hit(500.0) or big.hp != 0.0:
		return "overkill hit wrecks at exactly 0"
	return ""


func _run_revive() -> String:
	var standing := TowerHealth.new(80.0)
	standing.take_hit(10.0)
	if standing.tick_revive(true, 5.0, REVIVE_TIME, REVIVE_FRACTION) or not is_equal_approx(standing.hp, 70.0):
		return "standing tower is never revived"
	var health := _wreck()
	if health.tick_revive(true, 1.0, REVIVE_TIME, REVIVE_FRACTION):
		return "first second of revive is not done"
	if not is_equal_approx(health.revive_progress(), 0.5):
		return "revive_progress is 0.5 after 1 s of 2"
	if not health.tick_revive(true, 1.0, REVIVE_TIME, REVIVE_FRACTION):
		return "second second of revive revives"
	if not is_equal_approx(health.hp, 40.0) or health.is_wrecked():
		return "revived at 40 of 80 (got %s)" % health.hp
	if health.revive_progress() != 0.0:
		return "revive_progress is 0 once revived"
	if health.tick_revive(true, 1.0, REVIVE_TIME, REVIVE_FRACTION):
		return "revive returns true only on the revive frame"
	var broken := _wreck()
	if broken.tick_revive(true, 1.9, REVIVE_TIME, REVIVE_FRACTION):
		return "1.9 s is not a revive"
	if broken.tick_revive(false, 0.1, REVIVE_TIME, REVIVE_FRACTION):
		return "hero away does not revive"
	if broken.revive_progress() != 0.0:
		return "hero away resets the progress"
	if broken.tick_revive(true, 0.2, REVIVE_TIME, REVIVE_FRACTION) or not broken.is_wrecked():
		return "1.9 s + break + 0.2 s is not a revive"
	var first := _wreck()
	var second := _wreck()
	first.tick_revive(true, 1.5, REVIVE_TIME, REVIVE_FRACTION)
	second.tick_revive(true, 0.5, REVIVE_TIME, REVIVE_FRACTION)
	if not first.tick_revive(true, 0.5, REVIVE_TIME, REVIVE_FRACTION) or second.tick_revive(true, 0.5, REVIVE_TIME, REVIVE_FRACTION):
		return "two wrecks progress each on their own"
	if not is_equal_approx(second.revive_progress(), 0.5):
		return "second wreck keeps its own progress"
	return ""


func _run_max_hp() -> String:
	var health := TowerHealth.new(80.0)
	health.take_hit(40.0)
	health.set_max_hp(120.0)
	if not is_equal_approx(health.hp, 60.0) or not is_equal_approx(health.max_hp(), 120.0):
		return "set_max_hp(120) at 40/80 gives 60/120 (got %s/%s)" % [health.hp, health.max_hp()]
	var wreck := _wreck()
	wreck.set_max_hp(200.0)
	if not wreck.is_wrecked() or wreck.hp != 0.0 or not is_equal_approx(wreck.max_hp(), 200.0):
		return "set_max_hp on a wreck keeps a wreck at 0"
	return ""


func _run_invalid() -> String:
	var base: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not base is Dictionary:
		return "real file parses"
	var no_hp: Dictionary = (base as Dictionary).duplicate(true)
	(no_hp["durability"] as Dictionary).erase("base_hp")
	if TowerStats.from_data(no_hp, "no_hp") != null:
		return "missing durability.base_hp refused"
	var no_block: Dictionary = (base as Dictionary).duplicate(true)
	no_block.erase("durability")
	if TowerStats.from_data(no_block, "no_block") != null:
		return "missing durability section refused"
	var too_much: Dictionary = (base as Dictionary).duplicate(true)
	(too_much["durability"] as Dictionary)["revive_fraction"] = 1.5
	if TowerStats.from_data(too_much, "too_much") != null:
		return "durability.revive_fraction above 1 refused"
	var zero_time: Dictionary = (base as Dictionary).duplicate(true)
	(zero_time["durability"] as Dictionary)["revive_time"] = 0
	if TowerStats.from_data(zero_time, "zero_time") != null:
		return "durability.revive_time of 0 refused"
	return ""


## A tower of 80 HP turned into a wreck.
func _wreck() -> TowerHealth:
	var health := TowerHealth.new(80.0)
	health.take_hit(80.0)
	return health
