## Wave difficulty curve (story 002, étape 1; volet C3 §3.1). Loaded once from a
## JSON file: one continuous formula (the "curve" object) gives every wave, so waves
## go on indefinitely with no hand-made table. Enemy count grows by a steady step
## up to a cap; enemy HP grows linearly up to [code]exp_from_wave[/code], then x
## [code]hp_growth[/code] per wave (Zombies-like). Each wave also gives the length
## of the crystal's path, capped. Same rule as [code]wave_params[/code] in
## tools/balance/model.py: change both together.
class_name WaveCurve
extends RefCounted

## Keys of the "curve" object that must be numbers of zero or more.
const CURVE_KEYS_ZERO_OK := ["count_per_wave", "hp_linear_per_wave", "path_per_wave"]
## Keys of the "curve" object that must be numbers above zero.
const CURVE_KEYS_POSITIVE := ["base_count", "count_cap", "exp_from_wave", "hp_growth", "path_base", "path_cap"]

## Fraction of the crystal's travel time during which enemies keep appearing (0 < x <= 1).
var spawn_window: float
## Tuning values for generating the crystal's path.
var path_settings: PathSettings
## Waves in one world (étape 5a); see [method is_final_wave].
var waves_per_world: int
## Enemy count multiplier of a world's final wave, applied to every enemy type.
var final_count_mult: float

## Enemy count of wave 1 (before the cap and the final-wave multiplier).
var base_count: float
## Enemies added per wave.
var count_per_wave: float
## Most enemies a wave's [code]enemy_count[/code] reaches (a world's final wave is then x [member final_count_mult]).
var count_cap: int
## HP multiplier added per wave up to [member exp_from_wave] (wave 1 is x1).
var hp_linear_per_wave: float
## From this wave on, the HP multiplier is x [member hp_growth] per wave.
var exp_from_wave: int
## HP multiplier ratio between two waves after [member exp_from_wave] (1.10 = +10 %).
var hp_growth: float
## Path length (pixels) of wave 1.
var path_base: float
## Path length added per wave.
var path_per_wave: float
## Longest path (pixels).
var path_cap: float


## True when wave [param wave] is the last of its world (8, 16, ... with 8 waves per
## world): [code]wave % waves_per_world == 0[/code]. The single rule, shared by
## [WaveSpawner] (through [method is_final_wave]) and [WorldRun].
static func is_final_wave_of(wave: int, per_world: int) -> bool:
	return per_world > 0 and wave > 0 and wave % per_world == 0


## True when wave [param wave] is a world's final wave ([method is_final_wave_of]).
func is_final_wave(wave: int) -> bool:
	return is_final_wave_of(wave, waves_per_world)


## Reads and validates the JSON file at [param path]. Returns [code]null[/code]
## and prints an error naming the file and the faulty key if anything is wrong.
static func load_from_file(path: String) -> WaveCurve:
	var text: String = FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("WaveCurve: cannot read '%s' (%s)." % [path, error_string(FileAccess.get_open_error())])
		return null
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary:
		push_error("WaveCurve: '%s' is not a valid JSON object." % path)
		return null
	return from_data(data as Dictionary, path)


