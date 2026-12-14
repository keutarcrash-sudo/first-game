## Shooter behaviour, the cannon (story 004, moved from the T1 CannonTower): fires at
## the designated enemy when in range, else at the nearest one, every
## [code]fire_interval[/code] seconds. Its shots are [HeroBullet]s configured from the
## tower values, so they hit through the same contract (physics layer 2,
## [code]take_damage[/code]).
## Towers T1: its [TowerRecord] (level, branch) is read at every shot, so an upgrade acts
## at once. Incendiaire (level 2+): its own burn, tagged with the record id. Perforant:
## shells hit [code]pierce_total[/code] enemies (level 2+), [code]l3_shots[/code] shells spread
## over [code]l3_spread_degrees[/code] at level 3. Level 3 fires faster with « Surcharge ».
## Towers T2a: the amplifier bonuses at the tower ([member TowerBehaviour.TowerContext.amp_at])
## are read at every shot: damage x (1 + damage), interval / (1 + rate), burn duration x (1 + state).
## Towers T2b, Canon de siège (evolved Perforant): shells hit [code]pierce_total[/code] enemies
## (all of them), damage x [code]damage_mult[/code], range and shell reach x [code]range_mult[/code],
## shells drawn [constant SIEGE_SHELL_SCALE] times bigger. Volcan acts at death ([TowerEffects]).
## Towers T2c links, read at every shot ([method TowerBehaviour.TowerContext.link_of]): Barrage,
## interval / (1 + [code]rate_bonus[/code]), multiplied with the other bonuses; Obus chargés,
## every shell hit sends a spark of [code]spark_damage[/code] (x the shell's damage multipliers)
## to the nearest other enemy within [code]spark_range[/code], one [ChainLimiter] effect each,
## drawn as a short line for [constant SPARK_SECONDS].
## Towers T2c relics: Tourelles jumelles doubles every shell of every shot (Perforant level 3:
## 4 shells; Canon de siège: 2 giant shells), the two side by side [constant TWIN_GAP] px apart;
## Fondations renforcées, every damage of the tower (shells, burns, sparks) x
## [method TowerBehaviour.TowerContext.damage_factor].
class_name ShooterBehaviour
extends TowerBehaviour

const INCENDIAIRE := &"incendiaire"
const PERFORANT := &"perforant"
const SIEGE_SHELL_SCALE := 2.0  # Look of the Canon de siège shells: radius x 2 ("obus géants").
const BARRAGE := "barrage"
const OBUS_CHARGES := "obus_charges"
## Seconds a spark line stays visible, and its look.
const SPARK_SECONDS := 0.12
const SPARK_COLOR := Color(1.0, 0.9, 0.3, 0.95)
const SPARK_WIDTH := 2.0
## Tourelles jumelles: pixels between the two shells of a doubled shot (a look, « légèrement écartés »).
const TWIN_GAP := 10.0

var _tower: Tower
var _def: TowerDef
var _record: TowerRecord
var _ctx: TowerBehaviour.TowerContext
var _cooldown := 0.0
var _sparks: Array[Dictionary] = []  # Visible sparks: { "from": Vector2, "to": Vector2 (world), "left": float }.


## See [method TowerBehaviour.setup].
func setup(tower: Tower, def: TowerDef, record: TowerRecord, ctx: TowerBehaviour.TowerContext) -> void:
	_tower = tower
	_def = def
	_record = record
	_ctx = ctx


## Range with the card and item bonuses.
func range_now() -> float:
	var siege_factor: float = _evolution_number("range_mult") if _is_siege() else 1.0
	return _def.range * _ctx.modifiers.tower_range_factor() * siege_factor


## Counts the cooldown down and fires when it is over and an enemy is in range.
func physics_tick(delta: float) -> void:
	if not _sparks.is_empty():
		_tick_sparks(delta)
	_cooldown = maxf(_cooldown - delta, 0.0)
	if _cooldown > 0.0:
		return
	var target: Enemy = _designated_in_range()
	if target == null:
		target = _find_nearest_enemy()
	if target == null:
		return
	var amp: Dictionary = _ctx.amp_at.call(_tower.global_position, _record.id)
	_fire(target, amp)
	_cooldown = _number("fire_interval") * _ctx.modifiers.cannon_interval_factor() / (1.0 + float(amp["rate"]))
	var barrage: Dictionary = _ctx.link_of(_record, BARRAGE)
	if not barrage.is_empty():
		_cooldown /= 1.0 + float(barrage["rate_bonus"])  # Barrage (towers T2c).
	_cooldown *= _ctx.modifiers.tower_fire_rate_factor()  # Ingénieur (arbre B1): every tower.
	if _record.level >= TowerRecord.MAX_LEVEL:
		_cooldown *= _ctx.modifiers.tier3_fire_rate_factor()  # « Surcharge ».


