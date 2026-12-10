## Skill web (arbre A, docs/superpowers/specs/2026-11-29-arbre-a-toile-cristaux-design.md
## §3-§5), loaded from assets/data/skill_web.json. Pure logic: crystals per
## wave, hero levels and node ceiling, placing nodes, respec, hero unlocks and
## the effects of a hero's placed nodes. It never touches the scene tree or
## files: the caller passes the [SaveProgress] in.
## One web for every hero; each hero places its own nodes, starting from its
## start node (implicit, free, outside the ceiling, never listed in
## [member SaveProgress.HeroProgress.nodes]).
## Node effects are card effects (checked by [method CardCatalog.is_effect_valid])
## or the web's own effects of [constant OWN_EFFECT_NUMBER_KEYS].
class_name SkillWeb
extends RefCounted

## [member WebNode.size] of a start node: free, one per hero.
const START_SIZE := &"start"
## [member WebNode.size] of a keystone: at most one placed per hero, and it
## needs a [member WebNode.drawback].
const KEYSTONE_SIZE := &"keystone"
## [method refusal] message when the hero already has a keystone placed.
const KEYSTONE_REFUSAL := "Tu as déjà une case clé : refais l'arbre pour en changer."
## Node sizes with a price, read from the "sizes" object of the file.
const PRICED_SIZES: Array[String] = ["small", "notable", "keystone"]
## Effect types proper to the web (the old tree's), with the numeric keys each
## one needs (all above 0). [code]unlock_cards[/code] also needs a
## [code]card_ids[/code] list. They are read by the bonus functions below and
## never returned by [method effects_for].
const OWN_EFFECT_NUMBER_KEYS := {
	"crystal_max_hp_bonus": ["value"],
	"starting_gold_bonus": ["value"],
	"start_card_choice": [],
	"unlock_cards": [],
	"cards_offered_bonus": ["value"],
}

## One node of the web, as described in the JSON file. Named WebNode rather
## than Node so that it does not shadow Godot's Node class.
class WebNode extends RefCounted:
	## Unique id (also the id stored in the save).
	var id: String
	## Name shown on hover.
	var display_name: String
	## Readable effect shown on hover.
	var description: String
	## &"small", &"notable", &"keystone" or [constant SkillWeb.START_SIZE].
	var size: StringName
	## Spec id of the hero starting here, "" for any other node.
	var start_for: String
	## Position in the web's frame (about 2000 x 1400 px).
	var position: Vector2
	## Ids of the linked nodes (links are undirected: always both ways here).
	var links := PackedStringArray()
	## Effects: dictionaries with a "type" key and that type's values. Read only.
	var effects: Array[Dictionary] = []
	## Price in crystals (0 for a start node).
	var cost: int
	## Price to pay shown in red on hover, "" if none. Never empty on a keystone.
	var drawback: String = ""

## Crystals per successful wave before the wave and life bonuses.
var crystals_base: int
## One extra crystal every this many (global) waves.
var crystals_waves_per_extra: int
## Crystals added for a crystal at full life (scaled down by the life left).
var crystals_intact_bonus: int
## Earned crystals needed to go from level 1 to level 2.
var level_first_step: int
## Extra earned crystals needed for each further level.
var level_step_growth: int
## Node ceiling before adding the level.
var base_slots: int
## Share of the spent crystals given back by a respec (rounded down).
var respec_refund: float

var _size_costs: Dictionary = {}  # StringName size -> int price
var _unlock_levels: Dictionary = {}  # spec id -> level any hero must reach
var _legacy_prices: Dictionary = {}  # old tree id -> int price
var _legacy_spec_unlocks: Dictionary = {}  # old tree id -> spec id
var _nodes: Array[WebNode] = []
var _by_id: Dictionary = {}  # id -> WebNode
var _starts: Dictionary = {}  # spec id -> WebNode


