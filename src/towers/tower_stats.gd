## Tuning values of the towers (story 004, towers T1, towers T2a). Loaded once from a
## JSON file: the shared blocks [code]designation[/code], [code]reserve[/code] (prices),
## [code]freeze[/code] (freeze rules), [code]chain[/code] (chain-reaction cap),
## [code]durability[/code] (life and revive of the towers, towers T3) and
## [code]links[/code] (links between neighbouring towers, towers T2c), the
## [code]towers[/code] section (tower id -> [TowerDef]: label, behaviour, base_cost,
## range, radius, sheet, height_px, optional colours, the behaviour values and the
## branches), the [code]legendaries[/code] section (towers T2d: legendary id -> [TowerDef]
## with [member TowerDef.legendary], never bought; see [method legendary_defs]) and
## [code]starting_unlocked[/code] (tower ids buildable from the start).
## Every required value must be a positive number; any error returns [code]null[/code]
## and names the file and the key.
## Units: cost in gold, range / radius / distances in pixels, speed in pixels per
## second, intervals in seconds, slow_factor a fraction of the normal enemy speed.
class_name TowerStats
extends RefCounted

const DESIGNATION_KEYS := ["click_margin"]
const RESERVE_KEYS := ["price_step"]
const FREEZE_KEYS := ["dwell", "duration", "cooldown", "frozen_vulnerability"]
const CHAIN_KEYS := ["max_per_frame"]
const ULT_BOOST_KEYS := ["radius", "duration"]
## Keys of the durability section (towers T3); [code]revive_fraction[/code] is at most 1.
const DURABILITY_KEYS := ["base_hp", "evolved_mult", "legendary_mult", "revive_radius", "revive_time", "revive_fraction", "hit_flash", "alert_window"]
## Numeric keys of each hero's block of the ult_boost section (towers T2d), by specialization id;
## each block also has a [code]color[/code] (the outline of the boosted towers).
const ULT_BOOST_HERO_KEYS := {
	"archer": ["crit_chance", "crit_mult"],
	"maitre_feu": ["burn_dps", "burn_duration"],
	"maitre_eau": ["wet", "slow", "slow_duration"],
}
## Keys every tower carries, whatever its behaviour.
const TOWER_NUMBER_KEYS := ["base_cost", "range", "radius", "height_px"]
## Tower keys that are not values of the behaviour.
const TOWER_META_KEYS := ["label", "behaviour", "base_cost", "range", "radius", "sheet", "height_px", "color", "icon_color", "branches"]
## Known behaviours: behaviour -> the values its towers must carry.
const BEHAVIOUR_KEYS := {
	"shooter": ["damage", "fire_interval", "bullet_speed", "bullet_radius", "bullet_max_range"],
	"frost_aura": ["slow_factor"],
	"chain_lightning": ["interval", "damage", "jumps", "jump_range", "wet_mult"],
	"flame_cone": ["angle_degrees", "dps", "burn_dps", "burn_duration"],
	"mortar": ["min_range", "interval", "flight", "damage", "blast_radius", "slowed_mult"],
	"amplifier": ["damage_bonus"],
}
## Known behaviours of the legendary towers (towers T2d): behaviour -> the values they must carry.
const LEGENDARY_BEHAVIOUR_KEYS := {
	"thermal_shock": ["radius_aura", "tick", "burn_dps", "burn_duration", "freeze", "blast_damage", "blast_radius"],
	"storm": ["range", "interval", "damage", "jumps", "jump_range", "freeze", "shard_damage", "shard_hops"],
	"vortex": ["radius_aura", "pull_speed", "pull_stop", "dps"],
	"sky_artillery": ["interval", "shells", "damage", "blast_radius", "flight"],
	"eruption": ["interval", "range", "geysers", "damage", "burn_dps", "burn_duration", "stun", "geyser_radius"],
	"network_core": ["damage_bonus"],
}
## Keys every legendary carries, whatever its behaviour.
const LEGENDARY_NUMBER_KEYS := ["radius", "height_px"]
## Legendary keys that are not values of the behaviour.
const LEGENDARY_META_KEYS := ["label", "behaviour", "sheet", "height_px", "radius", "range", "color", "icon_color", "link_kinds", "fusion"]
## Kind or branch wildcard of a legendary's [code]fusion[/code] and [code]link_kinds[/code].
const FUSION_ANY := &"*"
## Branches and keys a behaviour's code reads: behaviour -> branch id -> keys
## ([code]label[/code] is a string, the others positive numbers).
const BRANCH_KEYS := {
	"shooter": {
		"incendiaire": ["label", "burn_duration", "burn_dps", "card_duration_mult", "l3_explosion_radius", "l3_explosion_damage"],
		"perforant": ["label", "pierce_total", "l3_shots", "l3_spread_degrees"],
	},
	"frost_aura": {
		"blizzard": ["label", "range_mult", "dwell", "l3_wet_duration"],
		"eclats": ["label", "shard_radius", "shard_damage", "l3_shard_freeze"],
	},
	"chain_lightning": {
		"surtension": ["label", "jumps", "wet_mult", "l3_jumps"],
		"arc": ["label", "range", "stun", "l3_stun", "l3_damage_mult"],
	},
	"flame_cone": {
		"napalm": ["label", "burn_dps", "burn_duration", "l3_stack_max"],
		"souffle": ["label", "angle_degrees", "push_speed", "l3_range"],
	},
	"mortar": {
		"grappe": ["label", "bomblets", "l3_bomblets", "bomblet_damage", "bomblet_radius"],
		"sismique": ["label", "crater_duration", "crater_slow", "l3_crater_duration", "l3_crater_slow", "crater_radius"],
	},
	"amplifier": {
		"cadence": ["label", "rate_bonus", "l3_rate_bonus"],
		"catalyseur": ["label", "state_bonus", "l3_state_bonus"],
	},
}
## Evolution of each branch (towers T2b): behaviour -> branch id -> the numeric keys its
## [code]evolution[/code] block must carry, besides [code]name[/code] and exactly one of
## [code]requires_item[/code] / [code]requires_card[/code]. Required for these branches.
const EVOLUTION_KEYS := {
	"shooter": {
		"incendiaire": ["lava_radius", "lava_duration", "lava_dps"],
		"perforant": ["pierce_total", "damage_mult", "range_mult"],
	},
	"frost_aura": {
		"blizzard": ["pulse_interval", "pulse_freeze"],
		"eclats": ["shard_hops", "hop_range"],
	},
	"chain_lightning": {
		"surtension": ["second_bolt"],
		"arc": ["pull_speed", "pull_stop"],
	},
	"flame_cone": {
		"napalm": ["angle_degrees"],
		"souffle": ["blast_radius", "blast_damage", "burn_dps", "burn_duration"],
	},
	"mortar": {
		"grappe": ["shells", "spread"],
		"sismique": ["impact_stun"],
	},
	"amplifier": {
		"cadence": ["rate_mult"],
		"catalyseur": ["share_burn_dps", "share_burn_duration", "share_slow", "share_slow_duration", "share_wet", "share_stun"],
	},
}
## String keys of an evolution block.
const EVOLUTION_TEXT_KEYS := ["name", "requires_item", "requires_card"]
## Links between towers (towers T2c): link id -> the numeric keys its code reads. Every
## link of this table is required; [code]id[/code], [code]label[/code], [code]towers[/code]
## and [code]color[/code] are required for all.
const LINK_KEYS := {
	"vapeur": ["interval", "cloud_radius", "cloud_duration", "slow", "wet", "search_radius"],
	"supraconducteur": ["freeze"],
	"bombe_incendiaire": ["burn_dps", "burn_duration"],
	"obus_charges": ["spark_damage", "spark_range"],
	"grele": ["slow", "slow_duration"],
	"barrage": ["rate_bonus"],
	"plasma": ["burning_mult"],
	"resonance": ["damage_bonus"],
}
## Keys of a link that are not positive numbers.
const LINK_META_KEYS := ["id", "label", "towers", "color"]
## Number of upgrade costs: level 1 -> 2, then level 2 -> 3.
const UPGRADE_COUNT := 2

