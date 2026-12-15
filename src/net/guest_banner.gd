## Banner of a co-op guest (étape 2a): « L'hôte prépare la suite… », shown whenever the game is
## neither in BUILD nor in COMBAT (the host is on the map, the cards, the shop...), and
## « Connexion à l'hôte… » whenever no snapshot has arrived for a while ([method set_connecting]).
## Display only.
class_name GuestBanner
extends CanvasLayer

## The text shown.
const TEXT := "L'hôte prépare la suite…"
## The text shown while the host's snapshots are not arriving.
const CONNECTING_TEXT := "Connexion à l'hôte…"
const FONT_SIZE := 36
const TEXT_COLOR := Color(0.55, 0.9, 1.0)
const TOP_MARGIN := 120.0
## Above the HUD, under the screens.
const LAYER := 10

var _state: GameState
var _label: Label
var _connecting := false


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


## Shows (or stops showing) « Connexion à l'hôte… » whatever the phase.
func set_connecting(connecting: bool) -> void:
	if connecting == _connecting:
		return
	_connecting = connecting
	_refresh()


## True while « Connexion à l'hôte… » is requested.
func is_connecting() -> bool:
	return _connecting


## The text currently displayed.
func shown_text() -> String:
	return _label.text if _label != null else ""


func _refresh() -> void:
	if _label == null or _state == null:
		return
	_label.text = CONNECTING_TEXT if _connecting else TEXT
	visible = _connecting or (_state.phase != GameState.Phase.BUILD and _state.phase != GameState.Phase.COMBAT)
