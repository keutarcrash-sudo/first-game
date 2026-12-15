## Enemy (story 002): walks straight to the crystal, wherever it is now. Sits on physics layer 2
## ("enemies") so hero bullets hit it, and implements [method take_damage].
## Contact with the crystal is tested here, by distance, on every physics
## frame: an enemy never depends on a one-shot signal, so it cannot get stuck
## against the crystal (known bug of the GDevelop prototype).
class_name Enemy
extends Area2D

## Emitted when hero fire brings the hit points to zero. Not emitted when the
## enemy frees itself by touching the crystal.
signal died
## Emitted right after [signal died] when the killing blow was heavy (critical hit, ability).
signal died_heavy
## Emitted right after [signal died]: where the enemy fell and whether it was burning / frozen at that instant
## (cards Brasier éternel and Zéro absolu, see [CardEffects]).
signal died_with_state(position: Vector2, was_burning: bool, was_frozen: bool)
## Emitted right after [signal died_with_state] when the killing blow came from a tower
## (towers T2c: Batterie, Recyclage), see [method KillAttribution.by_tower].
signal died_by_tower(position: Vector2)
## Emitted right after [signal died_with_state] when the killing blow did not come from a
## tower (the opposite of [signal died_by_tower]): a hero kill (arbre B2, Adrénaline).
signal died_by_hero(position: Vector2)

## Emitted for every hit, with the damage really removed (the amount the damage numbers show).
signal damaged(amount: float, source: StringName, crit: bool)

const COLOR := Color(1.0, 0.35, 0.3)  # Disc colour, only used when no sprite sheet was given.
const DAMAGED_DARKEN := 0.55  # Colour brightness at 0 HP, scaled up to 1 at full HP.
const ENEMY_LAYER := 2  # Bit value of physics layer 2, "enemies".
const MARK_TRANSFER_MIN_SECONDS := 1.0  # Proie: the shortest mark handed on (rule, plan arbre B2).
const SLOWED_TINT := Color(0.3, 0.55, 1.0)
const SLOWED_TINT_AMOUNT := 0.6  # 0 = no tint, 1 = fully blue.
const BURNING_TINT := Color(1.0, 0.75, 0.15)
const BURNING_TINT_AMOUNT := 0.5  # Fill tint, used when the enemy is not also slowed (blue fill wins).
const BURNING_RING_WIDTH := 4.0  # The orange ring is always drawn while burning, so both states stay readable together.
const BURNING_RING_POINTS := 24
const MARKED_COLOR := Color(1.0, 0.95, 0.2)  # Small yellow ring around the body (story 008).
const MARKED_RING_GAP := 5.0  # Drawn outside the body, so it stays visible next to the burning ring.
const MARKED_RING_WIDTH := 3.0  # Lines have no antialiasing feather since 4.7, so not thinner than this.
const WET_TINT := Color(0.08, 0.2, 0.65)  # Darker and deeper than SLOWED_TINT, so wet and slowed read apart (story 009).
const WET_TINT_AMOUNT := 0.55
const WET_DROP_COLOR := Color(0.55, 0.85, 1.0)
const WET_DROP_RADIUS := 3.0
const WET_DROP_COUNT := 3
const FROZEN_TINT := Color(0.88, 0.97, 1.0)  # Whitish ice look, wins over every other fill tint.
const FROZEN_TINT_AMOUNT := 0.85
const FROZEN_OUTLINE_COLOR := Color(0.75, 0.95, 1.0)
const FROZEN_OUTLINE_WIDTH := 7.0  # Thick outline, clearly wider than the other rings.
const STUNNED_COLOR := Color(0.85, 0.7, 1.0)  # Little stars over the head while stunned (towers T2a, Tesla Arc).
const STUNNED_STAR_RADIUS := 3.0
const STUNNED_STAR_COUNT := 3
const STUNNED_STAR_SPREAD := 0.6  # Radians between two stars, on the top of the state ring.
const FUSE_TINT := Color(1.0, 0.1, 0.1)  # Kamikaze blink while its fuse burns.
const FUSE_TINT_AMOUNT := 0.8
const RING_HEIGHT_RATIO := 0.32  # With a sprite, state rings have radius height_px x this, around the silhouette centre.
const RING_UNDER_WIDTH := 2.0  # Black under-ring: this many pixels wider on each side of every ring.
const HIT_POSE_SECONDS := 0.2  # The hit animation plays this long, once per hit.
const SABOTEUR_OUTLINE_WIDTH := 5.0  # Saboteur outline (towers T3), drawn under the other state marks.
const SABOTEUR_PULSE_PERIOD := 0.6  # Seconds of one bright-dim-bright pulse of that outline.
const SABOTEUR_PULSE_DARKEN := 0.45  # How much darker the outline gets at the dim end of the pulse.
const CONTACT_EPSILON := 0.01  # Pixels of float rounding allowed when a saboteur stops exactly at contact distance.

var _sprite: DirectionalSprite
var _visual_height := 0.0
var _hit_left := 0.0  # Seconds of hit pose remaining (visual only).