## Tower ids buildable from the start of a run, in file order.
var starting_unlocked: Array[StringName] = []
## Extra distance in pixels around an enemy's body within which a left click designates it.
var designation_click_margin: float
## Extra base price, in gold, for each tower of the same kind already bought (free towers do not count).
var price_step: int
## Upgrade prices in gold: index 0 is level 1 -> 2, index 1 is level 2 -> 3.
var upgrade_costs: Array[int] = []
## Seconds an enemy must spend in at least one frost zone before it freezes.
var freeze_dwell: float
## Seconds a freeze lasts.
var freeze_duration: float
## Seconds after a freeze ends before the enemy can freeze again.
var freeze_cooldown: float
## Extra damage fraction taken by a frozen enemy (0.25 = +25 %).
var frozen_vulnerability: float
## Most chain effects (explosions, shards) resolved in one frame.
var chain_max_per_frame: int
## Largest distance in pixels between the centres of two linked towers (towers T2c).
var link_distance: float
## Ultimate boost (towers T2d): pixels from the hero within which the placed towers are boosted
## when the ultimate is cast, and seconds the boost lasts.
var ult_boost_radius: float
var ult_boost_duration: float
## Hit points of a basic tower (towers T3); see [method max_hp_for].
var base_hp: float
## Multiplier of [member base_hp] for an evolved tower.
var evolved_hp_mult: float
## Multiplier of [member base_hp] for a legendary tower (it wins over evolved).
var legendary_hp_mult: float
## Pixels from a wreck's centre within which the hero revives it.
var revive_radius: float
## Seconds the hero must stay within [member revive_radius] without a break.
var revive_time: float
## Fraction of its maximum hit points a revived tower comes back with, in ]0, 1].
var revive_fraction: float
## Seconds of the red flash of a tower that is hit.
var hit_flash: float
## Seconds after a hit during which an off-screen tower shows a red arrow at the screen edge.
var alert_window: float
## The links, in file order (towers T2c): each the file's object with [code]id[/code] and
## [code]label[/code] (String), [code]towers[/code] (two StringName kinds, [code]&"*"[/code]
## = any other kind, see [LinkRules]), [code]color[/code] (a [Color]) and its numeric values
## ([code]slow[/code] is a speed factor). Shared: never modify.
var links: Array[Dictionary] = []

var _defs: Array[TowerDef] = []
var _legendary_defs: Array[TowerDef] = []
var _by_id: Dictionary = {}  # StringName -> TowerDef (normal and legendary).
var _ult_boost_heroes: Dictionary = {}  # StringName spec id -> Dictionary of its numeric values.
var _ult_boost_colors: Dictionary = {}  # StringName spec id -> Color of the boosted towers' outline.


