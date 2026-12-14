class_name EnemyView
extends Node2D
## Affichage seul d'un ennemi chez l'invité : sprite (ou disque si la feuille manque)
## et anneaux d'état. Aucune logique de jeu, aucune collision.

const FALLBACK_COLOR := Color(1.0, 0.35, 0.3)
const FALLBACK_RADIUS := 14.0
const RING_POINTS := 24
const RING_WIDTH := 3.0

const HIT_POSE_SECONDS := 0.2

var _sprite: DirectionalSprite
var _hit_left: float = 0.0
var _flags: int = 0
var _radius: float = FALLBACK_RADIUS
var _hp_ratio: float = 1.0
var _last_pos: Vector2 = Vector2.ZERO
var _has_last: bool = false


## Prépare l'image : [param sheet] dessinée [param height_px] de haut ; null = disque.
func setup(sheet: SpriteSheet, height_px: float) -> void:
	if sheet == null:
		return
	_sprite = DirectionalSprite.new()
	_sprite.show_behind_parent = true
	add_child(_sprite)
	_sprite.setup(sheet, height_px, true)
	if sheet.has_animation(&"run"):
		_sprite.play(&"run")
	_radius = height_px * 0.35
	set_process(false)


## Place l'ennemi, oriente le sprite selon le déplacement et met à jour l'état.
func show_state(pos: Vector2, hp_ratio: float, flags: int) -> void:
	if _has_last and _sprite != null and pos.distance_squared_to(_last_pos) > 0.01:
		_sprite.set_facing((pos - _last_pos).angle())
	_last_pos = pos
	_has_last = true
	position = pos
	if flags != _flags or not is_equal_approx(hp_ratio, _hp_ratio):
		_flags = flags
		if is_designated():
			set_process(true)
		_hp_ratio = hp_ratio
		queue_redraw()


## Joue la pose « touché » (0,2 s) comme l'ennemi du solo ; sans feuille ou sans cette
## animation, ne fait rien.
func play_hit() -> void:
	if _sprite == null or _hit_left > 0.0 or not _sprite.has_animation(&"hit"):
		return
	_hit_left = HIT_POSE_SECONDS
	_sprite.play(&"hit")
	set_process(true)


## Vrai pendant la pose « touché ».
func is_hit_posing() -> bool:
	return _hit_left > 0.0


## Rayon du corps : les chiffres de dégâts s'affichent juste au-dessus.
func body_radius() -> float:
	return _radius


func _process(delta: float) -> void:
	if is_designated():
		queue_redraw()  # The ring pulses with time.
	if _hit_left > 0.0:
		_hit_left -= delta
		if _hit_left <= 0.0:
			if _sprite != null and _sprite.has_animation(&"run"):
				_sprite.play(&"run")
	if _hit_left <= 0.0 and not is_designated():
		set_process(false)


## Drapeaux d'état affichés (voir [constant WorldSnapshot.FLAG_BURNING] etc.).
func flags() -> int:
	return _flags


func _draw() -> void:
	if _sprite == null:
		draw_circle(Vector2.ZERO, _radius, FALLBACK_COLOR)
	if _flags & WorldSnapshot.FLAG_BURNING:
		_ring(_radius, Color(1.0, 0.5, 0.1))
	if _flags & WorldSnapshot.FLAG_WET:
		_ring(_radius, Color(0.3, 0.6, 1.0))
	if _flags & WorldSnapshot.FLAG_FROZEN:
		_ring(_radius, Color(0.7, 0.9, 1.0))
	if _flags & WorldSnapshot.FLAG_MARKED:
		_ring(_radius + 5.0, Color(1.0, 0.9, 0.2))
	if _flags & WorldSnapshot.FLAG_DESIGNATED:
		_designation_ring()
	if _hp_ratio < 1.0:
		var w: float = _radius * 2.0
		var top: float = -_radius - 8.0
		draw_rect(Rect2(-w * 0.5, top, w, 4.0), Color(0.0, 0.0, 0.0, 0.7))
		draw_rect(Rect2(-w * 0.5, top, w * clampf(_hp_ratio, 0.0, 1.0), 4.0), Color(0.3, 0.9, 0.3))


## Vrai quand l'ennemi porte l'anneau de désignation (bit 16 de l'instantané).
func is_designated() -> bool:
	return (_flags & WorldSnapshot.FLAG_DESIGNATED) != 0


## Le même anneau pulsé que [TargetDesignator] dessine chez l'hôte.
func _designation_ring() -> void:
	var time: float = Time.get_ticks_msec() / 1000.0
	var ring_radius: float = _radius + TargetDesignator.RING_GAP + TargetDesignator.PULSE_AMPLITUDE * sin(time * TargetDesignator.PULSE_SPEED)
	draw_arc(Vector2.ZERO, ring_radius, 0.0, TAU, TargetDesignator.RING_POINTS, TargetDesignator.RING_COLOR, TargetDesignator.RING_WIDTH)


func _ring(r: float, color: Color) -> void:
	draw_arc(Vector2.ZERO, r, 0.0, TAU, RING_POINTS, color, RING_WIDTH)