var _burn_left := 0.0  # Seconds of burning remaining.
var _burn_damage_per_second := 0.0
var _burn_full_duration := 0.0  # Duration given by the last apply_burn call.
var _burn_stack_base := 0.0  # Base damage per second of the stacking burn in effect (Napalm level 3); 0 = none.
var _burn_stacks := 0.0  # Its multiplier so far, from 1 up to its stack_max.
var _modifiers: PlayerModifiers  # Card bonuses (Combustion, Marée montante); null = none.
var _damage_numbers: DamageNumbers  # Floating damage numbers; null = none shown.
var _mark_left := 0.0  # Seconds of « marqué » remaining (story 008).

var _wet_left := 0.0  # Seconds of « trempé » remaining (story 009).
var _frozen_left := 0.0  # Seconds of « gelé » remaining: the enemy cannot move.
var _freeze_cooldown_left := 0.0  # Seconds during which the enemy cannot be frozen again.
var _freeze_cooldown_after := 0.0  # Cooldown that starts when the current freeze ends.
var _frozen_vulnerability := 0.0  # Extra damage fraction while frozen (towers.json), see set_frozen_vulnerability.
var _chill := ChillRules.new()  # Time spent in the frost towers' zones (towers T1).
var _chill_dwell_needed := INF  # Lowest dwell asked for since the last physics step; INF = no frost zone.
var _chill_duration := 0.0  # Freeze asked for along with that dwell.
var _chill_cooldown := 0.0
var _chill_tower_id := -1
var _last_freezer_id := -1  # Id of the last tower that froze this enemy; -1 = none.
var _last_burner_id := -1  # Id of the last cannon whose shells burnt this enemy; -1 = none.
var _burn_by_tower := false  # The burn was last set or refreshed by a tower (towers T2c).

var _push_left := 0.0  # Seconds of push remaining (étape 3a, Vague).
var _push_velocity := Vector2.ZERO  # Pixels per second added to the walk while pushed.
var _push_bounds := Rect2()  # Global rect the pushed enemy stays in; no area = unbounded.
var _along_velocity := Vector2.ZERO  # Strongest continuous push asked for since the last physics step (Souffle).
var _pull_velocity := Vector2.ZERO  # Sum of the pulls asked for since the last physics step (Champ magnétique).
var _stun_left := 0.0  # Seconds of « étourdi » remaining (towers T2a): no walk, no strike, no shot.

var _slow_factor := 1.0  # Speed fraction in effect this frame.
var _requested_slow_factor := 1.0  # Lowest factor asked for since the last physics step.
var _timed_slow_factor := 1.0  # Speed fraction of the timed slow (Nexus, towers T2b).
var _timed_slow_left := 0.0  # Seconds of the timed slow remaining.
var _crystal: Crystal
var _touch_distance_sq: float
var _contact_damage: float
var _speed: float
var _radius: float
var _hit_radius_ratio := 0.0  # Hit zone radius per pixel of sprite height (defence_stats.json).
var _hp: float
var _max_hp: float
var _kamikaze: KamikazeBehaviour  # Set by setup_type for the "kamikaze" behaviour; null otherwise.
var _artillery: ArtilleryBehaviour  # Set by setup_type for the "artillery" behaviour; null otherwise.
var _saboteur: SaboteurBehaviour  # Set by setup_type for the "saboteur" behaviour; null otherwise.


## Sets stats, hit points ([param hp]), spawn position and target. Call before adding the enemy to the tree.
func setup(stats: DefenceStats, hp: float, start_position: Vector2, crystal: Crystal) -> void:
	_crystal = crystal
	_contact_damage = stats.enemy_contact_damage
	_speed = stats.enemy_speed
	_radius = stats.enemy_radius
	_hit_radius_ratio = stats.hit_radius_ratio
	_hp = hp
	_max_hp = hp
	var touch_distance: float = crystal.radius + _radius
	_touch_distance_sq = touch_distance * touch_distance
	position = start_position


## Applies an enemy type of [EnemyTypes] on top of [method setup]: hit points and speed are
## multiplied by the type's multipliers and the behaviour component is created
## ("contact" = the plain goblin rules, no component). [param hazards_parent] receives the
## announced attacks and [param state] makes them vanish when the phase leaves COMBAT; [param field_rect] and [param rng] are used by the artillery only.
## Call after [method setup] and before adding the enemy to the tree.
func setup_type(type: Dictionary, roster: HeroRoster, impact: ImpactFeedback, hazards_parent: Node, state: GameState, field_rect: Rect2 = Rect2(), rng: RandomNumberGenerator = null) -> void:
	_hp *= float(type["hp_mult"])
	_max_hp = _hp
	_speed *= float(type["speed_mult"])
	match type["behaviour"]:
		"kamikaze":
			_kamikaze = KamikazeBehaviour.new(type, _crystal, roster, impact, hazards_parent, state)
		"artillery":
			_artillery = ArtilleryBehaviour.new(type, _crystal, roster, impact, hazards_parent, state, field_rect, rng)
		"saboteur":
			_saboteur = SaboteurBehaviour.new(type)


## Gives a saboteur the node whose [Tower] children it attacks (towers T3). Does nothing for
## the other types. Call after [method setup_type].
func set_tower_targets(towers: Node2D) -> void:
	if _saboteur != null:
		_saboteur.set_towers(towers)


