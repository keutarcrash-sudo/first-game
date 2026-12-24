## Logic check for FusionRules, TowerReserve.fuse and the legendaries section of TowerStats
## (towers T2d, Task 1). Run with:
## godot --headless -s res://tests/unit/towers/fusion_rules_check.gd
## Prints "FUSION_RULES OK" or "FUSION_RULES FAIL: <reason>" then quits.
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const PATH := "res://assets/data/towers.json"
const RICH := 100000


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("FUSION_RULES OK")
	else:
		print("FUSION_RULES FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _run() -> String:
	var stats: TowerStats = TowerStats.load_from_file(PATH)
	if stats == null:
		return "real file loads"
	var legendaries: Array[TowerDef] = stats.legendary_defs()
	if legendaries.size() != 6:
		return "six legendaries read (got %d)" % legendaries.size()
	for def: TowerDef in stats.defs():
		if def.legendary:
			return "defs() holds only the normal towers"
	var shock: TowerDef = stats.def_of(&"choc_thermique")
	if shock == null or not shock.legendary or shock.behaviour != &"thermal_shock":
		return "def_of finds a legendary"
	if not is_equal_approx(float(shock.values["blast_damage"]), 40.0) or not is_equal_approx(shock.radius, 18.0) or not is_equal_approx(shock.height_px, 132.0):
		return "choc_thermique values read"
	if not is_equal_approx(stats.def_of(&"tempete_electrique").range, 260.0):
		return "tempete_electrique range read"
	for def: TowerDef in legendaries:
		if TowerBehaviour.create(def.behaviour) == null:
			return "create knows the behaviour %s" % def.behaviour
	var failed: String = _run_options(stats, legendaries)
	if failed.is_empty():
		failed = _run_fuse(stats)
	if failed.is_empty():
		failed = _run_invalid()
	return failed


func _run_options(stats: TowerStats, legendaries: Array[TowerDef]) -> String:
	var volcan: TowerRecord = _record(1, &"cannon", &"incendiaire", true)
	var winter: TowerRecord = _record(2, &"frost", &"blizzard", true)
	if _legendary_ids(FusionRules.options(volcan, _list([winter]), legendaries)) != [&"choc_thermique"] as Array[StringName]:
		return "Volcan + Cœur de l'hiver give choc_thermique"
	if _legendary_ids(FusionRules.options(winter, _list([volcan]), legendaries)) != [&"choc_thermique"] as Array[StringName]:
		return "the pair works in either order"
	var plain_cannon: TowerRecord = _record(3, &"cannon", &"incendiaire", false)
	var plain_frost: TowerRecord = _record(4, &"frost", &"blizzard", false)
	if not FusionRules.options(plain_cannon, _list([plain_frost]), legendaries).is_empty():
		return "the same pair not evolved gives nothing"
	if not FusionRules.options(volcan, _list([plain_frost]), legendaries).is_empty():
		return "a partner not evolved gives nothing"
	var avalanche: TowerRecord = _record(5, &"frost", &"eclats", true)
	if not FusionRules.options(volcan, _list([avalanche]), legendaries).is_empty():
		return "the wrong branch gives nothing"
	var surregime: TowerRecord = _record(6, &"amplifier", &"cadence", true)
	var orage: TowerRecord = _record(7, &"tesla", &"surtension", true)
	if _legendary_ids(FusionRules.options(surregime, _list([orage]), legendaries)) != [&"coeur_du_reseau"] as Array[StringName]:
		return "evolved amplifier + evolved Tesla give coeur_du_reseau"
	var nexus: TowerRecord = _record(8, &"amplifier", &"catalyseur", true)
	if not FusionRules.options(surregime, _list([nexus]), legendaries).is_empty():
		return "two amplifiers do not fuse"
	# Orage with an Avalanche (Tempête électrique) and an amplifier (Cœur du réseau): two options.
	var both: Array[Dictionary] = FusionRules.options(orage, _list([avalanche, surregime]), legendaries)
	if both.size() != 2 or not _legendary_ids(both).has(&"tempete_electrique") or not _legendary_ids(both).has(&"coeur_du_reseau"):
		return "a tower with two fusions has two options (got %s)" % [_legendary_ids(both)]
	var legend: TowerRecord = _record(9, &"choc_thermique", &"", false)
	legend.legendary = true
	legend.evolved = true
	if not FusionRules.options(legend, _list([surregime, volcan]), legendaries).is_empty():
		return "a legendary has no option"
	if not FusionRules.options(surregime, _list([legend]), legendaries).is_empty():
		return "a legendary is never a partner"
	if FusionRules.link_kinds(volcan, stats.def_of(&"cannon")) != [&"cannon"] as Array[StringName]:
		return "a normal tower links as its kind"
	return ""


func _run_fuse(stats: TowerStats) -> String:
	var reserve := TowerReserve.new(stats)
	var cannon: TowerRecord = reserve.buy(&"cannon", RICH, 1.0)
	var frost: TowerRecord = reserve.buy(&"frost", RICH, 1.0)
	var extra: TowerRecord = reserve.add_free(&"tesla")
	var cannon_price: int = reserve.price_of_next(&"cannon", 1.0)
	var frost_price: int = reserve.price_of_next(&"frost", 1.0)
	if reserve.buy(&"choc_thermique", RICH, 1.0) != null or reserve.add_free(&"choc_thermique") != null:
		return "a legendary is never bought nor given"
	_max_out(cannon, &"incendiaire")
	_max_out(frost, &"blizzard")
	if reserve.fuse(cannon, frost, &"coeur_du_reseau") != null:
		return "fuse refuses a legendary the pair does not make"
	if reserve.fuse(cannon, frost, &"cannon") != null:
		return "fuse refuses a normal tower id"
	if not reserve.evolve(cannon) or not reserve.evolve(frost):
		return "both towers evolve"
	var legend: TowerRecord = reserve.fuse(cannon, frost, &"choc_thermique")
	if legend == null:
		return "fuse makes the legendary"
	var records: Array[TowerRecord] = reserve.records()
	if records.has(cannon) or records.has(frost) or not records.has(extra) or not records.has(legend) or records.size() != 2:
		return "fuse removes both records and adds one"
	if not legend.legendary or legend.kind != &"choc_thermique" or legend.placed:
		return "the new record is a legendary in the reserve"
	if StringName((legend.fused_from["b"] as Dictionary)["branch"]) != &"blizzard":
		return "fused_from keeps the sources"
	if FusionRules.link_kinds(legend, stats.def_of(&"choc_thermique")) != [&"cannon", &"frost"] as Array[StringName]:
		return "the legendary links as its two source kinds"
	if reserve.price_of_next(&"cannon", 1.0) != cannon_price or reserve.price_of_next(&"frost", 1.0) != frost_price:
		return "fuse does not touch the prices"
	if reserve.upgrade_cost(legend, 1.0) != -1 or reserve.try_upgrade(legend, &"", RICH, 1.0) != -1 or reserve.evolve(legend):
		return "a legendary is never upgraded or evolved"
	var kinds: Array[StringName] = [&"choc_thermique", &"tesla"]
	if reserve.least_owned_kind(kinds) != &"tesla":
		return "least_owned_kind ignores the legendary"
	var only_legend: Array[StringName] = [&"choc_thermique"]
	if reserve.least_owned_kind(only_legend) != &"":
		return "least_owned_kind never returns a legendary"
	if reserve.fuse(cannon, frost, &"choc_thermique") != null:
		return "fused records cannot fuse again"
	return ""


## Each broken copy of the real file must be refused (null).
func _run_invalid() -> String:
	var base: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not base is Dictionary:
		return "real file parses"
	var no_section: Dictionary = (base as Dictionary).duplicate(true)
	no_section.erase("legendaries")
	if TowerStats.from_data(no_section, "no_section") != null:
		return "missing legendaries refused"
	var no_value: Dictionary = (base as Dictionary).duplicate(true)
	(no_value["legendaries"]["choc_thermique"] as Dictionary).erase("blast_radius")
	if TowerStats.from_data(no_value, "no_value") != null:
		return "missing legendary value refused"
	var bad_branch: Dictionary = (base as Dictionary).duplicate(true)
	(bad_branch["legendaries"]["eruption"]["fusion"]["a"] as Dictionary)["branch"] = "grappe"
	if TowerStats.from_data(bad_branch, "bad_branch") != null:
		return "fusion branch of another tower refused"
	var reused: Dictionary = (base as Dictionary).duplicate(true)
	(reused["legendaries"] as Dictionary)["cannon"] = (reused["legendaries"] as Dictionary)["eruption"]
	if TowerStats.from_data(reused, "reused") != null:
		return "legendary reusing a tower id refused"
	return ""


func _record(id: int, kind: StringName, branch: StringName, evolved: bool) -> TowerRecord:
	var record := TowerRecord.new()
	record.id = id
	record.kind = kind
	record.branch = branch
	record.level = TowerRecord.MAX_LEVEL
	record.evolved = evolved
	return record


## Level 3 on [param branch] without spending gold (the reserve's upgrade path is checked elsewhere).
func _max_out(record: TowerRecord, branch: StringName) -> void:
	record.branch = branch
	record.level = TowerRecord.MAX_LEVEL


func _list(records: Array) -> Array[TowerRecord]:
	var typed: Array[TowerRecord] = []
	for record: TowerRecord in records:
		typed.append(record)
	return typed


func _legendary_ids(options: Array[Dictionary]) -> Array[StringName]:
	var ids: Array[StringName] = []
	for option: Dictionary in options:
		ids.append(StringName(option["legendary"]))
	return ids
