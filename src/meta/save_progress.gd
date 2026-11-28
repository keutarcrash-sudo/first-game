## Saved progression. Plain data; file access only happens in the load and
## save methods. Format 2 (arbre A, skill web) is one entry per hero:
## [code]{"version": 2, "heroes": {"archer": {"crystals": 5, "earned": 30, "nodes": ["ar_critique_1"]}}, "legacy_unlocked": ["maitre_feu"]}[/code],
## read with [method load_web] / [method from_data], written with [method save_web].
## A format-1 file ([code]{"version": 1, "total_points": 12, "owned_ids": [...]}[/code])
## is converted on reading (see [member converted]).
class_name SaveProgress
extends RefCounted

## Deprecated: removed in Task 3. Format-1 version written by [method save_to_file].
const SAVE_VERSION := 1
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

## Deprecated: removed in Task 3. Format-1 points not spent yet. Never negative.
var total_points := 0
## Deprecated: removed in Task 3. Format-1 ids of the owned upgrades, in purchase order.
var owned_ids := PackedStringArray()
## Format 2: progression of each hero, spec id -> [SaveProgress.HeroProgress].
## Use [method hero] to read or create an entry.
var heroes: Dictionary = {}
## Format 2: spec ids unlocked by the old tree, kept whatever the levels.
var legacy_unlocked := PackedStringArray()
## Format 2: [code]true[/code] when the data read was format 1 and has been
## converted; the caller should then write the file again with [method save_web].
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


## Format 2: reads the progression at [param path] (see [method from_data]).
## A missing file gives an empty progression silently; an unreadable file gives
## an empty progression and a warning, never an error.
static func load_web(path: String, web: SkillWeb) -> SaveProgress:
	if not FileAccess.file_exists(path):
		return SaveProgress.new()
	# A JSON instance rather than JSON.parse_string, which prints an engine error on a corrupt file.
	var json := JSON.new()
	var parsed: bool = json.parse(FileAccess.get_file_as_string(path)) == OK
	return from_data(json.data if parsed else null, path, web)


## Format 2: builds the progression from parsed JSON [param data];
## [param source] names it in warnings. Version 1 is converted: the archer gets
## its unspent points plus the price of each old upgrade owned, as crystals
## available and earned; the old Maître du feu / de l'eau unlocks are kept in
## [member legacy_unlocked]; [member converted] is set. Version 2 is checked
## against [param web]: unknown heroes and unknown, start or repeated nodes are
## dropped with a warning (nothing is refunded); a hero entry with invalid
## values is dropped alone. Any other version or an invalid top-level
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


## Deprecated: removed in Task 3. Reads the progression at [param path]. A missing file gives an empty
## progression silently; an unreadable or invalid file gives an empty
## progression and a warning, never an error. Owned ids that [param tree] does
## not know are dropped with a warning.
static func load_from_file(path: String, tree: SkillTree) -> SaveProgress:
	var progress := SaveProgress.new()
	if not FileAccess.file_exists(path):
		return progress
	# A JSON instance rather than JSON.parse_string, which prints an engine error on a corrupt file.
	var json := JSON.new()
	var parsed: bool = json.parse(FileAccess.get_file_as_string(path)) == OK
	var data: Variant = json.data if parsed else null
	if not data is Dictionary:
		push_warning("SaveProgress: '%s' is unreadable or not a JSON object; starting with an empty progression." % path)
		return progress
	var version: Variant = data.get("version")
	var points: Variant = data.get("total_points")
	var owned: Variant = data.get("owned_ids")
	if not (version is float or version is int) or version != SAVE_VERSION \
			or not (points is float or points is int) or points < 0 or not owned is Array:
		push_warning("SaveProgress: '%s' has an unknown version or invalid keys; starting with an empty progression." % path)
		return progress
	progress.total_points = floori(points)
	for id: Variant in owned:
		if id is String and tree.has_upgrade(id) and not progress.owned_ids.has(id):
			progress.owned_ids.append(id)
		else:
			push_warning("SaveProgress: '%s' lists an unknown or repeated upgrade (%s); it is ignored." % [path, id])
	return progress


## Format 2: writes [method to_data] to [param path]. Returns [code]false[/code]
## and prints a warning if the file cannot be written; the game goes on either way.
func save_web(path: String) -> bool:
	return _write(path, to_data())


## Deprecated: removed in Task 3. Writes the format-1 progression to [param path]. Returns [code]false[/code] and prints
## a warning if the file cannot be written; the game goes on either way.
func save_to_file(path: String) -> bool:
	return _write(path, {
		"version": SAVE_VERSION,
		"total_points": total_points,
		"owned_ids": Array(owned_ids),
	})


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
	return progress
