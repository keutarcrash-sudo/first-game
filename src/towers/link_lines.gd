## Draws the links between placed towers (towers T2c, spec §3.1): a neon line in the
## link colour between each linked pair, and the names of a tower's links under it while
## the cursor is over its body. Fed by the [TowerPlacer] ([method show_links]) after every
## placement, pick-up and end of wave. Placed under the towers node, with its transform,
## so the lines run under the tower images.
class_name LinkLines
extends Node2D

## Width in pixels of the bright core of a link line.
const CORE_WIDTH := 2.0
## Width in pixels of the soft glow around it.
const GLOW_WIDTH := 7.0
const GLOW_ALPHA := 0.3
const FONT_SIZE := 14
## Gap in pixels between a tower's body and its first link name.
const LABEL_GAP := 14.0
const LABEL_LINE := 16.0
const LABEL_WIDTH := 200.0

var _segments: Array[Dictionary] = []  # { "from": Vector2, "to": Vector2, "color": Color }
var _labels: Array[Dictionary] = []  # { "at": Vector2, "radius": float, "names": PackedStringArray, "colors": Array[Color] }
var _hovered: int = -1  # Index in _labels of the tower under the cursor, -1 for none.


## Shows [param segments] ([code]{ "from": Vector2, "to": Vector2, "color": Color }[/code],
## local positions) and, for hovering, [param labels] ([code]{ "at": Vector2, "radius":
## float, "names": PackedStringArray, "colors": Array }[/code], one per linked tower).
func show_links(segments: Array[Dictionary], labels: Array[Dictionary]) -> void:
	_segments = segments
	_labels = labels
	_hovered = -1
	set_process(not _labels.is_empty())
	queue_redraw()


## Number of line segments shown.
func segment_count() -> int:
	return _segments.size()


func _ready() -> void:
	set_process(not _labels.is_empty())


func _process(_delta: float) -> void:
	var mouse: Vector2 = get_local_mouse_position()
	var hovered: int = -1
	for index: int in _labels.size():
		var label: Dictionary = _labels[index]
		var radius: float = label["radius"]
		if mouse.distance_squared_to(label["at"] as Vector2) <= radius * radius:
			hovered = index
			break
	if hovered != _hovered:
		_hovered = hovered
		queue_redraw()


func _draw() -> void:
	for segment: Dictionary in _segments:
		var color: Color = segment["color"]
		draw_line(segment["from"] as Vector2, segment["to"] as Vector2, Color(color, GLOW_ALPHA), GLOW_WIDTH, true)
		draw_line(segment["from"] as Vector2, segment["to"] as Vector2, color, CORE_WIDTH, true)
	if _hovered < 0 or _hovered >= _labels.size():
		return
	var label: Dictionary = _labels[_hovered]
	draw_link_names(self, label["at"] as Vector2, float(label["radius"]), label["names"] as PackedStringArray, label["colors"] as Array)


## Draws [param names] (each in the colour of the same index in [param colors]) centred
## under a tower of body [param radius] at [param at], on [param canvas]. Shared with the
## placement preview.
static func draw_link_names(canvas: CanvasItem, at: Vector2, radius: float, names: PackedStringArray, colors: Array) -> void:
	var font: Font = NeonFonts.numbers()
	if font == null:
		font = ThemeDB.fallback_font
	var baseline: Vector2 = at + Vector2(-LABEL_WIDTH * 0.5, radius + LABEL_GAP + FONT_SIZE)
	for index: int in names.size():
		var color: Color = colors[index] if index < colors.size() else Color.WHITE
		canvas.draw_string(font, baseline + Vector2(0.0, LABEL_LINE * index), names[index], HORIZONTAL_ALIGNMENT_CENTER, LABEL_WIDTH, FONT_SIZE, color)