## The ultimate boost values of the hero of [param spec_id] (its block of the
## [code]ult_boost[/code] section, read by [method UltBoostRules.hit_effect]), or an empty
## Dictionary for a hero without a boost. Shared: never modify.
func ult_boost_values(spec_id: StringName) -> Dictionary:
	var values: Dictionary = _ult_boost_heroes.get(spec_id, {})
	return values


## Colour of the outline of the towers boosted by the hero of [param spec_id]; transparent for
## a hero without a boost.
func ult_boost_color(spec_id: StringName) -> Color:
	return _ult_boost_colors.get(spec_id, Color(0.0, 0.0, 0.0, 0.0))


## Maximum hit points of the tower [param record] (towers T3): [member base_hp], times
## [member legendary_hp_mult] for a legendary, else times [member evolved_hp_mult] once evolved.
func max_hp_for(record: TowerRecord) -> float:
	if record.legendary:
		return base_hp * legendary_hp_mult
	if record.evolved:
		return base_hp * evolved_hp_mult
	return base_hp


## Every normal tower type, in file order (never the legendaries).
func defs() -> Array[TowerDef]:
	return _defs.duplicate()


## Every legendary tower type (towers T2d), in file order.
func legendary_defs() -> Array[TowerDef]:
	return _legendary_defs.duplicate()


## True if [param id] is a legendary tower type (towers T2d).
func is_legendary(id: StringName) -> bool:
	var def: TowerDef = def_of(id)
	return def != null and def.legendary


## The tower type [param id], normal or legendary, or [code]null[/code] if unknown.
func def_of(id: StringName) -> TowerDef:
	return _by_id.get(id) as TowerDef


## Base price in gold of a tower of [param kind] (0 if unknown).
func cost_of(kind: StringName) -> int:
	var def: TowerDef = def_of(kind)
	return 0 if def == null else def.base_cost


## Body radius in pixels of a tower of [param kind] (0 if unknown).
func radius_of(kind: StringName) -> float:
	var def: TowerDef = def_of(kind)
	return 0.0 if def == null else def.radius


## Branch ids of a tower of [param kind], in file order.
func branch_ids(kind: StringName) -> Array[StringName]:
	var def: TowerDef = def_of(kind)
	if def == null:
		var none: Array[StringName] = []
		return none
	return def.branch_ids()


## Value [param key] of branch [param branch] of a tower of [param kind], or
## [code]null[/code] if the tower, the branch or the key does not exist.
func branch_value(kind: StringName, branch: StringName, key: String) -> Variant:
	var def: TowerDef = def_of(kind)
	return null if def == null else def.branch_value(branch, key)


## Checks the requirement of every evolution against the catalogs and records its
## display names on the [TowerDef]s (towers T2b). [param items] and [param cards] map an
## id (String) to a Dictionary with [code]name[/code] (display name), [code]spec[/code]
## (specialization id, "" for all) and [code]spec_name[/code] (its display name).
## Returns false after an error naming [param path] and the key if an id is unknown.
func resolve_evolutions(items: Dictionary, cards: Dictionary, path: String) -> bool:
	for def: TowerDef in _defs:
		for branch: StringName in def.evolutions:
			var item: String = def.requirement_item(branch)
			var source: Dictionary = items if not item.is_empty() else cards
			var id: String = item if not item.is_empty() else def.requirement_card(branch)
			var key: String = "requires_item" if not item.is_empty() else "requires_card"
			if not source.has(id):
				push_error("TowerStats: key 'towers.%s.branches.%s.evolution.%s' in '%s' must be the id of an existing %s (got '%s')." % [def.id, branch, key, path, "item" if not item.is_empty() else "card", id])
				return false
			var info: Dictionary = source[id]
			def.set_requirement_info(branch, String(info.get("name", id)), StringName(String(info.get("spec", ""))), String(info.get("spec_name", "")))
	return true


## Reads and validates the JSON file at [param path]. Returns [code]null[/code]
## and prints an error naming the file and the faulty key if anything is wrong.
static func load_from_file(path: String) -> TowerStats:
	var text: String = FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("TowerStats: cannot read '%s' (%s)." % [path, error_string(FileAccess.get_open_error())])
		return null
	return from_data(JSON.parse_string(text), path)


