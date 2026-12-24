## Co-op build grid, like a battleship board: thin neon lines over the field and the name of each
## cell ("B3") in its top-left corner, so players can call out places. Shown only during BUILD;
## display only, never created in solo. Columns are letters (A, B... Z, AA...), rows numbers from 1.
class_name BattleGrid
extends Node2D

const LINE_COLOR := Color(25.0 / 255.0, 227.0 / 255.0, 1.0, 0.25)
## -1: always one screen pixel. A width in field pixels vanishes when the camera zooms out.
const LINE_WIDTH := -1.0
const LABEL_COLOR := Color(25.0 / 255.0, 227.0 / 255.0, 1.0, 0.45)
const LABEL_SIZE := 24
## Gap between a cell's top-left corner and its name, in field pixels.
const LABEL_MARGIN := Vector2(8.0, 6.0)

var _field_rect: Rect2
var _cell_size := 0.0
var _state: GameState


## Letters of the column [param index] (0-based): 0 is "A", 25 "Z", 26 "AA".
static func column_name(index: int) -> String:
	var name_so_far := ""
	var rest: int = index
	while rest >= 0:
		name_so_far = String.chr("A".unicode_at(0) + rest % 26) + name_so_far
		rest = floori(rest / 26.0) - 1
	return name_so_far


## Name of the cell at [param column] and [param row] (both 0-based): (1, 2) is "B3".
static func cell_name(column: int, row: int) -> String:
	return "%s%d" % [column_name(column), row + 1]


## Lays the grid over [param field_rect] with square cells of side [param cell_size] and follows
## the phase of [param state]: visible during BUILD only.
func setup(field_rect: Rect2, cell_size: float, state: GameState) -> void:
	_field_rect = field_rect
	_cell_size = cell_size
	_state = state
	if not _state.phase_changed.is_connected(_on_phase_changed):
		_state.phase_changed.connect(_on_phase_changed)
	_on_phase_changed(_state.phase)
	queue_redraw()


## Number of columns; a partial cell at the right edge counts.
func columns() -> int:
	return ceili(_field_rect.size.x / _cell_size) if _cell_size > 0.0 else 0


## Number of rows; a partial cell at the bottom edge counts.
func rows() -> int:
	return ceili(_field_rect.size.y / _cell_size) if _cell_size > 0.0 else 0


## Column and row (0-based) of the cell holding [param point], or (-1, -1) off the field.
func cell_at(point: Vector2) -> Vector2i:
	if _cell_size <= 0.0 or not _field_rect.has_point(point):
		return Vector2i(-1, -1)
	return Vector2i(((point - _field_rect.position) / _cell_size).floor())


func _on_phase_changed(phase: GameState.Phase) -> void:
	visible = phase == GameState.Phase.BUILD


func _draw() -> void:
	var top_left: Vector2 = _field_rect.position
	var bottom_right: Vector2 = _field_rect.end
	# Inner lines only: the arena's own border closes the outer cells.
	for column: int in range(1, columns()):
		var x: float = top_left.x + column * _cell_size
		draw_line(Vector2(x, top_left.y), Vector2(x, bottom_right.y), LINE_COLOR, LINE_WIDTH)
	for row: int in range(1, rows()):
		var y: float = top_left.y + row * _cell_size
		draw_line(Vector2(top_left.x, y), Vector2(bottom_right.x, y), LINE_COLOR, LINE_WIDTH)
	var font: Font = NeonFonts.title()
	if font == null:
		return
	var baseline: Vector2 = LABEL_MARGIN + Vector2(0.0, font.get_ascent(LABEL_SIZE))
	for column: int in columns():
		for row: int in rows():
			draw_string(font, top_left + Vector2(column, row) * _cell_size + baseline, cell_name(column, row),
				HORIZONTAL_ALIGNMENT_LEFT, -1.0, LABEL_SIZE, LABEL_COLOR)
