## Start menu shown before the hero choice: « Solo » (the usual game) or
## « Coop » (online lobby). Owns no game state: it only emits signals.
class_name StartMenuScreen
extends CanvasLayer

## The player chose the solo game.
signal solo_pressed
## The player chose online co-op.
signal coop_pressed

const SCREEN_LAYER := 10
const DIM_COLOR := Color(0.0, 0.0, 0.05, 0.9)
const TITLE_FONT_SIZE := 64
const BUTTON_FONT_SIZE := 32
const BUTTON_SIZE := Vector2(300.0, 64.0)
const COLUMN_SPACING := 28
const TEXT_COLOR := Color(0.9, 0.95, 1.0)
const VERSION_FONT_SIZE := 20
const VERSION_COLOR := Color(0.9, 0.95, 1.0, 0.6)
const VERSION_MARGIN := 16.0

var _coop_button: Button


func _init() -> void:
	layer = SCREEN_LAYER
	visible = false


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = DIM_COLOR
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", COLUMN_SPACING)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(column)
	var title := Label.new()
	title.text = "Que veux-tu jouer ?"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override(&"font_size", TITLE_FONT_SIZE)
	title.add_theme_color_override(&"font_color", TEXT_COLOR)
	NeonFonts.style_label(title, NeonFonts.title())
	column.add_child(title)
	column.add_child(_make_button("Solo", solo_pressed.emit))
	_coop_button = _make_button("Coop", coop_pressed.emit)
	column.add_child(_coop_button)
	root.add_child(_make_version_label())


## Shows the menu.
func open() -> void:
	visible = true


## Enables or disables « Coop » (disabled when the network config failed to load).
func set_coop_enabled(enabled: bool) -> void:
	_coop_button.disabled = not enabled


## Small « Version vN » text in the bottom-right corner, to tell builds apart.
func _make_version_label() -> Label:
	var label := Label.new()
	label.text = GameVersion.label_text(GameVersion.read())
	label.add_theme_font_size_override(&"font_size", VERSION_FONT_SIZE)
	label.add_theme_color_override(&"font_color", VERSION_COLOR)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, int(VERSION_MARGIN))
	label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	return label


func _make_button(text: String, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE  # Space starts waves: a focused button must not react to it.
	button.custom_minimum_size = BUTTON_SIZE
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override(&"font_size", BUTTON_FONT_SIZE)
	button.pressed.connect(func() -> void:
		visible = false
		on_pressed.call())
	return button
