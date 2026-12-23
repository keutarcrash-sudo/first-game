## The big number of seconds left to decide, at the top centre of the screen, above the world map
## and the shop (coop 4a). Red under 10 seconds. Each player has his own; it only shows what it
## is told.
class_name CountdownLabel
extends CanvasLayer

## Canvas layer: above the map and place screens.
const LAYER := ItemCard.SCREEN_LAYER + 1
## Font size of the number.
const FONT_SIZE := 40
## Width of the number's black outline.
const OUTLINE_SIZE := 8
## Gap between the top of the screen and the number.
const TOP_MARGIN := 0.0
## Under this many seconds the number turns red.
const URGENT_SECONDS := 10
## Colour of the number.
const TEXT_COLOR := Color(1.0, 1.0, 1.0)
## Colour of the number under [constant URGENT_SECONDS].
const URGENT_COLOR := Color(1.0, 0.3, 0.3)

var _label: Label
var _seconds := -1


func _init() -> void:
	layer = LAYER
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS  # Readable while the game is paused.
	_label = Label.new()
	_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_label.offset_top = TOP_MARGIN
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE  # Never eats a click.
	_label.add_theme_font_size_override(&"font_size", FONT_SIZE)
	_label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_label.add_theme_constant_override(&"outline_size", OUTLINE_SIZE)
	add_child(_label)


func _ready() -> void:
	var font: Font = NeonFonts.title()
	if font != null:
		_label.add_theme_font_override(&"font", font)


## Shows [param seconds], or hides the number when it is -1.
func show_seconds(seconds: int) -> void:
	seconds = maxi(seconds, -1)
	if seconds == _seconds:
		return
	_seconds = seconds
	visible = seconds >= 0
	_label.text = str(seconds)
	_label.add_theme_color_override(&"font_color", URGENT_COLOR if seconds < URGENT_SECONDS else TEXT_COLOR)


## The number shown, -1 when hidden.
func seconds() -> int:
	return _seconds
