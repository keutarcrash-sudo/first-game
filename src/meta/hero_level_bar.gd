## Hero level bar (volet C2, docs/superpowers/specs/2026-12-10-volet-c2-comprendre-design.md):
## « Niv. N » then a neon bar filled by the crystals earned since the start of the
## level out of those the level needs, and under it « x / y cristaux pour le niv. N+1 » (no arrow: the title fonts lack U+2192).
## Fed with the dictionaries of [method SkillWeb.level_progress]
## ([code]{"level", "current", "needed"}[/code]); display only, it knows no rule.
## [method animate_to] fills it from one progress to another, wrapping at each level
## passed. Always processed, so it also animates while the tree is paused (defeat
## screen). Lay it out in a container or give it a [member Control.custom_minimum_size].
class_name HeroLevelBar
extends Control

const MIN_WIDTH := 200.0
const LEVEL_WIDTH := 78.0  # Room for « Niv. 99 » in the title font.
const ROW_HEIGHT := 30.0  # A 22 px Bangers line.
const BAR_HEIGHT := 16.0
const BAR_TOP := 7.0  # Vertically centres the bar on the level line.
const TEXT_HEIGHT := 24.0
const LEVEL_FONT_SIZE := 22
const TEXT_FONT_SIZE := 16
const BACK_COLOR := Color(0.05, 0.08, 0.15, 0.85)
const FILL_COLOR := Color(1.0, 0.85, 0.25)
const BORDER_COLOR := Color(0.55, 0.9, 1.0)
const LEVEL_COLOR := Color(1.0, 0.9, 0.35)
const TEXT_COLOR := Color(0.9, 0.95, 1.0)
const BORDER_WIDTH := 2.0
## Whole length of [method animate_to], shared by the levels it crosses.
const ANIMATION_SECONDS := 1.0
const ANIMATION_DELAY := 0.15  # The screen is seen before the bar moves.
## Shortest piece of the animation for one level, in seconds.
const MIN_STEP_SECONDS := 0.12

var _level_label: Label
var _text_label: Label
var _level := 1
var _current := 0.0
var _needed := 0
var _tween: Tween


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(MIN_WIDTH, ROW_HEIGHT + TEXT_HEIGHT)
	_level_label = _make_label(LEVEL_FONT_SIZE, LEVEL_COLOR)
	add_child(_level_label)
	_text_label = _make_label(TEXT_FONT_SIZE, TEXT_COLOR)
	add_child(_text_label)
	_layout()
	_update_texts()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout()


## Shows [param progress] at once (a [method SkillWeb.level_progress] dictionary)
## and stops a running animation.
func show_progress(progress: Dictionary) -> void:
	_stop()
	_set_fill(float(progress.get("current", 0)), int(progress.get("level", 1)), int(progress.get("needed", 0)))


## Shows [param from], then fills the bar up to [param to] in about
## [constant ANIMATION_SECONDS] s: to the end of each level passed, back to
## empty with the next level, and on. The levels between the two use a need
## interpolated between theirs (they only flash by). Shows [param to] at once
## when the bar is not in the tree or [param to] is not after [param from].
func animate_to(from: Dictionary, to: Dictionary) -> void:
	show_progress(from)
	var from_level: int = int(from.get("level", 1))
	var to_level: int = int(to.get("level", 1))
	var from_current: float = float(from.get("current", 0))
	var to_current: float = float(to.get("current", 0))
	var from_needed: int = int(from.get("needed", 0))
	var to_needed: int = int(to.get("needed", 0))
	if not is_inside_tree() or to_level < from_level or (to_level == from_level and to_current <= from_current):
		show_progress(to)
		return
	# One step per level shown: [level, start, end, needed]; its length weighs its duration.
	var steps: Array[Array] = []
	for level: int in range(from_level, to_level + 1):
		var needed: int = from_needed
		if level == to_level:
			needed = to_needed
		elif level > from_level:
			var weight: float = float(level - from_level) / float(to_level - from_level)
			needed = roundi(lerpf(float(from_needed), float(to_needed), weight))
		var start: float = from_current if level == from_level else 0.0
		var end: float = to_current if level == to_level else float(needed)
		steps.append([level, start, end, needed])
	var total := 0.0
	for step: Array in steps:
		total += _fraction_of(step[2], step[3]) - _fraction_of(step[1], step[3])
	_tween = create_tween()
	_tween.tween_interval(ANIMATION_DELAY)
	for step: Array in steps:
		var share: float = (_fraction_of(step[2], step[3]) - _fraction_of(step[1], step[3])) / maxf(total, 0.001)
		var seconds: float = maxf(ANIMATION_SECONDS * share, MIN_STEP_SECONDS)
		var level: int = step[0]
		var needed: int = step[3]
		_tween.tween_method(_set_fill.bind(level, needed), float(step[1]), float(step[2]), seconds)
	_tween.tween_callback(_set_fill.bind(to_current, to_level, to_needed))


func _draw() -> void:
	var bar := Rect2(Vector2(LEVEL_WIDTH, BAR_TOP), Vector2(maxf(size.x - LEVEL_WIDTH, 0.0), BAR_HEIGHT))
	draw_rect(bar, BACK_COLOR)
	var fraction: float = _fraction_of(_current, _needed)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * fraction, bar.size.y)), FILL_COLOR)
	draw_rect(bar, Color.BLACK, false, BORDER_WIDTH * 2.0)  # Comic outline under the neon edge.
	draw_rect(bar, BORDER_COLOR, false, BORDER_WIDTH)


## Shown values for [param level]: [param current] of [param needed] crystals.
## The tween calls it with [param current] first (then the bound level and need).
func _set_fill(current: float, level: int, needed: int) -> void:
	_current = current
	_level = level
	_needed = needed
	_update_texts()
	queue_redraw()


func _stop() -> void:
	if _tween != null:
		_tween.kill()
		_tween = null


func _update_texts() -> void:
	_level_label.text = "Niv. %d" % _level
	_text_label.text = "%d / %d cristaux pour le niv. %d" % [floori(_current), _needed, _level + 1]


func _layout() -> void:
	_level_label.position = Vector2.ZERO
	_level_label.size = Vector2(LEVEL_WIDTH, ROW_HEIGHT)
	_text_label.position = Vector2(0.0, ROW_HEIGHT)
	_text_label.size = Vector2(size.x, TEXT_HEIGHT)
	queue_redraw()


static func _fraction_of(current: float, needed: int) -> float:
	return clampf(current / float(needed), 0.0, 1.0) if needed > 0 else 0.0


func _make_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	NeonFonts.style_label(label, NeonFonts.title())
	return label