## Reads and validates the JSON file at [param path] (see [method from_data]).
## Returns [code]null[/code] and prints an error naming the file and the faulty
## key if anything is wrong.
static func load_from_file(path: String, catalog: CardCatalog, specs: SpecializationCatalog, rules: ProcRules, abilities: AbilityCatalog) -> SkillWeb:
	var text: String = FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("SkillWeb: cannot read '%s' (%s)." % [path, error_string(FileAccess.get_open_error())])
		return null
	return from_data(JSON.parse_string(text), path, catalog, specs, rules, abilities)


## Validates [param data] (the parsed JSON; [param source] names it in errors).
## Card ids of [code]unlock_cards[/code] must exist in [param catalog], spec ids
## in [param specs]; card effects are checked against [param rules] and
## [param abilities]. Every spec of [param specs] needs exactly one start node,
## every link an existing node, and every node must be reachable from a start
## (without crossing another hero's start). A node's optional
## [code]drawback[/code] must be a non-empty string, and a keystone needs one.
## Returns [code]null[/code] and prints an error otherwise.
static func from_data(data: Variant, source: String, catalog: CardCatalog, specs: SpecializationCatalog, rules: ProcRules, abilities: AbilityCatalog) -> SkillWeb:
	if not data is Dictionary or not data.get("nodes") is Array:
		push_error("SkillWeb: '%s' must be a JSON object with a 'nodes' list." % source)
		return null
	var web := SkillWeb.new()
	var crystals: Variant = data.get("crystals")
	web.crystals_base = _read_int(crystals, "base", "crystals", source, 1)
	web.crystals_waves_per_extra = _read_int(crystals, "waves_per_extra", "crystals", source, 1)
	web.crystals_intact_bonus = _read_int(crystals, "intact_bonus", "crystals", source, 0)
	var levels: Variant = data.get("levels")
	web.level_first_step = _read_int(levels, "first_step", "levels", source, 1)
	web.level_step_growth = _read_int(levels, "step_growth", "levels", source, 0)
	web.base_slots = _read_int(levels, "base_slots", "levels", source, 0)
	if web.crystals_base < 0 or web.crystals_waves_per_extra < 0 or web.crystals_intact_bonus < 0 \
			or web.level_first_step < 0 or web.level_step_growth < 0 or web.base_slots < 0:
		return null
	var refund: Variant = data.get("respec_refund")
	if not (refund is float or refund is int) or refund < 0 or refund > 1:
		push_error("SkillWeb: key 'respec_refund' in '%s' must be a number from 0 to 1 (got %s)." % [source, refund])
		return null
	web.respec_refund = float(refund)
	for size: String in PRICED_SIZES:
		var price: int = _read_int(data.get("sizes"), size, "sizes", source, 1)
		if price < 0:
			return null
		web._size_costs[StringName(size)] = price
	if not _parse_hero_unlocks(data.get("hero_unlocks"), source, web, specs) \
			or not _parse_legacy(data.get("legacy"), source, web, specs):
		return null
	var raw_nodes: Array = data["nodes"]
	for i: int in raw_nodes.size():
		var parsed: WebNode = _parse_node(raw_nodes[i], i, source, web, catalog, specs, rules, abilities)
		if parsed == null:
			return null
		web._nodes.append(parsed)
		web._by_id[parsed.id] = parsed
	if not _link_both_ways(web, source):
		return null
	for spec: SpecializationDef in specs.specs:
		if not web._starts.has(spec.id):
			push_error("SkillWeb: key 'nodes' in '%s' needs a start node (size 'start') with start_for '%s'." % [source, spec.id])
			return null
	var reached: Dictionary = {}
	for start: WebNode in web._starts.values():
		for id: String in web._reachable_from(start):
			reached[id] = true
	for i: int in web._nodes.size():
		if not reached.has(web._nodes[i].id):
			push_error("SkillWeb: key 'nodes[%d]' in '%s' ('%s') cannot be reached from any start node." % [i, source, web._nodes[i].id])
			return null
	return web


## Every node, in file order.
func nodes() -> Array[SkillWeb.WebNode]:
	var copy: Array[WebNode] = []
	copy.assign(_nodes)
	return copy


