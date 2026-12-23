## Check for Crystal.pay_hp (coop 3): hit points paid for a hero's return ignore the damage factor,
## emit health_changed, and destroy the crystal once at 0.
## Run with: godot --headless -s res://tests/unit/crystal/crystal_pay_check.gd
## Prints "CRYSTAL PAY OK" or "CRYSTAL PAY FAIL: <case>" then quits.
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const DEFENCE_PATH := "res://assets/data/defence_stats.json"


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("CRYSTAL PAY OK")
	else:
		print("CRYSTAL PAY FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _run() -> String:
	var defence: DefenceStats = DefenceStats.load_from_file(DEFENCE_PATH)
	if defence == null:
		return "load"
	var crystal := Crystal.new()
	crystal.setup(defence, 0.0)
	var destroyed: Array[int] = [0]
	var changes: Array[int] = [0]
	crystal.destroyed.connect(func() -> void: destroyed[0] += 1)
	crystal.health_changed.connect(func(_c: float, _m: float) -> void: changes[0] += 1)
	crystal.set_damage_factor(0.5)
	var before: float = crystal.current_hp
	crystal.pay_hp(10.0)
	if absf(before - crystal.current_hp - 10.0) > 0.001:
		return "pay_hp ignores the damage factor: %f" % (before - crystal.current_hp)
	crystal.take_damage(10.0)
	if absf(before - crystal.current_hp - 15.0) > 0.001:
		return "take_damage still uses the factor"
	if changes[0] != 2:
		return "health_changed per payment"
	crystal.pay_hp(0.0)
	crystal.pay_hp(-3.0)
	if changes[0] != 2:
		return "a null or negative payment does nothing"
	crystal.pay_hp(1000000.0)
	crystal.pay_hp(5.0)
	if crystal.current_hp != 0.0 or destroyed[0] != 1:
		return "destroyed once: %d" % destroyed[0]
	crystal.free()
	return ""
