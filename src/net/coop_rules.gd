## Numbers and classifications of the online co-op rules, loaded once from a JSON
## file (assets/data/coop.json): the price of a hero's return after a death, the
## wait for each player's choice, the countdown of each decision screen, the size of the
## build grid's cells, the search for a free spot of a
## tower (Démocrachie), and which card/item effect types are team
## effects (shared by every player) as opposed to hero effects (personal).
class_name CoopRules
extends RefCounted

## Share of the pot a return costs, by death of the game (0-based; the last one repeats). Never negative.
var respawn_cost_fractions: PackedFloat32Array = PackedFloat32Array()
## A return never costs less than this much gold.
var respawn_min_gold: int
## Crystal hit points paid for each gold the pot cannot cover (above 0).
var crystal_hp_per_gold: float
## Seconds after which the host decides for a player who has not chosen yet (above 0).
var choice_timeout_seconds: float
## Side of a cell of the build grid, in field pixels (above 0).
var grid_cell_size: float
## Gap between two search rings for a free tower spot, in field pixels (above 0).
var placement_search_step: float
## Furthest distance of that search, in field pixels (above 0).
var placement_search_max: float
## Effect types that act on the whole team (towers, crystal, economy, enemies).
var team_effect_types: PackedStringArray = PackedStringArray()
## Effect types that only act on the hero of the player who took the card or item.
var hero_effect_types: PackedStringArray = PackedStringArray()
var _countdown_seconds: Dictionary = {}  # StringName kind -> float seconds.


## Seconds of the countdown of the decision screen [param kind] ([code]&"map"[/code],
## [code]&"place"[/code] or [code]&"build"[/code]). 0.0 for an unknown kind.
func countdown_seconds(kind: StringName) -> float:
	return _countdown_seconds.get(kind, 0.0)


## True if the effect [param type] is a team effect. A type in neither list is a hero effect.
func is_team_effect(type: String) -> bool:
	return team_effect_types.has(type)


## True if [param effects] is not empty and every effect is a team effect: such a card belongs to the
## team (its stack cap and "already held" count the team's takes, not one hero's).
func all_team_effects(effects: Array[Dictionary]) -> bool:
	if effects.is_empty():
		return false
	for effect: Dictionary in effects:
		if not is_team_effect(String(effect["type"])):
			return false
	return true


## Reads and validates the JSON file at [param path]. Returns [code]null[/code]
## and prints an error naming the file and the faulty key if anything is wrong.
static func load_from(path: String) -> CoopRules:
	var text: String = FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("CoopRules: cannot read '%s' (%s)." % [path, error_string(FileAccess.get_open_error())])
		return null
	return from_dict(JSON.parse_string(text), path)


## Validates already-parsed JSON [param data] ([param source] names it in error
## messages). Returns [code]null[/code] and prints an error if anything is wrong.
static func from_dict(data: Variant, source: String) -> CoopRules:
	if not data is Dictionary:
		push_error("CoopRules: '%s' is not a valid JSON object." % source)
		return null
	var dict: Dictionary = data
	var rules := CoopRules.new()
	var fractions: Variant = dict.get("respawn_cost_fractions")
	if not fractions is Array or (fractions as Array).is_empty():
		push_error("CoopRules: key 'respawn_cost_fractions' in '%s' must be a non-empty array." % source)
		return null
	for fraction: Variant in fractions:
		if not (fraction is float or fraction is int) or fraction < 0:
			push_error("CoopRules: each 'respawn_cost_fractions' entry in '%s' must be a number of 0 or more (got %s)." % [source, fraction])
			return null
		rules.respawn_cost_fractions.append(float(fraction))
	var min_gold: Variant = dict.get("respawn_min_gold")
	if not (min_gold is float or min_gold is int) or min_gold < 0:
		push_error("CoopRules: key 'respawn_min_gold' in '%s' must be a number of 0 or more (got %s)." % [source, min_gold])
		return null
	rules.respawn_min_gold = roundi(min_gold)
	for key: String in ["crystal_hp_per_gold", "choice_timeout_seconds", "grid_cell_size", "placement_search_step", "placement_search_max"]:
		var value: Variant = dict.get(key)
		if not (value is float or value is int) or value <= 0:
			push_error("CoopRules: key '%s' in '%s' must be a positive number (got %s)." % [key, source, value])
			return null
	rules.crystal_hp_per_gold = float(dict["crystal_hp_per_gold"])
	rules.choice_timeout_seconds = float(dict["choice_timeout_seconds"])
	rules.grid_cell_size = float(dict["grid_cell_size"])
	rules.placement_search_step = float(dict["placement_search_step"])
	rules.placement_search_max = float(dict["placement_search_max"])
	var countdowns: Variant = dict.get("countdown_seconds")
	if not countdowns is Dictionary:
		push_error("CoopRules: key 'countdown_seconds' in '%s' must be an object." % source)
		return null
	for kind: String in ["map", "place", "build"]:
		var seconds: Variant = (countdowns as Dictionary).get(kind)
		if not (seconds is float or seconds is int) or seconds <= 0:
			push_error("CoopRules: key 'countdown_seconds.%s' in '%s' must be a positive number (got %s)." % [kind, source, seconds])
			return null
		rules._countdown_seconds[StringName(kind)] = float(seconds)
	for key: String in ["team_effect_types", "hero_effect_types"]:
		var types: Variant = dict.get(key)
		if not types is Array:
			push_error("CoopRules: key '%s' in '%s' must be an array of strings." % [key, source])
			return null
		var target: PackedStringArray = rules.team_effect_types if key == "team_effect_types" else rules.hero_effect_types
		for type: Variant in types:
			if not type is String or (type as String).is_empty():
				push_error("CoopRules: each '%s' entry in '%s' must be a non-empty string (got %s)." % [key, source, type])
				return null
			if target.has(type):
				push_error("CoopRules: '%s' appears twice in '%s' of '%s'." % [type, key, source])
				return null
			target.append(type)
	for type: String in rules.team_effect_types:
		if rules.hero_effect_types.has(type):
			push_error("CoopRules: effect type '%s' of '%s' is in both team_effect_types and hero_effect_types." % [type, source])
			return null
	return rules