## The node [param id], or [code]null[/code] if the web has none.
func node(id: String) -> SkillWeb.WebNode:
	return _by_id.get(id) as WebNode


## The start node of the hero [param spec_id], or [code]null[/code].
func start_of(spec_id: String) -> SkillWeb.WebNode:
	return _starts.get(spec_id) as WebNode


## Crystals earned by a successful wave: base + floor(wave / waves_per_extra)
## + floor(intact_bonus x [param hp_fraction]) ([param wave_number] is the
## global wave number, [param hp_fraction] the crystal's life left / max, clamped to 0..1).
func crystals_for_wave(wave_number: int, hp_fraction: float) -> int:
	var fraction: float = clampf(hp_fraction, 0.0, 1.0)
	return crystals_base + floori(float(maxi(wave_number, 0)) / float(crystals_waves_per_extra)) \
			+ floori(float(crystals_intact_bonus) * fraction)


## Total earned crystals needed to reach [param level] (0 for level 1 and below).
## Going from L to L+1 takes first_step + step_growth x (L - 1).
func earned_for_level(level: int) -> int:
	var total := 0
	for from_level: int in range(1, level):
		total += level_first_step + level_step_growth * (from_level - 1)
	return total


## Level of a hero who earned [param earned] crystals in total (1 at start).
func level_for(earned: int) -> int:
	var level := 1
	while earned >= earned_for_level(level + 1):
		level += 1
	return level


## Earned crystals still missing to reach the next level.
func crystals_to_next_level(earned: int) -> int:
	return earned_for_level(level_for(earned) + 1) - earned


## Progress of a hero who earned [param earned] crystals in total, for a level
## bar: [code]{"level": int, "current": int, "needed": int}[/code] where
## [code]current[/code] is the crystals earned since the start of the level and
## [code]needed[/code] the crystals that level asks to reach the next one.
func level_progress(earned: int) -> Dictionary:
	var level: int = level_for(earned)
	var start: int = earned_for_level(level)
	return {"level": level, "current": earned - start, "needed": earned_for_level(level + 1) - start}


## Node ceiling of a hero who earned [param earned] crystals: base_slots + level.
## The start node does not count.
func slots_for(earned: int) -> int:
	return base_slots + level_for(earned)


## Level any hero must reach to unlock [param spec_id], 0 if no level does.
func hero_unlock_level(spec_id: String) -> int:
	return int(_unlock_levels.get(spec_id, 0))


## Ids placed by the hero [param spec_id]: its start first, then its placed
## nodes that this web knows, in placing order.
func placed_ids(spec_id: String, progress: SaveProgress) -> PackedStringArray:
	var ids := PackedStringArray()
	var start: WebNode = start_of(spec_id)
	if start != null:
		ids.append(start.id)
	for id: String in _hero_or_empty(progress, spec_id).nodes:
		if _by_id.has(id) and not ids.has(id):
			ids.append(id)
	return ids


## Why the hero [param spec_id] cannot place [param node_id] now, as a short
## French message; "" when the node can be placed. Never changes [param progress].
func refusal(spec_id: String, node_id: String, progress: SaveProgress) -> String:
	var target: WebNode = node(node_id)
	if target == null:
		return "Case inconnue."
	if start_of(spec_id) == null:
		return "Ce héros n'a pas de départ sur la toile."
	if target.size == START_SIZE:
		return "Départ déjà posé." if target.start_for == spec_id else "Départ d'un autre héros."
	var hero: SaveProgress.HeroProgress = _hero_or_empty(progress, spec_id)
	if hero.nodes.has(node_id):
		return "Case déjà posée."
	var placed: PackedStringArray = placed_ids(spec_id, progress)
	var linked := false
	for link: String in target.links:
		if placed.has(link):
			linked = true
			break
	if not linked:
		return "Cette case n'est pas reliée à vos cases posées."
	# Checked after "already placed" and "not linked" (those say more about the
	# node itself) and before the ceiling and the price (a respec is needed anyway).
	if target.size == KEYSTONE_SIZE and not keystone_of(spec_id, progress).is_empty():
		return KEYSTONE_REFUSAL
	# The start is in placed but outside the ceiling.
	var slots: int = slots_for(hero.earned)
	if placed.size() - 1 >= slots:
		return "Plafond atteint : %d cases au niveau %d." % [slots, level_for(hero.earned)]
	if hero.crystals < target.cost:
		return "Pas assez de cristaux (%d / %d)." % [hero.crystals, target.cost]
	return ""


