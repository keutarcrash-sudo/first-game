class_name NameTag
extends Node2D
## Pseudo d'un joueur et petite barre de vie, affichés au-dessus de son héros (chez l'hôte au-dessus
## des héros des invités, chez l'invité dans chaque [HeroView]). Affichage seul.

const BAR_WIDTH := 40.0
const BAR_HEIGHT := 4.0
const FONT_SIZE := 13
const TEXT_SHADOW := Color(0.0, 0.0, 0.0, 0.8)

var _name: String = ""
var _color: Color = Color.WHITE
var _ratio: float = 1.0


## Donne le pseudo et la couleur d'équipe. [param tag_name] est le pseudo affiché.
func setup(tag_name: String, color: Color) -> void:
	_name = tag_name
	_color = color
	queue_redraw()


## Règle la barre de vie : [param ratio] de 0 à 1.
func set_health(ratio: float) -> void:
	var clamped: float = clampf(ratio, 0.0, 1.0)
	if is_equal_approx(clamped, _ratio):
		return
	_ratio = clamped
	queue_redraw()


## Le pseudo affiché.
func player_name() -> String:
	return _name


## La couleur d'équipe.
func color() -> Color:
	return _color


## La part de vie dessinée (0 à 1).
func health_ratio() -> float:
	return _ratio


func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	var size: Vector2 = font.get_string_size(_name, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE)
	var base := Vector2(-size.x * 0.5, -BAR_HEIGHT - 3.0)
	draw_string(font, base + Vector2(1.0, 1.0), _name, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE, TEXT_SHADOW)
	draw_string(font, base, _name, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE, _color)
	draw_rect(Rect2(-BAR_WIDTH * 0.5, 0.0, BAR_WIDTH, BAR_HEIGHT), Color(0.0, 0.0, 0.0, 0.7))
	draw_rect(Rect2(-BAR_WIDTH * 0.5, 0.0, BAR_WIDTH * _ratio, BAR_HEIGHT), Color(0.3, 0.9, 0.3))
