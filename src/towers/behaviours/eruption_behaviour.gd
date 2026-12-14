## Éruption, legendary of Fournaise + Tremblement (towers T2d, spec §2.2 and §2.4): every
## [code]interval[/code] seconds, when an enemy is within [code]range[/code], a fissure as long
## as the range opens from the tower toward the nearest one (the designated enemy first), then
## [code]geysers[/code] fire geysers burst along it, one after another every
## [constant GEYSER_STEP] s, from the tower outwards. Each geyser deals [code]damage[/code] to
## every enemy within [code]geyser_radius[/code], sets it burning ([code]burn_dps[/code] for
## [code]burn_duration[/code] s, this tower as burner) and stuns it [code]stun[/code] s. Every
## geyser past the first counts against the [ChainLimiter] (dropped past the cap). The damage
## takes the card multiplier, the amplifier [code]damage[/code] bonus and the Fondations factor
## (the burn the Fondations factor only, as the Choc thermique); [code]state[/code] lengthens the
## burn and the stun; [code]rate[/code] and « Surcharge » shorten the interval; the Nexus states
## are set on every enemy hit. The geysers still to come vanish when the phase leaves COMBAT.
## Drawn: a glowing jagged fissure and growing, fading geyser rings.
class_name EruptionBehaviour
extends TowerBehaviour

const GEYSER_STEP := 0.1  # Seconds between two geysers of one fissure.
const FISSURE_SECONDS := 1.0  # The fissure fades over this time.
const FISSURE_KINKS := 6
const FISSURE_JITTER := 8.0
const FISSURE_GLOW := Color(1.0, 0.35, 0.1, 0.5)
const FISSURE_CORE := Color(1.0, 0.85, 0.4, 0.95)
const FISSURE_GLOW_WIDTH := 9.0
const FISSURE_CORE_WIDTH := 3.0
const GEYSER_SECONDS := 0.45  # A geyser ring grows and fades over this time.
const GEYSER_COLOR := Color(1.0, 0.5, 0.15)
const GEYSER_WIDTH := 4.0
const GEYSER_POINTS := 24

var _tower: Tower
var _def: TowerDef
var _record: TowerRecord
var _ctx: TowerBehaviour.TowerContext
var _cooldown := 0.0
var _fissure: PackedVector2Array = PackedVector2Array()  # World points of the last fissure.
var _fissure_left := 0.0
var _pending: Array[Vector2] = []  # World centres of the geysers still to burst, next first.
var _step_left := 0.0
var _amp: Dictionary = {}  # Amplifier bonuses read at the shot, used by its geysers.
var _geysers_all: Array[Vector2] = []  # Every geyser centre of the last fissure (for the guests' view).
var _visual_radius := 0.0  # Geyser radius of a visual instance.
var _bursts: Array[Dictionary] = []  # Visible geysers: { "at": Vector2, "left": float }.


## See [method TowerBehaviour.setup].
func setup(tower: Tower, def: TowerDef, record: TowerRecord, ctx: TowerBehaviour.TowerContext) -> void:
	_tower = tower
	_def = def
	_record = record
	_ctx = ctx


## Range (and fissure length) with the card and item range bonuses.
func range_now() -> float:
	return _number("range") * _ctx.modifiers.tower_range_factor()


## Bursts the geysers due, ages the visuals, then fires a new fissure when due.
func physics_tick(delta: float) -> void:
	_age_visuals(delta)
	if _ctx.state != null and _ctx.state.phase != GameState.Phase.COMBAT:
		_pending.clear()
		return
	if not _pending.is_empty():
		_step_left -= delta
		while not _pending.is_empty() and _step_left <= 0.0:
			var at: Vector2 = _pending.pop_front()
			_burst(at)
			_step_left += GEYSER_STEP
	_cooldown = maxf(_cooldown - delta, 0.0)
	if _cooldown > 0.0 or not _pending.is_empty():
		return
	var target: Enemy = _designated_in_range()
	if target == null:
		target = _nearest_in_range()
	if target == null:
		return
	_amp = _ctx.amp_at.call(_tower.global_position, _record.id)
	_open_fissure(target.global_position)
	_cooldown = _number("interval") / (1.0 + float(_amp["rate"]))
	_cooldown *= _ctx.modifiers.tower_fire_rate_factor()  # Ingénieur (arbre B1): every tower.
	if _record.level >= TowerRecord.MAX_LEVEL:
		_cooldown *= _ctx.modifiers.tier3_fire_rate_factor()  # « Surcharge ».


