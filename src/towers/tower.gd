## A placed tower (story 004, towers T2a): a coloured halo on the ground, the tower
## image on top of it, and a faint ring showing its range. What it does comes from its
## [TowerBehaviour], created from its [TowerDef] in [method setup] and ticked every
## physics frame; the range ring follows [method TowerBehaviour.range_now]. The image is
## a [DirectionalSprite] child, drawn after (so over) the halo, which turns gold once
## the tower has evolved (towers T2b), and pulses in rainbow colours, under a sparkle crown, for a legendary (towers T2d).
## Towers T3: the tower holds a [TowerHealth] from [method setup] (full life at each placement,
## dropped with the node at the end of the wave). Hits come through [method take_tower_damage];
## at 0 HP it is a wreck: its behaviour is no longer ticked nor drawn (what it already launched
## finishes on its own), its image and halo turn grey, and the hero given by [method set_revive]
## revives it by staying near its centre. Drawn in code: a life bar above it while damaged, a
## red flash on each hit and a progress ring around a wreck being revived.
class_name Tower
extends Node2D

## Emitted on each hit that removes life (also the one that wrecks the tower).
signal hit
## Emitted when the tower falls to 0 HP and becomes a wreck.
signal wrecked
## Emitted when the hero has revived the wreck (it stands again).
signal revived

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
## Wreck look (towers T3): image multiplied by this grey, halo drawn in this grey.
const WRECK_TINT := Color(0.38, 0.38, 0.42)
const WRECK_HALO_COLOR := Color(0.5, 0.5, 0.55)
## Hit flash (towers T3): image tint and halo overlay colour while the flash lasts.
const HIT_FLASH_TINT := Color(1.0, 0.35, 0.35)
const HIT_FLASH_COLOR := Color(1.0, 0.15, 0.2, 0.55)
## Life bar above a damaged tower (towers T3): size, gap above the image, outline and colours
## (the fill goes from LOW at 0 to FULL at full life).
const LIFE_BAR_WIDTH := 44.0
const LIFE_BAR_HEIGHT := 6.0
const LIFE_BAR_GAP := 6.0
const LIFE_BAR_OUTLINE := 2.0
const LIFE_BAR_BACK := Color(0.05, 0.05, 0.1, 0.85)
const LIFE_BAR_EDGE := Color(0.0, 0.0, 0.0, 1.0)
const LIFE_BAR_LOW := Color(1.0, 0.2, 0.3)
const LIFE_BAR_FULL := Color(0.25, 1.0, 0.45)
## Revive ring around a wreck (towers T3): pixels past the body radius, widths and colours.
const REVIVE_RING_GAP := 9.0
const REVIVE_RING_WIDTH := 4.0
const REVIVE_RING_BACK := Color(1.0, 1.0, 1.0, 0.15)
const REVIVE_RING_COLOR := Color(0.3, 1.0, 0.95, 0.95)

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
var _stats: TowerStats  # Max HP per record and hit flash (towers T3); from the ctx of setup.
var _health: TowerHealth  # Null without stats: the tower then never takes damage.
var _modifiers: PlayerModifiers  # From the ctx of setup: tower_hp_factor (arbre B1); null = factor 1.
var _roster: HeroRoster  # Revives the wreck (set_revive); null = no revive.
var _revive_radius: float = 0.0
var _revive_time: float = 0.0
var _revive_fraction: float = 0.0
var _flash_left: float = 0.0  # Seconds of red hit flash left.
var _since_hit: float = INF  # Seconds since the last hit; INF = never hit.
var _drawn_progress: float = 0.0  # Revive progress last drawn (the ring is redrawn while it moves).
var _height_px: float = 0.0  # Height of the image (the life bar sits above it).


