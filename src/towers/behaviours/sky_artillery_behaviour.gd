## Artillerie céleste, legendary of Bombardement + Canon de siège (towers T2d, spec §2.2):
## every [code]interval[/code] seconds, [code]shells[/code] [MortarShell]s (cyan announcement,
## [code]flight[/code] s) fall on the living enemies nearest to the crystal, anywhere on the
## field, one shell per enemy; with fewer enemies than shells, the extra shells fall again on
## the nearest ones, within half the blast radius of them. Each shell deals [code]damage[/code]
## within [code]blast_radius[/code]. Every shell past the first counts against the
## [ChainLimiter] (dropped past the cap). The damage takes the card multiplier, the amplifier
## [code]damage[/code] bonus and the Fondations factor; [code]rate[/code] and « Surcharge »
## shorten the interval; the Nexus states are set on every enemy of a blast.
class_name SkyArtilleryBehaviour
extends TowerBehaviour

const EXTRA_SPREAD_RATIO := 0.5  # Extra shells on an enemy already aimed at: within this x the blast radius.

var _tower: Tower
var _def: TowerDef
var _record: TowerRecord
var _ctx: TowerBehaviour.TowerContext
var _cooldown := 0.0


## See [method TowerBehaviour.setup].
func setup(tower: Tower, def: TowerDef, record: TowerRecord, ctx: TowerBehaviour.TowerContext) -> void:
	_tower = tower
	_def = def
	_record = record
	_ctx = ctx


## No range: the shells fall anywhere on the field (no range ring).
func range_now() -> float:
	return 0.0


## Counts the cooldown down and, when due and an enemy lives, fires the volley.
func physics_tick(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	if _cooldown > 0.0:
		return
	var targets: Array[Enemy] = _nearest_to_crystal()
	if targets.is_empty():
		return
	var amp: Dictionary = _ctx.amp_at.call(_tower.global_position, _record.id)
	var damage: float = _number("damage") * _ctx.modifiers.damage_multiplier() \
		* (1.0 + float(amp["damage"])) * _ctx.damage_factor(_record)  # Fondations renforcées.
	var blast_radius: float = _number("blast_radius")
	var shells: int = int(_number("shells"))
	var limiter: ChainLimiter = _ctx.chain_limiter
	for i: int in shells:
		if i > 0 and limiter != null and not limiter.try_consume(Engine.get_process_frames()):
			break  # Past the cap: the rest are dropped.
		var at: Vector2 = targets[i % targets.size()].global_position
		if i >= targets.size():
			at += Vector2.from_angle(randf() * TAU) * randf() * blast_radius * EXTRA_SPREAD_RATIO
		_fire(at, damage, blast_radius, amp)
	var first: Vector2 = _tower.global_position.direction_to(targets[0].global_position)
	if first != Vector2.ZERO:
		_tower.set_facing(first.angle())
	_cooldown = _number("interval") / (1.0 + float(amp["rate"]))
	_cooldown *= _ctx.modifiers.tower_fire_rate_factor()  # Ingénieur (arbre B1): every tower.
	if _record.level >= TowerRecord.MAX_LEVEL:
		_cooldown *= _ctx.modifiers.tier3_fire_rate_factor()  # « Surcharge ».


## Launches one shell at [param at].
func _fire(at: Vector2, damage: float, blast_radius: float, amp: Dictionary) -> void:
	var shell := MortarShell.new()
	shell.state = _ctx.state
	shell.enemies = _ctx.enemies
	shell.ground = _ctx.ground if _ctx.ground != null else _ctx.bullets
	shell.chain_limiter = _ctx.chain_limiter
	shell.tower_hit = _ctx.tower_hit.bind(_record)  # Ultimate boost (towers T2d).
	shell.from = _tower.global_position
	shell.to = at
	shell.flight = _number("flight")
	shell.damage = damage
	shell.blast_radius = blast_radius
	var shared: Variant = amp.get("shared")
	if shared is Array:
		shell.shared_states = shared as Array  # Nexus.
	_ctx.bullets.add_child(shell)


## The living enemies, nearest to the crystal first, at most [code]shells[/code] of them
## (nearest to the tower when there is no crystal).
func _nearest_to_crystal() -> Array[Enemy]:
	var found: Array[Enemy] = []
	var enemies: Node2D = _ctx.enemies
	for i: int in enemies.get_child_count():
		var enemy := enemies.get_child(i) as Enemy
		if enemy != null and not enemy.is_queued_for_deletion():
			found.append(enemy)
	if found.is_empty():
		return found
	var crystal: Node2D = _ctx.crystal
	var from: Vector2 = crystal.global_position if crystal != null and is_instance_valid(crystal) else _tower.global_position
	found.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		return a.global_position.distance_squared_to(from) < b.global_position.distance_squared_to(from))
	var shells: int = int(_number("shells"))
	if found.size() > shells:
		found.resize(shells)
	return found


## Value [param key] of this legendary (required and validated by [constant TowerStats.LEGENDARY_BEHAVIOUR_KEYS]).
func _number(key: String) -> float:
	return float(_def.value(key, _record.branch, _record.level))