## The visible sparks (Obus chargés) as short lines.
func draw(canvas: CanvasItem) -> void:
	for spark: Dictionary in _sparks:
		var from: Vector2 = _tower.to_local(spark["from"] as Vector2)
		var to: Vector2 = _tower.to_local(spark["to"] as Vector2)
		canvas.draw_line(from, to, SPARK_COLOR, SPARK_WIDTH, true)


## The sparks still visible: count then from/to world points, else empty.
func visual_state() -> Array:
	if _sparks.is_empty():
		return []
	var state: Array = [_sparks.size()]
	for spark: Dictionary in _sparks:
		var from: Vector2 = spark["from"]
		var to: Vector2 = spark["to"]
		state.append_array([from.x, from.y, to.x, to.y])
	return state


## Shows the sparks of [param state] for [constant SPARK_SECONDS].
func apply_visual_state(state: Array) -> void:
	_sparks.clear()
	if state.is_empty():
		return
	var count: int = clampi(int(state[0]), 0, 16)
	for i: int in count:
		var at: int = 1 + i * 4
		if at + 4 > state.size():
			break
		_sparks.append({"from": Vector2(float(state[at]), float(state[at + 1])), "to": Vector2(float(state[at + 2]), float(state[at + 3])), "left": SPARK_SECONDS})


## Fades the sparks of a visual instance.
func visual_tick(delta: float) -> bool:
	if _sparks.is_empty():
		return false
	_tick_sparks(delta)
	return true


## Counts the spark lines down, drops the ended ones and redraws (also once after the last).
func _tick_sparks(delta: float) -> void:
	var kept: Array[Dictionary] = []
	for spark: Dictionary in _sparks:
		var left: float = float(spark["left"]) - delta
		if left > 0.0:
			spark["left"] = left
			kept.append(spark)
	_sparks = kept
	_tower.queue_redraw()


## Obus chargés: a spark of [param damage] from the enemy hit at [param from] (instance id
## [param hit_id], left out) to the nearest other living enemy within [param spark_range],
## if the [ChainLimiter] allows one more effect this frame. A tower hit ([code]by_tower[/code]).
func _spark(from: Vector2, hit_id: int, damage: float, spark_range: float) -> void:
	if not is_instance_valid(_tower):
		return
	var target: Enemy = _nearest_other(from, spark_range, hit_id)
	if target == null:
		return
	var limiter: ChainLimiter = _ctx.chain_limiter
	if limiter != null and not limiter.try_consume(Engine.get_process_frames()):
		return
	var to: Vector2 = target.global_position
	_ctx.tower_hit(target, damage, &"cannon", _record)  # Ultimate boost (towers T2d).
	_sparks.append({"from": from, "to": to, "left": SPARK_SECONDS})
	_tower.queue_redraw()


## The living enemy nearest to [param at] within [param max_distance] whose instance id is
## not [param skip_id], or null.
func _nearest_other(at: Vector2, max_distance: float, skip_id: int) -> Enemy:
	var nearest: Enemy = null
	var nearest_sq: float = max_distance * max_distance
	var enemies: Node2D = _ctx.enemies
	for i: int in enemies.get_child_count():
		var enemy := enemies.get_child(i) as Enemy
		if enemy == null or enemy.is_queued_for_deletion() or enemy.get_instance_id() == skip_id:
			continue
		var distance_sq: float = at.distance_squared_to(enemy.global_position)
		if distance_sq <= nearest_sq:
			nearest_sq = distance_sq
			nearest = enemy
	return nearest


## The designated enemy when it is within this tower's range, else null.
func _designated_in_range() -> Enemy:
	var designated: Enemy = _ctx.designator.target()
	if designated == null:
		return null
	var attack_range: float = _tower.attack_range
	if _tower.global_position.distance_squared_to(designated.global_position) > attack_range * attack_range:
		return null
	return designated


func _find_nearest_enemy() -> Enemy:
	var nearest: Enemy = null
	var nearest_sq: float = _tower.attack_range * _tower.attack_range
	var enemies: Node2D = _ctx.enemies
	for i: int in enemies.get_child_count():
		var enemy := enemies.get_child(i) as Enemy
		if enemy == null or enemy.is_queued_for_deletion():
			continue
		var distance_sq: float = _tower.global_position.distance_squared_to(enemy.global_position)
		if distance_sq <= nearest_sq:
			nearest_sq = distance_sq
			nearest = enemy
	return nearest


