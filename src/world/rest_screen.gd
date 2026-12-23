## Rest screen (étape 5a, spec §7.3): two choices, only one possible — heal the
## hero or repair the crystal. Shows the real amounts given by the caller. Owns
## no game state: it only emits [signal hero_chosen] or [signal crystal_chosen].
## A choice whose target is already full is greyed out (« PV au max »); when both
## are, « Retour à la carte » emits [signal back_requested] instead.
## In vote mode (co-op Démocrachie) the buttons emit [signal rest_voted] and the screen stays open,
## with the voters' dots under each choice ([method set_vote_dots]).
class_name RestScreen
extends CanvasLayer

## Emitted when the player picks the hero heal. The screen hides itself first.
signal hero_chosen
## Emitted when the player picks the crystal repair. The screen hides itself first.
signal crystal_chosen
## Emitted by « Retour à la carte » (offered only when hero and crystal are both
## full). The screen hides itself first.
signal back_requested
## Vote mode: the player clicked a choice ([code]"heal"[/code], [code]"repair"[/code] or
## [code]"continue"[/code]). The screen stays open.
signal rest_voted(option: String)

const CHOICE_SIZE := Vector2(300.0, 160.0)
const BACK_BUTTON_SIZE := Vector2(320.0, 56.0)
const FULL_TEXT := "PV au max"
const HEAL := "heal"
const REPAIR := "repair"
const CONTINUE := "continue"
const VOTE_TEXT := "Votez !"
const VOTE_FONT_SIZE := 26
const VOTE_COLOR := Color(1.0, 0.9, 0.35)

var _hero_button: Button
var _crystal_button: Button
var _back_button: Button
var _vote_label: Label
var _dots: Dictionary = {}  # option -> VoteDots
var _voting := false


func _init() -> void:
	layer = ItemCard.SCREEN_LAYER
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS  # Works while the game is paused.


func _ready() -> void:
	var column: VBoxContainer = ItemCard.build_overlay(self, "Repos : un seul choix")
	_vote_label = ItemCard.make_label(VOTE_TEXT, VOTE_FONT_SIZE, VOTE_COLOR)
	_vote_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NeonFonts.style_label(_vote_label, NeonFonts.title())
	column.add_child(_vote_label)
	var row: HBoxContainer = ItemCard.make_row()
	column.add_child(row)
	_hero_button = _make_choice(ItemIcon.category_color(&"survival"))
	_hero_button.pressed.connect(_on_choice_pressed.bind(true))
	_add_with_dots(row, _hero_button, HEAL)
	_crystal_button = _make_choice(ItemIcon.category_color(&"utility"))
	_crystal_button.pressed.connect(_on_choice_pressed.bind(false))
	_add_with_dots(row, _crystal_button, REPAIR)
	var actions: HBoxContainer = ItemCard.make_row()
	column.add_child(actions)
	_back_button = ItemCard.make_button("Retour à la carte", BACK_BUTTON_SIZE)
	_back_button.pressed.connect(_on_back_pressed)
	_add_with_dots(actions, _back_button, CONTINUE)


## Opens the screen: the hero choice heals [param hero_heal] hit points (already
## computed from the hero's maximum), the crystal choice repairs [param crystal_heal].
## [param hero_full] / [param crystal_full]: that target is at its maximum, its
## choice is disabled; both full shows « Retour à la carte », or « Continuer » when
## [param can_go_back] is false (no other place to pick). [param voting]: vote mode, where a full
## team only has « Continuer ». The screen must be in the tree.
func open(hero_heal: float, crystal_heal: float, hero_full: bool, crystal_full: bool, can_go_back: bool = true, voting: bool = false) -> void:
	_voting = voting
	_vote_label.visible = voting
	set_vote_dots({})
	for dots: VoteDots in _dots.values():
		dots.visible = voting
	_hero_button.text = "Soigner le héros\n%s" % (FULL_TEXT if hero_full else "+%d PV" % roundi(hero_heal))
	_hero_button.disabled = hero_full
	_crystal_button.text = "Réparer le cristal\n%s" % (FULL_TEXT if crystal_full else "+%d PV" % roundi(crystal_heal))
	_crystal_button.disabled = crystal_full
	_back_button.visible = hero_full and crystal_full
	_back_button.text = "Retour à la carte" if can_go_back and not voting else "Continuer"
	(_dots[CONTINUE] as VoteDots).visible = voting and _back_button.visible
	visible = true


## Dots under the choices: [code]{option: Array[Color]}[/code].
func set_vote_dots(dots: Dictionary) -> void:
	for option: String in _dots:
		var colors: Array[Color] = []
		colors.assign(dots.get(option, []))
		(_dots[option] as VoteDots).set_colors(colors)


## [param button] in [param row], with the dots of [param option] under it.
func _add_with_dots(row: HBoxContainer, button: Button, option: String) -> void:
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(box)
	box.add_child(button)
	var dots := VoteDots.new()
	dots.visible = false
	box.add_child(dots)
	_dots[option] = dots


## Hides the screen without emitting anything (the co-op host decides at zero).
func close() -> void:
	visible = false


func _make_choice(color: Color) -> Button:
	var button: Button = ItemCard.make_button("", CHOICE_SIZE)
	button.add_theme_color_override(&"font_color", color)
	button.add_theme_color_override(&"font_hover_color", color.lightened(0.3))
	ItemCard.apply_frame(button, color)
	return button


func _on_choice_pressed(hero: bool) -> void:
	if _voting:
		rest_voted.emit(HEAL if hero else REPAIR)
		return
	visible = false
	if hero:
		hero_chosen.emit()
	else:
		crystal_chosen.emit()


func _on_back_pressed() -> void:
	if _voting:
		rest_voted.emit(CONTINUE)
		return
	visible = false
	back_requested.emit()
