## The « Prêt » button and « Prêts : x/y », low on the right of the screen, above the world map and
## the shop (coop 4a, when the lobby turned the countdown off). Each player has his own: it tells what
## he clicks and shows what it is told.
class_name ReadyButton
extends CanvasLayer

## The player clicked: he is ([param ready]) or is no longer ready.
signal toggled(ready: bool)
## The host clicked « Forcer » (Démocrachie, countdown off): the vote is decided now.
signal force_pressed
## Emitted when a new decision screen opens: « not ready » again, without [signal toggled].
signal screen_opened
## Emitted each time the count shown changes.
signal count_changed

const LAYER := ItemCard.SCREEN_LAYER + 1
const MARGIN := 16.0
## Raised above the bottom right button of the map (« C'est parti ! ») and below the shop's cards.
const BOTTOM_MARGIN := 108.0
const SPACING := 12
const FONT_SIZE := 24
const OUTLINE_SIZE := 6
const BUTTON_MIN_SIZE := Vector2(140.0, 52.0)
const TEXT := "Prêt"
const PRESSED_TEXT := "Prêt !"
const FORCE_TEXT := "Forcer"
## « Forcer » stays locked this long after it (re)appears: a double click must not decide the next
## vote before anyone could vote.
const FORCE_ARM_SECONDS := 0.6
const COUNT_TEXT := "Prêts : %d/%d"
const PRESSED_MODULATE := Color(0.5, 1.0, 0.55)

var _button: Button
var _label: Label
var _force_button: Button
var _wanted := false  # A decision screen is open.
var _force_arming := 0  # Latest arming of « Forcer »: an older timer unlocks nothing.
var _total := -1  # Players awaited: -1 unknown yet, 0 nothing to be ready for.


func _init() -> void:
	layer = LAYER
	visible = false
	var box := HBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.offset_left = -MARGIN
	box.offset_right = -MARGIN
	box.offset_top = -BOTTOM_MARGIN
	box.offset_bottom = -BOTTOM_MARGIN
	box.add_theme_constant_override(&"separation", SPACING)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE  # Only the button takes clicks.
	add_child(box)
	_label = Label.new()
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override(&"font_size", FONT_SIZE)
	_label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_label.add_theme_constant_override(&"outline_size", OUTLINE_SIZE)
	box.add_child(_label)
	_button = Button.new()
	_button.text = TEXT
	_button.toggle_mode = true
	_button.focus_mode = Control.FOCUS_NONE  # Space launches the wave, it must not click here.
	_button.custom_minimum_size = BUTTON_MIN_SIZE
	_button.add_theme_font_size_override(&"font_size", FONT_SIZE)
	_button.toggled.connect(_on_button_toggled)
	box.add_child(_button)
	_force_button = Button.new()
	_force_button.text = FORCE_TEXT
	_force_button.focus_mode = Control.FOCUS_NONE
	_force_button.custom_minimum_size = BUTTON_MIN_SIZE
	_force_button.add_theme_font_size_override(&"font_size", FONT_SIZE)
	_force_button.visible = false
	_force_button.pressed.connect(_on_force_pressed)
	box.add_child(_force_button)


func _ready() -> void:
	var font: Font = NeonFonts.title()
	if font != null:
		_label.add_theme_font_override(&"font", font)
		_button.add_theme_font_override(&"font", font)
		_force_button.add_theme_font_override(&"font", font)


## A new decision screen: « not ready » again, and shown.
func show_for_screen() -> void:
	_button.set_pressed_no_signal(false)
	_refresh_button()
	_wanted = true
	_refresh_visible()
	screen_opened.emit()


## No decision screen: hidden.
func hide_button() -> void:
	_wanted = false
	_refresh_visible()


## Shows or hides « Forcer » (the host only, while a vote is open). Each call that shows it is a new
## vote: it is locked for [constant FORCE_ARM_SECONDS].
func set_force_visible(shown: bool) -> void:
	_force_button.visible = shown
	_force_arming += 1
	_force_button.disabled = shown
	if shown and is_inside_tree():
		var arming: int = _force_arming
		get_tree().create_timer(FORCE_ARM_SECONDS, true, false, true).timeout.connect(func() -> void:
			if arming == _force_arming:
				_force_button.disabled = false)


## True when this player is « Prêt ».
func is_ready_pressed() -> bool:
	return _button.button_pressed


## Same as a click on « Prêt » (the shop's « Partir » in Démocrachie). Nothing when hidden.
func toggle() -> void:
	if visible:
		_button.button_pressed = not _button.button_pressed


## Same as a click on « Forcer » (the host's Space key). Nothing while it is hidden or locked.
func press_force() -> void:
	if _force_button.visible:
		_on_force_pressed()


func _on_force_pressed() -> void:
	if not _force_button.disabled:
		force_pressed.emit()


## [param ready] players of [param total] are ready. A [param total] of 0 hides the button (the
## screen has nothing to be ready for, a treasure for instance).
func set_count(ready: int, total: int) -> void:
	_total = maxi(total, 0)
	_label.text = COUNT_TEXT % [ready, _total]
	_refresh_visible()
	count_changed.emit()


## The count text shown.
func text_shown() -> String:
	return _label.text


func _on_button_toggled(pressed: bool) -> void:
	_refresh_button()
	toggled.emit(pressed)


func _refresh_button() -> void:
	_button.text = PRESSED_TEXT if _button.button_pressed else TEXT
	_button.modulate = PRESSED_MODULATE if _button.button_pressed else Color.WHITE


func _refresh_visible() -> void:
	visible = _wanted and _total != 0
