## Saved progression. Plain data; file access only happens in the load and
## save methods. Format 2 (arbre A, skill web) is one entry per hero:
## [code]{"version": 2, "heroes": {"archer": {"crystals": 5, "earned": 30, "nodes": ["ar_critique_1"]}}, "legacy_unlocked": ["maitre_feu"]}[/code],
## read with [method load_web] / [method from_data], written with [method save_web].
## A format-1 file ([code]{"version": 1, "total_points": 12, "owned_ids": [...]}[/code])
## is converted on reading (see [member converted]).
class_name SaveProgress
extends RefCounted

## Old format version, converted when read by [method from_data].
const LEGACY_VERSION := 1
## Format version written by [method save_web] and [method to_data].
const WEB_VERSION := 2
## Hero that receives the crystals converted from a format-1 save.
const LEGACY_HERO := "archer"

## Format 2 (skill web, arbre A): what one hero owns on the [SkillWeb].
## Its start node is implicit (always placed, never listed in [member nodes]).
class HeroProgress extends RefCounted:
	## Crystals available to spend. Never negative.
	var crystals: int = 0
	## Crystals earned in total; never goes down, sets the hero's level.
	var earned: int = 0
	## Ids of the placed web nodes (not the start), in placing order.
	var nodes := PackedStringArray()

## Format 2: progression of each hero, spec id -> [SaveProgress.HeroProgress].
## Use [method hero] to read or create an entry.
var heroes: Dictionary = {}
## Format 2: spec ids unlocked by the old tree, kept whatever the levels.
var legacy_unlocked := PackedStringArray()
## Format 2: [code]true[/code] when the data read was format 1 and has been
## converted, or was format 2 with placed nodes no longer linked to their start
## (removed and refunded by [method SkillWeb.prune_unreachable]); the caller
## should then write the file again with [method save_web].
var converted: bool = false


## Format 2: the progression of the hero [param spec_id], created empty (and
## stored) if it is not there yet.
func hero(spec_id: String) -> SaveProgress.HeroProgress:
	if not heroes.has(spec_id):
		heroes[spec_id] = HeroProgress.new()
	return heroes[spec_id] as HeroProgress


## Format 2: adds [param amount] crystals to the hero [param spec_id], both
## available and earned (the entry is created if needed). A negative
## [param amount] is ignored with a warning.
func add_crystals(spec_id: String, amount: int) -> void:
	if amount < 0:
		push_warning("SaveProgress: add_crystals(%s, %d) ignored, the amount is negative." % [spec_id, amount])
		return
	var entry: HeroProgress = hero(spec_id)
	entry.crystals += amount
	entry.earned += amount


## Format 2: the progression as plain data, ready for [method JSON.stringify]
## (the shape is in the class description).
func to_data() -> Dictionary:
	var hero_data: Dictionary = {}
	for spec_id: String in heroes:
		var entry: HeroProgress = heroes[spec_id] as HeroProgress
		hero_data[spec_id] = {
			"crystals": entry.crystals,
			"earned": entry.earned,
			"nodes": Array(entry.nodes),
		}
	return {
		"version": WEB_VERSION,
		"heroes": hero_data,
		"legacy_unlocked": Array(legacy_unlocked),
	}


## Co-op: the progression of the hero [param spec_id] as the profile a guest sends to the host:
## [code]{"spec_id", "earned", "nodes"}[/code] (the crystals to spend stay on the guest's side).
func to_profile(spec_id: String) -> Dictionary:
	var entry: HeroProgress = hero(spec_id)
	return {"spec_id": spec_id, "earned": entry.earned, "nodes": Array(entry.nodes)}


