## Banner of a co-op guest (étape 2a): « L'hôte prépare la suite… », shown whenever the game is
## neither in BUILD nor in COMBAT (the host is on the map, the cards, the shop...). Display only.
class_name GuestBanner
extends CanvasLayer

## The text shown.
const TEXT := "L'hôte prépare la suite…"
const FONT_SIZE := 36
const TEXT_COLOR := Color(0.55, 0.9, 1.0)
const TOP_MARGIN := 120.0
## Above the HUD, under the screens.
const LAYER := 10

var _state: GameState
var _label: Label


## Builds the label and follows [param state]'s phase.
func setup(state: GameState) -> void:
	layer = LAYER
	_label = Label.new()
	_label.text = TEXT
	_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_label.offset_top = TOP_MARGIN
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override(&"font_size", FONT_SIZE)
	_label.add_theme_color_override(&"font_color", TEXT_COLOR)
	NeonFonts.style_label(_label, NeonFonts.title())
	add_child(_label)
	_state = state
	state.phase_changed.connect(_refresh.unbind(1))
	_refresh()


func _refresh() -> void:
	visible = _state.phase != GameState.Phase.BUILD and _state.phase != GameState.Phase.COMBAT
