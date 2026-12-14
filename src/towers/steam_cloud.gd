## Steam cloud of the Vapeur link (towers T2c, frost and flamethrower neighbours): for its
## lifetime, every physics frame, asks each enemy within its radius to be slowed to its speed
## factor ([method Enemy.apply_slow]: the enemy drops the slow by itself once no one refreshes
## it) and makes it wet for the wet seconds ([method Enemy.apply_wet], refreshed while inside).
## It deals no damage. Drawn as a pale disc fading out. Frees itself at the end of its lifetime
## or as soon as the phase leaves COMBAT. Place it in the ground layer.
class_name SteamCloud
extends Node2D

const FILL_COLOR := Color(0.85, 0.95, 1.0, 0.35)
const EDGE_COLOR := Color(0.75, 0.91, 1.0, 0.7)
const EDGE_WIDTH := 2.0
const ARC_POINTS := 40

var _radius := 0.0
var _duration := 0.0
var _slow := 1.0
var _wet := 0.0
var _state: GameState
var _enemies: Node2D
var _time := 0.0


## Cloud of [param radius] pixels lasting [param duration] seconds, slowing to
## [param slow_factor] (0.7 = 30 % slower) and wetting for [param wet_seconds] the enemies
## under [param enemies]; it vanishes when [param state]'s phase is not COMBAT ([param state]
## may be null). Call before adding to the tree, then set global_position.
func setup(radius: float, duration: float, slow_factor: float, wet_seconds: float, state: GameState, enemies: Node2D) -> void:
	_radius = radius
	_duration = duration
	_slow = slow_factor
	_wet = wet_seconds
	_state = state
	_enemies = enemies


func _physics_process(delta: float) -> void:
	if (_state != null and _state.phase != GameState.Phase.COMBAT) or not is_instance_valid(_enemies):
		queue_free()
		return
	_time += delta
	if _time >= _duration:
		queue_free()
		return
	var radius_sq: float = _radius * _radius
	for i: int in _enemies.get_child_count():
		var enemy := _enemies.get_child(i) as Enemy
		if enemy != null and not enemy.is_queued_for_deletion() and enemy.global_position.distance_squared_to(global_position) <= radius_sq:
			enemy.apply_slow(_slow)
			if _wet > 0.0:
				enemy.apply_wet(_wet)
	queue_redraw()


func _draw() -> void:
	var fade: float = 1.0 if _duration <= 0.0 else clampf(1.0 - _time / _duration, 0.0, 1.0)
	draw_circle(Vector2.ZERO, _radius, Color(FILL_COLOR, FILL_COLOR.a * fade))
	draw_arc(Vector2.ZERO, _radius, 0.0, TAU, ARC_POINTS, Color(EDGE_COLOR, EDGE_COLOR.a * fade), EDGE_WIDTH, true)


## Coop host: what [method spawn_visual] needs (global x, y, radius, duration).
func fx_params() -> Array:
	return [global_position.x, global_position.y, _radius, _duration]


## Coop guest: a visual-only copy under [param parent]; [param empty_enemies] has no child, so it
## never affects anyone. Null on bad [param params].
static func spawn_visual(parent: Node, params: Array, empty_enemies: Node2D) -> Node2D:
	if not FxCodec.numbers(params, 4):
		return null
	var zone := SteamCloud.new()
	zone.setup(float(params[2]), float(params[3]), 1.0, 0.0, null, empty_enemies)
	return FxCodec.place(parent, zone, Vector2(float(params[0]), float(params[1])))