## Gives the enemy the card modifiers read every frame (Combustion, Marée montante). Optional:
## without them no card acts on it. Call before adding the enemy to the tree.
func set_modifiers(modifiers: PlayerModifiers) -> void:
	_modifiers = modifiers


## Sets the extra damage fraction taken while frozen, whatever froze the enemy
## ([member TowerStats.frozen_vulnerability], 0.25 = +25 %). Without this call a frozen
## enemy takes no extra damage. Call before adding the enemy to the tree.
func set_frozen_vulnerability(value: float) -> void:
	_frozen_vulnerability = value


## Gives the enemy the node that shows the damage it takes. Optional: without it no
## number is shown. Call before adding the enemy to the tree.
func set_damage_numbers(numbers: DamageNumbers) -> void:
	_damage_numbers = numbers


## Draws the enemy with [param sheet] at [param height_px] on screen instead of a disc
## (graphics only: the collision radius and every rule stay the same). Call before
## adding the enemy to the tree and after [method setup]; the sheet may be shared by all enemies.
func set_visual(sheet: SpriteSheet, height_px: float) -> void:
	_visual_height = height_px
	_sprite = DirectionalSprite.new()
	_sprite.show_behind_parent = true  # The state marks drawn by this node stay over the sprite.
	add_child(_sprite)
	_sprite.setup(sheet, height_px, true)
	_sprite.play(&"run")
	_refresh_look()


## Angle in radians (as [method Vector2.angle]) from the enemy toward the crystal.
func facing_angle() -> float:
	return (_crystal.global_position - global_position).angle()


func _ready() -> void:
	collision_layer = ENEMY_LAYER
	collision_mask = 0
	monitoring = false
	var shape := CircleShape2D.new()
	# The hit zone follows the drawing; the body radius (radius(), contact, push) stays unchanged.
	shape.radius = hit_radius()
	var collision := CollisionShape2D.new()
	collision.shape = shape
	add_child(collision)


func _physics_process(delta: float) -> void:
	# An enemy killed this frame (queued for deletion) must not hurt the crystal.
	if is_queued_for_deletion():
		return
	# The slow is only what the towers asked for since the last frame: when no
	# tower refreshes it, it ends here, together with the blue tint.
	if _wet_left > 0.0 and _modifiers != null and _modifiers.has_flag(&"wet_slow"):
		apply_slow(_modifiers.flag_value(&"wet_slow", "factor"))  # Marée montante; the strongest slow wins.
	if _mark_left > 0.0 and _modifiers != null and _modifiers.has_flag(&"marked_slow"):
		apply_slow(_modifiers.flag_value(&"marked_slow", "factor"))  # Flèches de givre (arbre B2); the strongest slow wins.
	if _timed_slow_left > 0.0:
		apply_slow(_timed_slow_factor)  # Nexus: the strongest slow wins.
		_timed_slow_left -= delta
		if _timed_slow_left <= 0.0:
			_timed_slow_factor = 1.0
	var was_slowed: bool = is_slowed()
	_slow_factor = _requested_slow_factor
	_requested_slow_factor = 1.0
	if is_slowed() != was_slowed:
		_refresh_look()
	if _burn_left > 0.0:
		# Damage over time goes through _damage, without the hit pose (a burn kill still emits died) and triggers no combo.
		var burn_time: float = minf(delta, _burn_left)
		_burn_left -= burn_time
		_damage(_burn_damage_per_second * burn_time, false, false, true, &"burn")
		if is_queued_for_deletion():
			return
		if _burn_left <= 0.0:
			_burn_stacks = 0.0
			_burn_stack_base = 0.0
			_refresh_look()
	if _mark_left > 0.0:
		_mark_left -= delta
		if _mark_left <= 0.0:
			_refresh_look()
	if _wet_left > 0.0:
		_wet_left -= delta
		if _wet_left <= 0.0:
			_refresh_look()
	# Every freeze timer only counts down here, with the physics delta: a freeze
	# always ends by itself, whatever the towers do (or whether they still exist).
	_freeze_cooldown_left = maxf(_freeze_cooldown_left - delta, 0.0)
	if _frozen_left > 0.0:
		_frozen_left -= delta
		if _frozen_left <= 0.0:
			_freeze_cooldown_left = _freeze_cooldown_after
			_refresh_look()
	if _stun_left > 0.0:
		_stun_left -= delta
		if _stun_left <= 0.0:
			_refresh_look()
	_tick_chill(delta)
	if _push_left > 0.0:
		var push_time: float = minf(delta, _push_left)
		_push_left -= push_time
		_move_pushed(_push_velocity * push_time)
		if _artillery != null:
			global_position = _artillery.clamp_to_field(global_position, _radius)  # A push must not leave the field.
	if _along_velocity != Vector2.ZERO:
		# Asked for during the last frame only: it ends here when no tower refreshes it.
		if _frozen_left <= 0.0 and _stun_left <= 0.0:
			global_position += _along_velocity * delta
			if _artillery != null:
				global_position = _artillery.clamp_to_field(global_position, _radius)
		_along_velocity = Vector2.ZERO
	if _pull_velocity != Vector2.ZERO:
		# Asked for during the last frame only; it moves a stunned enemy too, never a frozen one.
		if _frozen_left <= 0.0:
			global_position += _pull_velocity * delta
			if _artillery != null:
				global_position = _artillery.clamp_to_field(global_position, _radius)
		_pull_velocity = Vector2.ZERO
	# The crystal moves, so the target is read again every frame.
	var target: Vector2 = _crystal.global_position
	# A saboteur walks to its tower instead while one stands (towers T3); re-chosen every frame.
	var tower: Tower = _saboteur.target(global_position) if _saboteur != null else null
	var tower_contact := 0.0
	if tower != null:
		target = tower.global_position
		tower_contact = tower.radius + _radius
	var fusing: bool = _kamikaze != null and _kamikaze.is_fusing()
	var can_act: bool = _frozen_left <= 0.0 and _stun_left <= 0.0 and not fusing  # A stunned artillery neither walks nor shoots.
	if can_act:
		if _artillery != null:
			global_position = _artillery.next_position(global_position, target, _speed * _slow_factor * delta, _radius)
			_artillery.tick_fire(global_position, delta)
		elif tower != null:
			# Stops at contact distance, never inside the tower.
			var step: float = minf(_speed * _slow_factor * delta, maxf(global_position.distance_to(target) - tower_contact, 0.0))
			global_position = global_position.move_toward(target, step)
		else:
			position = position.move_toward(target, _speed * _slow_factor * delta)
	if _sprite != null:
		_update_visual(target)
	if fusing:
		_refresh_look()  # The fuse blinks red.
	if _saboteur != null:
		queue_redraw()  # The outline pulses.
		if tower != null:
			if can_act and global_position.distance_to(target) <= tower_contact + CONTACT_EPSILON:
				_saboteur.tick_strike(tower, delta)
			return  # A saboteur with a target never touches the crystal.
	if _artillery != null:
		return  # The artillery never touches the crystal: it shoots from afar.
	if _stun_left > 0.0:
		return  # A stunned enemy does not strike (nor light a fuse); a fuse already lit keeps burning.
	if position.distance_squared_to(target) <= _touch_distance_sq:
		if _kamikaze != null:
			_kamikaze.begin_fuse(self)  # Stops and explodes later: no contact damage, no instant free.
		else:
			_crystal.take_damage(_contact_damage)
			queue_free()


