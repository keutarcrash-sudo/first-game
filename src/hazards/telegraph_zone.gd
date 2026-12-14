## Announced attack (étape 4, spec §6.3): a translucent circle on the ground (red by default,
## cyan for a friendly shot such as the mortar's, towers T2a) that
## fills from the centre to the edge over [code]duration[/code] seconds, then emits
## [signal impacted] and frees itself. The owner of the attack decides what the impact
## does (damage, flash, onomatopoeia) by listening to the signal. The zone frees itself
## without impacting when the phase leaves COMBAT or when [method cancel] is called.
## Place it in a layer drawn above the decor and below the characters.
class_name TelegraphZone
extends Node2D

## Emitted once when the announcement completes, with the global centre of the zone.
signal impacted(center: Vector2)

const OUTLINE_COLOR := Color(1.0, 0.25, 0.35)  # Default colour: an enemy attack.
const FILL_ALPHA := 0.25  # The fill is the outline colour at this opacity.
const BACK_OUTLINE_COLOR := Color(0.0, 0.0, 0.0)
const OUTLINE_WIDTH := 3.0
const BACK_OUTLINE_WIDTH := 5.0
const ARC_POINTS := 48

var _radius := 0.0
var _duration := 0.0
var _time := 0.0
var _state: GameState
var _follow: Node2D
var _done := false
var _color := OUTLINE_COLOR


## True when a body of [param body_radius] at [param body_pos] touches the disc of
## [param radius] around [param center] (edge included).
static func hits_body(center: Vector2, radius: float, body_pos: Vector2, body_radius: float) -> bool:
	return center.distance_to(body_pos) <= radius + body_radius


## True when [param point] lies inside the disc of [param radius] around [param center] (edge included).
static func hits_point(center: Vector2, radius: float, point: Vector2) -> bool:
	return center.distance_to(point) <= radius


## Configures the zone: disc of [param radius] pixels announced for [param duration]
## seconds. It frees itself without impact as soon as [param state]'s phase is not COMBAT.
## If [param follow] is given, the zone follows its global position while that node is
## valid; once it is gone the zone stays at its last position. [param color] is the outline
## colour (the fill uses it translucent); the default red marks an enemy attack. Call before
## adding to the tree, then set global_position (unless following).
func setup(radius: float, duration: float, state: GameState, follow: Node2D = null, color: Color = OUTLINE_COLOR) -> void:
	_radius = radius
	_duration = duration
	_state = state
	_follow = follow
	_color = color


## Radius of the announced disc in pixels (coop host).
func radius() -> float:
	return _radius


## Announcement duration in seconds (coop host).
func duration() -> float:
	return _duration


## The node the zone follows, or null (coop host).
func follow_target() -> Node2D:
	return _follow


## Outline colour of the zone (coop host: only the default red enemy attacks are sent).
func color() -> Color:
	return _color


## Frees the zone without emitting [signal impacted].
func cancel() -> void:
	_done = true
	queue_free()


func _physics_process(delta: float) -> void:
	if _done:
		return
	if _state != null and _state.phase != GameState.Phase.COMBAT:
		cancel()
		return
	if _follow != null and is_instance_valid(_follow) and not _follow.is_queued_for_deletion():
		global_position = _follow.global_position
	_time += delta
	queue_redraw()
	if _time >= _duration:
		_done = true
		impacted.emit(global_position)
		queue_free()


func _draw() -> void:
	var progress: float = 1.0 if _duration <= 0.0 else clampf(_time / _duration, 0.0, 1.0)
	draw_circle(Vector2.ZERO, _radius * progress, Color(_color, FILL_ALPHA))
	draw_arc(Vector2.ZERO, _radius, 0.0, TAU, ARC_POINTS, BACK_OUTLINE_COLOR, BACK_OUTLINE_WIDTH)
	draw_arc(Vector2.ZERO, _radius, 0.0, TAU, ARC_POINTS, _color, OUTLINE_WIDTH)


## Coop host: what [method spawn_visual] needs, for the friendly (cyan) zones (global x, y, radius,
## duration, colour). The red enemy zones travel as [code]zone_started[/code] events.
func fx_params() -> Array:
	return [global_position.x, global_position.y, _radius, _duration, _color]


## Coop guest: a visual-only zone under [param parent]. Null on bad [param params].
static func spawn_visual(parent: Node, params: Array, _empty_enemies: Node2D) -> Node2D:
	if not FxCodec.numbers(params, 4) or params.size() < 5 or not (params[4] is Color):
		return null
	var zone := TelegraphZone.new()
	zone.setup(float(params[2]), float(params[3]), null, null, params[4])
	return FxCodec.place(parent, zone, Vector2(float(params[0]), float(params[1])))
