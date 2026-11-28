## Small red arrows at the screen edge pointing to towers that were hit recently
## and are off screen. Only shown in COMBAT. Display only (towers T3).
class_name TowerAlertPointer
extends Control

const EDGE_MARGIN: float = 40.0
const ARROW_SIZE: float = 14.0
const ARROW_COLOR: Color = Color(1.0, 0.25, 0.2)

var _towers: Node2D
var _state: GameState
var _alert_window: float = 0.0


## Starts watching the Tower children of [param towers]; an arrow shows while a tower was hit
## less than [param alert_window] seconds ago. Full-screen, ignores the mouse.
func setup(towers: Node2D, state: GameState, alert_window: float) -> void:
	_towers = towers
	_state = state
	_alert_window = alert_window
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if _towers == null or _state == null or _state.phase != GameState.Phase.COMBAT:
		return
	var screen: Rect2 = Rect2(Vector2.ZERO, get_viewport_rect().size)
	var inner: Rect2 = screen.grow(-EDGE_MARGIN)
	var centre: Vector2 = screen.get_center()
	var canvas: Transform2D = get_viewport().get_canvas_transform()
	for child: Node in _towers.get_children():
		var tower: Tower = child as Tower
		if tower == null or tower.is_queued_for_deletion() or tower.is_wrecked():
			continue
		if tower.seconds_since_hit() > _alert_window:
			continue
		var screen_pos: Vector2 = canvas * tower.global_position
		if inner.has_point(screen_pos):
			continue
		var dir: Vector2 = (screen_pos - centre).normalized()
		var spot: Vector2 = _edge_point(centre, dir, inner)
		var side: Vector2 = dir.orthogonal()
		var tip: Vector2 = spot + dir * ARROW_SIZE
		draw_colored_polygon(PackedVector2Array([tip, spot + side * ARROW_SIZE * 0.6, spot - side * ARROW_SIZE * 0.6]), ARROW_COLOR)


## Point where the ray from [param centre] along [param dir] leaves [param inner].
func _edge_point(centre: Vector2, dir: Vector2, inner: Rect2) -> Vector2:
	var half: Vector2 = inner.size * 0.5
	var scale_x: float = half.x / absf(dir.x) if absf(dir.x) > 0.0001 else INF
	var scale_y: float = half.y / absf(dir.y) if absf(dir.y) > 0.0001 else INF
	return centre + dir * minf(scale_x, scale_y)