## Tint of the body for the current state: darker when hurt, then one fill tint
## (frozen > slowed > wet > burning).
func _body_color() -> Color:
	var shade: float = lerpf(DAMAGED_DARKEN, 1.0, _hp / _max_hp)
	var color := Color(COLOR.r * shade, COLOR.g * shade, COLOR.b * shade)
	if _sprite != null:
		color = Color(shade, shade, shade)  # Neutral base: the sprite keeps its own colours.
	if _kamikaze != null and _kamikaze.is_blink_red():
		return color.lerp(FUSE_TINT, FUSE_TINT_AMOUNT)
	if _frozen_left > 0.0:
		color = color.lerp(FROZEN_TINT, FROZEN_TINT_AMOUNT)
	elif is_slowed():
		color = color.lerp(SLOWED_TINT, SLOWED_TINT_AMOUNT)
	elif _wet_left > 0.0:
		color = color.lerp(WET_TINT, WET_TINT_AMOUNT)
	elif _burn_left > 0.0:
		color = color.lerp(BURNING_TINT, BURNING_TINT_AMOUNT)
	return color


## Called whenever a state or the hit points change: updates the sprite tint at once and redraws the marks.
func _refresh_look() -> void:
	if _sprite != null:
		_sprite.tint = _body_color()
	queue_redraw()


func _draw() -> void:
	var center := Vector2.ZERO
	var ring_radius: float = _radius
	if _sprite != null:
		# The sprite body is centred on the position: the rings share its centre.
		ring_radius = _visual_height * RING_HEIGHT_RATIO
	else:
		draw_circle(Vector2.ZERO, _radius, _body_color())
	if _saboteur != null:
		var pulse: float = 0.5 + 0.5 * cos(TAU * Time.get_ticks_msec() / 1000.0 / SABOTEUR_PULSE_PERIOD)
		var outline: Color = _saboteur.outline_color().darkened(SABOTEUR_PULSE_DARKEN * (1.0 - pulse))
		_draw_ring(center, ring_radius, outline, SABOTEUR_OUTLINE_WIDTH)
	if _burn_left > 0.0:
		_draw_ring(center, ring_radius, BURNING_TINT, BURNING_RING_WIDTH)
	if _wet_left > 0.0:
		for i: int in WET_DROP_COUNT:
			var angle: float = TAU * i / WET_DROP_COUNT - PI / 2.0
			var drop_at: Vector2 = center + Vector2.from_angle(angle) * (ring_radius * 0.55)
			draw_circle(drop_at, WET_DROP_RADIUS + RING_UNDER_WIDTH, Color.BLACK)
			draw_circle(drop_at, WET_DROP_RADIUS, WET_DROP_COLOR)
	if _frozen_left > 0.0:
		_draw_ring(center, ring_radius, FROZEN_OUTLINE_COLOR, FROZEN_OUTLINE_WIDTH)
	if _mark_left > 0.0:
		_draw_ring(center, ring_radius + MARKED_RING_GAP, MARKED_COLOR, MARKED_RING_WIDTH)
	if _stun_left > 0.0:
		for i: int in STUNNED_STAR_COUNT:
			var angle: float = -PI / 2.0 + (i - (STUNNED_STAR_COUNT - 1) / 2.0) * STUNNED_STAR_SPREAD
			var star_at: Vector2 = center + Vector2.from_angle(angle) * (ring_radius + MARKED_RING_GAP)
			draw_circle(star_at, STUNNED_STAR_RADIUS + RING_UNDER_WIDTH, Color.BLACK)
			draw_circle(star_at, STUNNED_STAR_RADIUS, STUNNED_COLOR)