## Places [param node_id] for the hero [param spec_id]: takes its price from the
## hero's crystals and adds it to the hero's nodes. Returns "" on success,
## otherwise the [method refusal] message, and then [param progress] is unchanged.
func allocate(spec_id: String, node_id: String, progress: SaveProgress) -> String:
	var refused: String = refusal(spec_id, node_id, progress)
	if not refused.is_empty():
		return refused
	var hero: SaveProgress.HeroProgress = progress.hero(spec_id)
	hero.crystals -= node(node_id).cost
	hero.nodes.append(node_id)
	return ""


## Removes every placed node of the hero [param spec_id] (the start stays) and
## gives back floor(respec_refund x crystals spent on known nodes). The earned
## total, hence the level, does not change. Returns the crystals given back.
func respec(spec_id: String, progress: SaveProgress) -> int:
	if not progress.heroes.has(spec_id):
		return 0
	var hero: SaveProgress.HeroProgress = progress.hero(spec_id)
	var spent := 0
	for id: String in hero.nodes:
		if _by_id.has(id):
			spent += node(id).cost
	var given_back: int = floori(float(spent) * respec_refund)
	hero.crystals += given_back
	hero.nodes.clear()
	return given_back


## Id of the keystone placed by the hero [param spec_id], "" if none. Never
## changes [param progress].
func keystone_of(spec_id: String, progress: SaveProgress) -> String:
	for id: String in placed_ids(spec_id, progress):
		if node(id).size == KEYSTONE_SIZE:
			return id
	return ""


## For every hero of [param progress], removes the placed nodes that can no
## longer be reached from his start through his own placed nodes (after the
## web changed) and gives back their whole price as available crystals (the
## earned total does not change). Ids unknown to this web are left alone
## ([SaveProgress] drops them). Kept nodes stay in placing order. Returns the
## crystals given back in total (0 when nothing was removed).
func prune_unreachable(progress: SaveProgress) -> int:
	var total := 0
	for spec_id: String in progress.heroes:
		var start: WebNode = start_of(spec_id)
		if start == null:
			continue
		var hero: SaveProgress.HeroProgress = progress.heroes[spec_id] as SaveProgress.HeroProgress
		var reached := PackedStringArray([start.id])
		var queue: Array[WebNode] = [start]
		while not queue.is_empty():
			var current: WebNode = queue.pop_back()
			for link: String in current.links:
				var next: WebNode = node(link)
				# Only the hero's own placed nodes, never another hero's start.
				if reached.has(link) or not hero.nodes.has(link) or next == null or next.size == START_SIZE:
					continue
				reached.append(link)
				queue.append(next)
		var kept := PackedStringArray()
		var removed := PackedStringArray()
		for id: String in hero.nodes:
			var placed: WebNode = node(id)
			if placed == null or reached.has(id):
				kept.append(id)
			elif not removed.has(id):
				removed.append(id)
				hero.crystals += placed.cost
				total += placed.cost
		hero.nodes = kept
	return total


## Spec ids the player may choose, in [param specs] file order: those available
## at start, those in [member SaveProgress.legacy_unlocked], and those whose
## unlock level any hero of [param progress] has reached.
func unlocked_spec_ids(progress: SaveProgress, specs: SpecializationCatalog) -> PackedStringArray:
	var best_level := 1
	for spec_id: String in progress.heroes:
		best_level = maxi(best_level, level_for((progress.heroes[spec_id] as SaveProgress.HeroProgress).earned))
	var ids := PackedStringArray()
	for spec: SpecializationDef in specs.specs:
		var level: int = hero_unlock_level(spec.id)
		if spec.available_at_start or progress.legacy_unlocked.has(spec.id) or (level > 0 and best_level >= level):
			ids.append(spec.id)
	return ids