## The fissure, then the geyser rings, while they are visible.
func draw(canvas: CanvasItem) -> void:
	if _fissure_left > 0.0 and _fissure.size() >= 2:
		var fade: float = _fissure_left / FISSURE_SECONDS
		var local := PackedVector2Array()
		for point: Vector2 in _fissure:
			local.append(_tower.to_local(point))
		canvas.draw_polyline(local, Color(FISSURE_GLOW, FISSURE_GLOW.a * fade), FISSURE_GLOW_WIDTH, true)
		canvas.draw_polyline(local, Color(FISSURE_CORE, FISSURE_CORE.a * fade), FISSURE_CORE_WIDTH, true)
	var radius: float = _visual_radius if _visual_proxy != null else _number("geyser_radius")
	for burst: Dictionary in _bursts:
		var progress: float = 1.0 - float(burst["left"]) / GEYSER_SECONDS
		var color := Color(GEYSER_COLOR, 1.0 - progress)
		var at: Vector2 = burst["at"]
		var center: Vector2 = _tower.to_local(at)
		canvas.draw_circle(center, radius * progress, Color(color, color.a * 0.3))
		canvas.draw_arc(center, radius * progress, 0.0, TAU, GEYSER_POINTS, color, GEYSER_WIDTH, true)


## The fissure while it is visible: geyser radius, fissure points, geyser centres (world), else empty.
func visual_state() -> Array:
	if _fissure_left <= 0.0 or _fissure.size() < 2:
		return []
	var state: Array = [_number("geyser_radius")]
	TowerBehaviour.write_points(state, _fissure)
	TowerBehaviour.write_points(state, PackedVector2Array(_geysers_all))
	return state


## Shows the fissure of [param state] and bursts its geysers one after another.
func apply_visual_state(state: Array) -> void:
	if state.is_empty():
		return
	_visual_radius = float(state[0])
	var read: Array = TowerBehaviour.read_points(state, 1)
	_fissure = read[0]
	var geysers: Array = TowerBehaviour.read_points(state, read[1])
	_pending.clear()
	for point: Vector2 in geysers[0]:
		_pending.append(point)
	_fissure_left = FISSURE_SECONDS
	_step_left = 0.0


## Bursts the geysers due (drawing only) and fades the visuals of a visual instance.
func visual_tick(delta: float) -> bool:
	var busy: bool = _fissure_left > 0.0 or not _bursts.is_empty() or not _pending.is_empty()
	if not _pending.is_empty():
		_step_left -= delta
		while not _pending.is_empty() and _step_left <= 0.0:
			_bursts.append({"at": _pending.pop_front(), "left": GEYSER_SECONDS})
			_step_left += GEYSER_STEP
	_age_visuals(delta)
	return busy


## Opens the fissure toward [param toward] and queues its geysers.
func _open_fissure(toward: Vector2) -> void:
	var origin: Vector2 = _tower.global_position
	var direction: Vector2 = origin.direction_to(toward)
	if direction == Vector2.ZERO:
		direction = Vector2.RIGHT
	_tower.set_facing(direction.angle())
	var end: Vector2 = origin + direction * _tower.attack_range
	var side: Vector2 = direction.orthogonal()
	_fissure = PackedVector2Array()
	_fissure.append(origin)
	for i: int in FISSURE_KINKS:
		var t: float = float(i + 1) / float(FISSURE_KINKS + 1)
		_fissure.append(origin.lerp(end, t) + side * randf_range(-FISSURE_JITTER, FISSURE_JITTER))
	_fissure.append(end)
	_fissure_left = FISSURE_SECONDS
	_pending.clear()
	var count: int = int(_number("geysers"))
	for i: int in count:
		_pending.append(origin.lerp(end, float(i + 1) / float(count)))
	_geysers_all = _pending.duplicate()
	_step_left = 0.0  # The first geyser bursts next frame.
	_tower.queue_redraw()


