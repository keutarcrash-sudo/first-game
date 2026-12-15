## Vortex de feu, legendary of Dragon + Champ magnétique (towers T2d, spec §2.2 and §2.4):
## every physics frame, every living enemy within [code]radius_aura[/code] is pulled toward the
## tower ([method Enemy.pull_towards], [code]pull_speed[/code] px/s, stopping at
## [code]pull_stop[/code] px) and takes [code]dps[/code] continuous direct damage
## ([code]take_dot_damage(..., &"tower_dot", true)[/code]), which stops as soon as it leaves the
## aura. The damage takes the card multiplier, the amplifier [code]damage[/code] and
## [code]rate[/code] bonuses (read every frame, as the flamethrower), the Fondations factor and
## « Surcharge »; the Nexus states are set at most every [constant SHARE_INTERVAL] s.
## A turning spiral of flames is drawn over the aura.
class_name VortexBehaviour
extends TowerBehaviour

const SPIRAL_ARMS := 3
const SPIRAL_POINTS := 16
const SPIRAL_TURN_SPEED := 1.5  # Radians per second.
const SPIRAL_TWIST := 2.5  # Radians from the centre to the aura edge.
const SPIRAL_COLOR := Color(1.0, 0.45, 0.15, 0.35)
const SPIRAL_WIDTH := 3.0
## Seconds between two « hits » of the continuous aura for the Nexus shared states (as the
## flamethrower's [constant FlameConeBehaviour.SHARE_INTERVAL]).
const SHARE_INTERVAL := 1.0

var _tower: Tower
var _def: TowerDef
var _record: TowerRecord
var _ctx: TowerBehaviour.TowerContext
var _time := 0.0
var _share_left := 0.0  # Seconds until the aura sets the Nexus shared states again.


## See [method TowerBehaviour.setup].
func setup(tower: Tower, def: TowerDef, record: TowerRecord, ctx: TowerBehaviour.TowerContext) -> void:
	_tower = tower
	_def = def
	_record = record
	_ctx = ctx


## The aura radius with the card and item range bonuses.
func range_now() -> float:
	return _number("radius_aura") * _ctx.modifiers.tower_range_factor()


## Pulls and burns the enemies in the aura.
func physics_tick(delta: float) -> void:
	_time += delta
	_tower.queue_redraw()  # The spiral turns.
	var amp: Dictionary = _ctx.amp_at.call(_tower.global_position, _record.id)
	var dps: float = _number("dps") * _ctx.modifiers.damage_multiplier() \
		* (1.0 + float(amp["damage"])) * (1.0 + float(amp["rate"])) \
		* _ctx.damage_factor(_record)  # Fondations renforcées (towers T2c).
	dps /= _ctx.modifiers.tower_fire_rate_factor()  # Ingénieur (arbre B1): an interval factor, so it divides.
	if _record.level >= TowerRecord.MAX_LEVEL:
		dps /= _ctx.modifiers.tier3_fire_rate_factor()  # « Surcharge »: an interval factor, so it divides.
	_share_left = maxf(_share_left - delta, 0.0)
	var share: bool = amp.has("shared") and _share_left <= 0.0  # Nexus (towers T2b).
	if share:
		_share_left = SHARE_INTERVAL
	var speed: float = _number("pull_speed")
	var stop: float = _number("pull_stop")
	var origin: Vector2 = _tower.global_position
	var range_sq: float = _tower.attack_range * _tower.attack_range
	var enemies: Node2D = _ctx.enemies
	for i: int in enemies.get_child_count():
		var enemy := enemies.get_child(i) as Enemy
		if enemy == null or enemy.is_queued_for_deletion() or origin.distance_squared_to(enemy.global_position) > range_sq:
			continue
		enemy.pull_towards(origin, speed, stop)
		enemy.take_dot_damage(dps * delta, &"tower_dot", true)
		if share:
			NexusRules.apply_amp(enemy, amp)


## The aura reach (the spiral is always there), as a lasting state.
func visual_state() -> Array:
	return [_tower.attack_range]


## The spiral is a lasting state: repeated now and then.
func visual_continuous() -> bool:
	return true


## Gives the visual spiral its reach.
func apply_visual_state(state: Array) -> void:
	_tower.attack_range = float(state[0]) if not state.is_empty() else 0.0


## Turns the spiral of a visual instance.
func visual_tick(delta: float) -> bool:
	_time += delta
	return _tower.attack_range > 0.0


## A few turning flame arms over the aura.
func draw(canvas: CanvasItem) -> void:
	var edge: float = _tower.attack_range
	if edge <= 0.0:
		return
	for arm: int in SPIRAL_ARMS:
		var start: float = _time * SPIRAL_TURN_SPEED + TAU * float(arm) / SPIRAL_ARMS
		var points := PackedVector2Array()
		for i: int in SPIRAL_POINTS + 1:
			var t: float = float(i) / SPIRAL_POINTS
			points.append(Vector2.from_angle(start + SPIRAL_TWIST * t) * edge * t)
		canvas.draw_polyline(points, SPIRAL_COLOR, SPIRAL_WIDTH, true)


## Value [param key] of this legendary (required and validated by [constant TowerStats.LEGENDARY_BEHAVIOUR_KEYS]).
func _number(key: String) -> float:
	return float(_def.value(key, _record.branch, _record.level))
