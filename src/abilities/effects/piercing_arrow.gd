## Piercing arrow of the Archer's primary ability (étape 3a, « Flèche perforante »):
## flies in a straight line, hits every enemy it touches exactly once without
## stopping, and disappears after [code]range[/code] pixels or on leaving the field.
## Each enemy hit takes the damage and is then marked.
## Enemies sit on physics layer 2 and implement [code]take_damage(amount: float)[/code].
class_name PiercingArrow
extends Area2D

const COLOR := Color(1.0, 0.95, 0.6)
const LENGTH := 28.0
const ENEMY_LAYER := 2  # Bit value of physics layer 2, "enemies".

var _damage: float
var _mark_duration: float
var _velocity: Vector2
var _direction: Vector2
var _range: float
var _radius: float
var _field_rect: Rect2
var _travelled := 0.0
var _hit_ids: Dictionary = {}  # Instance ids of the enemies already hit.
var _visual := false  # A guest's copy (coop): draws only, never hurts.


## Sets the arrow up from [param def] (values speed, range, radius), a normalised
## [param direction], the [param field_rect] it is freed on leaving, the
## [param damage] dealt to each enemy and the [param mark_duration] it applies.
## Call before adding the arrow to the tree.
func setup(def: AbilityDef, direction: Vector2, field_rect: Rect2, damage: float, mark_duration: float) -> void:
	_direction = direction
	_velocity = direction * float(def.values["speed"])
	_range = float(def.values["range"])
	_radius = float(def.values["radius"])
	_field_rect = field_rect
	_damage = damage
	_mark_duration = mark_duration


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
	var step: Vector2 = _velocity * delta
	position += step
	_travelled += step.length()
	if _travelled >= _range or (not _visual and not _field_rect.has_point(global_position)):
		queue_free()


func _draw() -> void:
	var half: Vector2 = _direction * (LENGTH * 0.5)
	draw_line(-half, half, COLOR, _radius)


func _on_hit(target: Node2D) -> void:
	if is_queued_for_deletion() or _hit_ids.has(target.get_instance_id()):
		return
	_hit_ids[target.get_instance_id()] = true
	if not target.has_method(&"take_damage"):
		return
	var enemy := target as Enemy
	if enemy != null:
		enemy.take_damage(_damage, true)
	else:
		target.call(&"take_damage", _damage)
	# After the damage: Enemy.apply_mark ignores an enemy the hit just killed.
	if enemy != null:
		enemy.apply_mark(_mark_duration)


## Coop host: what [method spawn_visual] needs (global x, y, direction x, y, speed, range, radius).
func fx_params() -> Array:
	return [global_position.x, global_position.y, _direction.x, _direction.y, _velocity.length(), _range, _radius]


## Coop guest: a visual-only copy of an arrow under [param parent]; it ends on its range or on
## [method fx_end]. Null on bad [param params].
static func spawn_visual(parent: Node, params: Array, _empty_enemies: Node2D) -> Node2D:
	if not FxCodec.numbers(params, 7):
		return null
	var arrow := PiercingArrow.new()
	arrow._visual = true
	arrow._direction = Vector2(float(params[2]), float(params[3]))
	arrow._velocity = arrow._direction * float(params[4])
	arrow._range = float(params[5])
	arrow._radius = float(params[6])
	return FxCodec.place(parent, arrow, Vector2(float(params[0]), float(params[1])))


## Coop guest: the host says the arrow is gone.
func fx_end(_at: Vector2) -> void:
	queue_free()
