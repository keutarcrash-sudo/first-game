class_name TowerView
extends Node2D
## Affichage seul d'une tour chez l'invité : sprite (ou carré si la feuille manque),
## niveau, barre de vie, teinte quand elle est détruite. Aucune logique de jeu.

const FALLBACK_COLOR := Color(0.6, 0.6, 0.7)
const WRECK_TINT := Color(0.4, 0.4, 0.4)

## Id du modèle de tour.
var def_id: String = ""
## Niveau affiché.
var level: int = 1
var _sprite: DirectionalSprite
var _height: float = 48.0
var _hp_ratio: float = 1.0
var _wrecked: bool = false


## Prépare l'image : [param sheet] dessinée [param height_px] de haut ; null = carré.
func setup(sheet: SpriteSheet, height_px: float) -> void:
	_height = height_px
	if sheet == null:
		queue_redraw()
		return
	_sprite = DirectionalSprite.new()
	add_child(_sprite)
	_sprite.setup(sheet, height_px, true)
	if sheet.has_animation(&"idle"):
		_sprite.play(&"idle")


## Met à jour niveau, vie et état détruit.
func show_state(new_level: int, hp_ratio: float, wrecked: bool) -> void:
	level = new_level
	_hp_ratio = hp_ratio
	_wrecked = wrecked
	if _sprite != null:
		_sprite.tint = WRECK_TINT if wrecked else Color.WHITE
	queue_redraw()


## Vrai si la tour est détruite.
func is_wrecked() -> bool:
	return _wrecked


func _draw() -> void:
	if _sprite == null:
		var half: float = _height * 0.5
		draw_rect(Rect2(-half, -half, _height, _height), WRECK_TINT if _wrecked else FALLBACK_COLOR)
	var top: float = -_height * 0.5 - 10.0
	var w: float = 36.0
	draw_rect(Rect2(-w * 0.5, top, w, 4.0), Color(0.0, 0.0, 0.0, 0.7))
	draw_rect(Rect2(-w * 0.5, top, w * clampf(_hp_ratio, 0.0, 1.0), 4.0), Color(0.3, 0.9, 0.3))
