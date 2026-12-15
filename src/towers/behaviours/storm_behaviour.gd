## Tempête électrique, legendary of Orage + Avalanche (towers T2d, spec §2.2 and §2.4): every
## [code]interval[/code] seconds, a bolt of [code]damage[/code] strikes the designated enemy
## when within [code]range[/code], else the nearest one, then bounces [code]jumps[/code] times
## to the nearest enemy not yet struck within [code]jump_range[/code] of the last one (as the
## Tesla, [ChainLightningBehaviour]). Every enemy struck is briefly frozen [code]freeze[/code] s
## ([method Enemy.brief_freeze]). An enemy killed by the bolt throws shards that hop
## [code]shard_hops[/code] times to the nearest living enemy not hit yet by that shard within
## [code]jump_range[/code], [code]shard_damage[/code] each; each shard hop uses one effect of the
## [ChainLimiter] and a shard kill throws no shard. The damage takes the card multiplier, the
## amplifier [code]damage[/code] bonus and the Fondations factor; [code]rate[/code] shortens the
## interval, [code]state[/code] lengthens the freeze and the Nexus states are set on the struck
## enemies. « Surcharge » shortens the interval (a legendary is level 3). Bolt and shards are drawn as neon broken lines for [constant BOLT_SECONDS].
class_name StormBehaviour
extends TowerBehaviour

const BOLT_SECONDS := 0.2
const BOLT_KINKS := 3
const BOLT_JITTER := 9.0
const BOLT_GLOW := Color(0.45, 0.8, 1.0, 0.5)
const BOLT_CORE := Color(0.92, 0.98, 1.0, 0.95)
const BOLT_GLOW_WIDTH := 8.0
const BOLT_CORE_WIDTH := 2.5
const SHARD_COLOR := Color(0.75, 0.95, 1.0, 0.9)
const SHARD_WIDTH := 3.0

var _tower: Tower
var _def: TowerDef
var _record: TowerRecord
var _ctx: TowerBehaviour.TowerContext
var _cooldown := 0.0
var _bolt: PackedVector2Array = PackedVector2Array()  # World points of the last bolt's broken line.
var _shards: Array[PackedVector2Array] = []  # World points of each shard line of the last bolt.
var _bolt_left := 0.0


## See [method TowerBehaviour.setup].
func setup(tower: Tower, def: TowerDef, record: TowerRecord, ctx: TowerBehaviour.TowerContext) -> void:
	_tower = tower
	_def = def
	_record = record
	_ctx = ctx


## Range with the card and item range bonuses.
func range_now() -> float:
	return _number("range") * _ctx.modifiers.tower_range_factor()


## Counts the cooldown and the display down, and fires when an enemy is in range.
func physics_tick(delta: float) -> void:
	if _bolt_left > 0.0:
		_bolt_left -= delta
		_tower.queue_redraw()  # Also once after it ends, to clear it.
	_cooldown = maxf(_cooldown - delta, 0.0)
	if _cooldown > 0.0:
		return
	var target: Enemy = _designated_in_range()
	if target == null:
		target = _nearest_enemy(_tower.global_position, _tower.attack_range, {})
	if target == null:
		return
	var amp: Dictionary = _ctx.amp_at.call(_tower.global_position, _record.id)
	var direction: Vector2 = _tower.global_position.direction_to(target.global_position)
	if direction != Vector2.ZERO:
		_tower.set_facing(direction.angle())
	_strike(target, amp)
	_cooldown = _number("interval") / (1.0 + float(amp["rate"]))
	_cooldown *= _ctx.modifiers.tower_fire_rate_factor()  # Ingénieur (arbre B1): every tower.
	if _record.level >= TowerRecord.MAX_LEVEL:
		_cooldown *= _ctx.modifiers.tier3_fire_rate_factor()  # « Surcharge ».


## The last bolt and its shards as neon broken lines, while they are visible.
func draw(canvas: CanvasItem) -> void:
	if _bolt_left <= 0.0:
		return
	if _bolt.size() >= 2:
		var local: PackedVector2Array = _to_local(_bolt)
		canvas.draw_polyline(local, BOLT_GLOW, BOLT_GLOW_WIDTH, true)
		canvas.draw_polyline(local, BOLT_CORE, BOLT_CORE_WIDTH, true)
	for shard: PackedVector2Array in _shards:
		if shard.size() >= 2:
			canvas.draw_polyline(_to_local(shard), SHARD_COLOR, SHARD_WIDTH, true)


## The bolt and its shards still visible (world points), else empty.
func visual_state() -> Array:
	if _bolt_left <= 0.0 or _bolt.size() < 2:
		return []
	var state: Array = []
	TowerBehaviour.write_points(state, _bolt)
	state.append(_shards.size())
	for shard: PackedVector2Array in _shards:
		TowerBehaviour.write_points(state, shard)
	return state


