## Fireball of the Maître du feu's primary ability (étape 3a, « Boule de feu »):
## flies toward the mouse and explodes on the first enemy touched, at the end of
## its range or on leaving the field. The explosion damages and sets on fire every
## enemy within [code]explosion_radius[/code], then fades out and frees the fireball.
## Enemies sit on physics layer 2 and implement [code]take_damage(amount: float)[/code].
class_name Fireball
extends Area2D

## Emitted when the fireball explodes, at [param at] (coop host: [code]fx_end[/code]).
signal exploded(at: Vector2)

const COLOR := Color(1.0, 0.55, 0.1)
const EXPLOSION_DURATION := 0.3  # Seconds the explosion circle takes to expand and fade.
const ENEMY_LAYER := 2  # Bit value of physics layer 2, "enemies".

var _damage: float
var _burn_duration: float
var _burn_dps: float
var _velocity: Vector2
var _range: float
var _radius: float
var _explosion_radius: float
var _field_rect: Rect2
var _enemies: Node2D
var _travelled := 0.0
var _exploded := false
var _explosion_time := 0.0
var _impact: ImpactFeedback
var _visual := false  # A guest's copy (coop): draws only, never hurts, never spawns a burst.


## Sets the fireball up from [param def] (values speed, range, radius, explosion_radius),
## a normalised [param direction], the [param field_rect] it explodes on leaving, the
## [param enemies] parent, the [param damage] dealt to each enemy in the explosion and
## the burn it applies ([param burn_duration] seconds at [param burn_dps] per second).
## Call before adding the fireball to the tree.
func setup(def: AbilityDef, direction: Vector2, field_rect: Rect2, enemies: Node2D, damage: float, burn_duration: float, burn_dps: float) -> void:
	_velocity = direction * float(def.values["speed"])
	_range = float(def.values["range"])
	_radius = float(def.values["radius"])
	_explosion_radius = float(def.values["explosion_radius"])
	_field_rect = field_rect
	_enemies = enemies
	_damage = damage
	_burn_duration = burn_duration
	_burn_dps = burn_dps


## Gives the fireball the feedback node that shakes the screen when it explodes. Optional.
func set_impact(impact: ImpactFeedback) -> void:
	_impact = impact


func _ready() -> void:
	collision_layer = 0
	collision_mask = 0 if _visual else ENEMY_LAYER
	var shape := CircleShape2D.new()
	shape.radius = _radius
	var collision := CollisionShape2D.new()
	collision.shape = shape
	add_child(collision)
	if _visual:
		return
	body_entered.connect(_on_hit)
	area_entered.connect(_on_hit)


func _physics_process(delta: float) -> void:
	if _exploded:
		_explosion_time += delta
		if _explosion_time >= EXPLOSION_DURATION:
			queue_free()
		else:
			queue_redraw()
		return
	var step: Vector2 = _velocity * delta
	position += step
	_travelled += step.length()
	if _travelled >= _range or (not _visual and not _field_rect.has_point(global_position)):
		_explode()


func _draw() -> void:
	if _exploded:
		var t: float = clampf(_explosion_time / EXPLOSION_DURATION, 0.0, 1.0)
		var color := Color(COLOR.r, COLOR.g, COLOR.b, 1.0 - t)
		draw_circle(Vector2.ZERO, _explosion_radius * t, color)
	else:
		draw_circle(Vector2.ZERO, _radius, COLOR)


func _on_hit(_target: Node2D) -> void:
	_explode()


func _explode() -> void:
	if _exploded or is_queued_for_deletion():
		return
	_exploded = true
	# The last step may have overshot the range or left the field: put the blast back inside.
	if _travelled > _range and _velocity != Vector2.ZERO:
		global_position -= _velocity.normalized() * (_travelled - _range)
	if _field_rect.has_area():
		global_position = Vector2(
			clampf(global_position.x, _field_rect.position.x, _field_rect.end.x),
			clampf(global_position.y, _field_rect.position.y, _field_rect.end.y))
	_velocity = Vector2.ZERO
	exploded.emit(global_position)
	if not _visual:  # A guest gets the host's PopBurst through the effects channel.
		PopBurst.spawn(get_parent(), global_position, "POW !", COLOR, _explosion_radius)
	if _impact != null:
		_impact.shake(&"small")
	if _enemies != null:
		for child: Node in _enemies.get_children():
			var enemy := child as Enemy
			if enemy == null or enemy.is_queued_for_deletion():
				continue
			if enemy.global_position.distance_to(global_position) > _explosion_radius + enemy.radius():
				continue
			enemy.take_damage(_damage, true)
			# After the damage: Enemy.apply_burn ignores an enemy the blast just killed.
			enemy.apply_burn(_burn_duration, _burn_dps)
	queue_redraw()


## Coop host: what [method spawn_visual] needs (global x, y, velocity x, y, range, radius, explosion radius).
func fx_params() -> Array:
	return [global_position.x, global_position.y, _velocity.x, _velocity.y, _range, _radius, _explosion_radius]


## Coop guest: a visual-only copy of a fireball under [param parent]; it ends on its range or on
## [method fx_end]. [param empty_enemies] is the (childless) enemies parent. Null on bad [param params].
static func spawn_visual(parent: Node, params: Array, empty_enemies: Node2D) -> Node2D:
	if not FxCodec.numbers(params, 7):
		return null
	var fireball := Fireball.new()
	fireball._visual = true
	fireball._velocity = Vector2(float(params[2]), float(params[3]))
	fireball._range = float(params[4])
	fireball._radius = float(params[5])
	fireball._explosion_radius = float(params[6])
	fireball._enemies = empty_enemies
	return FxCodec.place(parent, fireball, Vector2(float(params[0]), float(params[1])))


## Coop guest: the host says the fireball ended at [param at]: explode there.
func fx_end(at: Vector2) -> void:
	if _exploded:
		return
	global_position = at
	_travelled = 0.0  # The position is the host's: no overshoot correction.
	_explode()
