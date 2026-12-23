## Logic check for SkillWeb and the real assets/data/skill_web.json (arbre A, B1, B2). Run with:
## godot --headless -s res://tests/unit/meta/skill_web_check.gd
## Prints "SKILL WEB OK" or "SKILL WEB FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const WEB_PATH := "res://assets/data/skill_web.json"
const CARDS_PATH := "res://assets/data/cards.json"
const RARITIES_PATH := "res://assets/data/card_rarities.json"
const PROCS_PATH := "res://assets/data/procs.json"
const SPECS_PATH := "res://assets/data/specializations.json"
const ABILITIES_PATH := "res://assets/data/abilities.json"
const TOWERS_PATH := "res://assets/data/towers.json"
## The 45 node ids of arbre A: saves refer to them, so they must all still exist.
const ARBRE_A_IDS: Array[String] = [
	"ar_depart", "ar_critique_1", "ar_critique_2", "ar_degats_crit", "ar_oeil", "ar_marque_1", "ar_marque_2",
	"ar_traverse", "ar_cadence_1", "ar_cadence_2", "fe_depart", "fe_braise_1", "fe_braise_2", "fe_puissance_1",
	"fe_combustion", "fe_duree_1", "fe_duree_2", "fe_propagation", "fe_cadence", "fe_puissance_2", "ea_depart",
	"ea_trempe_1", "ea_trempe_2", "ea_glace", "ea_grand_froid", "ea_gel_1", "ea_gel_2", "ea_gel_mordant",
	"ea_froid", "ea_cadence", "ce_cristal_1", "ce_peau_dure", "ce_pas_leger", "ce_pillage", "ce_aimant",
	"ce_portee", "ce_ameliorations", "ce_prix_tours", "ce_bourse_1", "ce_bourse_2", "ce_depart_en_trombe",
	"ce_cristal_2", "ce_cristal_blinde", "ce_plus_de_choix", "ce_arsenal",
]
## The 36 node ids added by arbre B1 (common paths): kept for the same reason.
const ARBRE_B1_IDS: Array[String] = [
	"in_cadence_1", "in_portee_1", "in_prix_1", "in_cadence_2", "in_portee_2", "in_architecte", "in_prix_2",
	"in_tour_bonus", "in_cadence_3", "in_surchauffe", "in_portee_3", "in_atelier", "ga_cristal_1", "ga_tours_1",
	"ga_cristal_2", "ga_tours_2", "ga_cristal_3", "ga_bastion", "ga_tours_3", "ga_releve", "ga_cristal_4",
	"ga_rempart", "ga_tours_4", "ga_reparation", "ma_or_1", "ma_depart_1", "ma_ramassage_1", "ma_or_2",
	"ma_depart_2", "ma_avarice", "ma_or_3", "ma_interets", "ma_ramassage_2", "ma_bon_client", "ma_depart_3",
	"ma_fouineur",
]
## The 6 keystones after arbre B2: 3 common paths (B1) and the 3 archer paths.
const KEYSTONE_IDS: Array[String] = ["in_architecte", "ga_bastion", "ma_avarice", "ti_un_seul_tir", "mi_tempete", "ch_traqueur"]
## Arbre B2: each archer path is 12 nodes (8 small, 3 notable, 1 keystone) and the eau-archer zone 5 (1 notable).
const ARBRE_B2_PATHS: Dictionary = {"ti_": [8, 3, 1], "mi_": [8, 3, 1], "ch_": [8, 3, 1], "ea_ar_": [4, 1, 0]}

