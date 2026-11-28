## A placed tower (story 004, towers T2a): a coloured halo on the ground, the tower
## image on top of it, and a faint ring showing its range. What it does comes from its
## [TowerBehaviour], created from its [TowerDef] in [method setup] and ticked every
## physics frame; the range ring follows [method TowerBehaviour.range_now]. The image is
## a [DirectionalSprite] child, drawn after (so over) the halo, which turns gold once
## the tower has evolved (towers T2b), and pulses in rainbow colours, under a sparkle crown, for a legendary (towers T2d).
class_name Tower
extends Node2D

const RING_COLOR := Color(1.0, 1.0, 1.0, 0.18)
const RING_WIDTH := 2.0
const RING_POINTS := 48
const HALO_FILL_ALPHA := 0.25
const HALO_EDGE_ALPHA := 0.7
const HALO_EDGE_WIDTH := 3.0
## Halo colour of an evolved tower (towers T2b).
const EVOLVED_HALO_COLOR := Color(1.0, 0.82, 0.2)
## Rainbow halo of a legendary (towers T2d): edge segments, hue turns per second, pulse.
const RAINBOW_SEGMENTS := 12
const RAINBOW_ARC_POINTS := 5
const RAINBOW_TURN_SPEED := 0.25
const RAINBOW_PULSE_SPEED := 3.0
const RAINBOW_PULSE_AMOUNT := 0.12
const RAINBOW_SATURATION := 0.75
## Sparkle crown of a legendary (spec §2.3): sparkles turning around the halo, their distance
## (x the body radius), size in pixels, turns per second and twinkle speed.
const SPARKLE_COUNT := 6
const SPARKLE_DISTANCE := 1.45
const SPARKLE_SIZE := 4.0
const SPARKLE_TURN_SPEED := 0.15
const SPARKLE_TWINKLE_SPEED := 5.0
const SPARKLE_WIDTH := 1.5
## Faint outline of a tower boosted by the hero's ultimate (towers T2d): pixels past the body
## radius, alpha and width.
const BOOST_OUTLINE_GAP := 5.0
const BOOST_OUTLINE_ALPHA := 0.55
const BOOST_OUTLINE_WIDTH := 2.5

## Body radius in pixels (placement footprint and halo size).
var radius: float
## Range in pixels.
var attack_range: float
var _halo_color: Color
var _record: TowerRecord
var _drawn_evolved: bool = false
var _legendary: bool = false
var _rainbow_time: float = 0.0
var _sprite: DirectionalSprite
var _behaviour: TowerBehaviour
var _boost_color := Color(0.0, 0.0, 0.0, 0.0)  # Outline of the ultimate boost; transparent = none.


## Sets the tower type [param def], its [param record] (shared, never copied: level and
## branch are read live) and the shared [param ctx], and creates its behaviour. Call
## before adding the tower to the tree.
func setup(def: TowerDef, record: TowerRecord, ctx: TowerBehaviour.TowerContext) -> void:
	radius = def.radius
	_halo_color = def.color
	_record = record
	_drawn_evolved = record.evolved
	_legendary = record.legendary
	_behaviour = TowerBehaviour.create(def.behaviour)
	if _behaviour == null:
		set_physics_process(false)
		return
	_behaviour.setup(self, def, record, ctx)
	attack_range = _behaviour.range_now()


## Gives the tower its image: [param sheet] drawn [param height_px] tall.
func set_visual(sheet: SpriteSheet, height_px: float) -> void:
	if _sprite == null:
		_sprite = DirectionalSprite.new()
		add_child(_sprite)
	_sprite.setup(sheet, height_px, true)
	_sprite.play(&"idle")


## Shows the faint outline of the ultimate boost in [param color] (the hero's), or hides it
## when [param color] is transparent (towers T2d).
func set_boost_outline(color: Color) -> void:
	_boost_color = color
	queue_redraw()


## What this tower does, or [code]null[/code] for an unknown behaviour.
func behaviour() -> TowerBehaviour:
	return _behaviour


## Turns the tower image toward [param angle] (radians, as [method Vector2.angle]).
func set_facing(angle: float) -> void:
	if _sprite != null:
		_sprite.set_facing(angle)