## Shows the bolt and shards of [param state] for [constant BOLT_SECONDS].
func apply_visual_state(state: Array) -> void:
	var read: Array = TowerBehaviour.read_points(state, 0)
	_bolt = read[0]
	_shards.clear()
	var index: int = read[1]
	var count: int = clampi(int(state[index]), 0, 16) if index < state.size() else 0
	index += 1
	for i: int in count:
		read = TowerBehaviour.read_points(state, index)
		_shards.append(read[0])
		index = read[1]
	_bolt_left = BOLT_SECONDS if _bolt.size() >= 2 else 0.0


## Fades the bolt of a visual instance.
func visual_tick(delta: float) -> bool:
	if _bolt_left <= 0.0:
		return false
	_bolt_left -= delta
	return true


## The bolt from the tower on [param first] and its bounces, then the shards of its kills.
func _strike(first: Enemy, amp: Dictionary) -> void:
	var factor: float = _ctx.modifiers.damage_multiplier() * (1.0 + float(amp["damage"])) \
		* _ctx.damage_factor(_record)  # Fondations renforcées (towers T2c).
	var damage: float = _number("damage") * factor
	var freeze: float = _number("freeze") * (1.0 + float(amp["state"]))
	var jump_range: float = _number("jump_range")
	var strikes_left: int = int(_number("jumps")) + 1
	var struck: Dictionary = {}  # Instance ids of the enemies this bolt hit.
	var kills: Array[Vector2] = []  # Where the bolt killed.
	var from: Vector2 = _tower.global_position
	_bolt = PackedVector2Array()
	_bolt.append(from)
	_shards.clear()
	var enemy: Enemy = first
	while enemy != null and strikes_left > 0:
		strikes_left -= 1
		struck[enemy.get_instance_id()] = true
		var at: Vector2 = enemy.global_position
		_bolt.append_array(_broken_segment(from, at))
		from = at
		_ctx.tower_hit(enemy, damage, &"cannon", _record)  # Ultimate boost (towers T2d).
		if enemy.is_queued_for_deletion():
			kills.append(at)
		else:
			enemy.brief_freeze(freeze)
			NexusRules.apply_amp(enemy, amp)
		if strikes_left > 0:
			enemy = _nearest_enemy(at, jump_range, struck)
	var shard_damage: float = _number("shard_damage") * factor
	var hops: int = int(_number("shard_hops"))
	for kill_at: Vector2 in kills:
		_throw_shard(kill_at, hops, jump_range, shard_damage)
	_bolt_left = BOLT_SECONDS
	_tower.queue_redraw()


## One shard from [param at]: [param hops] hops to the nearest living enemy not hit by it yet
## within [param hop_range], [param damage] each, one [ChainLimiter] effect per hop.
func _throw_shard(at: Vector2, hops: int, hop_range: float, damage: float) -> void:
	var hit: Dictionary = {}
	var line := PackedVector2Array()
	line.append(at)
	var from: Vector2 = at
	for i: int in hops:
		var next: Enemy = _nearest_enemy(from, hop_range, hit)
		if next == null:
			break
		var limiter: ChainLimiter = _ctx.chain_limiter
		if limiter != null and not limiter.try_consume(Engine.get_process_frames()):
			break
		hit[next.get_instance_id()] = true
		var to: Vector2 = next.global_position
		line.append(to)
		_ctx.tower_hit(next, damage, &"area", _record)
		from = to
	if line.size() >= 2:
		_shards.append(line)


## [param points] (world) in the tower's local space.
func _to_local(points: PackedVector2Array) -> PackedVector2Array:
	var local := PackedVector2Array()
	for point: Vector2 in points:
		local.append(_tower.to_local(point))
	return local


## The points of a jagged line from [param from] (left out) to [param to] (included).
func _broken_segment(from: Vector2, to: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	var side: Vector2 = (to - from).orthogonal().normalized()
	for i: int in BOLT_KINKS:
		var t: float = float(i + 1) / float(BOLT_KINKS + 1)
		points.append(from.lerp(to, t) + side * randf_range(-BOLT_JITTER, BOLT_JITTER))
	points.append(to)
	return points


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


## The living enemy nearest to [param at] within [param max_distance] whose instance id
## is not a key of [param skip], or null.
func _nearest_enemy(at: Vector2, max_distance: float, skip: Dictionary) -> Enemy:
	var nearest: Enemy = null
	var nearest_sq: float = max_distance * max_distance
	var enemies: Node2D = _ctx.enemies
	for i: int in enemies.get_child_count():
		var enemy := enemies.get_child(i) as Enemy
		if enemy == null or enemy.is_queued_for_deletion() or skip.has(enemy.get_instance_id()):
			continue
		var distance_sq: float = at.distance_squared_to(enemy.global_position)
		if distance_sq <= nearest_sq:
			nearest_sq = distance_sq
			nearest = enemy
	return nearest


## Value [param key] of this legendary (required and validated by [constant TowerStats.LEGENDARY_BEHAVIOUR_KEYS]).
func _number(key: String) -> float:
	return float(_def.value(key, _record.branch, _record.level))
