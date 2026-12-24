## Démocrachie: draws one player's planned towers (the « ghosts », half transparent, with their
## label) and the preview of the selection under the cursor, red when the spot or the price is refused. It only
## shows what its [PlanController] holds; visible in BUILD.
class_name PlanView
extends Node2D

## Opacity of a ghost.
const GHOST_ALPHA := 0.5
## World pixels: the camera is zoomed out in BUILD.
const FONT_SIZE := 40
const LABEL_WIDTH := 320.0
const OUTLINE_SIZE := 8
const RING_WIDTH := 2.0
const RING_POINTS := 48

var _controller: PlanController
var _placer: TowerPlacer
var _field: Rect2
var _sprites: Dictionary = {}  # Label -> DirectionalSprite
var _preview: DirectionalSprite
var _preview_kind: StringName = &""


## [param placer] gives the tower images and ranges, [param field] the arena.
func setup(controller: PlanController, placer: TowerPlacer, field: Rect2) -> void:
	_controller = controller
	_placer = placer
	_field = field
	controller.selection_changed.connect(_rebuild)
	_preview = DirectionalSprite.new()
	_preview.visible = false
	add_child(_preview)
	_rebuild()


## Number of ghosts shown.
func ghost_count() -> int:
	return _sprites.size()


func _rebuild() -> void:
	var seen: Dictionary = {}
	for ghost: Dictionary in _controller.ghosts():
		var label: String = ghost["label"]
		seen[label] = true
		var sprite: DirectionalSprite = _sprites.get(label)
		if sprite == null:
			sprite = DirectionalSprite.new()
			sprite.modulate.a = GHOST_ALPHA
			add_child(sprite)
			_sprites[label] = sprite
			_dress(sprite, ghost["kind"])
		sprite.position = ghost["spot"]
	for label: String in _sprites.keys():
		if not seen.has(label):
			(_sprites[label] as Node).queue_free()
			_sprites.erase(label)
	queue_redraw()


func _dress(sprite: DirectionalSprite, kind: StringName) -> void:
	var sheet: SpriteSheet = _placer.sheet_of(kind)
	sprite.visible = sheet != null
	if sheet != null:
		sprite.setup(sheet, _placer.tower_stats().def_of(kind).height_px, true)
		sprite.play(&"idle")


func _process(_delta: float) -> void:
	visible = _controller.state == null or _controller.state.phase == GameState.Phase.BUILD
	var kind: StringName = _controller.selected_kind()
	var mouse: Vector2 = get_local_mouse_position()
	if kind != _preview_kind and kind != &"":
		_preview_kind = kind
		_dress(_preview, kind)
	_preview.position = mouse
	_preview.visible = kind != &"" and _field.has_point(mouse) and _placer.sheet_of(kind) != null
	queue_redraw()


func _draw() -> void:
	var stats: TowerStats = _placer.tower_stats()
	var font: Font = NeonFonts.title()
	if font == null:
		font = ThemeDB.fallback_font
	for ghost: Dictionary in _controller.ghosts():
		var spot: Vector2 = ghost["spot"]
		var radius: float = ghost["radius"]
		draw_arc(spot, radius, 0.0, TAU, RING_POINTS, Color(PlanController.GHOST_COLOR, GHOST_ALPHA), RING_WIDTH)
		var at: Vector2 = spot + Vector2(-LABEL_WIDTH * 0.5, radius + FONT_SIZE)
		draw_string_outline(font, at, ghost["label"], HORIZONTAL_ALIGNMENT_CENTER, LABEL_WIDTH, FONT_SIZE, OUTLINE_SIZE, Color.BLACK)
		draw_string(font, at, ghost["label"], HORIZONTAL_ALIGNMENT_CENTER, LABEL_WIDTH, FONT_SIZE, PlanController.GHOST_COLOR)
	var kind: StringName = _controller.selected_kind()
	var mouse: Vector2 = get_local_mouse_position()
	if kind == &"" or not _field.has_point(mouse) or stats.def_of(kind) == null:
		return
	var payable: bool = _controller.selected_record() != null \
			or _controller.price_of_next(kind) <= _controller.budget() - _controller.spent()
	var valid: bool = payable and _controller.is_spot_valid(mouse, kind)
	var color: Color = TowerPlacer.VALID_COLOR if valid else TowerPlacer.INVALID_COLOR
	_preview.tint = color
	draw_arc(mouse, _placer.range_of(kind, _controller.selected_record()), 0.0, TAU, RING_POINTS, color, RING_WIDTH)