## One geyser at [param at]: damage, burn, stun and Nexus states on every enemy around.
func _burst(at: Vector2) -> void:
	var limiter: ChainLimiter = _ctx.chain_limiter
	var first: bool = _pending.size() == int(_number("geysers")) - 1
	if not first and limiter != null and not limiter.try_consume(Engine.get_process_frames()):
		_pending.clear()  # Past the cap: the rest are dropped.
		return
	_bursts.append({"at": at, "left": GEYSER_SECONDS})
	var state_factor: float = 1.0 + float(_amp.get("state", 0.0))
	var damage: float = _number("damage") * _ctx.modifiers.damage_multiplier() \
		* (1.0 + float(_amp.get("damage", 0.0))) * _ctx.damage_factor(_record)  # Fondations renforcées.
	var burn_dps: float = _number("burn_dps") * _ctx.damage_factor(_record)
	var burn_duration: float = _number("burn_duration") * state_factor
	var stun: float = _number("stun") * state_factor
	var radius: float = _number("geyser_radius")
	var radius_sq: float = radius * radius
	var hit: Array[Enemy] = []  # A snapshot: a kill cannot disturb the loop below.
	var enemies: Node2D = _ctx.enemies
	for i: int in enemies.get_child_count():
		var enemy := enemies.get_child(i) as Enemy
		if enemy != null and not enemy.is_queued_for_deletion() and enemy.global_position.distance_squared_to(at) <= radius_sq:
			hit.append(enemy)
	for enemy: Enemy in hit:
		if not is_instance_valid(enemy) or enemy.is_queued_for_deletion():
			continue
		_ctx.tower_hit(enemy, damage, &"area", _record)  # Ultimate boost (towers T2d).
		if enemy.is_queued_for_deletion():
			continue
		enemy.apply_burn(burn_duration, burn_dps, _record.id, 1.0, true)
		enemy.stun(stun)
		NexusRules.apply_amp(enemy, _amp)


## Fades the fissure and the geyser rings; redraws while one is visible.
func _age_visuals(delta: float) -> void:
	var visible: bool = _fissure_left > 0.0 or not _bursts.is_empty()
	_fissure_left = maxf(_fissure_left - delta, 0.0)
	for i: int in range(_bursts.size() - 1, -1, -1):
		var left: float = float(_bursts[i]["left"]) - delta
		if left <= 0.0:
			_bursts.remove_at(i)
		else:
			_bursts[i]["left"] = left
	if visible:
		_tower.queue_redraw()  # Also once after the last one ends, to clear it.


## The designated enemy when it is within this tower's range, else null.
func _designated_in_range() -> Enemy:
	if _ctx.designator == null:
		return null
	var designated: Enemy = _ctx.designator.target()
	if designated == null or designated.is_queued_for_deletion():
		return null
	var attack_range: float = _tower.attack_range
	if _tower.global_position.distance_squared_to(designated.global_position) > attack_range * attack_range:
		return null
	return designated


## The living enemy within range nearest to the tower, or null.
func _nearest_in_range() -> Enemy:
	var nearest: Enemy = null
	var nearest_sq: float = _tower.attack_range * _tower.attack_range
	var origin: Vector2 = _tower.global_position
	var enemies: Node2D = _ctx.enemies
	for i: int in enemies.get_child_count():
		var enemy := enemies.get_child(i) as Enemy
		if enemy == null or enemy.is_queued_for_deletion():
			continue
		var distance_sq: float = origin.distance_squared_to(enemy.global_position)
		if distance_sq <= nearest_sq:
			nearest_sq = distance_sq
			nearest = enemy
	return nearest


## Value [param key] of this legendary (required and validated by [constant TowerStats.LEGENDARY_BEHAVIOUR_KEYS]).
func _number(key: String) -> float:
	return float(_def.value(key, _record.branch, _record.level))