var _catalog: CardCatalog
var _specs: SpecializationCatalog
var _rules: ProcRules
var _abilities: AbilityCatalog


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("SKILL WEB OK")
	else:
		print("SKILL WEB FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


## Returns the name of the first failing case, or "" if all pass.
func _run() -> String:
	_rules = ProcRules.load_from_file(PROCS_PATH)
	var rarities: CardRarities = CardRarities.load_from_file(RARITIES_PATH)
	var towers: TowerStats = TowerStats.load_from_file(TOWERS_PATH)
	if _rules == null or rarities == null or towers == null:
		return "load_dependencies"
	_specs = SpecializationCatalog.load_from_file(SPECS_PATH, _rules)
	_abilities = null if _specs == null else AbilityCatalog.load_from_file(ABILITIES_PATH, _specs)
	_catalog = null if _abilities == null else CardCatalog.load_from_file(CARDS_PATH, _rules, _specs, rarities, _abilities, towers)
	if _catalog == null:
		return "load_catalogs"
	var web: SkillWeb = SkillWeb.load_from_file(WEB_PATH, _catalog, _specs, _rules, _abilities)
	if web == null:
		return "loads"
	for check: Callable in [_check_shape, _check_formulas, _check_refusals, _check_allocate_and_respec,
			_check_unlocks, _check_effects, _check_legacy]:
		var failed: String = check.call(web)
		if not failed.is_empty():
			return failed
	for check: Callable in [_check_invalid_data, _check_keystones, _check_prune]:
		var failed: String = check.call()
		if not failed.is_empty():
			return failed
	return ""


func _check_shape(web: SkillWeb) -> String:
	var count: int = web.nodes().size()
	if count < 110 or count > 130:
		return "between_110_and_130_nodes (%d)" % count
	var starts := 0
	var keystones := 0
	var names: Dictionary = {}
	for web_node: SkillWeb.WebNode in web.nodes():
		if web_node.size == SkillWeb.START_SIZE:
			starts += 1
		if web_node.size == SkillWeb.KEYSTONE_SIZE:
			keystones += 1
			if web_node.drawback.strip_edges().is_empty():
				return "keystone_has_drawback_%s" % web_node.id
		if names.has(web_node.display_name):
			return "unique_display_names (%s)" % web_node.display_name
		names[web_node.display_name] = true
	if starts != 3:
		return "three_starts"
	if keystones != 6:
		return "six_keystones (%d)" % keystones
	for id: String in KEYSTONE_IDS:
		if web.node(id) == null or web.node(id).size != SkillWeb.KEYSTONE_SIZE or web.node(id).drawback.strip_edges().is_empty():
			return "keystone_%s" % id
	for id: String in ARBRE_A_IDS + ARBRE_B1_IDS:
		if web.node(id) == null:
			return "existing_id_kept_%s" % id
	var failed_paths: String = _check_b2_paths(web)
	if not failed_paths.is_empty():
		return failed_paths
	for spec_id: String in ["archer", "maitre_feu", "maitre_eau"]:
		var start: SkillWeb.WebNode = web.start_of(spec_id)
		if start == null or start.start_for != spec_id or start.cost != 0:
			return "start_of_%s" % spec_id
	# Every node reachable from some start through the (both-ways) links.
	var seen: Dictionary = {}
	var queue: Array[SkillWeb.WebNode] = [web.start_of("archer"), web.start_of("maitre_feu"), web.start_of("maitre_eau")]
	while not queue.is_empty():
		var current: SkillWeb.WebNode = queue.pop_back()
		if seen.has(current.id):
			continue
		seen[current.id] = true
		for link: String in current.links:
			var next: SkillWeb.WebNode = web.node(link)
			if next == null or not next.links.has(current.id):
				return "links_both_ways_%s_%s" % [current.id, link]
			queue.append(next)
	if seen.size() != count:
		return "all_reachable"
	var small: SkillWeb.WebNode = web.node("ar_critique_1")
	var notable: SkillWeb.WebNode = web.node("ar_oeil")
	if small == null or small.cost != 5 or notable == null or notable.cost != 15:
		return "costs_by_size"
	if web.node("inconnue") != null or web.start_of("inconnu") != null:
		return "unknown_lookups_null"
	return ""


# Arbre B2: the size counts of each archer path and of the eau-archer zone, found by id prefix
# (no prefix of ARBRE_B2_PATHS is the start of another, so no node is counted twice).
func _check_b2_paths(web: SkillWeb) -> String:
	for prefix: String in ARBRE_B2_PATHS:
		var counts: Array[int] = [0, 0, 0]
		for web_node: SkillWeb.WebNode in web.nodes():
			if not web_node.id.begins_with(prefix):
				continue
			if web_node.size == &"small":
				counts[0] += 1
			elif web_node.size == &"notable":
				counts[1] += 1
			elif web_node.size == SkillWeb.KEYSTONE_SIZE:
				counts[2] += 1
		var wanted: Array = ARBRE_B2_PATHS[prefix]
		if counts[0] != int(wanted[0]) or counts[1] != int(wanted[1]) or counts[2] != int(wanted[2]):
			return "b2_path_%s (%s)" % [prefix, counts]
	return ""


func _check_formulas(web: SkillWeb) -> String:
	# 5 + floor(n / 2) + floor(5 x life fraction).
	var waves: Array[Array] = [[1, 1.0, 10], [1, 0.0, 5], [8, 0.5, 11], [9, 0.99, 13]]
	for row: Array in waves:
		if web.crystals_for_wave(row[0], row[1]) != row[2]:
			return "crystals_for_wave_%d_%s" % [row[0], row[1]]
	var levels: Array[Array] = [[0, 1], [19, 1], [20, 2], [44, 2], [45, 3], [75, 4]]
	for row: Array in levels:
		if web.level_for(row[0]) != row[1]:
			return "level_for_%d" % row[0]
	if web.slots_for(0) != 5:
		return "slots_for_0"
	if web.crystals_to_next_level(0) != 20 or web.crystals_to_next_level(30) != 15:
		return "crystals_to_next_level"
	if web.earned_for_level(6) != 150:
		return "earned_for_level_6"
	# level_progress: [earned, level, current, needed].
	var progresses: Array[Array] = [[0, 1, 0, 20], [19, 1, 19, 20], [20, 2, 0, 25], [50, 3, 5, 30]]
	for row: Array in progresses:
		var progress: Dictionary = web.level_progress(row[0])
		if progress.get("level") != row[1] or progress.get("current") != row[2] or progress.get("needed") != row[3]:
			return "level_progress_%d" % row[0]
	return ""


func _check_refusals(web: SkillWeb) -> String:
	var progress := SaveProgress.new()
	progress.hero("archer").crystals = 100
	if web.allocate("archer", "ce_cristal_1", progress).is_empty() or progress.hero("archer").crystals != 100 \
			or not progress.hero("archer").nodes.is_empty():
		return "refuses_unlinked"
	if web.refusal("archer", "fe_depart", progress).is_empty() or web.refusal("archer", "inconnue", progress).is_empty():
		return "refuses_other_start_and_unknown"
	# No crystals yet, so a refusal; asking must not create the hero entry.
	if web.refusal("maitre_feu", "fe_braise_1", progress).is_empty() or progress.heroes.has("maitre_feu"):
		return "refusal_is_read_only"
	var poor := SaveProgress.new()
	poor.hero("archer").crystals = 3
	if web.allocate("archer", "ar_critique_1", poor).is_empty() or poor.hero("archer").crystals != 3 \
			or not poor.hero("archer").nodes.is_empty():
		return "refuses_too_expensive"
	var full := SaveProgress.new()
	full.hero("archer").crystals = 100
	for id: String in ["ar_critique_1", "ar_critique_2", "ar_marque_1", "ar_cadence_1", "ar_degats_crit"]:
		if not web.allocate("archer", id, full).is_empty():
			return "ceiling_setup_%s" % id
	if web.allocate("archer", "ar_marque_2", full).is_empty() or full.hero("archer").nodes.size() != 5 \
			or full.hero("archer").crystals != 75:
		return "refuses_at_ceiling"
	if web.allocate("archer", "ar_critique_1", full).is_empty():
		return "refuses_already_placed"
	return ""


func _check_allocate_and_respec(web: SkillWeb) -> String:
	var progress := SaveProgress.new()
	var hero: SaveProgress.HeroProgress = progress.hero("archer")
	hero.crystals = 10
	hero.earned = 30
	if not web.allocate("archer", "ar_critique_1", progress).is_empty() or hero.crystals != 5 \
			or not hero.nodes.has("ar_critique_1"):
		return "allocate_valid"
	if not web.allocate("archer", "ar_critique_2", progress).is_empty() or hero.crystals != 0:
		return "allocate_second"
	# 10 spent, 50 % back rounded down = 5; the start stays, the level does not move.
	if web.respec("archer", progress) != 5 or hero.crystals != 5 or not hero.nodes.is_empty() or hero.earned != 30:
		return "respec_gives_half"
	if web.placed_ids("archer", progress) != PackedStringArray(["ar_depart"]):
		return "respec_keeps_start"
	if not web.allocate("archer", "ar_critique_1", progress).is_empty() or hero.crystals != 0:
		return "respec_then_place_again"
	if web.respec("maitre_eau", SaveProgress.new()) != 0:
		return "respec_unknown_hero"
	return ""


func _check_unlocks(web: SkillWeb) -> String:
	var progress := SaveProgress.new()
	if web.unlocked_spec_ids(progress, _specs) != PackedStringArray(["archer"]):
		return "unlocked_archer_only"
	progress.hero("archer").earned = 45
	if web.unlocked_spec_ids(progress, _specs) != PackedStringArray(["archer", "maitre_feu"]):
		return "unlocked_fire_at_level_3"
	progress.hero("maitre_feu").earned = 149
	if web.unlocked_spec_ids(progress, _specs) != PackedStringArray(["archer", "maitre_feu"]):
		return "water_not_before_150"
	progress.hero("maitre_feu").earned = 150
	if web.unlocked_spec_ids(progress, _specs) != PackedStringArray(["archer", "maitre_feu", "maitre_eau"]):
		return "unlocked_water_at_level_6"
	var legacy := SaveProgress.new()
	legacy.legacy_unlocked = PackedStringArray(["maitre_eau"])
	if web.unlocked_spec_ids(legacy, _specs) != PackedStringArray(["archer", "maitre_eau"]):
		return "legacy_unlock_kept"
	return ""


func _check_effects(web: SkillWeb) -> String:
	var progress := SaveProgress.new()
	var hero: SaveProgress.HeroProgress = progress.hero("archer")
	hero.crystals = 100
	hero.earned = 20  # Level 2: 6 slots.
	for id: String in ["ar_critique_1", "ar_critique_2", "ar_cadence_1", "ar_cadence_2", "ce_prix_tours", "ce_bourse_1"]:
		if not web.allocate("archer", id, progress).is_empty():
			return "effects_setup_%s" % id
	var effects: Array[Dictionary] = web.effects_for("archer", progress)
	if effects.size() != 5:
		return "effects_for_count (%d)" % effects.size()
	for effect: Dictionary in effects:
		if SkillWeb.OWN_EFFECT_NUMBER_KEYS.has(effect["type"]) or not CardCatalog.EFFECT_NUMBER_KEYS.has(effect["type"]):
			return "effects_for_cards_only"
	if web.starting_gold_bonus("archer", progress) != 15 or web.crystal_max_hp_bonus("archer", progress) != 0.0 \
			or web.has_start_card_choice("archer", progress) or web.cards_offered_bonus("archer", progress) != 0 \
			or not web.unlocked_card_ids("archer", progress).is_empty():
		return "own_effects"
	if not web.effects_for("maitre_feu", progress).is_empty():
		return "effects_per_hero"
	return ""


func _check_legacy(web: SkillWeb) -> String:
	if web.legacy_price("cristal_blinde") != 25 or web.legacy_price("spec_maitre_feu") != 15 or web.legacy_price("inconnu") != -1:
		return "legacy_price"
	if web.legacy_spec_unlock("spec_maitre_feu") != "maitre_feu" or web.legacy_spec_unlock("cristal_renforce") != "":
		return "legacy_spec_unlock"
	return ""


func _node(id: String, size: String, links: Array, start_for: String = "") -> Dictionary:
	var effects: Array = [] if size == "start" else [{"type": "damage_bonus", "value": 0.05}]
	return {"id": id, "display_name": id, "description": "d", "size": size, "start_for": start_for,
		"position": [0, 0], "links": links, "effects": effects}


func _base_data() -> Dictionary:
	return {
		"crystals": {"base": 5, "waves_per_extra": 2, "intact_bonus": 5},
		"levels": {"first_step": 20, "step_growth": 5, "base_slots": 4},
		"respec_refund": 0.5,
		"sizes": {"small": 5, "notable": 15, "keystone": 40},
		"hero_unlocks": [{"spec_id": "maitre_feu", "level": 3}],
		"legacy": {"prices": {"cristal_renforce": 10}, "spec_unlocks": {"spec_maitre_feu": "maitre_feu"}},
		"nodes": [_node("a", "start", ["x"], "archer"), _node("f", "start", ["x"], "maitre_feu"),
			_node("e", "start", ["x"], "maitre_eau"), _node("x", "small", [])],
	}


# from_data accepts the minimal valid web and rejects each invalid one (null + push_error).
func _check_invalid_data() -> String:
	if SkillWeb.from_data(_base_data(), "memory", _catalog, _specs, _rules, _abilities) == null:
		return "from_data_valid"
	var cases: Dictionary = {}
	var unknown_link: Dictionary = _base_data()
	unknown_link["nodes"].append(_node("y", "small", ["nowhere"]))
	cases["unknown_link"] = unknown_link
	var unreachable: Dictionary = _base_data()
	unreachable["nodes"].append(_node("y", "small", []))
	cases["unreachable_node"] = unreachable
	var bad_size: Dictionary = _base_data()
	bad_size["nodes"].append(_node("y", "huge", ["x"]))
	cases["unknown_size"] = bad_size
	var bad_effect: Dictionary = _base_data()
	var odd: Dictionary = _node("y", "small", ["x"])
	odd["effects"] = [{"type": "no_such_effect", "value": 1}]
	bad_effect["nodes"].append(odd)
	cases["unknown_effect"] = bad_effect
	var no_drawback: Dictionary = _base_data()
	no_drawback["nodes"].append(_node("y", "keystone", ["x"]))
	cases["keystone_without_drawback"] = no_drawback
	var empty_drawback: Dictionary = _base_data()
	var blank: Dictionary = _keystone("y", ["x"])
	blank["drawback"] = "  "
	empty_drawback["nodes"].append(blank)
	cases["empty_drawback"] = empty_drawback
	var missing_start: Dictionary = _base_data()
	missing_start["nodes"] = [_node("a", "start", ["x"], "archer"), _node("x", "small", [])]
	cases["missing_start"] = missing_start
	for case_name: String in cases:
		if SkillWeb.from_data(cases[case_name], "memory", _catalog, _specs, _rules, _abilities) != null:
			return "rejects_%s" % case_name
	return ""


func _keystone(id: String, links: Array) -> Dictionary:
	var data: Dictionary = _node(id, "keystone", links)
	data["drawback"] = "Prix de %s" % id
	return data


# One keystone per hero: the second is refused with the exact text, until a respec.
func _check_keystones() -> String:
	var data: Dictionary = _base_data()
	data["nodes"].append(_keystone("k1", ["a"]))
	data["nodes"].append(_keystone("k2", ["a"]))
	var web: SkillWeb = SkillWeb.from_data(data, "memory", _catalog, _specs, _rules, _abilities)
	if web == null:
		return "keystones_load"
	if web.node("k1").drawback != "Prix de k1" or web.node("x").drawback != "":
		return "keystones_drawback_read"
	var progress := SaveProgress.new()
	progress.hero("archer").crystals = 100
	if web.keystone_of("archer", progress) != "":
		return "keystone_of_none"
	if not web.allocate("archer", "k1", progress).is_empty() or web.keystone_of("archer", progress) != "k1":
		return "first_keystone_placed"
	if web.refusal("archer", "k2", progress) != SkillWeb.KEYSTONE_REFUSAL \
			or web.allocate("archer", "k2", progress) != SkillWeb.KEYSTONE_REFUSAL \
			or progress.hero("archer").nodes.has("k2"):
		return "second_keystone_refused"
	if SkillWeb.KEYSTONE_REFUSAL != "Tu as déjà une case clé : refais l'arbre pour en changer.":
		return "keystone_refusal_text"
	web.respec("archer", progress)
	if not web.allocate("archer", "k2", progress).is_empty() or web.keystone_of("archer", progress) != "k2":
		return "keystone_after_respec"
	return ""


# A placed node cut off from its start by a web change is removed and refunded in full.
func _check_prune() -> String:
	var before: Dictionary = _base_data()
	before["nodes"].append_array([_node("p", "small", ["a"]), _node("q", "small", ["p"]), _node("r", "small", ["q"])])
	var old_web: SkillWeb = SkillWeb.from_data(before, "memory", _catalog, _specs, _rules, _abilities)
	if old_web == null:
		return "prune_old_web_loads"
	var progress := SaveProgress.new()
	var hero: SaveProgress.HeroProgress = progress.hero("archer")
	hero.crystals = 15
	hero.earned = 40
	for id: String in ["p", "q", "r"]:
		if not old_web.allocate("archer", id, progress).is_empty():
			return "prune_allocate_%s" % id
	if old_web.prune_unreachable(progress) != 0 or hero.nodes.size() != 3 or hero.crystals != 0:
		return "prune_nothing_on_same_web"
	# The new web links r to x instead of q: r is no longer reachable through archer's nodes.
	var after: Dictionary = _base_data()
	after["nodes"].append_array([_node("p", "small", ["a"]), _node("q", "small", ["p"]), _node("r", "small", ["x"])])
	var new_web: SkillWeb = SkillWeb.from_data(after, "memory", _catalog, _specs, _rules, _abilities)
	if new_web == null:
		return "prune_new_web_loads"
	var cost_r: int = new_web.node("r").cost
	if new_web.prune_unreachable(progress) != cost_r:
		return "prune_returns_price"
	if hero.nodes != PackedStringArray(["p", "q"]) or hero.crystals != cost_r or hero.earned != 40:
		return "prune_removes_r_only (%s, %d)" % [hero.nodes, hero.crystals]
	if new_web.prune_unreachable(progress) != 0 or hero.crystals != cost_r:
		return "prune_nothing_left"
	return ""
