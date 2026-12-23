## Logic check for RespawnCost (price of a hero's return and how it is split between the pot and the crystal).
## Run with: godot --headless -s res://tests/unit/net/respawn_cost_check.gd
## Prints "RESPAWN COST OK" or "RESPAWN COST FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const COOP_PATH := "res://assets/data/coop.json"


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("RESPAWN COST OK")
	else:
		print("RESPAWN COST FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _run() -> String:
	var rules: CoopRules = CoopRules.load_from(COOP_PATH)
	if rules == null:
		return "real coop.json loads"
	var expected: Array[int] = [40, 70, 100, 100]
	for index: int in expected.size():
		if RespawnCost.price(index, 200, rules) != expected[index]:
			return "price of death %d with a pot of 200 is %d" % [index, expected[index]]
	if RespawnCost.price(0, 20, rules) != 15:
		return "minimum price applies"
	if RespawnCost.price(9, 200, rules) != 100:
		return "last fraction repeats"
	if RespawnCost.price(0, 0, rules) != 15:
		return "empty pot still costs the minimum"
	var split: Dictionary = RespawnCost.split(15, 10, rules)
	if split.get("gold") != 10 or not is_equal_approx(float(split.get("crystal_hp")), 2.5):
		return "split(15, 10)"
	split = RespawnCost.split(40, 200, rules)
	if split.get("gold") != 40 or not is_equal_approx(float(split.get("crystal_hp")), 0.0):
		return "split(40, 200)"
	split = RespawnCost.split(15, 0, rules)
	if split.get("gold") != 0 or not is_equal_approx(float(split.get("crystal_hp")), 7.5):
		return "split(15, 0)"
	if not split.get("gold") is int or not split.get("crystal_hp") is float:
		return "split value types"
	return ""