## A ring over a black ring [constant RING_UNDER_WIDTH] pixels wider on each side, so it reads on any background.
func _draw_ring(center: Vector2, ring_radius: float, color: Color, width: float) -> void:
	draw_arc(center, ring_radius, 0.0, TAU, BURNING_RING_POINTS, Color.BLACK, width + RING_UNDER_WIDTH * 2.0)
	draw_arc(center, ring_radius, 0.0, TAU, BURNING_RING_POINTS, color, width)


## Faces the crystal and goes back from the hit pose to the run animation.
func _update_visual(target: Vector2) -> void:
	_sprite.set_facing((target - global_position).angle())
	_sprite.speed_scale = 0.0 if _frozen_left > 0.0 or _stun_left > 0.0 else 1.0  # A frozen or stunned enemy holds its frame.
	if _hit_left > 0.0:
		_hit_left -= get_physics_process_delta_time()
		if _hit_left <= 0.0:
			_sprite.play(&"run")


## Radius in pixels of the hit zone (the collision shape): the touchable area
## that clicks and hover must use. Never smaller than [method radius].
func hit_radius() -> float:
	return maxf(_radius, _visual_height * _hit_radius_ratio)


## Hit points as a fraction of the maximum, 0 to 1 (coop snapshot).
func hp_ratio() -> float:
	if _max_hp <= 0.0:
		return 0.0
	return clampf(_hp / _max_hp, 0.0, 1.0)


## Body radius in pixels.
func radius() -> float:
	return _radius


## Asks for a slow to [param factor] (a fraction of normal speed, 0.45 = 45 %)
## for the next physics step only. Towers call it every physics frame while the
## enemy is in range; several callers do not stack, the lowest factor wins.
func apply_slow(factor: float) -> void:
	_requested_slow_factor = minf(_requested_slow_factor, factor)


## Slows the enemy to [param factor] of its speed for [param duration] seconds (towers T2b,
## Nexus), counted down by the physics step; it joins the per-frame slows of
## [method apply_slow] (the lowest factor wins). While one runs, the lower factor and the
## longer time left are kept.
func apply_timed_slow(factor: float, duration: float) -> void:
	if is_queued_for_deletion() or duration <= 0.0:
		return
	_timed_slow_factor = minf(_timed_slow_factor, factor) if _timed_slow_left > 0.0 else factor
	_timed_slow_left = maxf(_timed_slow_left, duration)


## Asks for the frost towers' freeze for the next physics step only: towers call it every
## physics frame while the enemy is in range. Once the enemy has spent [param dwell_needed]
## seconds in at least one zone (several towers do not add up), it is frozen with
## [method freeze_from]. The lowest [param dwell_needed] asked for in the frame wins (Blizzard),
## together with its [param duration], [param cooldown] and [param tower_id].
func apply_chill(dwell_needed: float, duration: float, cooldown: float, tower_id: int) -> void:
	if dwell_needed >= _chill_dwell_needed:
		return
	_chill_dwell_needed = dwell_needed
	_chill_duration = duration
	_chill_cooldown = cooldown
	_chill_tower_id = tower_id


## Id of the last tower that froze this enemy ([method freeze_from], [method try_freeze]); -1 if none.
func last_freezer_id() -> int:
	return _last_freezer_id


## Id of the last cannon whose shells burnt this enemy ([method apply_burn]); -1 if none.
## Burns from other sources do not clear it.
func last_burner_id() -> int:
	return _last_burner_id


## True while a tower is slowing this enemy (as of this enemy's last physics
## step). Meant to be read by other effects, such as the cannon combo.
func is_slowed() -> bool:
	return _slow_factor < 1.0


## True while this enemy carries [param state]. Other effects (see [ProcRules])
## read states through this. To add a state, add a case to the match below.
func has_state(state: StringName) -> bool:
	match state:
		&"slowed":
			return is_slowed()
		&"burning":
			return _burn_left > 0.0
		&"marked":
			return _mark_left > 0.0
		&"wet":
			return _wet_left > 0.0
		&"frozen":
			return _frozen_left > 0.0
		&"stunned":
			return is_stunned()
	return false


## True while the enemy is stunned ([method stun]).
func is_stunned() -> bool:
	return _stun_left > 0.0