## Validates already parsed JSON [param data]; [param path] names the source in
## error messages. Returns [code]null[/code] after an error if anything is wrong.
static func from_data(data: Variant, path: String) -> TowerStats:
	if not data is Dictionary:
		push_error("TowerStats: '%s' is not a valid JSON object." % path)
		return null
	var designation: Dictionary = _read_section(data, "designation", DESIGNATION_KEYS, path)
	if designation.is_empty():
		return null
	var reserve: Dictionary = _read_section(data, "reserve", RESERVE_KEYS, path)
	var freeze: Dictionary = _read_section(data, "freeze", FREEZE_KEYS, path)
	var chain: Dictionary = _read_section(data, "chain", CHAIN_KEYS, path)
	if reserve.is_empty() or freeze.is_empty() or chain.is_empty():
		return null
	var ult_boost: Dictionary = _read_section(data, "ult_boost", ULT_BOOST_KEYS, path)
	if ult_boost.is_empty():
		return null
	var durability: Dictionary = _read_section(data, "durability", DURABILITY_KEYS, path)
	if durability.is_empty():
		return null
	if float(durability["revive_fraction"]) > 1.0:
		push_error("TowerStats: key 'durability.revive_fraction' in '%s' must be at most 1 (got %s)." % [path, durability["revive_fraction"]])
		return null
	var hero_boosts: Dictionary = {}
	for spec_id: String in ULT_BOOST_HERO_KEYS:
		var block: Dictionary = _read_section(ult_boost, spec_id, ULT_BOOST_HERO_KEYS[spec_id], path + " (section 'ult_boost')")
		if block.is_empty():
			return null
		if not _is_color(block.get("color")):
			push_error("TowerStats: key 'ult_boost.%s.color' in '%s' must be an array of 3 numbers in [0, 1]." % [spec_id, path])
			return null
		hero_boosts[spec_id] = block
	var water_slow: float = float((hero_boosts["maitre_eau"] as Dictionary)["slow"])
	if water_slow > 1.0:
		push_error("TowerStats: key 'ult_boost.maitre_eau.slow' in '%s' must be at most 1 (a speed factor, got %s)." % [path, water_slow])
		return null
	var crit_chance: float = float((hero_boosts["archer"] as Dictionary)["crit_chance"])
	if crit_chance > 1.0:
		push_error("TowerStats: key 'ult_boost.archer.crit_chance' in '%s' must be at most 1 (got %s)." % [path, crit_chance])
		return null
	if not _is_whole(reserve["price_step"], "reserve.price_step", path):
		return null
	if not _is_whole(chain["max_per_frame"], "chain.max_per_frame", path):
		return null
	var costs_read: Array[int] = _read_upgrade_costs(reserve, path)
	if costs_read.is_empty():
		return null
	var defs_read: Array[TowerDef] = _read_towers(data, path)
	if defs_read.is_empty():
		return null
	var stats := TowerStats.new()
	for def: TowerDef in defs_read:
		stats._defs.append(def)
		stats._by_id[def.id] = def
	var unlocked: Variant = data.get("starting_unlocked")
	if not unlocked is Array or (unlocked as Array).is_empty():
		push_error("TowerStats: key 'starting_unlocked' in '%s' must be a non-empty array of tower ids." % path)
		return null
	for tower_id: Variant in unlocked:
		if not tower_id is String or not stats._by_id.has(StringName(tower_id as String)):
			push_error("TowerStats: key 'starting_unlocked' in '%s' names an unknown tower (%s)." % [path, tower_id])
			return null
		stats.starting_unlocked.append(StringName(tower_id as String))
	var legendaries_read: Array[TowerDef] = _read_legendaries(data, stats._by_id, path)
	if legendaries_read.is_empty():
		return null
	for def: TowerDef in legendaries_read:
		stats._legendary_defs.append(def)
		stats._by_id[def.id] = def
	var links_read: Array[Dictionary] = _read_links(data, stats._by_id, path)
	if links_read.is_empty():
		return null
	stats.links = links_read
	stats.link_distance = float((data["links"] as Dictionary)["distance"])
	stats.designation_click_margin = designation["click_margin"]
	stats.price_step = int(reserve["price_step"])
	stats.upgrade_costs = costs_read
	stats.freeze_dwell = freeze["dwell"]
	stats.freeze_duration = freeze["duration"]
	stats.freeze_cooldown = freeze["cooldown"]
	stats.frozen_vulnerability = freeze["frozen_vulnerability"]
	stats.chain_max_per_frame = int(chain["max_per_frame"])
	stats.ult_boost_radius = float(ult_boost["radius"])
	stats.ult_boost_duration = float(ult_boost["duration"])
	stats.base_hp = float(durability["base_hp"])
	stats.evolved_hp_mult = float(durability["evolved_mult"])
	stats.legendary_hp_mult = float(durability["legendary_mult"])
	stats.revive_radius = float(durability["revive_radius"])
	stats.revive_time = float(durability["revive_time"])
	stats.revive_fraction = float(durability["revive_fraction"])
	stats.hit_flash = float(durability["hit_flash"])
	stats.alert_window = float(durability["alert_window"])
	for spec_id: String in hero_boosts:
		var block: Dictionary = hero_boosts[spec_id]
		var values: Dictionary = {}
		for key: String in ULT_BOOST_HERO_KEYS[spec_id]:
			values[key] = float(block[key])
		stats._ult_boost_heroes[StringName(spec_id)] = values
		stats._ult_boost_colors[StringName(spec_id)] = _to_color(block["color"] as Array)
	return stats


## True if [param value] is a whole number; otherwise prints an error naming
## [param key] and returns false.
static func _is_whole(value: float, key: String, path: String) -> bool:
	if value == floorf(value):
		return true
	push_error("TowerStats: key '%s' in '%s' must be a whole number (got %s)." % [key, path, value])
	return false


## Returns [code]reserve.upgrade_costs[/code] as whole positive numbers, or an
## empty array after printing an error.
static func _read_upgrade_costs(reserve: Dictionary, path: String) -> Array[int]:
	var costs: Array[int] = []
	var raw: Variant = reserve.get("upgrade_costs")
	if not raw is Array or (raw as Array).size() != UPGRADE_COUNT:
		push_error("TowerStats: key 'reserve.upgrade_costs' in '%s' must be an array of %d prices (got %s)." % [path, UPGRADE_COUNT, raw])
		return costs
	for value: Variant in raw:
		if not (value is float or value is int) or value <= 0 or value != floorf(value):
			push_error("TowerStats: key 'reserve.upgrade_costs' in '%s' must hold positive whole numbers (got %s)." % [path, value])
			costs.clear()
			return costs
		costs.append(int(value))
	return costs


