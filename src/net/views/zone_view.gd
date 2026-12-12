class_name ZoneView
extends Node2D
## Affichage seul d'une zone annoncée (même dessin que TelegraphZone) chez l'invité.
## Le remplissage grandit avec le temps passé en argument de [method tick].

## Id de l'ennemi suivi par la zone (0 = zone fixe).
var follow_id: int = 0
var _radius: float = 0.0
var _duration: float = 0.0
var _start_ms: int = -1
var _progress: float = 0.0


## Règle rayon (pixels) et durée (secondes) de l'annonce.
func setup(radius: float, duration: float) -> void:
	_radius = radius
	_duration = duration


## Avance l'animation à l'instant [param now_ms] (le premier appel fixe le départ).
func tick(now_ms: int) -> void:
	if _start_ms < 0:
		_start_ms = now_ms
	var p: float = 1.0
	if _duration > 0.0:
		p = clampf(float(now_ms - _start_ms) / 1000.0 / _duration, 0.0, 1.0)
	if not is_equal_approx(p, _progress):
		_progress = p
		queue_redraw()


## Avancement du remplissage, de 0 à 1.
func progress() -> float:
	return _progress


func _draw() -> void:
	var color: Color = TelegraphZone.OUTLINE_COLOR
	draw_circle(Vector2.ZERO, _radius * _progress, Color(color, TelegraphZone.FILL_ALPHA))
	draw_arc(Vector2.ZERO, _radius, 0.0, TAU, TelegraphZone.ARC_POINTS, TelegraphZone.BACK_OUTLINE_COLOR, TelegraphZone.BACK_OUTLINE_WIDTH)
	draw_arc(Vector2.ZERO, _radius, 0.0, TAU, TelegraphZone.ARC_POINTS, color, TelegraphZone.OUTLINE_WIDTH)