## Stuns the enemy for at least [param seconds] (towers T2a, Tesla Arc): it does not move,
## does not strike the crystal and an artillery does not shoot; a kamikaze fuse already lit
## keeps burning. Keeps the longer of the current and the new stun, and cancels a push in progress.
func stun(seconds: float) -> void:
	if is_queued_for_deletion() or seconds <= 0.0:
		return
	var was_stunned: bool = is_stunned()
	_stun_left = maxf(_stun_left, seconds)
	_push_left = 0.0
	_along_velocity = Vector2.ZERO
	if not was_stunned:
		_refresh_look()


## Sets the enemy on fire for [param duration] seconds, taking [param damage_per_second]
## per second. A burn already running is merged with [method BurnRules.merge]: the stronger
## damage per second and the longer time left are kept. [param burner_id] is the
## id of the cannon whose shell lit it, -1 for any other source (see [method last_burner_id]);
## -1 keeps the cannon remembered so far, so other fires (hero, Brasier éternel, flamethrower) add to it.
## With [param stack_max] above 1 (Napalm level 3) the burn stacks: while the enemy keeps burning
## from calls with the same [param damage_per_second], the multiplier grows by 1 per second of
## physics frames spent re-applying it, up to [param stack_max] (see [method BurnRules.stacked_dps]).
## [param by_tower]: a tower set it; the burn belongs to whoever set or refreshed it last.
func apply_burn(duration: float, damage_per_second: float, burner_id: int = -1, stack_max: float = 1.0, by_tower: bool = false) -> void:
	if is_queued_for_deletion():
		return
	_burn_by_tower = by_tower
	var was_burning: bool = _burn_left > 0.0
	if burner_id >= 0:
		_last_burner_id = burner_id
	var new_dps: float = damage_per_second
	if stack_max > 1.0:
		if was_burning and is_equal_approx(_burn_stack_base, damage_per_second):
			_burn_stacks = minf(_burn_stacks + get_physics_process_delta_time(), stack_max)
		else:
			_burn_stack_base = damage_per_second
			_burn_stacks = 1.0
		new_dps = BurnRules.stacked_dps(damage_per_second, _burn_stacks, stack_max)
	var current_dps: float = _burn_damage_per_second if was_burning else 0.0
	var merged: Vector2 = BurnRules.merge(current_dps, _burn_left, new_dps, duration)
	if not was_burning or duration >= _burn_left:
		_burn_full_duration = duration
	_burn_damage_per_second = merged.x
	_burn_left = merged.y
	if not was_burning:
		_refresh_look()


## Seconds of the last burn given to this enemy (0 if never burnt): what Brasier éternel passes on.
func burn_full_duration() -> float:
	return _burn_full_duration


## Burn damage per second currently in effect (0 if never burnt).
func burn_damage_per_second() -> float:
	return _burn_damage_per_second


## Marks the enemy for [param duration] seconds (story 008, Archer critical hit).
## A new call refreshes the duration; it never stacks.
func apply_mark(duration: float) -> void:
	if is_queued_for_deletion():
		return
	var was_marked: bool = _mark_left > 0.0
	_mark_left = duration
	if not was_marked:
		_refresh_look()


## Marks the enemy for at least [param duration] seconds: keeps the longer of the current
## and the new duration (étape 3b, Œil du chasseur), unlike [method apply_mark].
func extend_mark(duration: float) -> void:
	if is_queued_for_deletion():
		return
	var was_marked: bool = _mark_left > 0.0
	_mark_left = maxf(_mark_left, duration)
	if not was_marked and _mark_left > 0.0:
		_refresh_look()


## Makes the enemy wet (« trempé ») for [param duration] seconds (story 009,
## Maître de l'eau). A new call refreshes the duration; it never stacks.
func apply_wet(duration: float) -> void:
	if is_queued_for_deletion():
		return
	var was_wet: bool = _wet_left > 0.0
	_wet_left = duration
	if not was_wet:
		_refresh_look()


## « trempé + glace = gelé » (story 009): if the enemy is wet, not frozen and not
## in its freeze cooldown, freezes it (it cannot move; it can still be hit and die)
## for [param duration] seconds, then forbids a new freeze for [param cooldown]
## seconds. Returns [code]true[/code] when the enemy was frozen by this call. Shares the
## frozen state and the cooldown with the frost towers' freeze ([method freeze_from]);
## [param tower_id] is the tower asking, -1 if none.
func try_freeze(duration: float, cooldown: float, tower_id: int = -1) -> bool:
	if _wet_left <= 0.0:
		return false
	return freeze_from(duration, cooldown, tower_id)


## Freezes the enemy for [param duration] seconds unless it is already frozen or in its
## freeze cooldown; [param cooldown] seconds without a new freeze start when it ends.
## [param tower_id] is remembered as [method last_freezer_id]. Used by the frost towers
## (through [method apply_chill]) and by the level 3 shards. Returns [code]true[/code]
## when the enemy was frozen by this call.
func freeze_from(duration: float, cooldown: float, tower_id: int) -> bool:
	if is_queued_for_deletion() or not _chill.can_freeze(_frozen_left > 0.0, _freeze_cooldown_left):
		return false
	_frozen_left = duration
	_freeze_cooldown_after = cooldown
	_last_freezer_id = tower_id
	_chill.reset()
	_push_left = 0.0  # A frozen enemy stops dead, even mid-push.
	_along_velocity = Vector2.ZERO
	_refresh_look()
	return true


