## Logic check for WaveCurve, the continuous wave formula of volet C3 (spec §3.1). Run with:
## godot --headless -s res://tests/unit/waves/wave_curve_check.gd
## Prints "WAVE CURVE OK" or "WAVE CURVE FAIL: <name>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const WAVES_PATH := "res://assets/data/waves.json"
const ECONOMY_PATH := "res://assets/data/economy.json"
const LAST_CHECKED_WAVE := 40
const FAR_WAVE := 60
const RATIO_TOLERANCE := 1e-6


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("WAVE CURVE OK")
	else:
		print("WAVE CURVE FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _run() -> String:
	var curve: WaveCurve = WaveCurve.load_from_file(WAVES_PATH)
	if curve == null:
		return "the shipped waves.json loads"
	var failed: String = _check_shipped(curve)
	if not failed.is_empty():
		return failed
	failed = _check_gold()
	if not failed.is_empty():
		return failed
	return _check_validation()


## The shipped curve: growing HP, x hp_growth after exp_from_wave, capped counts and path.
func _check_shipped(curve: WaveCurve) -> String:
	var previous_hp: float = 0.0
	for wave: int in range(1, LAST_CHECKED_WAVE + 1):
		var params: Dictionary = curve.get_wave(wave)
		var hp: float = params["hp_multiplier"]
		if wave == 1 and not is_equal_approx(hp, 1.0):
			return "wave 1 has hp_multiplier 1"
		if hp <= previous_hp:
			return "hp_multiplier strictly grows (wave %d: %f after %f)" % [wave, hp, previous_hp]
		if wave > curve.exp_from_wave and absf(hp / previous_hp - curve.hp_growth) > RATIO_TOLERANCE:
			return "wave %d: hp ratio %f is hp_growth %f" % [wave, hp / previous_hp, curve.hp_growth]
		previous_hp = hp
		var count: int = params["enemy_count"]
		if count < 1 or count > curve.count_cap:
			return "wave %d: enemy_count %d within [1, count_cap %d]" % [wave, count, curve.count_cap]
		if float(params["path_length"]) > curve.path_cap or float(params["path_length"]) <= 0.0:
			return "wave %d: path_length within (0, path_cap]" % wave
		# Only a world's final wave goes over the cap, by final_count_mult.
		var mult: float = curve.final_count_mult if curve.is_final_wave(wave) else 1.0
		if roundi(count * mult) > roundi(curve.count_cap * mult):
			return "wave %d: final-wave count stays within count_cap x final_count_mult" % wave
	var far: Dictionary = curve.get_wave(FAR_WAVE)
	var far_hp: float = far["hp_multiplier"]
	if is_nan(far_hp) or is_inf(far_hp) or far_hp <= 0.0:
		return "wave %d: hp_multiplier is finite" % FAR_WAVE
	if far["enemy_count"] != curve.count_cap:
		return "wave %d: enemy_count sits at the cap" % FAR_WAVE
	if not is_equal_approx(float(far["path_length"]), curve.path_cap):
		return "wave %d: path_length sits at the cap" % FAR_WAVE
	return ""


## Kill gold grows with the wave: roundi(gold_per_kill x (1 + growth x (w - 1))).
func _check_gold() -> String:
	var economy: EconomyStats = EconomyStats.load_from_file(ECONOMY_PATH)
	if economy == null:
		return "the shipped economy.json loads"
	if economy.gold_per_kill_at(1) != economy.gold_per_kill:
		return "wave 1 kill gold is gold_per_kill"
	var expected: int = roundi(economy.gold_per_kill * (1.0 + economy.gold_per_kill_growth * 9))
	if economy.gold_per_kill_at(10) != expected:
		return "wave 10 kill gold = %d, expected %d" % [economy.gold_per_kill_at(10), expected]
	if economy.gold_per_kill_growth > 0.0 and economy.gold_per_kill_at(30) <= economy.gold_per_kill_at(1):
		return "kill gold grows with the wave"
	return ""


## Formula on hand-written values, then a missing or bad key is refused (null).
func _check_validation() -> String:
	var good: Dictionary = _valid_data()
	var curve: WaveCurve = WaveCurve.from_data(good, "test")
	if curve == null:
		return "a valid curve is accepted"
	# base 5 + 2.5/wave, cap 20; hp 1 + 0.5/wave up to wave 3, then x1.1; path 100 + 50/wave, cap 300.
	var cases: Array = [
		[1, 5, 1.0, 100.0], [2, 8, 1.5, 150.0], [3, 10, 2.0, 200.0],
		[4, 13, 2.2, 250.0], [5, 15, 2.42, 300.0], [10, 20, 2.0 * pow(1.1, 7), 300.0],
	]
	for c: Array in cases:
		var params: Dictionary = curve.get_wave(c[0])
		if params["enemy_count"] != c[1] or not is_equal_approx(params["hp_multiplier"], c[2]) or not is_equal_approx(params["path_length"], c[3]):
			return "get_wave(%d) = %s, expected %s" % [c[0], params, c.slice(1)]
	for key: String in ["base_count", "count_per_wave", "count_cap", "hp_linear_per_wave", "exp_from_wave", "hp_growth", "path_base", "path_per_wave", "path_cap"]:
		var missing: Dictionary = good.duplicate(true)
		(missing["curve"] as Dictionary).erase(key)
		if WaveCurve.from_data(missing, "test") != null:
			return "refuses a curve without '%s'" % key
	var broken: Array = [
		["no curve", func(d: Dictionary) -> void: d.erase("curve")],
		["hp_growth 1", func(d: Dictionary) -> void: d["curve"]["hp_growth"] = 1.0],
		["count_cap 2.5", func(d: Dictionary) -> void: d["curve"]["count_cap"] = 2.5],
		["negative count_per_wave", func(d: Dictionary) -> void: d["curve"]["count_per_wave"] = -1.0],
		["path_cap below path_base", func(d: Dictionary) -> void: d["curve"]["path_cap"] = 50.0],
		["text base_count", func(d: Dictionary) -> void: d["curve"]["base_count"] = "5"],
		["no world", func(d: Dictionary) -> void: d.erase("world")],
	]
	for b: Array in broken:
		var copy: Dictionary = good.duplicate(true)
		(b[1] as Callable).call(copy)
		if WaveCurve.from_data(copy, "test") != null:
			return "refuses: %s" % b[0]
	return ""


func _valid_data() -> Dictionary:
	return {
		"spawn_window": 0.7,
		"path": {"segment_length": 160.0, "max_turn_degrees": 50.0, "margin": 120.0},
		"curve": {
			"base_count": 5, "count_per_wave": 2.5, "count_cap": 20,
			"hp_linear_per_wave": 0.5, "exp_from_wave": 3, "hp_growth": 1.1,
			"path_base": 100.0, "path_per_wave": 50.0, "path_cap": 300.0,
		},
		"world": {"waves_per_world": 8, "final_count_mult": 1.15},
	}
