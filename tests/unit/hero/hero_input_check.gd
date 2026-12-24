## Check for the abstract hero inputs. Run with:
## godot --headless -s res://tests/unit/hero/hero_input_check.gd
## Prints "HERO INPUT OK" or "HERO INPUT FAIL: <case>" then quits.
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const HERO_SCENE := "res://src/hero/hero.tscn"
const STATS_PATH := "res://assets/data/hero_stats.json"
const PROCS_PATH := "res://assets/data/procs.json"
const SPECS_PATH := "res://assets/data/specializations.json"
const FRAMES := 10
const AIM_OFFSET := 100.0
const AIM_DOWN_MIN_Y := 0.99
const REMOTE_SPOT := Vector2(300.0, 300.0)
const OUTSIDE_SPOT := Vector2(-5000.0, -5000.0)


func _init() -> void:
	var failed: String = await _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("HERO INPUT OK")
	else:
		print("HERO INPUT FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _run() -> String:
	var stats: HeroStats = HeroStats.load_from_file(STATS_PATH)
	var rules: ProcRules = ProcRules.load_from_file(PROCS_PATH)
	if stats == null or rules == null:
		return "load_dependencies"
	var specs: SpecializationCatalog = SpecializationCatalog.load_from_file(SPECS_PATH, rules)
	if specs == null or specs.specs.is_empty():
		return "load_specs"
	var arena := Rect2(Vector2.ZERO, stats.arena_size)
	var hero: Hero = (load(HERO_SCENE) as PackedScene).instantiate()
	root.add_child(hero)
	var bullets := Node2D.new()
	root.add_child(bullets)
	hero.setup(stats, arena, bullets, rules)
	hero.equip(specs.specs[0], PlayerModifiers.new(rules), RandomNumberGenerator.new())
	hero.global_position = arena.get_center()
	if not hero.input() is LocalHeroInput:
		return "default input is local"
	var remote := RemoteHeroInput.new()
	hero.set_input(remote)
	if hero.input() != remote:
		return "set_input"
	remote.move = Vector2.ZERO
	remote.aim = hero.global_position + Vector2(AIM_OFFSET, 0.0)
	var start: Vector2 = hero.global_position
	for i in FRAMES:
		await physics_frame
	if hero.global_position.distance_to(start) > 0.01:
		return "no move when move is zero"
	remote.move = Vector2.RIGHT
	for i in FRAMES:
		await physics_frame
	if hero.global_position.x <= start.x + 1.0:
		return "moves right"
	# A remote hero placed by reports (walks = false) only reports its direction.
	remote.walks = false
	remote.move = Vector2.RIGHT
	var stay: Vector2 = hero.global_position
	for i in FRAMES:
		await physics_frame
	if hero.global_position.distance_to(stay) > 0.01 or hero.move_direction() != Vector2.RIGHT:
		return "walks=false: no self movement, direction kept"
	remote.walks = true
	remote.move = Vector2.ZERO
	remote.aim = hero.global_position + Vector2(0.0, AIM_OFFSET)
	await physics_frame
	await physics_frame
	var aim: Vector2 = hero._aim_direction
	if aim.y < AIM_DOWN_MIN_Y:
		return "aims down"
	hero.set_remote_position(REMOTE_SPOT)
	if hero.global_position != REMOTE_SPOT:
		return "set_remote_position places the hero"
	hero.set_remote_position(OUTSIDE_SPOT)
	if hero.global_position.x < arena.position.x or hero.global_position.y < arena.position.y:
		return "set_remote_position clamped"
	var local: LocalHeroInput = LocalHeroInput.new(hero)
	if local.move_vector() != Vector2.ZERO:
		return "local input idle without keys"
	hero.queue_free()
	bullets.queue_free()
	return ""