## Freezes the enemy for [param duration] seconds whatever its freeze cooldown or
## wetness (étape 3b, Raz-de-marée); same look and rules as [method try_freeze]. A
## freeze already running is only extended, never shortened. The cooldown that
## follows the freeze is left unchanged. A new freeze (not an extension) forgets the
## tower that froze last: [method last_freezer_id] becomes -1.
func force_freeze(duration: float, tower_id: int = -1) -> void:
	if is_queued_for_deletion():
		return
	if _frozen_left <= 0.0 or tower_id >= 0:
		_last_freezer_id = tower_id  # A tower pulse (Cœur de l'hiver) keeps its id for its level 3 effects.
	_frozen_left = maxf(_frozen_left, duration)
	_freeze_cooldown_left = 0.0
	_push_left = 0.0
	_refresh_look()


## Short freeze of [param seconds] (towers T2c, Supraconducteur): respects the freeze
## cooldown already running (nothing during it) but does not arm one, so the frost towers'
## freeze is not delayed (no cooldown follows it). A freeze already running is only extended,
## keeping the cooldown that follows it. A new freeze forgets the tower that froze last
## ([method last_freezer_id] becomes -1).
func brief_freeze(seconds: float) -> void:
	if is_queued_for_deletion() or seconds <= 0.0:
		return
	if _frozen_left <= 0.0:
		if _freeze_cooldown_left > 0.0:
			return
		_last_freezer_id = -1
		_freeze_cooldown_after = 0.0  # None is armed when it ends.
	elif _frozen_left >= seconds:
		return
	_frozen_left = maxf(_frozen_left, seconds)
	_push_left = 0.0
	_refresh_look()


## Shoves the enemy by [param offset] pixels, spread over [param duration] seconds, on top
## of its walk (étape 3a, Vague). Does nothing while frozen or stunned. A new push replaces the
## current one. While pushed, the position stays inside [param bounds] (a global rect)
## unless it has no area, in which case it is not limited.
func push(offset: Vector2, duration: float, bounds: Rect2 = Rect2()) -> void:
	if is_queued_for_deletion() or _frozen_left > 0.0 or _stun_left > 0.0:
		return
	_push_bounds = bounds
	if duration <= 0.0:
		_push_left = 0.0
		_move_pushed(offset)
		return
	_push_velocity = offset / duration
	_push_left = duration


## Pushes the enemy at [param speed] pixels per second along [param direction] during the next
## physics step only (towers T2a, Souffle): towers call it every physics frame while the enemy is
## in their cone. Several callers do not add up, the strongest push wins. Ignored while frozen or
## stunned. An artillery stays inside its field.
func push_along(direction: Vector2, speed: float) -> void:
	if is_queued_for_deletion() or _frozen_left > 0.0 or _stun_left > 0.0 or speed <= 0.0 or direction == Vector2.ZERO:
		return
	var velocity: Vector2 = direction.normalized() * speed
	if velocity.length_squared() > _along_velocity.length_squared():
		_along_velocity = velocity


## Pulls the enemy toward [param point] (world position) at [param speed] pixels per second
## during the next physics step only (towers T2b, Champ magnétique): towers call it every
## physics frame while the enemy is in their zone. Unlike [method push_along], the pulls add
## up, on top of the walk and of the other pushes. Works on a stunned enemy, ignored on a
## frozen one, and does nothing within [param stop_distance] pixels of [param point]. An
## artillery stays inside its field.
func pull_towards(point: Vector2, speed: float, stop_distance: float) -> void:
	if is_queued_for_deletion() or _frozen_left > 0.0 or speed <= 0.0:
		return
	var offset: Vector2 = point - global_position
	if offset.length_squared() <= stop_distance * stop_distance:
		return
	_pull_velocity += offset.normalized() * speed


## Counts the time spent in the frost zones asked for since the last step ([method apply_chill])
## and freezes the enemy once it reaches the dwell. The time only counts while a freeze may
## start: while frozen or in the cooldown it stays at 0.
func _tick_chill(delta: float) -> void:
	var chilled: bool = _chill_dwell_needed < INF
	if not _chill.can_freeze(_frozen_left > 0.0, _freeze_cooldown_left):
		_chill.reset()
	elif _chill.tick(delta, chilled, _chill_dwell_needed):
		freeze_from(_chill_duration, _chill_cooldown, _chill_tower_id)
	_chill_dwell_needed = INF


func _move_pushed(step: Vector2) -> void:
	var target: Vector2 = global_position + step
	if _push_bounds.has_area():
		# Shrunk by the radius so the whole body stays in the field.
		var inner: Rect2 = _push_bounds.grow(-_radius)
		if inner.has_area():
			target.x = clampf(target.x, inner.position.x, inner.end.x)
			target.y = clampf(target.y, inner.position.y, inner.end.y)
	global_position = target