## Card effects of the nodes placed by the hero [param spec_id] (the web's own
## effects excluded), to hand to [PlayerModifiers]. The dictionaries are the
## web's own: read them, do not change them.
func effects_for(spec_id: String, progress: SaveProgress) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for id: String in placed_ids(spec_id, progress):
		for effect: Dictionary in node(id).effects:
			if not OWN_EFFECT_NUMBER_KEYS.has(effect["type"]):
				found.append(effect)
	return found


## Extra crystal max hit points from the nodes placed by [param spec_id].
func crystal_max_hp_bonus(spec_id: String, progress: SaveProgress) -> float:
	var total := 0.0
	for effect: Dictionary in _own_effects(spec_id, progress, "crystal_max_hp_bonus"):
		total += float(effect["value"])
	return total


## Extra starting gold from the nodes placed by [param spec_id].
func starting_gold_bonus(spec_id: String, progress: SaveProgress) -> int:
	var total := 0
	for effect: Dictionary in _own_effects(spec_id, progress, "starting_gold_bonus"):
		total += roundi(effect["value"])
	return total


## True when a node placed by [param spec_id] offers a card choice before wave 1.
func has_start_card_choice(spec_id: String, progress: SaveProgress) -> bool:
	return not _own_effects(spec_id, progress, "start_card_choice").is_empty()


## Ids of the locked-by-default cards that the nodes placed by [param spec_id] add to the draws.
func unlocked_card_ids(spec_id: String, progress: SaveProgress) -> PackedStringArray:
	var ids := PackedStringArray()
	for effect: Dictionary in _own_effects(spec_id, progress, "unlock_cards"):
		for card_id: String in effect["card_ids"]:
			if not ids.has(card_id):
				ids.append(card_id)
	return ids


## Extra cards offered at each card choice by the nodes placed by [param spec_id].
func cards_offered_bonus(spec_id: String, progress: SaveProgress) -> int:
	var total := 0
	for effect: Dictionary in _own_effects(spec_id, progress, "cards_offered_bonus"):
		total += roundi(effect["value"])
	return total


## Price of the old tree node [param old_id] (for the save migration), -1 if unknown.
func legacy_price(old_id: String) -> int:
	return int(_legacy_prices.get(old_id, -1))


## Spec id that the old tree node [param old_id] unlocked, "" if none.
func legacy_spec_unlock(old_id: String) -> String:
	return str(_legacy_spec_unlocks.get(old_id, ""))


# The hero's progression without creating it, so read-only queries never change the save.
func _hero_or_empty(progress: SaveProgress, spec_id: String) -> SaveProgress.HeroProgress:
	if progress.heroes.has(spec_id):
		return progress.heroes[spec_id] as SaveProgress.HeroProgress
	return SaveProgress.HeroProgress.new()


func _own_effects(spec_id: String, progress: SaveProgress, type: String) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for id: String in placed_ids(spec_id, progress):
		for effect: Dictionary in node(id).effects:
			if effect["type"] == type:
				found.append(effect)
	return found


# Ids reachable from [param start], never entering another hero's start node.
func _reachable_from(start: WebNode) -> PackedStringArray:
	var seen := PackedStringArray([start.id])
	var queue: Array[WebNode] = [start]
	while not queue.is_empty():
		var current: WebNode = queue.pop_back()
		for link: String in current.links:
			var next: WebNode = node(link)
			if seen.has(link) or next.size == START_SIZE:
				continue
			seen.append(link)
			queue.append(next)
	return seen


# A whole number of at least [param minimum] at [param section].[param key], or -1 (error printed).
static func _read_int(section: Variant, key: String, where: String, source: String, minimum: int) -> int:
	var value: Variant = section.get(key) if section is Dictionary else null
	if not (value is float or value is int) or value < minimum or float(value) != floorf(float(value)):
		push_error("SkillWeb: key '%s.%s' in '%s' must be a whole number of at least %d (got %s)." % [where, key, source, minimum, value])
		return -1
	return int(value)


