## Choc thermique, legendary of Volcan + Cœur de l'hiver (towers T2d, spec §2.2 and §2.4):
## every [code]tick[/code] seconds, every living enemy within [code]radius_aura[/code] is set
## burning ([code]burn_dps[/code] for [code]burn_duration[/code] s, this tower as burner) and
## briefly frozen [code]freeze[/code] s ([method Enemy.brief_freeze], which never arms the
## refreeze cooldown). The death blast of an enemy both burning and frozen in the aura is done
## by [TowerEffects]. The amplifier bonuses are read at every tick: [code]state[/code] lengthens
## the burn and the freeze, [code]rate[/code] shortens the tick, as « Surcharge » does; the
## Nexus states are set at every tick. The burn dps takes the
## Fondations factor (as the flamethrower burn). A shock ring spreads over the aura at each tick
## that touched an enemy.
class_name ThermalShockBehaviour
extends TowerBehaviour

const RING_COLOR := Color(1.0, 0.6, 0.9, 0.9)
const RING_WIDTH := 4.0
const RING_SECONDS := 0.4
const RING_POINTS := 48

var _tower: Tower
var _def: TowerDef
var _record: TowerRecord
var _ctx: TowerBehaviour.TowerContext
var _tick_left := 0.0
var _ring_left := 0.0
var _rings := 0  # Rings sent so far: makes two rings of the same size differ for the guests.


## See [method TowerBehaviour.setup].
func setup(tower: Tower, def: TowerDef, record: TowerRecord, ctx: TowerBehaviour.TowerContext) -> void:
	_tower = tower
	_def = def
	_record = record
	_ctx = ctx


## The aura radius with the card and item range bonuses.
func range_now() -> float:
	return _number("radius_aura") * _ctx.modifiers.tower_range_factor()


## Counts the tick down and, when due, burns and freezes the enemies in the aura.
func physics_tick(delta: float) -> void:
	if _ring_left > 0.0:
		_ring_left = maxf(_ring_left - delta, 0.0)
		_tower.queue_redraw()
	_tick_left = maxf(_tick_left - delta, 0.0)
	if _tick_left > 0.0:
		return
	var amp: Dictionary = _ctx.amp_at.call(_tower.global_position, _record.id)
	var state_factor: float = 1.0 + float(amp["state"])
	var burn_dps: float = _number("burn_dps") * _ctx.damage_factor(_record)  # Fondations renforcées.
	var burn_duration: float = _number("burn_duration") * state_factor
	var freeze: float = _number("freeze") * state_factor
	var origin: Vector2 = _tower.global_position
	var range_sq: float = _tower.attack_range * _tower.attack_range
	var touched := false
	var enemies: Node2D = _ctx.enemies
	for i: int in enemies.get_child_count():
		var enemy := enemies.get_child(i) as Enemy
		if enemy == null or enemy.is_queued_for_deletion() or origin.distance_squared_to(enemy.global_position) > range_sq:
			continue
		enemy.apply_burn(burn_duration, burn_dps, _record.id, 1.0, true)
		enemy.brief_freeze(freeze)
		NexusRules.apply_amp(enemy, amp)  # Nexus (towers T2b); once per tick.
		touched = true
	if not touched:
		return  # Due again next frame: the first enemy to enter is hit at once.
	_tick_left = _number("tick") / (1.0 + float(amp["rate"]))
	_tick_left *= _ctx.modifiers.tower_fire_rate_factor()  # Ingénieur (arbre B1): every tower.
	if _record.level >= TowerRecord.MAX_LEVEL:
		_tick_left *= _ctx.modifiers.tier3_fire_rate_factor()  # « Surcharge ».
	_ring_left = RING_SECONDS
	_rings += 1


## The ring while it is visible: its reach and its number, else empty.
func visual_state() -> Array:
	if _ring_left <= 0.0:
		return []
	return [_tower.attack_range, _rings]


## Shows a new ring of [param state].
func apply_visual_state(state: Array) -> void:
	if state.size() < 2:
		return
	_tower.attack_range = float(state[0])
	_ring_left = RING_SECONDS


## Fades the ring of a visual instance.
func visual_tick(delta: float) -> bool:
	if _ring_left <= 0.0:
		return false
	_ring_left = maxf(_ring_left - delta, 0.0)
	return true


## The shock ring of the last tick, growing to the aura edge, while it is visible.
func draw(canvas: CanvasItem) -> void:
	if _ring_left <= 0.0:
		return
	var progress: float = 1.0 - _ring_left / RING_SECONDS
	var color := Color(RING_COLOR, RING_COLOR.a * (1.0 - progress))
	canvas.draw_arc(Vector2.ZERO, _tower.attack_range * progress, 0.0, TAU, RING_POINTS, color, RING_WIDTH, true)


## Value [param key] of this legendary (required and validated by [constant TowerStats.LEGENDARY_BEHAVIOUR_KEYS]).
func _number(key: String) -> float:
	return float(_def.value(key, _record.branch, _record.level))
