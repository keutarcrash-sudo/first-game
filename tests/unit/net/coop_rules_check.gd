## Logic check for CoopRules loading and validation (real coop.json + in-memory variants), and that
## every card/item/skill-web effect type is classed as exactly one of team or hero.
## Run with: godot --headless -s res://tests/unit/net/coop_rules_check.gd
## Prints "COOP RULES OK" or "COOP RULES FAIL: <case>" then quits (exit 1 on failure).
## Errors printed while it runs are expected (invalid data cases).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const COOP_PATH := "res://assets/data/coop.json"
const DATA_FILES: Array[String] = ["res://assets/data/cards.json", "res://assets/data/items.json", "res://assets/data/skill_web.json"]


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("COOP RULES OK")
	else:
		print("COOP RULES FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _valid() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(COOP_PATH))
	return (parsed as Dictionary).duplicate(true)


## Collects the "type" of every dictionary found in an "effects" array, anywhere in [param node].
func _collect_types(node: Variant, found: Dictionary) -> void:
	if node is Dictionary:
		var dict: Dictionary = node
		var effects: Variant = dict.get("effects")
		if effects is Array:
			for effect: Variant in effects:
				if effect is Dictionary and (effect as Dictionary).get("type") is String:
					found[(effect as Dictionary)["type"]] = true
		for value: Variant in dict.values():
			_collect_types(value, found)
	elif node is Array:
		for value: Variant in node:
			_collect_types(value, found)


func _run() -> String:
	var rules: CoopRules = CoopRules.load_from(COOP_PATH)
	if rules == null:
		return "real coop.json loads"
	if rules.respawn_cost_fractions != PackedFloat32Array([0.20, 0.35, 0.50]):
		return "respawn fractions"
	if rules.respawn_min_gold != 15 or not is_equal_approx(rules.crystal_hp_per_gold, 0.5) or not is_equal_approx(rules.choice_timeout_seconds, 60.0):
		return "other fields"
	for kind: StringName in [&"map", &"place", &"build"]:
		if not is_equal_approx(rules.countdown_seconds(kind), 45.0):
			return "countdown of %s" % kind
	if rules.countdown_seconds(&"card") != 0.0:
		return "unknown countdown kind gives 0"
	if not is_equal_approx(rules.grid_cell_size, 200.0):
		return "grid cell size"
	if not is_equal_approx(rules.placement_search_step, 20.0) or not is_equal_approx(rules.placement_search_max, 600.0):
		return "placement search"
	if not rules.is_team_effect("tower_cost_mult") or rules.is_team_effect("damage_bonus"):
		return "is_team_effect"
	if rules.is_team_effect("some_unknown_effect"):
		return "unknown type is a hero effect"
	if CoopRules.from_dict(_valid(), "mem") == null:
		return "valid dict accepted"
	if CoopRules.load_from("res://assets/data/does_not_exist.json") != null:
		return "missing file rejected"
	var data: Dictionary = _valid()
	data["respawn_cost_fractions"] = [0.2, -0.1]
	if CoopRules.from_dict(data, "mem") != null:
		return "negative fraction rejected"
	data = _valid()
	data["respawn_cost_fractions"] = []
	if CoopRules.from_dict(data, "mem") != null:
		return "empty fractions rejected"
	data = _valid()
	data["crystal_hp_per_gold"] = 0
	if CoopRules.from_dict(data, "mem") != null:
		return "crystal_hp_per_gold of 0 rejected"
	data = _valid()
	data["crystal_hp_per_gold"] = -1
	if CoopRules.from_dict(data, "mem") != null:
		return "negative crystal_hp_per_gold rejected"
	data = _valid()
	data["respawn_min_gold"] = -1
	if CoopRules.from_dict(data, "mem") != null:
		return "negative respawn_min_gold rejected"
	data = _valid()
	data["choice_timeout_seconds"] = 0
	if CoopRules.from_dict(data, "mem") != null:
		return "zero timeout rejected"
	data = _valid()
	(data["hero_effect_types"] as Array).append((data["team_effect_types"] as Array)[0])
	if CoopRules.from_dict(data, "mem") != null:
		return "type in both lists rejected"
	data = _valid()
	data["team_effect_types"] = "tower_cost_mult"
	if CoopRules.from_dict(data, "mem") != null:
		return "list that is not an array rejected"
	data = _valid()
	(data["team_effect_types"] as Array).append(12)
	if CoopRules.from_dict(data, "mem") != null:
		return "non-string type rejected"
	data = _valid()
	data.erase("hero_effect_types")
	if CoopRules.from_dict(data, "mem") != null:
		return "missing hero_effect_types rejected"
	for key: String in ["map", "place", "build"]:
		for bad: Variant in [0, -5, "45"]:
			data = _valid()
			data["countdown_seconds"][key] = bad
			if CoopRules.from_dict(data, "mem") != null:
				return "countdown %s of %s rejected" % [key, bad]
		data = _valid()
		(data["countdown_seconds"] as Dictionary).erase(key)
		if CoopRules.from_dict(data, "mem") != null:
			return "missing countdown %s rejected" % key
	data = _valid()
	data.erase("countdown_seconds")
	if CoopRules.from_dict(data, "mem") != null:
		return "missing countdown_seconds rejected"
	for bad: Variant in [0, -200, "200"]:
		data = _valid()
		data["grid_cell_size"] = bad
		if CoopRules.from_dict(data, "mem") != null:
			return "grid_cell_size of %s rejected" % bad
	data = _valid()
	data.erase("grid_cell_size")
	if CoopRules.from_dict(data, "mem") != null:
		return "missing grid_cell_size rejected"
	for key: String in ["placement_search_step", "placement_search_max"]:
		for bad: Variant in [0, -20, "20"]:
			data = _valid()
			data[key] = bad
			if CoopRules.from_dict(data, "mem") != null:
				return "%s of %s rejected" % [key, bad]
		data = _valid()
		data.erase(key)
		if CoopRules.from_dict(data, "mem") != null:
			return "missing %s rejected" % key
	# Every effect type of the game is classed exactly once.
	var types: Dictionary = {}
	for path: String in DATA_FILES:
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed == null:
			return "cannot read %s" % path
		_collect_types(parsed, types)
	if types.size() < 40:
		return "effect types were collected (got %d)" % types.size()
	for type: String in types:
		var in_team: bool = rules.team_effect_types.has(type)
		var in_hero: bool = rules.hero_effect_types.has(type)
		if in_team == in_hero:
			# SkillWeb's own types are read by the web, never given to PlayerModifiers.
			if not SkillWeb.OWN_EFFECT_NUMBER_KEYS.has(type):
				return "effect type '%s' is %s" % [type, "in both lists" if in_team else "in neither list"]
	return ""