## Sets the tower type [param def], its [param record] (shared, never copied: level and
## branch are read live) and the shared [param ctx], and creates its behaviour. Towers T3: also
## creates its life at full, [method TowerStats.max_hp_for] of [param record], and takes the hit
## flash duration, both from [member TowerBehaviour.TowerContext.stats]. Call before adding the
## tower to the tree.
func setup(def: TowerDef, record: TowerRecord, ctx: TowerBehaviour.TowerContext) -> void:
	radius = def.radius
	_halo_color = def.color
	_record = record
	_drawn_evolved = record.evolved
	_legendary = record.legendary
	if ctx != null and ctx.stats != null:
		_stats = ctx.stats
		_modifiers = ctx.modifiers
		_health = TowerHealth.new(_max_hp())
	_behaviour = TowerBehaviour.create(def.behaviour)
	if _behaviour == null:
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
	_height_px = height_px
	_apply_tint()


## Gives the tower the [param roster] whose heroes revive it once wrecked (towers T3): one hero must stay
## within [param revive_radius] pixels of its centre for [param revive_time] seconds without a
## break; it then stands again with [param revive_fraction] of its maximum HP (the
## [member TowerStats.revive_radius], [member TowerStats.revive_time] and
## [member TowerStats.revive_fraction] values). Called by the [TowerPlacer] at the placement.
func set_revive(roster: HeroRoster, revive_radius: float, revive_time: float, revive_fraction: float) -> void:
	_roster = roster
	_revive_radius = revive_radius
	_revive_time = revive_time
	_revive_fraction = revive_fraction


## Removes [param amount] hit points (towers T3, a saboteur's strike): emits [signal hit] and
## flashes red; the hit that brings it to 0 also emits [signal wrecked]. Nothing on a wreck or
## for an amount of 0 or less.
func take_tower_damage(amount: float) -> void:
	if _health == null or _health.is_wrecked() or amount <= 0.0:
		return
	var wrecking: bool = _health.take_hit(amount)
	_since_hit = 0.0
	_flash_left = _stats.hit_flash
	_apply_tint()
	queue_redraw()
	hit.emit()
	if wrecking:
		_drawn_progress = 0.0
		wrecked.emit()


## True while the tower is a wreck (0 HP): it does nothing until revived.
func is_wrecked() -> bool:
	return _health != null and _health.is_wrecked()


## Seconds since the tower was last hit, or [constant @GDScript.INF] if it never was.
func seconds_since_hit() -> float:
	return _since_hit


## Shows the faint outline of the ultimate boost in [param color] (the hero's), or hides it
## when [param color] is transparent (towers T2d).
func set_boost_outline(color: Color) -> void:
	_boost_color = color
	queue_redraw()


## The record this tower was built from (null before [method setup]).
func record() -> TowerRecord:
	return _record


## Hit points as a fraction of the maximum, 1 without life (coop snapshot).
func life_fraction() -> float:
	return 1.0 if _health == null else _health.fraction()


## What this tower does, or [code]null[/code] for an unknown behaviour.
func behaviour() -> TowerBehaviour:
	return _behaviour


## Turns the tower image toward [param angle] (radians, as [method Vector2.angle]).
func set_facing(angle: float) -> void:
	if _sprite != null:
		_sprite.set_facing(angle)


## Maximum hit points of this tower: [method TowerStats.max_hp_for] of its record times
## [method PlayerModifiers.tower_hp_factor] (Bastion, Gardien, arbre B1).
func _max_hp() -> float:
	var factor: float = 1.0 if _modifiers == null else _modifiers.tower_hp_factor()
	return _stats.max_hp_for(_record) * factor


func _physics_process(delta: float) -> void:
	if _record != null and _record.evolved != _drawn_evolved:
		_drawn_evolved = _record.evolved
		if _health != null:
			_health.set_max_hp(_max_hp())  # F5 in COMBAT: keeps the fraction (towers T3).
		queue_redraw()  # Golden halo once evolved (towers T2b).
	_tick_health(delta)
	if _behaviour == null:
		return
	var current_range: float = _behaviour.range_now()
	if not is_equal_approx(current_range, attack_range):
		attack_range = current_range
		queue_redraw()  # The range ring follows (items, étape 5a).
	if is_wrecked():
		return  # A wreck does nothing; what it already launched lives on its own (towers T3).
	if _legendary:
		_rainbow_time += delta
		queue_redraw()  # The rainbow halo turns and pulses (towers T2d).
	_behaviour.physics_tick(delta)