## Returns the validated [code]towers[/code] section as [TowerDef]s in file order,
## or an empty array after printing an error.
static func _read_towers(data: Dictionary, path: String) -> Array[TowerDef]:
	var result: Array[TowerDef] = []
	if not data.get("towers") is Dictionary or (data["towers"] as Dictionary).is_empty():
		push_error("TowerStats: section 'towers' is missing or empty in '%s'." % path)
		return result
	var section: Dictionary = data["towers"]
	var seen_branches: Dictionary = {}  # Branch id -> "towers.<id>" that declared it first.
	for tower_id: String in section:
		var def: TowerDef = _read_tower(tower_id, section[tower_id], path, seen_branches)
		if def == null:
			result.clear()
			return result
		result.append(def)
	return result


## Validates tower [param tower_id]; returns [code]null[/code] after printing an error.
## [param seen_branches] collects the branch ids of the towers read so far (see [method _read_branches]).
static func _read_tower(tower_id: String, raw: Variant, path: String, seen_branches: Dictionary) -> TowerDef:
	var where: String = "towers.%s" % tower_id
	if not raw is Dictionary:
		push_error("TowerStats: key '%s' in '%s' must be an object." % [where, path])
		return null
	var tower: Dictionary = raw
	for key: String in ["label", "behaviour", "sheet"]:
		if not tower.get(key) is String or (tower[key] as String).is_empty():
			push_error("TowerStats: key '%s.%s' in '%s' must be a non-empty string." % [where, key, path])
			return null
	var behaviour: String = tower["behaviour"]
	if not BEHAVIOUR_KEYS.has(behaviour):
		push_error("TowerStats: key '%s.behaviour' in '%s' names an unknown behaviour '%s'." % [where, path, behaviour])
		return null
	var def := TowerDef.new()
	def.id = StringName(tower_id)
	def.label = tower["label"]
	def.behaviour = StringName(behaviour)
	def.sheet_path = tower["sheet"]
	for key: String in tower:
		if TOWER_META_KEYS.has(key):
			continue
		var value: Variant = tower[key]
		if not (value is float or value is int) or value <= 0:
			push_error("TowerStats: key '%s.%s' in '%s' must be a positive number (got %s)." % [where, key, path, value])
			return null
		def.values[key] = value
	for key: String in TOWER_NUMBER_KEYS + (BEHAVIOUR_KEYS[behaviour] as Array):
		var value: Variant = tower.get(key)
		if value == null:
			push_error("TowerStats: key '%s.%s' is missing in '%s'." % [where, key, path])
			return null
		if not (value is float or value is int) or value <= 0:
			push_error("TowerStats: key '%s.%s' in '%s' must be a positive number (got %s)." % [where, key, path, value])
			return null
	if not _is_whole(tower["base_cost"], where + ".base_cost", path):
		return null
	if def.values.has("slow_factor") and float(def.values["slow_factor"]) > 1.0:
		push_error("TowerStats: key '%s.slow_factor' in '%s' must be at most 1 (got %s)." % [where, path, def.values["slow_factor"]])
		return null
	def.base_cost = int(tower["base_cost"])
	def.range = tower["range"]
	def.radius = tower["radius"]
	def.height_px = tower["height_px"]
	if tower.has("color"):
		if not _is_color(tower["color"]):
			push_error("TowerStats: key '%s.color' in '%s' must be an array of 3 numbers in [0, 1]." % [where, path])
			return null
		def.color = _to_color(tower["color"])
	def.icon_color = def.color
	if tower.has("icon_color"):
		if not _is_color(tower["icon_color"]):
			push_error("TowerStats: key '%s.icon_color' in '%s' must be an array of 3 numbers in [0, 1]." % [where, path])
			return null
		def.icon_color = _to_color(tower["icon_color"])
	def.branches = _read_branches(tower.get("branches"), where, behaviour, path, seen_branches, def.evolutions)
	if def.branches.is_empty():
		return null
	return def