static func _parse_hero_unlocks(raw: Variant, source: String, web: SkillWeb, specs: SpecializationCatalog) -> bool:
	if not raw is Array:
		push_error("SkillWeb: key 'hero_unlocks' in '%s' must be a list." % source)
		return false
	var unlocks: Array = raw
	for i: int in unlocks.size():
		var where: String = "hero_unlocks[%d]" % i
		var entry: Variant = unlocks[i]
		if not entry is Dictionary or not entry.get("spec_id") is String or not specs.has_spec(entry["spec_id"]):
			push_error("SkillWeb: key '%s.spec_id' in '%s' must be the id of a specialization in specializations.json." % [where, source])
			return false
		var level: int = _read_int(entry, "level", where, source, 2)
		if level < 0:
			return false
		web._unlock_levels[String(entry["spec_id"])] = level
	return true


static func _parse_legacy(raw: Variant, source: String, web: SkillWeb, specs: SpecializationCatalog) -> bool:
	if not raw is Dictionary or not raw.get("prices") is Dictionary or not raw.get("spec_unlocks") is Dictionary:
		push_error("SkillWeb: key 'legacy' in '%s' must be an object with 'prices' and 'spec_unlocks' objects." % source)
		return false
	var prices: Dictionary = raw["prices"]
	for old_id: Variant in prices:
		var price: int = _read_int(prices, str(old_id), "legacy.prices", source, 1)
		if price < 0:
			return false
		web._legacy_prices[str(old_id)] = price
	var spec_unlocks: Dictionary = raw["spec_unlocks"]
	for old_id: Variant in spec_unlocks:
		var spec_id: Variant = spec_unlocks[old_id]
		if not spec_id is String or not specs.has_spec(spec_id):
			push_error("SkillWeb: key 'legacy.spec_unlocks.%s' in '%s' must be the id of a specialization in specializations.json (got %s)." % [old_id, source, spec_id])
			return false
		web._legacy_spec_unlocks[str(old_id)] = spec_id
	return true


static func _parse_node(raw: Variant, index: int, source: String, web: SkillWeb, catalog: CardCatalog, specs: SpecializationCatalog, rules: ProcRules, abilities: AbilityCatalog) -> WebNode:
	var where: String = "nodes[%d]" % index
	if not raw is Dictionary:
		push_error("SkillWeb: '%s' in '%s' must be an object." % [where, source])
		return null
	for key: String in ["id", "display_name", "description"]:
		if not raw.get(key) is String or (raw[key] as String).strip_edges().is_empty():
			push_error("SkillWeb: key '%s.%s' in '%s' must be a non-empty string." % [where, key, source])
			return null
	var result := WebNode.new()
	result.id = raw["id"]
	result.display_name = raw["display_name"]
	result.description = raw["description"]
	if web._by_id.has(result.id):
		push_error("SkillWeb: key '%s.id' in '%s' is a duplicate ('%s')." % [where, source, result.id])
		return null
	var size: Variant = raw.get("size")
	if not size is String or (size != String(START_SIZE) and not web._size_costs.has(StringName(size))):
		push_error("SkillWeb: key '%s.size' in '%s' must be 'start', 'small', 'notable' or 'keystone' (got %s)." % [where, source, size])
		return null
	result.size = StringName(size)
	result.cost = 0 if result.size == START_SIZE else int(web._size_costs[result.size])
	var start_for: Variant = raw.get("start_for", "")
	if not start_for is String:
		push_error("SkillWeb: key '%s.start_for' in '%s' must be a string." % [where, source])
		return null
	result.start_for = start_for
	if result.size == START_SIZE:
		if not specs.has_spec(result.start_for) or web._starts.has(result.start_for):
			push_error("SkillWeb: key '%s.start_for' in '%s' must be the id of a specialization without another start (got '%s')." % [where, source, result.start_for])
			return null
		web._starts[result.start_for] = result
	elif not result.start_for.is_empty():
		push_error("SkillWeb: key '%s.start_for' in '%s' must be '' for a node that is not a start." % [where, source])
		return null
	var position: Variant = raw.get("position")
	if not position is Array or (position as Array).size() != 2 \
			or not (position[0] is float or position[0] is int) or not (position[1] is float or position[1] is int):
		push_error("SkillWeb: key '%s.position' in '%s' must be a list of two numbers [x, y]." % [where, source])
		return null
	result.position = Vector2(float(position[0]), float(position[1]))
	if not raw.get("links") is Array:
		push_error("SkillWeb: key '%s.links' in '%s' must be a list of node ids." % [where, source])
		return null
	for link: Variant in raw["links"]:
		if not link is String or link == result.id:
			push_error("SkillWeb: key '%s.links' in '%s' must list ids of other nodes (got %s)." % [where, source, link])
			return null
		if not result.links.has(link):
			result.links.append(link)
	var has_drawback: bool = (raw as Dictionary).has("drawback")
	if not has_drawback and result.size == KEYSTONE_SIZE:
		push_error("SkillWeb: key '%s.drawback' in '%s' is required on a keystone (a non-empty string)." % [where, source])
		return null
	if has_drawback:
		var drawback: Variant = raw["drawback"]
		if not drawback is String or (drawback as String).strip_edges().is_empty():
			push_error("SkillWeb: key '%s.drawback' in '%s' must be a non-empty string (got %s)." % [where, source, drawback])
			return null
		result.drawback = drawback
	var effects: Variant = raw.get("effects")
	if not effects is Array or ((effects as Array).is_empty() and result.size != START_SIZE):
		push_error("SkillWeb: key '%s.effects' in '%s' must be a list, not empty except on a start node." % [where, source])
		return null
	for j: int in (effects as Array).size():
		var effect: Variant = effects[j]
		if not _is_node_effect_valid(effect, "%s.effects[%d]" % [where, j], source, catalog, rules, abilities):
			return null
		result.effects.append(effect)
	return result


