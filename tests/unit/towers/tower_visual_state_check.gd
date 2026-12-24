## Contrôle de l'« état visuel » des tours (coop 2b, tâche 6) : un comportement de jeu qui vient de
## tirer donne un état non vide ; une instance visuelle (sans contexte de jeu) le reçoit puis dessine
## sans planter et sans toucher d'ennemi. Lancer :
## godot --headless -s res://tests/unit/towers/tower_visual_state_check.gd
## Affiche "TOWER VISUAL STATE OK" ou "TOWER VISUAL STATE FAIL: <cas>" puis quitte.
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const TOWERS_PATH := "res://assets/data/towers.json"
const AURAS: Array[StringName] = [&"frost_aura", &"amplifier", &"network_core"]
const BEHAVIOURS: Array[StringName] = [&"chain_lightning", &"storm", &"flame_cone", &"eruption", &"thermal_shock", &"vortex", &"shooter"]


## Ennemi factice : compte les coups reçus, ne fait rien d'autre.
class FakeEnemy:
	extends Enemy
	var touched := 0

	func take_damage(_amount: float, _heavy: bool = false, _source: StringName = &"hero", _crit: bool = false, _by_tower: bool = false) -> void:
		touched += 1

	func take_dot_damage(_amount: float, _source: StringName = &"tower_dot", _by_tower: bool = false) -> void:
		touched += 1

	func has_state(_state: StringName) -> bool:
		return false

	func stun(_seconds: float) -> void:
		touched += 1

	func apply_burn(_duration: float, _dps: float, _burner_id: int = -1, _stack_max: float = 1.0, _by_tower: bool = false) -> void:
		touched += 1

	func brief_freeze(_seconds: float) -> void:
		touched += 1

	func push_along(_direction: Vector2, _speed: float) -> void:
		touched += 1

	func pull_towards(_point: Vector2, _speed: float, _stop_distance: float) -> void:
		touched += 1


## Toile de test : appelle le dessin du comportement dans son propre _draw.
class Canvas:
	extends Node2D
	var behaviour: TowerBehaviour
	var drew := false

	func _draw() -> void:
		behaviour.draw(self)
		drew = true


func _init() -> void:
	_go.call_deferred()


func _go() -> void:
	var failed: String = await _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("TOWER VISUAL STATE OK")
	else:
		print("TOWER VISUAL STATE FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _def_of(stats: TowerStats, behaviour: StringName) -> TowerDef:
	for def: TowerDef in stats.defs() + stats.legendary_defs():
		if def.behaviour == behaviour:
			return def
	return null


func _run() -> String:
	var stats: TowerStats = TowerStats.load_from_file(TOWERS_PATH)
	if stats == null:
		return "towers.json"
	for key: StringName in BEHAVIOURS:
		var failed: String = await _case(stats, key)
		if not failed.is_empty():
			return "%s: %s" % [key, failed]
	for key: StringName in AURAS:
		var failed: String = await _aura_case(stats, key)
		if not failed.is_empty():
			return "%s: %s" % [key, failed]
	var plain: TowerBehaviour = TowerBehaviour.create(&"amplifier")
	if not plain.visual_state().is_empty():
		return "default state is empty"
	plain.apply_visual_state([1.0, 2.0])  # Does nothing, does not crash.
	return ""


## An aura has no state: its visual instance draws with an empty state, without a game context.
func _aura_case(stats: TowerStats, key: StringName) -> String:
	var def: TowerDef = _def_of(stats, key)
	if def == null:
		return "no tower def"
	var visual: TowerBehaviour = TowerBehaviour.create(key)
	visual.setup_visual(def, 1, Vector2.ZERO)
	visual.apply_visual_state([])
	if not visual.visual_state().is_empty():
		return "aura state is empty"
	var canvas := Canvas.new()
	canvas.behaviour = visual
	root.add_child(canvas)
	visual.visual_tick(0.02)
	canvas.queue_redraw()
	await process_frame
	await process_frame
	var drew: bool = canvas.drew
	canvas.queue_free()
	visual.release_visual()
	return "" if drew else "aura draw did not run"


func _case(stats: TowerStats, key: StringName) -> String:
	var def: TowerDef = _def_of(stats, key)
	if def == null:
		return "no tower def"
	var enemies := Node2D.new()
	var near := FakeEnemy.new()
	near.position = Vector2(60.0, 0.0)
	enemies.add_child(near)
	var far := FakeEnemy.new()
	far.position = Vector2(90.0, 20.0)
	enemies.add_child(far)
	var ctx := TowerBehaviour.TowerContext.new()
	ctx.stats = stats
	ctx.enemies = enemies
	ctx.bullets = Node2D.new()
	ctx.modifiers = PlayerModifiers.new(null)
	ctx.designator = TargetDesignator.new()
	var record := TowerRecord.new()
	record.kind = def.id
	record.level = 1
	var tower := Tower.new()
	tower.attack_range = 200.0
	var game: TowerBehaviour = TowerBehaviour.create(key)
	game.setup(tower, def, record, ctx)
	for i: int in 3:
		game.physics_tick(0.016)
	if key == &"shooter":
		game.call("_spark", Vector2.ZERO, near.get_instance_id(), 5.0, 200.0)
		for i: int in 3:
			game.physics_tick(0.016)
	var state: Array = game.visual_state()
	if state.is_empty():
		return "game behaviour that fired has an empty state"
	for value: Variant in state:
		if not (value is float or value is int or value is bool):
			return "state must hold plain numbers"
	var touched_before: int = near.touched + far.touched
	var visual: TowerBehaviour = TowerBehaviour.create(key)
	visual.setup_visual(def, 1, Vector2.ZERO)
	visual.apply_visual_state(state)
	var canvas := Canvas.new()
	canvas.behaviour = visual
	root.add_child(canvas)
	visual.visual_tick(0.02)
	canvas.queue_redraw()
	await process_frame
	await process_frame
	var drew: bool = canvas.drew
	canvas.queue_free()
	visual.release_visual()
	if not drew:
		return "visual draw did not run"
	if near.touched + far.touched != touched_before:
		return "visual instance touched an enemy"
	return ""