## Returns the validated branches of a tower ([param where] names it) keyed by StringName,
## or an empty dictionary after printing an error. A tower needs at least one branch;
## every branch needs a non-empty [code]label[/code] string, and all its other values
## must be positive numbers. The branches and keys of [constant BRANCH_KEYS] for
## [param behaviour] are required. A branch id must be unique across all towers:
## [param seen_branches] (branch id -> tower key) holds those of the towers already read.
## The [code]evolution[/code] block of a branch is validated by [method _read_evolution]
## and goes into [param evolutions] (branch id -> block), not into the branch values.
static func _read_branches(raw: Variant, where: String, behaviour: String, path: String, seen_branches: Dictionary, evolutions: Dictionary) -> Dictionary:
	if not raw is Dictionary or (raw as Dictionary).is_empty():
		push_error("TowerStats: key '%s.branches' in '%s' must be a non-empty object." % [where, path])
		return {}
	var tower_branches: Dictionary = {}
	for id: String in raw:
		var branch_where: String = "%s.branches.%s" % [where, id]
		if seen_branches.has(id):
			push_error("TowerStats: key '%s' in '%s' reuses the branch id of '%s.branches.%s'; branch ids must be unique across all towers." % [branch_where, path, seen_branches[id], id])
			return {}
		seen_branches[id] = where
		var values: Variant = (raw as Dictionary)[id]
		if not values is Dictionary:
			push_error("TowerStats: key '%s' in '%s' must be an object." % [branch_where, path])
			return {}
		var label: Variant = (values as Dictionary).get("label")
		if not label is String or (label as String).is_empty():
			push_error("TowerStats: key '%s.label' in '%s' must be a non-empty string." % [branch_where, path])
			return {}
		var branch_values: Dictionary = (values as Dictionary).duplicate()
		branch_values.erase("evolution")
		for key: String in branch_values:
			var value: Variant = branch_values[key]
			if key != "label" and (not (value is float or value is int) or value <= 0):
				push_error("TowerStats: key '%s.%s' in '%s' must be a positive number (got %s)." % [branch_where, key, path, value])
				return {}
		var required_evolution: Array = ((EVOLUTION_KEYS.get(behaviour, {}) as Dictionary).get(id, []) as Array)
		var has_required: bool = (EVOLUTION_KEYS.get(behaviour, {}) as Dictionary).has(id)
		if (values as Dictionary).has("evolution") or has_required:
			var evolution: Dictionary = _read_evolution((values as Dictionary).get("evolution"), branch_where + ".evolution", required_evolution, path)
			if evolution.is_empty():
				return {}
			evolutions[StringName(id)] = evolution
		tower_branches[StringName(id)] = branch_values
	var required: Dictionary = BRANCH_KEYS.get(behaviour, {})
	for id: String in required:
		for key: String in required[id]:
			if not (tower_branches.get(StringName(id), {}) as Dictionary).has(key):
				push_error("TowerStats: key '%s.branches.%s.%s' is missing in '%s'." % [where, id, key, path])
				return {}
	return tower_branches


## Returns the validated evolution block [param raw] ([param where] names it), or an
## empty dictionary after printing an error: a non-empty [code]name[/code], exactly one
## non-empty [code]requires_item[/code] or [code]requires_card[/code], every
## [param required] key, and positive numbers for all the other keys.
static func _read_evolution(raw: Variant, where: String, required: Array, path: String) -> Dictionary:
	if not raw is Dictionary:
		push_error("TowerStats: key '%s' is missing in '%s' (or is not an object)." % [where, path])
		return {}
	var evolution: Dictionary = raw
	var evo_name: Variant = evolution.get("name")
	if not evo_name is String or (evo_name as String).is_empty():
		push_error("TowerStats: key '%s.name' in '%s' must be a non-empty string." % [where, path])
		return {}
	var has_item: bool = evolution.has("requires_item")
	if has_item == evolution.has("requires_card"):
		push_error("TowerStats: key '%s' in '%s' must have exactly one of 'requires_item' and 'requires_card'." % [where, path])
		return {}
	var requirement_key: String = "requires_item" if has_item else "requires_card"
	var requirement: Variant = evolution[requirement_key]
	if not requirement is String or (requirement as String).is_empty():
		push_error("TowerStats: key '%s.%s' in '%s' must be a non-empty id." % [where, requirement_key, path])
		return {}
	for key: String in evolution:
		var value: Variant = evolution[key]
		if not EVOLUTION_TEXT_KEYS.has(key) and (not (value is float or value is int) or value <= 0):
			push_error("TowerStats: key '%s.%s' in '%s' must be a positive number (got %s)." % [where, key, path, value])
			return {}
	for key: String in required:
		if not evolution.has(key):
			push_error("TowerStats: key '%s.%s' is missing in '%s'." % [where, key, path])
			return {}
	return evolution


## Returns the validated [code]legendaries[/code] section (towers T2d) as [TowerDef]s in
## file order, or an empty array after printing an error. [param towers] maps the normal
## tower ids (StringName) to their [TowerDef]; a legendary id must not reuse one. Every
## behaviour of [constant LEGENDARY_BEHAVIOUR_KEYS] needs one legendary.
static func _read_legendaries(data: Dictionary, towers: Dictionary, path: String) -> Array[TowerDef]:
	var result: Array[TowerDef] = []
	if not data.get("legendaries") is Dictionary or (data["legendaries"] as Dictionary).is_empty():
		push_error("TowerStats: section 'legendaries' is missing or empty in '%s'." % path)
		return result
	var section: Dictionary = data["legendaries"]
	var behaviours: Dictionary = {}  # Behaviour (String) -> true.
	for legendary_id: String in section:
		if towers.has(StringName(legendary_id)):
			push_error("TowerStats: key 'legendaries.%s' in '%s' reuses the id of a tower." % [legendary_id, path])
			result.clear()
			return result
		var def: TowerDef = _read_legendary(legendary_id, section[legendary_id], towers, path)
		if def == null:
			result.clear()
			return result
		behaviours[String(def.behaviour)] = true
		result.append(def)
	for behaviour: String in LEGENDARY_BEHAVIOUR_KEYS:
		if not behaviours.has(behaviour):
			push_error("TowerStats: section 'legendaries' in '%s' has no legendary of behaviour '%s'." % [path, behaviour])
			result.clear()
			return result
	return result