## Co-op: reads a profile built by [method to_profile] that came over the network, checking it
## against [param web] ([method from_data]: unknown or unlinked nodes are dropped). Returns
## [code]null[/code] when [param data] is not a well-formed profile of [param spec_id] (unknown or
## repeated node included) or places more nodes than its level allows.
static func from_profile(data: Variant, spec_id: String, web: SkillWeb) -> SaveProgress:
	if not data is Dictionary:
		return null
	var dict: Dictionary = data
	var earned: Variant = dict.get("earned")
	var nodes: Variant = dict.get("nodes")
	if str(dict.get("spec_id", "")) != spec_id or not dict.get("spec_id") is String or not _is_count(earned) or not nodes is Array:
		return null
	var ids: Array = nodes
	for id: Variant in ids:
		if not id is String or web.node(id) == null or ids.count(id) > 1:
			return null
	if ids.size() > web.slots_for(int(earned)):
		return null
	var entry: Dictionary = {"crystals": 0, "earned": int(earned), "nodes": ids}
	var progress: SaveProgress = from_data({"version": WEB_VERSION, "heroes": {spec_id: entry}}, "co-op profile", web)
	return progress


## Format 2: reads the progression at [param path] (see [method from_data]).
## A missing file gives an empty progression silently; an unreadable file gives
## an empty progression and a warning, never an error.
static func load_web(path: String, web: SkillWeb) -> SaveProgress:
	if not FileAccess.file_exists(path):
		return SaveProgress.new()
	# A JSON instance rather than JSON.parse_string, which prints an engine error on a corrupt file.
	var json := JSON.new()
	var parsed: bool = json.parse(FileAccess.get_file_as_string(path)) == OK
	var data: Variant = json.data if parsed else null
	if not _is_loadable(data):
		_back_up(path)
	return from_data(data, path, web)