## Fires at [param target] with the amplifier bonuses [param amp].
func _fire(target: Enemy, amp: Dictionary) -> void:
	var direction: Vector2 = _tower.global_position.direction_to(target.global_position)
	if direction == Vector2.ZERO:  # An enemy walking over the tower.
		direction = Vector2.RIGHT
	_tower.set_facing(direction.angle())
	var branch: StringName = _record.branch if _record.level >= 2 else &""
	var shots: int = 1
	var spread: float = 0.0
	if branch == PERFORANT and _record.level >= TowerRecord.MAX_LEVEL:
		shots = maxi(int(_branch_number(PERFORANT, "l3_shots")), 1)
		spread = deg_to_rad(_branch_number(PERFORANT, "l3_spread_degrees"))
	var twin: bool = _ctx.modifiers.twin_turrets()  # Tourelles jumelles (towers T2c).
	for i: int in shots:
		# Spread evenly around the aim: 2 shells of 8 degrees = -4 and +4.
		var offset: float = 0.0 if shots == 1 else spread * (float(i) / float(shots - 1) - 0.5)
		var shell_direction: Vector2 = direction.rotated(offset)
		if twin:
			var side: Vector2 = shell_direction.orthogonal() * (TWIN_GAP * 0.5)
			_fire_shell(shell_direction, branch, amp, side)
			_fire_shell(shell_direction, branch, amp, -side)
		else:
			_fire_shell(shell_direction, branch, amp, Vector2.ZERO)


## One shell along [param direction], set up for this tower's [param branch] (&"" below level 2),
## its damage x (1 + damage) and its burn duration x (1 + state) of the amplifier bonuses [param amp],
## launched [param side] pixels from the tower centre (Tourelles jumelles).
func _fire_shell(direction: Vector2, branch: StringName, amp: Dictionary, side: Vector2) -> void:
	var modifiers: PlayerModifiers = _ctx.modifiers
	var state_factor: float = 1.0 + float(amp["state"])  # Catalyseur.
	var siege: bool = _is_siege()
	var path_factor: float = _ctx.damage_factor(_record)  # Fondations renforcées.
	var damage_factor: float = modifiers.damage_multiplier() * (1.0 + float(amp["damage"])) * path_factor
	var damage: float = _number("damage") * damage_factor
	var max_range: float = _number("bullet_max_range")
	var radius: float = _number("bullet_radius")
	if siege:
		damage *= _evolution_number("damage_mult")
		max_range *= _evolution_number("range_mult")
		radius *= SIEGE_SHELL_SCALE
	var bullet := HeroBullet.new()
	bullet.configure(damage, _number("bullet_speed"), max_range, radius, direction, _ctx.arena_rect)
	bullet.set_proc_source(&"cannon", _ctx.rules)
	bullet.set_ult_boost(_ctx.ult_effect.bind(_record))  # Ultimate boost, read at each hit (towers T2d).
	if branch == INCENDIAIRE:
		# The branch's own burn; « Munitions incendiaires » makes it last longer.
		var duration: float = _branch_number(INCENDIAIRE, "burn_duration")
		if modifiers.burn_duration() > 0.0:
			duration *= _branch_number(INCENDIAIRE, "card_duration_mult")
		bullet.set_burn(duration * state_factor, _branch_number(INCENDIAIRE, "burn_dps") * path_factor, _record.id)
	else:
		bullet.set_burn(modifiers.burn_duration() * state_factor, modifiers.burn_damage_per_second() * path_factor, _record.id)
	if siege:
		bullet.set_pierce(int(_evolution_number("pierce_total")))
	elif branch == PERFORANT:
		bullet.set_pierce(int(_branch_number(PERFORANT, "pierce_total")))
	var charged: Dictionary = _ctx.link_of(_record, OBUS_CHARGES)
	if not charged.is_empty():
		bullet.set_on_enemy_hit(_spark.bind(float(charged["spark_damage"]) * damage_factor, float(charged["spark_range"])))
	var shared: Variant = amp.get("shared")
	if shared is Array:
		bullet.set_shared_states(shared as Array)  # Nexus (towers T2b).
	_ctx.bullets.add_child(bullet)
	bullet.global_position = _tower.global_position + side


## Base value [param key] of the tower (required and validated by [constant TowerStats.BEHAVIOUR_KEYS]).
func _number(key: String) -> float:
	return float(_def.values[key])


## Number [param key] of branch [param branch] (required and validated by [constant TowerStats.BRANCH_KEYS]).
func _branch_number(branch: StringName, key: String) -> float:
	return float(_def.branch_value(branch, key))


## True for a Canon de siège: an evolved level 3 Perforant cannon (towers T2b).
func _is_siege() -> bool:
	return _record.evolved and _record.level >= TowerRecord.MAX_LEVEL and _record.branch == PERFORANT


## Number [param key] of the Perforant evolution (required and validated by [constant TowerStats.EVOLUTION_KEYS]).
func _evolution_number(key: String) -> float:
	return float(_def.value(key, PERFORANT, _record.level, true))
