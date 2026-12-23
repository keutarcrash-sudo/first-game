## Check for the abilities of a hero driven from elsewhere (coop 2b, task 3): a remote caster casts
## on request, aims where its input says, uses the rectangle it is given and ignores the keyboard.
## Run with: godot --headless -s res://tests/unit/abilities/ability_caster_remote_check.gd
## Prints "ABILITY CASTER REMOTE OK" or "ABILITY CASTER REMOTE FAIL: <case>" then quits.
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const HERO_SCENE := "res://src/hero/hero.tscn"
const STATS_PATH := "res://assets/data/hero_stats.json"
const DEFENCE_PATH := "res://assets/data/defence_stats.json"
const PROCS_PATH := "res://assets/data/procs.json"
const SPECS_PATH := "res://assets/data/specializations.json"
const ABILITIES_PATH := "res://assets/data/abilities.json"
const VIEW_HALF := 200.0
const INSIDE_OFFSET := Vector2(100.0, 0.0)
const OUTSIDE_OFFSET := Vector2(600.0, 0.0)
const DASH_DISTANCE := 100.0
const DASH_DURATION := 0.5
const FRAMES := 5


func _init() -> void:
	var failed: String = await _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("ABILITY CASTER REMOTE OK")
	else:
		print("ABILITY CASTER REMOTE FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _run() -> String:
	await process_frame  # The root joins the tree after _init.
	var stats: HeroStats = HeroStats.load_from_file(STATS_PATH)
	var defence: DefenceStats = DefenceStats.load_from_file(DEFENCE_PATH)
	var rules: ProcRules = ProcRules.load_from_file(PROCS_PATH)
	if stats == null or defence == null or rules == null:
		return "load_dependencies"
	var specs: SpecializationCatalog = SpecializationCatalog.load_from_file(SPECS_PATH, rules)
	var catalog: AbilityCatalog = AbilityCatalog.load_from_file(ABILITIES_PATH, specs) if specs != null else null
	if catalog == null:
		return "load_catalog"
	var archer: SpecializationDef = null
	for spec: SpecializationDef in specs.specs:
		if spec.id == "archer":
			archer = spec
	if archer == null:
		return "archer_spec"
	var arena := Rect2(Vector2.ZERO, stats.arena_size)
	var state := GameState.new(0)
	var enemies := Node2D.new()
	var bullets := Node2D.new()
	root.add_child(enemies)
	root.add_child(bullets)
	var crystal := Crystal.new()
	crystal.setup(defence, 0.0)
	root.add_child(crystal)
	crystal.global_position = arena.position
	var modifiers := PlayerModifiers.new(rules)
	var hero: Hero = (load(HERO_SCENE) as PackedScene).instantiate()
	root.add_child(hero)
	hero.setup(stats, arena, bullets, rules)
	hero.equip(archer, modifiers, RandomNumberGenerator.new())
	hero.global_position = arena.get_center()
	var input := RemoteHeroInput.new()
	input.walks = false
	input.aim = hero.global_position + Vector2(300.0, 0.0)
	hero.set_input(input)
	var caster := AbilityCaster.new()
	root.add_child(caster)
	caster.setup(state, hero, enemies, bullets, arena, modifiers, rules)
	caster.set_remote(true)
	caster.set_local_feedback(false)
	caster.equip(catalog.for_spec("archer"))
	var done: Array[StringName] = []
	caster.cast_done.connect(func(slot: StringName) -> void: done.append(slot))

	# Primary: an arrow leaves to the right; the same slot again is on cooldown.
	if not caster.cast_slot(&"primary"):
		return "primary cast"
	var arrow: PiercingArrow = null
	for child: Node in bullets.get_children():
		if child is PiercingArrow:
			arrow = child
	if arrow == null or arrow._direction.x < 0.99:
		return "arrow goes right"
	if caster.cast_slot(&"primary"):
		return "primary on cooldown"
	if done != [&"primary"]:
		return "cast_done emitted once"
	if caster.cast_slot(&"r"):
		return "locked slot refuses"

	# Hunter eye: the rectangle given by the provider decides who is marked.
	caster.unlock(&"r")
	var inside := _enemy(defence, crystal, enemies, hero.global_position + INSIDE_OFFSET)
	var outside := _enemy(defence, crystal, enemies, hero.global_position + OUTSIDE_OFFSET)
	var centre: Vector2 = hero.global_position
	caster.set_view_rect_provider(func() -> Rect2: return Rect2(centre - Vector2(VIEW_HALF, VIEW_HALF), Vector2(VIEW_HALF, VIEW_HALF) * 2.0))
	if not caster.cast_slot(&"r"):
		return "hunter eye cast"
	if not inside.has_state(&"marked"):
		return "enemy in the rectangle is marked"
	if outside.has_state(&"marked"):
		return "enemy outside the rectangle is not marked"

	# A remote caster ignores the keyboard.
	caster.unlock(&"a")
	var key := InputEventAction.new()
	key.action = &"ability_a"
	key.pressed = true
	caster._unhandled_input(key)
	if caster.cooldown_left(&"a") > 0.0:
		return "remote ignores keys"

	# A dash of a hero placed by reports plays without moving it.
	var before: Vector2 = hero.global_position
	hero.dash(Vector2.RIGHT, DASH_DISTANCE, DASH_DURATION)
	if not hero.is_dashing():
		return "remote dash is on"
	for i in FRAMES:
		await physics_frame
	if hero.global_position.distance_to(before) > 0.01:
		return "remote dash does not move"
	hero.cancel_dash()

	# A respawn restarts every unlocked slot's cooldown at its full value; a locked slot stays at 0.
	caster.correct_cooldown(&"r", 0.0)
	caster.correct_cooldown(&"a", 0.0)
	var changes: Array[int] = [0]
	caster.cooldowns_changed.connect(func() -> void: changes[0] += 1)
	caster.start_all_cooldowns()
	if changes[0] < 1:
		return "start_all_cooldowns emits cooldowns_changed"
	for slot: StringName in [&"r", &"a"]:
		if caster.cooldown_left(slot) <= 0.0 or absf(caster.cooldown_total(slot) - caster.cooldown_left(slot)) > 0.001:
			return "start_all_cooldowns: %s at full cooldown" % slot
	if caster.is_unlocked(&"e") or caster.cooldown_left(&"e") != 0.0:
		return "start_all_cooldowns leaves a locked slot at 0"
	caster.correct_cooldown(&"r", 0.0)
	caster.correct_cooldown(&"a", 0.0)

	# Prediction mode (coop guest): the sender is called, nothing else happens (no ultimate boost).
	var sent: Array = []
	var ultimates: Array[Vector2] = []
	caster.ultimate_cast.connect(func(at: Vector2) -> void: ultimates.append(at))
	caster.set_predict(func(slot: StringName, aim: Vector2) -> void: sent.append([slot, aim]))
	caster.correct_cooldown(&"r", 0.0)
	if not caster.cast_slot(&"r") or sent.size() != 1 or sent[0][0] != &"r":
		return "predict: R calls the sender"
	if not ultimates.is_empty():
		return "predict: R does not emit ultimate_cast"
	if caster.cooldown_left(&"r") <= 0.0:
		return "predict: R cooldown starts"
	return ""


func _enemy(defence: DefenceStats, crystal: Crystal, parent: Node, at: Vector2) -> Enemy:
	var enemy := Enemy.new()
	enemy.setup(defence, 100.0, at, crystal)
	parent.add_child(enemy)
	return enemy
