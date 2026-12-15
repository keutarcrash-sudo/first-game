class_name HeroView
extends Node2D
## Affichage seul du héros d'un autre joueur chez l'invité : sprite (ou disque),
## orienté vers sa visée, avec une petite barre de vie. Aucune logique de jeu.

## Animations de l'instantané (champ `anim`).
const ANIM_IDLE := 0
const ANIM_RUN := 1
const ANIM_SHOOT := 2
const ANIM_ROLL := 3
const ANIM_DEATH := 4
const ANIM_NAMES: Array[StringName] = [&"idle", &"run", &"shoot", &"roll", &"death"]
const FALLBACK_COLOR := Color(0.4, 0.7, 1.0)
const FALLBACK_RADIUS := 16.0

var _sprite: DirectionalSprite
var _sheet: SpriteSheet
var _anim: int = -1
var _hp: float = 1.0
var _max_hp: float = 1.0
var _tag: NameTag


## Prépare l'image ; [param sheet] null = disque.
func setup(sheet: SpriteSheet, height_px: float) -> void:
	if sheet == null:
		return
	_sheet = sheet
	_sprite = DirectionalSprite.new()
	add_child(_sprite)
	_sprite.setup(sheet, height_px, true)


## Pose le pseudo et la couleur d'équipe au-dessus du héros (le [NameTag] porte alors la barre de vie).
func set_identity(player_name: String, color: Color) -> void:
	if _tag == null:
		_tag = NameTag.new()
		_tag.name = "NameTag"
		_tag.position = Vector2(0.0, -FALLBACK_RADIUS - 24.0)
		add_child(_tag)
	_tag.setup(player_name, color)
	_tag.set_health(clampf(_hp / maxf(_max_hp, 1.0), 0.0, 1.0))
	queue_redraw()


## Le [NameTag] de ce héros, ou null sans identité.
func name_tag() -> NameTag:
	return _tag


## Met à jour position, visée (point du monde), animation et vie.
func show_state(pos: Vector2, aim_dir: Vector2, anim: int, hp: float, max_hp: float) -> void:
	position = pos
	if aim_dir.length_squared() > 0.0001 and _sprite != null:
		_sprite.set_facing(aim_dir.angle())
	if anim != _anim:
		_anim = anim
		if _sprite != null and anim >= 0 and anim < ANIM_NAMES.size() and _sheet.has_animation(ANIM_NAMES[anim]):
			_sprite.play(ANIM_NAMES[anim])
	if not is_equal_approx(hp, _hp) or not is_equal_approx(max_hp, _max_hp):
		_hp = hp
		_max_hp = max_hp
		if _tag != null:
			_tag.set_health(clampf(_hp / maxf(_max_hp, 1.0), 0.0, 1.0))
		queue_redraw()


func _draw() -> void:
	if _sprite == null:
		draw_circle(Vector2.ZERO, FALLBACK_RADIUS, FALLBACK_COLOR)
	if _tag != null:
		return
	var w := 40.0
	var top: float = -FALLBACK_RADIUS - 24.0
	var ratio: float = clampf(_hp / maxf(_max_hp, 1.0), 0.0, 1.0)
	draw_rect(Rect2(-w * 0.5, top, w, 4.0), Color(0.0, 0.0, 0.0, 0.7))
	draw_rect(Rect2(-w * 0.5, top, w * ratio, 4.0), Color(0.3, 0.9, 0.3))