func _physics_process(delta: float) -> void:
	if _behaviour == null:
		return
	if _record != null and _record.evolved != _drawn_evolved:
		_drawn_evolved = _record.evolved
		queue_redraw()  # Golden halo once evolved (towers T2b).
	var current_range: float = _behaviour.range_now()
	if not is_equal_approx(current_range, attack_range):
		attack_range = current_range
		queue_redraw()  # The range ring follows (items, étape 5a).
	if _legendary:
		_rainbow_time += delta
		queue_redraw()  # The rainbow halo turns and pulses (towers T2d).
	_behaviour.physics_tick(delta)


func _draw() -> void:
	if _legendary:
		_draw_rainbow_halo()
	else:
		_draw_halo()
	draw_arc(Vector2.ZERO, attack_range, 0.0, TAU, RING_POINTS, RING_COLOR, RING_WIDTH)
	if _boost_color.a > 0.0:
		draw_arc(Vector2.ZERO, radius + BOOST_OUTLINE_GAP, 0.0, TAU, RING_POINTS, Color(_boost_color, BOOST_OUTLINE_ALPHA), BOOST_OUTLINE_WIDTH, true)
	if _behaviour != null:
		_behaviour.draw(self)


func _draw_halo() -> void:
	var halo: Color = EVOLVED_HALO_COLOR if _drawn_evolved else _halo_color
	var fill := Color(halo, HALO_FILL_ALPHA)
	var edge := Color(halo, HALO_EDGE_ALPHA)
	draw_circle(Vector2.ZERO, radius, fill)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, RING_POINTS, edge, HALO_EDGE_WIDTH, true)


## The halo of a legendary: a pulsing disc whose colour turns, edged by rainbow segments.
func _draw_rainbow_halo() -> void:
	var base_hue: float = fposmod(_rainbow_time * RAINBOW_TURN_SPEED, 1.0)
	var pulse: float = 1.0 + RAINBOW_PULSE_AMOUNT * sin(_rainbow_time * RAINBOW_PULSE_SPEED)
	var halo_radius: float = radius * pulse
	draw_circle(Vector2.ZERO, halo_radius, Color.from_hsv(base_hue, RAINBOW_SATURATION, 1.0, HALO_FILL_ALPHA))
	var step: float = TAU / RAINBOW_SEGMENTS
	for i: int in RAINBOW_SEGMENTS:
		var hue: float = fposmod(base_hue + float(i) / RAINBOW_SEGMENTS, 1.0)
		var color := Color.from_hsv(hue, RAINBOW_SATURATION, 1.0, HALO_EDGE_ALPHA)
		draw_arc(Vector2.ZERO, halo_radius, i * step, (i + 1) * step, RAINBOW_ARC_POINTS, color, HALO_EDGE_WIDTH, true)
	_draw_sparkle_crown(base_hue)


## The sparkle crown of a legendary: small four-point stars turning and twinkling around the halo.
func _draw_sparkle_crown(base_hue: float) -> void:
	var turn: float = _rainbow_time * SPARKLE_TURN_SPEED * TAU
	for i: int in SPARKLE_COUNT:
		var angle: float = turn + TAU * float(i) / SPARKLE_COUNT
		var at: Vector2 = Vector2.from_angle(angle) * radius * SPARKLE_DISTANCE
		var twinkle: float = 0.5 + 0.5 * sin(_rainbow_time * SPARKLE_TWINKLE_SPEED + float(i) * 1.7)
		var size: float = SPARKLE_SIZE * (0.5 + 0.5 * twinkle)
		var hue: float = fposmod(base_hue + float(i) / SPARKLE_COUNT, 1.0)
		var color := Color.from_hsv(hue, 0.4, 1.0, 0.5 + 0.5 * twinkle)
		draw_line(at + Vector2(-size, 0.0), at + Vector2(size, 0.0), color, SPARKLE_WIDTH, true)
		draw_line(at + Vector2(0.0, -size), at + Vector2(0.0, size), color, SPARKLE_WIDTH, true)