## Builds a curve from the parsed JSON object [param data]; [param path] names the
## source in error messages. Returns [code]null[/code] and prints an error naming
## the source and the faulty key if anything is wrong (used by tests too).
static func from_data(data: Dictionary, path: String) -> WaveCurve:
	var window: Variant = data.get("spawn_window")
	if not _is_number(window, false) or window > 1.0:
		push_error("WaveCurve: key 'spawn_window' in '%s' must be a number above 0 and at most 1." % path)
		return null
	var settings: PathSettings = PathSettings.from_dict(data.get("path"), path)
	if settings == null:
		return null
	var c: Variant = data.get("curve")
	if not c is Dictionary:
		push_error("WaveCurve: key 'curve' in '%s' must be an object." % path)
		return null
	for key: String in CURVE_KEYS_POSITIVE:
		if not _is_number(c.get(key), false):
			push_error("WaveCurve: key 'curve.%s' in '%s' is missing or not a positive number." % [key, path])
			return null
	for key: String in CURVE_KEYS_ZERO_OK:
		if not _is_number(c.get(key), true):
			push_error("WaveCurve: key 'curve.%s' in '%s' is missing or not a number of zero or more." % [key, path])
			return null
	for key: String in ["count_cap", "exp_from_wave"]:
		if float(c[key]) != floorf(float(c[key])):
			push_error("WaveCurve: key 'curve.%s' in '%s' must be a whole number." % [key, path])
			return null
	if roundi(c["base_count"]) < 1:
		push_error("WaveCurve: key 'curve.base_count' in '%s' must round to at least 1." % path)
		return null
	if float(c["hp_growth"]) <= 1.0:
		push_error("WaveCurve: key 'curve.hp_growth' in '%s' must be above 1 (waves get harder)." % path)
		return null
	if float(c["path_cap"]) < float(c["path_base"]):
		push_error("WaveCurve: key 'curve.path_cap' in '%s' must be at least 'curve.path_base'." % path)
		return null
	var curve := WaveCurve.new()
	var world: Variant = data.get("world")
	if not world is Dictionary:
		push_error("WaveCurve: key 'world' in '%s' must be an object." % path)
		return null
	var per_world: Variant = world.get("waves_per_world")
	if not _is_number(per_world, false) or float(per_world) != floorf(float(per_world)):
		push_error("WaveCurve: key 'world.waves_per_world' in '%s' must be a whole number of at least 1." % path)
		return null
	if not _is_number(world.get("final_count_mult"), false):
		push_error("WaveCurve: key 'world.final_count_mult' in '%s' must be a positive number." % path)
		return null
	curve.waves_per_world = int(per_world)
	curve.final_count_mult = float(world["final_count_mult"])
	curve.spawn_window = float(window)
	curve.path_settings = settings
	curve.base_count = float(c["base_count"])
	curve.count_per_wave = float(c["count_per_wave"])
	curve.count_cap = int(c["count_cap"])
	curve.hp_linear_per_wave = float(c["hp_linear_per_wave"])
	curve.exp_from_wave = int(c["exp_from_wave"])
	curve.hp_growth = float(c["hp_growth"])
	curve.path_base = float(c["path_base"])
	curve.path_per_wave = float(c["path_per_wave"])
	curve.path_cap = float(c["path_cap"])
	return curve


## Returns the parameters of wave [param wave_number] (1-based) as a Dictionary
## with the keys [code]enemy_count[/code] (int, at most [member count_cap]; a world's
## final wave multiplies the counts by [member final_count_mult] in
## [method WaveSpawner.composition_for]), [code]hp_multiplier[/code] and
## [code]path_length[/code] (pixels the crystal travels):
## count = clamp(roundi(base_count + count_per_wave x (w - 1)), 1, count_cap);
## hp = 1 + hp_linear_per_wave x (w - 1) up to exp_from_wave, then x hp_growth per wave;
## path = min(path_cap, path_base + path_per_wave x (w - 1)).
func get_wave(wave_number: int) -> Dictionary:
	var steps: int = maxi(wave_number, 1) - 1
	var count: int = maxi(1, mini(count_cap, roundi(base_count + count_per_wave * steps)))
	var hp: float
	if steps + 1 <= exp_from_wave:
		hp = 1.0 + hp_linear_per_wave * steps
	else:
		hp = (1.0 + hp_linear_per_wave * (exp_from_wave - 1)) * pow(hp_growth, steps + 1 - exp_from_wave)
	return {
		"enemy_count": count,
		"hp_multiplier": hp,
		"path_length": minf(path_cap, path_base + path_per_wave * steps),
	}


## A number, strictly positive unless [param allow_zero] is set (then zero or more).
static func _is_number(value: Variant, allow_zero: bool) -> bool:
	if not (value is float or value is int):
		return false
	return value >= 0 if allow_zero else value > 0