# True when [method from_data] will not fall back to an empty progression for the whole file.
static func _is_loadable(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	var version: Variant = (data as Dictionary).get("version")
	return _is_count(version) and (int(version) == LEGACY_VERSION or int(version) == WEB_VERSION)


# Copies the file at [param path] to path + ".bak" so the next save cannot destroy the only copy.
static func _back_up(path: String) -> void:
	var backup: String = path + ".bak"
	var err: Error = DirAccess.copy_absolute(path, backup)
	if err == OK:
		push_warning("SaveProgress: '%s' could not be used; a copy was kept at '%s'." % [path, backup])
	else:
		push_warning("SaveProgress: could not copy '%s' to '%s' (%s)." % [path, backup, error_string(err)])


## Format 2: builds the progression from parsed JSON [param data];
## [param source] names it in warnings. Version 1 is converted: the archer gets
## its unspent points plus the price of each old upgrade owned, as crystals
## available and earned; the old Maître du feu / de l'eau unlocks are kept in
## [member legacy_unlocked]; [member converted] is set. Version 2 is checked
## against [param web]: unknown heroes and unknown, start or repeated nodes are
## dropped with a warning (nothing is refunded); a hero entry with invalid
## values is dropped alone. Known nodes no longer reachable from the hero's
## start are then removed with their whole price given back, and
## [member converted] is set. Any other version or an invalid top-level
## value gives an empty progression and a warning, never an error.
static func from_data(data: Variant, source: String, web: SkillWeb) -> SaveProgress:
	if not data is Dictionary:
		push_warning("SaveProgress: '%s' is unreadable or not a JSON object; starting with an empty progression." % source)
		return SaveProgress.new()
	var dict: Dictionary = data
	var version: Variant = dict.get("version")
	if _is_count(version) and int(version) == LEGACY_VERSION:
		return _from_legacy(dict, source, web)
	if _is_count(version) and int(version) == WEB_VERSION:
		return _from_web(dict, source, web)
	push_warning("SaveProgress: '%s' has an unknown version (%s); starting with an empty progression." % [source, version])
	return SaveProgress.new()


## Format 2: writes [method to_data] to [param path]. Returns [code]false[/code]
## and prints a warning if the file cannot be written; the game goes on either way.
func save_web(path: String) -> bool:
	return _write(path, to_data())


# Writes [param content] as JSON to [param path]; false and a warning on failure.
func _write(path: String, content: Dictionary) -> bool:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("SaveProgress: cannot write '%s' (%s)." % [path, error_string(FileAccess.get_open_error())])
		return false
	var written: bool = file.store_string(JSON.stringify(content))
	# Closed explicitly rather than when the reference is dropped, so the data is flushed now.
	file.close()
	if not written:
		push_warning("SaveProgress: writing '%s' failed." % path)
	return written


# A JSON number that is a whole count: not negative, no fraction.
static func _is_count(value: Variant) -> bool:
	if not (value is int or value is float):
		return false
	var number: float = float(value)
	return number >= 0.0 and number == floorf(number)


# Format 1 -> format 2: points and old upgrade prices become archer crystals.
static func _from_legacy(dict: Dictionary, source: String, web: SkillWeb) -> SaveProgress:
	var progress := SaveProgress.new()
	var points: Variant = dict.get("total_points")
	var owned: Variant = dict.get("owned_ids")
	if not _is_count(points) or not owned is Array:
		push_warning("SaveProgress: '%s' (format 1) has invalid keys; starting with an empty progression." % source)
		return progress
	var crystals: int = int(points)
	var seen := PackedStringArray()
	for id: Variant in owned as Array:
		var price: int = web.legacy_price(str(id)) if id is String else -1
		if price < 0 or seen.has(str(id)):
			push_warning("SaveProgress: '%s' (format 1) lists an unknown or repeated upgrade (%s); it is ignored." % [source, id])
			continue
		seen.append(str(id))
		crystals += price
		var spec_id: String = web.legacy_spec_unlock(str(id))
		if not spec_id.is_empty() and not progress.legacy_unlocked.has(spec_id):
			progress.legacy_unlocked.append(spec_id)
	progress.add_crystals(LEGACY_HERO, crystals)
	progress.converted = true
	return progress


# Format 2, checked against [param web]. Invalid top-level keys give an empty
# progression; an invalid hero entry drops only that hero.
static func _from_web(dict: Dictionary, source: String, web: SkillWeb) -> SaveProgress:
	var raw_heroes: Variant = dict.get("heroes")
	var raw_unlocked: Variant = dict.get("legacy_unlocked", [])
	if not raw_heroes is Dictionary or not raw_unlocked is Array:
		push_warning("SaveProgress: '%s' has invalid 'heroes' or 'legacy_unlocked'; starting with an empty progression." % source)
		return SaveProgress.new()
	var progress := SaveProgress.new()
	var hero_dict: Dictionary = raw_heroes
	for spec_id: Variant in hero_dict:
		if not spec_id is String or web.start_of(str(spec_id)) == null:
			push_warning("SaveProgress: '%s' lists an unknown hero (%s); it is ignored." % [source, spec_id])
			continue
		var raw: Variant = hero_dict[spec_id]
		if not raw is Dictionary:
			push_warning("SaveProgress: '%s' key 'heroes.%s' is not an object; this hero is ignored." % [source, spec_id])
			continue
		var entry_dict: Dictionary = raw
		var crystals: Variant = entry_dict.get("crystals")
		var earned: Variant = entry_dict.get("earned")
		var raw_nodes: Variant = entry_dict.get("nodes")
		if not _is_count(crystals) or not _is_count(earned) or not raw_nodes is Array:
			push_warning("SaveProgress: '%s' key 'heroes.%s' has invalid crystals, earned or nodes; this hero is ignored." % [source, spec_id])
			continue
		var entry: HeroProgress = progress.hero(str(spec_id))
		entry.crystals = int(crystals)
		entry.earned = int(earned)
		for id: Variant in raw_nodes as Array:
			var web_node: SkillWeb.WebNode = web.node(str(id)) if id is String else null
			if web_node == null or web_node.size == SkillWeb.START_SIZE or entry.nodes.has(str(id)):
				push_warning("SaveProgress: '%s' hero '%s' lists an unknown, start or repeated node (%s); it is removed, nothing is refunded." % [source, spec_id, id])
				continue
			entry.nodes.append(str(id))
	for spec_id: Variant in raw_unlocked as Array:
		if not spec_id is String or web.start_of(str(spec_id)) == null or progress.legacy_unlocked.has(str(spec_id)):
			push_warning("SaveProgress: '%s' key 'legacy_unlocked' lists an unknown or repeated hero (%s); it is ignored." % [source, spec_id])
			continue
		progress.legacy_unlocked.append(str(spec_id))
	var given_back: int = web.prune_unreachable(progress)
	if given_back > 0:
		push_warning("SaveProgress: '%s' had placed nodes no longer linked to their start; they are removed and %d crystals given back." % [source, given_back])
		progress.converted = true
	return progress