## Validates legendary [param legendary_id]; returns [code]null[/code] after printing an
## error. [param towers] maps the normal tower ids to their [TowerDef].
static func _read_legendary(legendary_id: String, raw: Variant, towers: Dictionary, path: String) -> TowerDef:
	var where: String = "legendaries.%s" % legendary_id
	if not raw is Dictionary:
		push_error("TowerStats: key '%s' in '%s' must be an object." % [where, path])
		return null
	var legendary: Dictionary = raw
	for key: String in ["label", "behaviour", "sheet"]:
		if not legendary.get(key) is String or (legendary[key] as String).is_empty():
			push_error("TowerStats: key '%s.%s' in '%s' must be a non-empty string." % [where, key, path])
			return null
	var behaviour: String = legendary["behaviour"]
	if not LEGENDARY_BEHAVIOUR_KEYS.has(behaviour):
		push_error("TowerStats: key '%s.behaviour' in '%s' names an unknown legendary behaviour '%s'." % [where, path, behaviour])
		return null
	var def := TowerDef.new()
	def.id = StringName(legendary_id)
	def.label = legendary["label"]
	def.behaviour = StringName(behaviour)
	def.sheet_path = legendary["sheet"]
	def.legendary = true
	for key: String in legendary:
		if LEGENDARY_META_KEYS.has(key) and key != "range":
			continue
		var value: Variant = legendary[key]
		if not (value is float or value is int) or value <= 0:
			push_error("TowerStats: key '%s.%s' in '%s' must be a positive number (got %s)." % [where, key, path, value])
			return null
		if key != "range":
			def.values[key] = value
	for key: String in LEGENDARY_NUMBER_KEYS + (LEGENDARY_BEHAVIOUR_KEYS[behaviour] as Array):
		var value: Variant = legendary.get(key)
		if value == null:
			push_error("TowerStats: key '%s.%s' is missing in '%s'." % [where, key, path])
			return null
		if not (value is float or value is int) or value <= 0:
			push_error("TowerStats: key '%s.%s' in '%s' must be a positive number (got %s)." % [where, key, path, value])
			return null
	def.radius = legendary["radius"]
	def.height_px = legendary["height_px"]
	def.range = float(legendary.get("range", 0.0))
	for key: String in ["color", "icon_color"]:
		if legendary.has(key) and not _is_color(legendary[key]):
			push_error("TowerStats: key '%s.%s' in '%s' must be an array of 3 numbers in [0, 1]." % [where, key, path])
			return null
	if legendary.has("color"):
		def.color = _to_color(legendary["color"])
	def.icon_color = _to_color(legendary["icon_color"]) if legendary.has("icon_color") else def.color
	var kinds: Variant = legendary.get("link_kinds")
	if not kinds is Array or (kinds as Array).size() != 2:
		push_error("TowerStats: key '%s.link_kinds' in '%s' must be an array of 2 tower ids." % [where, path])
		return null
	for kind: Variant in kinds:
		if not kind is String or (kind != String(FUSION_ANY) and not towers.has(StringName(kind as String))):
			push_error("TowerStats: key '%s.link_kinds' in '%s' names an unknown tower (%s); use a tower id or \"*\"." % [where, path, kind])
			return null
		def.link_kinds.append(StringName(kind as String))
	if not legendary.get("fusion") is Dictionary:
		push_error("TowerStats: key '%s.fusion' is missing in '%s' (or is not an object)." % [where, path])
		return null
	for side: String in ["a", "b"]:
		var part: Dictionary = _read_fusion_side((legendary["fusion"] as Dictionary).get(side), "%s.fusion.%s" % [where, side], towers, path)
		if part.is_empty():
			return null
		def.fusion[side] = part
	if (def.fusion["a"] as Dictionary)["kind"] == FUSION_ANY:
		push_error("TowerStats: key '%s.fusion.a.kind' in '%s' must be a tower id (only 'b' may be \"*\")." % [where, path])
		return null
	return def


## Returns one validated side of a legendary's [code]fusion[/code] as
## [code]{ "kind": StringName, "branch": StringName }[/code], or an empty dictionary after
## printing an error: [code]kind[/code] a tower id or [code]"*"[/code], [code]branch[/code]
## [code]"*"[/code] or a branch of that tower that has an evolution ([code]"*"[/code] when the kind is).
static func _read_fusion_side(raw: Variant, where: String, towers: Dictionary, path: String) -> Dictionary:
	if not raw is Dictionary:
		push_error("TowerStats: key '%s' is missing in '%s' (or is not an object)." % [where, path])
		return {}
	var kind: Variant = (raw as Dictionary).get("kind")
	var branch: Variant = (raw as Dictionary).get("branch")
	if not kind is String or (kind != String(FUSION_ANY) and not towers.has(StringName(kind as String))):
		push_error("TowerStats: key '%s.kind' in '%s' must be a tower id or \"*\" (got %s)." % [where, path, kind])
		return {}
	if not branch is String:
		push_error("TowerStats: key '%s.branch' in '%s' must be a branch id or \"*\" (got %s)." % [where, path, branch])
		return {}
	var kind_id := StringName(kind as String)
	var branch_id := StringName(branch as String)
	if branch_id != FUSION_ANY:
		var def: TowerDef = towers.get(kind_id) as TowerDef
		if def == null or not def.has_evolution(branch_id):
			push_error("TowerStats: key '%s.branch' in '%s' must be an evolving branch of '%s' or \"*\" (got '%s')." % [where, path, kind, branch])
			return {}
	return {"kind": kind_id, "branch": branch_id}