static func _is_node_effect_valid(effect: Variant, where: String, source: String, catalog: CardCatalog, rules: ProcRules, abilities: AbilityCatalog) -> bool:
	if not effect is Dictionary or not effect.get("type") is String:
		push_error("SkillWeb: key '%s.type' in '%s' must be a string." % [where, source])
		return false
	var type: String = effect["type"]
	if not OWN_EFFECT_NUMBER_KEYS.has(type):
		if type == "unlock_tower":
			# Tower ids are only checked by CardCatalog against towers.json, which the web does not load.
			push_error("SkillWeb: key '%s.type' in '%s' cannot be 'unlock_tower' on a web node." % [where, source])
			return false
		return CardCatalog.is_effect_valid(effect, where, source, rules, abilities)
	for key: String in OWN_EFFECT_NUMBER_KEYS[type]:
		var value: Variant = effect.get(key)
		if not (value is float or value is int) or value <= 0:
			push_error("SkillWeb: key '%s.%s' in '%s' must be a number above 0 (got %s)." % [where, key, source, value])
			return false
	if type == "unlock_cards":
		var ids: Variant = effect.get("card_ids")
		if not ids is Array or (ids as Array).is_empty():
			push_error("SkillWeb: key '%s.card_ids' in '%s' must be a non-empty list of card ids." % [where, source])
			return false
		for card_id: Variant in ids:
			if not card_id is String or not catalog.has_card(card_id):
				push_error("SkillWeb: key '%s.card_ids' in '%s' must list ids of cards in cards.json (got %s)." % [where, source, card_id])
				return false
	return true


# Checks every link and adds the reverse one, so links work both ways.
static func _link_both_ways(web: SkillWeb, source: String) -> bool:
	for i: int in web._nodes.size():
		var current: WebNode = web._nodes[i]
		for link: String in current.links:
			if not web._by_id.has(link):
				push_error("SkillWeb: key 'nodes[%d].links' in '%s' names an unknown node ('%s')." % [i, source, link])
				return false
			var other: WebNode = web._by_id[link]
			if not other.links.has(current.id):
				other.links.append(current.id)
	return true
