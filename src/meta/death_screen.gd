## Defeat screen (story 007, arbre A): the game's summary — wave reached and
## crystals earned during this game (already banked wave by wave, see
## [code]main.gd[/code]) and the hero's level bar filling from before the game to
## now (volet C2) — with the « Arbre » button (opens the skill web) and
## « Rejouer ». Works while the tree is paused, sits above every other layer
## and stops clicks from reaching the game. Owns no state: it only emits
## [signal tree_pressed] / [signal replay_pressed].
class_name DeathScreen
extends CanvasLayer

## Emitted when the player clicks « Arbre » (the skill web screen opens over this one).
signal tree_pressed
## Emitted when the player clicks « Rejouer ».
signal replay_pressed
## Emitted when the player clicks « Retour au menu » (co-op guest end screen only).
signal menu_pressed

const SCREEN_LAYER := 20  # Above the HUD (1) and the card choice screen (10).
const DIM_COLOR := Color(0.0, 0.0, 0.05, 0.9)
const COLUMN_SEPARATION := 18
const BUTTON_SEPARATION := 24
const TITLE_FONT_SIZE := 52
const INFO_FONT_SIZE := 26
const BUTTON_FONT_SIZE := 26
const TITLE_COLOR := Color(1.0, 0.4, 0.35)
const TEXT_COLOR := Color(0.9, 0.95, 1.0)
const CRYSTALS_COLOR := Color(0.55, 0.9, 1.0)
const BUTTON_SIZE := Vector2(240.0, 54.0)
const LEVEL_BAR_WIDTH := 420.0

var _wave_label: Label
var _crystals_label: Label
var _level_bar: HeroLevelBar
var _title_label: Label
var _tree_button: Button
var _replay_button: Button
var _menu_button: Button


func _init() -> void:
	layer = SCREEN_LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS  # The game is paused while this screen is open.
	visible = false


## Builds the screen (title, the two summary lines, « Arbre » and « Rejouer »).
## Call once, after the screen is in the scene tree.
func setup() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP  # Clicks never reach the arena below.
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
	column.add_theme_constant_override(&"separation", COLUMN_SEPARATION)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(column)
	_title_label = _make_label("Défaite", TITLE_FONT_SIZE, TITLE_COLOR)
	column.add_child(_title_label)
	_wave_label = _make_label("", INFO_FONT_SIZE, TEXT_COLOR)
	column.add_child(_wave_label)
	_crystals_label = _make_label("", INFO_FONT_SIZE, CRYSTALS_COLOR)
	column.add_child(_crystals_label)
	_level_bar = HeroLevelBar.new()
	_level_bar.custom_minimum_size.x = LEVEL_BAR_WIDTH
	_level_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_level_bar.visible = false
	column.add_child(_level_bar)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override(&"separation", BUTTON_SEPARATION)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(buttons)
	_tree_button = _make_button("Arbre", tree_pressed.emit)
	buttons.add_child(_tree_button)
	_replay_button = _make_button("Rejouer", replay_pressed.emit)
	buttons.add_child(_replay_button)
	_menu_button = _make_button("Retour au menu", menu_pressed.emit)
	_menu_button.visible = false
	buttons.add_child(_menu_button)


## Shows the screen for a game that reached wave [param wave_reached] and
## earned [param crystals_earned] crystals over its won waves. The hero's level
## bar fills from [param progress_before] (at the hero choice) to
## [param progress_after] (now), both [method SkillWeb.level_progress]
## dictionaries; it is hidden when [param progress_after] is empty. [param title] is the heading
## (« Défaite » by default; a co-op guest may see « Victoire »).
func open(wave_reached: int, crystals_earned: int, progress_before: Dictionary = {}, progress_after: Dictionary = {}, title: String = "Défaite") -> void:
	_title_label.text = title
	_wave_label.visible = true
	_crystals_label.visible = true
	_tree_button.visible = true
	_replay_button.visible = true
	_menu_button.visible = false
	_wave_label.text = "Vague atteinte : %d" % wave_reached
	_crystals_label.text = "Cristaux gagnés pendant la partie : %d" % crystals_earned
	visible = true
	_level_bar.visible = not progress_after.is_empty()
	if _level_bar.visible:
		_level_bar.animate_to(progress_after if progress_before.is_empty() else progress_before, progress_after)


## Shows the end screen of a co-op guest: [param title] (e.g. « Défaite — vague 4 »), the wave reached
## and only « Retour au menu » (no crystals, no skill web, no replay: the host decides).
## A negative [param wave_reached] hides the wave line (an error message, no game played).
func open_guest(title: String, wave_reached: int) -> void:
	_title_label.text = title
	_wave_label.text = "Vague atteinte : %d" % wave_reached
	_wave_label.visible = wave_reached >= 0
	_crystals_label.visible = false
	_level_bar.visible = false
	_tree_button.visible = false
	_replay_button.visible = false
	_menu_button.visible = true
	visible = true


func _make_button(text: String, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = BUTTON_SIZE
	button.add_theme_font_size_override(&"font_size", BUTTON_FONT_SIZE)
	button.pressed.connect(on_pressed)
	return button


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	return label