## Removes [param amount] hit points; the enemy is freed at zero. A lethal
## [param heavy] hit (critical, ability) also emits [signal died_heavy]. [param source]
## (&"hero", &"cannon", &"area", &"tower_dot") and [param crit] only choose how the damage number looks.
## [param by_tower]: the hit comes from a tower (towers T2c kill attribution).
## Exécution (arbre B2, [code]execute[/code]): a hit that does not come from a tower and leaves
## the enemy alive under the threshold fraction of its maximum hit points finishes it through
## the normal death (gold, damage number, hero attribution). Damage over time never executes.
func take_damage(amount: float, heavy: bool = false, source: StringName = &"hero", crit: bool = false, by_tower: bool = false) -> void:
	if is_queued_for_deletion():
		return
	_damage(amount, true, heavy, false, source, crit, by_tower)
	if by_tower or is_queued_for_deletion() or _modifiers == null or not _modifiers.has_flag(&"execute"):
		return
	if _hp > 0.0 and _hp < _modifiers.flag_value(&"execute", "threshold") * _max_hp:
		_damage(_hp, false, heavy, false, source, crit, false, true)  # Exactly the hit points left.


## True while the enemy has all its hit points (arbre B2, critique sur pleine vie).
func is_full_health() -> bool:
	return _hp >= _max_hp


## Continuous damage (flame cone): like [method take_damage] but without replaying the
## hit pose every frame, so the enemy keeps walking while it burns.
## [param by_tower]: the damage comes from a tower (towers T2c kill attribution).
func take_dot_damage(amount: float, source: StringName = &"tower_dot", by_tower: bool = false) -> void:
	_damage(amount, false, false, false, source, false, by_tower)


## Shared by [method take_damage] and the burn (which must not replay the hit pose every frame).
## [param burn_tick]: the burn's own damage, amplified by Combustion even if the burn ends this very tick.
## Combustion (+value on every source while burning) multiplies with the combos already in [param amount],
## and so does the frozen vulnerability (towers' base + « Gel mordant », whatever froze the enemy).
## The amount removed (after Combustion) is reported to the damage numbers with [param source] and [param crit].
## [param by_tower] (ignored for a burn tick, which belongs to the burn's last setter) decides
## [signal died_by_tower] through [method KillAttribution.by_tower].
## [param exact]: remove [param amount] as is, without Combustion or the frozen factor (the
## Exécution blow, which must take exactly the hit points left even if a factor is below 1).
func _damage(amount: float, show_hit: bool, heavy: bool = false, burn_tick: bool = false, source: StringName = &"hero", crit: bool = false, by_tower: bool = false, exact: bool = false) -> void:
	if is_queued_for_deletion():
		return
	if not exact:
		if (burn_tick or _burn_left > 0.0) and _modifiers != null and _modifiers.has_flag(&"burning_vulnerability"):
			amount *= 1.0 + _modifiers.flag_value(&"burning_vulnerability", "value")
		var bonus: float = 0.0 if _modifiers == null else _modifiers.frozen_vulnerability_bonus()
		amount *= ChillRules.damage_factor(_frozen_left > 0.0, _frozen_vulnerability, bonus)
	_hp -= amount
	if is_instance_valid(_damage_numbers):
		_damage_numbers.report(self, amount, source, crit)
	if amount > 0.0:
		damaged.emit(amount, source, crit)
	if _hp <= 0.0:
		var was_burning: bool = burn_tick or _burn_left > 0.0
		if _kamikaze != null:
			_kamikaze.cancel()  # Killed during the fuse: no explosion.
		died.emit()
		if heavy:
			died_heavy.emit()
		died_with_state.emit(global_position, was_burning, _frozen_left > 0.0)
		if KillAttribution.by_tower(by_tower, burn_tick, _burn_by_tower):
			died_by_tower.emit(global_position)
		else:
			died_by_hero.emit(global_position)
		if is_instance_valid(_damage_numbers):
			_damage_numbers.flush(self)  # Pending burn / area sum shown now, not lost.
		queue_free()
		_transfer_mark()
	else:
		if show_hit and _sprite != null and _hit_left <= 0.0:
			_hit_left = HIT_POSE_SECONDS
			_sprite.play(&"hit")
		_refresh_look()


## Proie (arbre B2, [code]mark_transfer[/code]): a marked enemy that dies hands its mark (the
## time left, at least 1 s) to the nearest living enemy within range; nothing when there is none.
## Called once this enemy is queued for deletion, so it never picks itself.
func _transfer_mark() -> void:
	if _mark_left <= 0.0 or _modifiers == null or not _modifiers.has_flag(&"mark_transfer"):
		return
	var parent: Node = get_parent()
	if parent == null:
		return
	var best: Enemy = null
	var best_distance: float = _modifiers.flag_value(&"mark_transfer", "range")
	for child: Node in parent.get_children():
		var other := child as Enemy
		if other == null or other == self or other.is_queued_for_deletion():
			continue
		var distance: float = global_position.distance_to(other.global_position)
		if distance <= best_distance:
			best = other
			best_distance = distance
	if best != null:
		best.extend_mark(maxf(_mark_left, MARK_TRANSFER_MIN_SECONDS))