## Returns the validated [code]links.list[/code] of [param data] (see [member links]), or an
## empty array after printing an error. [param towers] maps the known tower ids
## (StringName) to their [TowerDef]. Checks [code]links.distance[/code] too.
static func _read_links(data: Dictionary, towers: Dictionary, path: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not data.get("links") is Dictionary:
		push_error("TowerStats: section 'links' is missing in '%s'." % path)
		return result
	var section: Dictionary = data["links"]
	var distance: Variant = section.get("distance")
	if not (distance is float or distance is int) or distance <= 0:
		push_error("TowerStats: key 'links.distance' in '%s' must be a positive number (got %s)." % [path, distance])
		return result
	if not section.get("list") is Array or (section["list"] as Array).is_empty():
		push_error("TowerStats: key 'links.list' in '%s' must be a non-empty array." % path)
		return result
	var seen: Dictionary = {}  # Link id (String) -> true.
	var list: Array = section["list"]
	for index: int in list.size():
		var where: String = "links.list[%d]" % index
		var link: Dictionary = _read_link(list[index], where, towers, path)
		if link.is_empty():
			result.clear()
			return result
		var id: String = link["id"]
		if seen.has(id):
			push_error("TowerStats: key '%s.id' in '%s' reuses the link id '%s'." % [where, path, id])
			result.clear()
			return result
		seen[id] = true
		result.append(link)
	for id: String in LINK_KEYS:
		if not seen.has(id):
			push_error("TowerStats: key 'links.list' in '%s' has no link '%s'." % [path, id])
			result.clear()
			return result
	return result


## Returns the validated link [param raw] ([param where] names it), or an empty dictionary
## after printing an error: non-empty [code]id[/code] and [code]label[/code], [code]towers[/code]
## two different kinds that are tower ids or [code]"*"[/code] (not both), [code]color[/code]
## an HTML colour, the [constant LINK_KEYS] of its id, positive numbers for the other keys
## and [code]slow[/code] at most 1.
static func _read_link(raw: Variant, where: String, towers: Dictionary, path: String) -> Dictionary:
	if not raw is Dictionary:
		push_error("TowerStats: key '%s' in '%s' must be an object." % [where, path])
		return {}
	var link: Dictionary = (raw as Dictionary).duplicate()
	for key: String in ["id", "label", "color"]:
		if not link.get(key) is String or (link[key] as String).is_empty():
			push_error("TowerStats: key '%s.%s' in '%s' must be a non-empty string." % [where, key, path])
			return {}
	var id: String = link["id"]
	where = "links.%s" % id
	if not Color.html_is_valid(link["color"] as String):
		push_error("TowerStats: key '%s.color' in '%s' must be an HTML colour like \"#ff9a1f\" (got '%s')." % [where, path, link["color"]])
		return {}
	link["color"] = Color.html(link["color"] as String)
	var pair: Variant = link.get("towers")
	if not pair is Array or (pair as Array).size() != 2:
		push_error("TowerStats: key '%s.towers' in '%s' must be an array of 2 tower ids." % [where, path])
		return {}
	var kinds: Array = []
	for kind: Variant in pair:
		if not kind is String or (kind != String(LinkRules.ANY) and not towers.has(StringName(kind as String))):
			push_error("TowerStats: key '%s.towers' in '%s' names an unknown tower (%s); use a tower id or \"*\"." % [where, path, kind])
			return {}
		kinds.append(StringName(kind as String))
	if kinds[0] == kinds[1]:
		push_error("TowerStats: key '%s.towers' in '%s' must name two different kinds (got %s)." % [where, path, pair])
		return {}
	link["towers"] = kinds
	for key: String in link:
		if LINK_META_KEYS.has(key):
			continue
		var value: Variant = link[key]
		if not (value is float or value is int) or value <= 0:
			push_error("TowerStats: key '%s.%s' in '%s' must be a positive number (got %s)." % [where, key, path, value])
			return {}
	if link.has("slow") and float(link["slow"]) > 1.0:
		push_error("TowerStats: key '%s.slow' in '%s' must be at most 1 (got %s)." % [where, path, link["slow"]])
		return {}
	for key: String in (LINK_KEYS.get(id, []) as Array):
		if not link.has(key):
			push_error("TowerStats: key '%s.%s' is missing in '%s'." % [where, key, path])
			return {}
	return link


## True if [param value] is an array of 3 numbers between 0 and 1 (red, green, blue).
static func _is_color(value: Variant) -> bool:
	if not value is Array or (value as Array).size() != 3:
		return false
	for channel: Variant in value:
		if not (channel is float or channel is int) or channel < 0 or channel > 1:
			return false
	return true


static func _to_color(value: Array) -> Color:
	return Color(float(value[0]), float(value[1]), float(value[2]))


## Returns the validated object [param section] of [param data], or an empty
## dictionary after printing an error.
static func _read_section(data: Dictionary, section: String, keys: Array, path: String) -> Dictionary:
	if not data.get(section) is Dictionary:
		push_error("TowerStats: section '%s' is missing in '%s'." % [section, path])
		return {}
	var values: Dictionary = data[section]
	for key: String in keys:
		if not values.has(key):
			push_error("TowerStats: key '%s.%s' is missing in '%s'." % [section, key, path])
			return {}
		var value: Variant = values[key]
		if not (value is float or value is int) or value <= 0:
			push_error("TowerStats: key '%s.%s' in '%s' must be a positive number (got %s)." % [section, key, path, value])
			return {}
	return values
