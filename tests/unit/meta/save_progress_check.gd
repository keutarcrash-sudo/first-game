## Logic check for SaveProgress format 2 and the format-1 conversion (arbre A),
## with the real assets/data/skill_web.json; no file is read or written. Run with:
## godot --headless -s res://tests/unit/meta/save_progress_check.gd
## Prints "SAVE PROGRESS OK" or "SAVE PROGRESS FAIL: <case>" then quits (exit 1 on failure).
## Warnings printed while it runs are expected (invalid data cases).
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
const SOURCE := "save_progress_check"
## Format-1 fixture from the brief: 12 unspent points + cristal_renforce (10) + spec_maitre_feu (15).
const LEGACY_POINTS := 12
const LEGACY_OWNED: Array[String] = ["cristal_renforce", "spec_maitre_feu"]
const LEGACY_EXPECTED := 12 + 10 + 15
## Placeable (non-start) archer nodes of the real web.
const ARCHER_NODES: Array[String] = ["ar_critique_1", "ar_critique_2"]
const ADDED := 7


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("SAVE PROGRESS OK")
	else:
		print("SAVE PROGRESS FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


## Returns the name of the first failing case, or "" if all pass.
func _run() -> String:
	var rules: ProcRules = ProcRules.load_from_file(PROCS_PATH)
	var rarities: CardRarities = CardRarities.load_from_file(RARITIES_PATH)
	var towers: TowerStats = TowerStats.load_from_file(TOWERS_PATH)
	if rules == null or rarities == null or towers == null:
		return "load_dependencies"
	var specs: SpecializationCatalog = SpecializationCatalog.load_from_file(SPECS_PATH, rules)
	var abilities: AbilityCatalog = null if specs == null else AbilityCatalog.load_from_file(ABILITIES_PATH, specs)
	var catalog: CardCatalog = null if abilities == null else CardCatalog.load_from_file(CARDS_PATH, rules, specs, rarities, abilities, towers)
	if catalog == null:
		return "load_catalogs"
	var web: SkillWeb = SkillWeb.load_from_file(WEB_PATH, catalog, specs, rules, abilities)
	if web == null:
		return "load_web"
	for check: Callable in [_check_legacy, _check_round_trip, _check_unknown_node,
			_check_unknown_hero, _check_invalid, _check_add_crystals, _check_pruned]:
		var failed: String = check.call(web)
		if not failed.is_empty():
			return failed
	return ""


func _check_legacy(web: SkillWeb) -> String:
	if web.legacy_price(LEGACY_OWNED[0]) + web.legacy_price(LEGACY_OWNED[1]) + LEGACY_POINTS != LEGACY_EXPECTED:
		return "legacy_fixture_prices"
	var data: Dictionary = {"version": 1, "total_points": LEGACY_POINTS, "owned_ids": LEGACY_OWNED.duplicate()}
	var progress: SaveProgress = SaveProgress.from_data(data, SOURCE, web)
	if not progress.converted:
		return "legacy_converted"
	if not progress.heroes.has("archer"):
		return "legacy_archer_entry"
	var archer: SaveProgress.HeroProgress = progress.hero("archer")
	if archer.crystals != LEGACY_EXPECTED or archer.earned != LEGACY_EXPECTED:
		return "legacy_archer_crystals (%d / %d)" % [archer.crystals, archer.earned]
	if not archer.nodes.is_empty():
		return "legacy_archer_no_nodes"
	if progress.legacy_unlocked != PackedStringArray(["maitre_feu"]):
		return "legacy_unlocked (%s)" % [progress.legacy_unlocked]
	if progress.to_data().get("version") != SaveProgress.WEB_VERSION:
		return "legacy_rewritten_as_format_2"
	return ""


func _check_round_trip(web: SkillWeb) -> String:
	var progress := SaveProgress.new()
	progress.add_crystals("archer", 40)
	progress.hero("archer").crystals = 30
	progress.hero("archer").nodes = PackedStringArray(ARCHER_NODES)
	progress.add_crystals("maitre_feu", 3)
	progress.legacy_unlocked.append("maitre_eau")
	var first: Dictionary = progress.to_data()
	# Through JSON text, as from the file: numbers come back as floats.
	var parsed: Variant = JSON.parse_string(JSON.stringify(first))
	var again: SaveProgress = SaveProgress.from_data(parsed, SOURCE, web)
	if again.converted:
		return "round_trip_not_converted"
	if JSON.stringify(again.to_data()) != JSON.stringify(first):
		return "round_trip_identical (%s)" % JSON.stringify(again.to_data())
	return ""


func _check_unknown_node(web: SkillWeb) -> String:
	var data: Dictionary = _web_data({"archer": {"crystals": 4, "earned": 20,
			"nodes": [ARCHER_NODES[0], "case_disparue", ARCHER_NODES[1]]}})
	var archer: SaveProgress.HeroProgress = SaveProgress.from_data(data, SOURCE, web).hero("archer")
	if archer.nodes != PackedStringArray(ARCHER_NODES):
		return "unknown_node_removed (%s)" % [archer.nodes]
	if archer.crystals != 4 or archer.earned != 20:
		return "unknown_node_nothing_refunded"
	return ""


func _check_unknown_hero(web: SkillWeb) -> String:
	var data: Dictionary = _web_data({"heros_inconnu": {"crystals": 9, "earned": 9, "nodes": []},
			"archer": {"crystals": 1, "earned": 2, "nodes": []}})
	var progress: SaveProgress = SaveProgress.from_data(data, SOURCE, web)
	if progress.heroes.has("heros_inconnu"):
		return "unknown_hero_ignored"
	if progress.hero("archer").crystals != 1 or progress.hero("archer").earned != 2:
		return "unknown_hero_others_kept"
	return ""


func _check_invalid(web: SkillWeb) -> String:
	var negative: Dictionary = _web_data({"archer": {"crystals": -1, "earned": 5, "nodes": []},
			"maitre_feu": {"crystals": 6, "earned": 8, "nodes": []},
			"maitre_eau": "pas un objet"})
	negative["legacy_unlocked"] = ["maitre_eau"]
	var kept: SaveProgress = SaveProgress.from_data(negative, SOURCE, web)
	if kept.heroes.has("archer") or kept.heroes.has("maitre_eau"):
		return "invalid_hero_dropped_alone"
	if not kept.heroes.has("maitre_feu") or kept.hero("maitre_feu").crystals != 6 or kept.hero("maitre_feu").earned != 8:
		return "invalid_hero_others_kept"
	if kept.legacy_unlocked != PackedStringArray(["maitre_eau"]):
		return "invalid_hero_legacy_kept"
	var unknown_version: Dictionary = _web_data({"archer": {"crystals": 1, "earned": 5, "nodes": []}})
	unknown_version["version"] = 99
	if not _is_empty(SaveProgress.from_data(unknown_version, SOURCE, web)):
		return "unknown_version_empty"
	if not _is_empty(SaveProgress.from_data("pas un objet", SOURCE, web)):
		return "not_an_object_empty"
	return ""


func _check_add_crystals(web: SkillWeb) -> String:
	var data: Dictionary = _web_data({"archer": {"crystals": 3, "earned": 25, "nodes": []}})
	var progress: SaveProgress = SaveProgress.from_data(data, SOURCE, web)
	progress.add_crystals("archer", ADDED)
	if progress.hero("archer").crystals != 3 + ADDED or progress.hero("archer").earned != 25 + ADDED:
		return "add_crystals_both"
	return ""


# ar_critique_2 alone is not linked to ar_depart (ar_critique_1 is missing): removed and refunded.
func _check_pruned(web: SkillWeb) -> String:
	var data: Dictionary = _web_data({"archer": {"crystals": 2, "earned": 30, "nodes": [ARCHER_NODES[1]]}})
	var progress: SaveProgress = SaveProgress.from_data(data, SOURCE, web)
	var archer: SaveProgress.HeroProgress = progress.hero("archer")
	if not progress.converted:
		return "pruned_converted"
	if not archer.nodes.is_empty() or archer.crystals != 2 + web.node(ARCHER_NODES[1]).cost or archer.earned != 30:
		return "pruned_refunded (%s, %d)" % [archer.nodes, archer.crystals]
	return ""


func _web_data(hero_data: Dictionary) -> Dictionary:
	return {"version": SaveProgress.WEB_VERSION, "heroes": hero_data, "legacy_unlocked": []}


func _is_empty(progress: SaveProgress) -> bool:
	return progress.heroes.is_empty() and progress.legacy_unlocked.is_empty() and not progress.converted