## Hit clock, red flash and the hero's revive of a wreck (towers T3).
func _tick_health(delta: float) -> void:
	if _health == null:
		return
	_since_hit += delta
	if _flash_left > 0.0:
		_flash_left = maxf(_flash_left - delta, 0.0)
		if _flash_left <= 0.0:
			_apply_tint()
		queue_redraw()
	if not _health.is_wrecked():
		return
	var hero_near := false
	if _roster != null:
		for hero: Hero in _roster.all():
			if hero.global_position.distance_to(global_position) <= _revive_radius:
				hero_near = true
				break
	if _health.tick_revive(hero_near, delta, _revive_time, _revive_fraction):
		_drawn_progress = 0.0
		_apply_tint()
		queue_redraw()
		revived.emit()
		return
	var progress: float = _health.revive_progress()
	if not is_equal_approx(progress, _drawn_progress):
		_drawn_progress = progress
		queue_redraw()  # The revive ring fills (or empties when the hero leaves).


## Image colour: red while the hit flash lasts, grey for a wreck, else untouched.
func _apply_tint() -> void:
	if _sprite == null:
		return
	if _flash_left > 0.0:
		_sprite.tint = HIT_FLASH_TINT
	elif is_wrecked():
		_sprite.tint = WRECK_TINT
	else:
		_sprite.tint = Color.WHITE


func _draw() -> void:
	var wreck: bool = is_wrecked()
	if _legendary and not wreck:
		_draw_rainbow_halo()
	else:
		_draw_halo()
	if _flash_left > 0.0:
		draw_circle(Vector2.ZERO, radius, HIT_FLASH_COLOR)
	if wreck:
		_draw_revive_ring()
		return  # No range ring, boost outline or behaviour drawing on a wreck (towers T3).
	draw_arc(Vector2.ZERO, attack_range, 0.0, TAU, RING_POINTS, RING_COLOR, RING_WIDTH)
	if _boost_color.a > 0.0:
		draw_arc(Vector2.ZERO, radius + BOOST_OUTLINE_GAP, 0.0, TAU, RING_POINTS, Color(_boost_color, BOOST_OUTLINE_ALPHA), BOOST_OUTLINE_WIDTH, true)
	if _behaviour != null:
		_behaviour.draw(self)
	if _health != null and _health.is_damaged():
		_draw_life_bar()


## Life bar of a damaged tower, above its image (towers T3): dark back, black comic outline,
## fill from red to green with the life left.
func _draw_life_bar() -> void:
	var top: float = -maxf(radius, _height_px * 0.5) - LIFE_BAR_GAP - LIFE_BAR_HEIGHT
	var back := Rect2(-LIFE_BAR_WIDTH * 0.5, top, LIFE_BAR_WIDTH, LIFE_BAR_HEIGHT)
	var life: float = _health.fraction()
	draw_rect(back.grow(LIFE_BAR_OUTLINE), LIFE_BAR_EDGE)
	draw_rect(back, LIFE_BAR_BACK)
	if life > 0.0:
		draw_rect(Rect2(back.position, Vector2(back.size.x * life, back.size.y)), LIFE_BAR_LOW.lerp(LIFE_BAR_FULL, life))


## Revive ring around a wreck while the hero revives it (towers T3): a faint full circle and
## a bright arc that fills clockwise from the top.
func _draw_revive_ring() -> void:
	var progress: float = _health.revive_progress() if _health != null else 0.0
	if progress <= 0.0:
		return
	var ring_radius: float = radius + REVIVE_RING_GAP
	draw_arc(Vector2.ZERO, ring_radius, 0.0, TAU, RING_POINTS, REVIVE_RING_BACK, REVIVE_RING_WIDTH, true)
	var start: float = -PI * 0.5
	var points: int = maxi(2, int(ceil(RING_POINTS * progress)) + 1)
	draw_arc(Vector2.ZERO, ring_radius, start, start + TAU * progress, points, REVIVE_RING_COLOR, REVIVE_RING_WIDTH, true)


func _draw_halo() -> void:
	var halo: Color = EVOLVED_HALO_COLOR if _drawn_evolved else _halo_color
	if is_wrecked():
		halo = WRECK_HALO_COLOR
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
