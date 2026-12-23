## Check for the hero roster and what uses it. Run with:
## godot --headless -s res://tests/unit/hero/hero_roster_check.gd
## Prints "HERO ROSTER OK" or "HERO ROSTER FAIL: <case>" then quits.
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const SPECS_PATH := "res://assets/data/specializations.json"
const HERO_SCENE := "res://src/hero/hero.tscn"
const STATS_PATH := "res://assets/data/hero_stats.json"
const PROCS_PATH := "res://assets/data/procs.json"
const ECONOMY_PATH := "res://assets/data/economy.json"
const FRAMES := 3
const IMPACT_CENTER := Vector2(500.0, 500.0)
const IMPACT_RADIUS := 100.0
const HERO_DAMAGE := 10.0
const FAR := Vector2(2000.0, 2000.0)
const COIN_GOLD := 7


func _init() -> void:
	var failed: String = await _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("HERO ROSTER OK")
	else:
		print("HERO ROSTER FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _make_hero(stats: HeroStats, rules: ProcRules, spec: SpecializationDef, at: Vector2) -> Hero:
	var hero: Hero = (load(HERO_SCENE) as PackedScene).instantiate()
	root.add_child(hero)
	var bullets := Node2D.new()
	root.add_child(bullets)
	hero.setup(stats, Rect2(Vector2.ZERO, Vector2(4000.0, 4000.0)), bullets, rules)
	hero.equip(spec, PlayerModifiers.new(rules), RandomNumberGenerator.new())
	hero.global_position = at
	return hero


func _run() -> String:
	var stats: HeroStats = HeroStats.load_from_file(STATS_PATH)
	var rules: ProcRules = ProcRules.load_from_file(PROCS_PATH)
	var economy: EconomyStats = EconomyStats.load_from_file(ECONOMY_PATH)
	if stats == null or rules == null or economy == null:
		return "load_dependencies"
	var specs: SpecializationCatalog = SpecializationCatalog.load_from_file(SPECS_PATH, rules)
	if specs == null or specs.specs.is_empty():
		return "load_specs"
	var spec: SpecializationDef = specs.specs[0]
	var a: Hero = _make_hero(stats, rules, spec, IMPACT_CENTER)
	var b: Hero = _make_hero(stats, rules, spec, IMPACT_CENTER + Vector2(20.0, 0.0))
	var c: Hero = _make_hero(stats, rules, spec, FAR)
	var roster := HeroRoster.new()
	if roster.local() != null or not roster.all().is_empty():
		return "empty roster"
	roster.add(a)
	roster.add(b)
	roster.add(b)
	roster.add(c)
	if roster.all().size() != 3:
		return "add (no duplicates)"
	if roster.local() != a:
		return "local is the first"
	# Artillery impact hurts both heroes in the radius and not the far one.
	var hp_a: float = a.health().current
	var hp_b: float = b.health().current
	var hp_c: float = c.health().current
	ArtilleryBehaviour._resolve_impact(IMPACT_CENTER, null, roster, null, null, IMPACT_RADIUS, 0.0, HERO_DAMAGE)
	if a.health().current >= hp_a or b.health().current >= hp_b:
		return "impact hurts both heroes in range"
	if c.health().current != hp_c:
		return "impact spares the far hero"
	# A freed hero is skipped.
	c.free()
	if roster.all().size() != 2:
		return "all() ignores a freed hero"
	roster.remove(b)
	if roster.all().size() != 1 or roster.all()[0] != a:
		return "remove"
	roster.add(b)
	# Gold: coin in range of the second hero only, picked once.
	b.global_position = Vector2(100.0, 100.0)
	a.global_position = FAR
	var state := GameState.new(0)
	var field := GoldField.new()
	root.add_child(field)
	field.setup(state, roster, economy, PlayerModifiers.new(rules))
	var picked: Array[int] = []
	field.coin_collected.connect(func(_at: Vector2, amount: int) -> void: picked.append(amount))
	field.drop(Vector2(100.0, 100.0), COIN_GOLD)
	for i: int in FRAMES:
		await physics_frame
	if picked.size() != 1 or field.count() != 0:
		return "coin picked once by the second hero"
	if state.gold != COIN_GOLD:
		return "gold added once"
	return ""
