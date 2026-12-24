## « Pour qui ? » (coop 4a): one button per player, in his team colour, and « Annuler ». A player the
## item cannot go to is greyed. Owns no game state: it emits the choice and hides itself.
class_name RecipientPicker
extends Control

## A player was clicked.
signal chosen(peer_id: int)
## « Annuler » was clicked.
signal cancelled

const BUTTON_SIZE := Vector2(240.0, 64.0)
const TITLE := "Pour qui ?"
## Backdrop behind the choice: dark enough that the shop cards do not show through.
const BACKDROP_COLOR := Color(0.02, 0.02, 0.05, 0.94)

var _item_label: Label
var _row: HBoxContainer


func _init() -> void:
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP  # The stall below cannot be clicked meanwhile.
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = BACKDROP_COLOR
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", ItemCard.COLUMN_SPACING)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(column)
	var title: Label = ItemCard.make_label(TITLE, ItemCard.TITLE_FONT_SIZE, ItemCard.TEXT_COLOR)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	column.add_child(title)
	_item_label = ItemCard.make_label("", ItemCard.NAME_FONT_SIZE, ItemCard.NAME_COLOR)
	_item_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_item_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	column.add_child(_item_label)
	_row = ItemCard.make_row()
	column.add_child(_row)
	var cancel: Button = ItemCard.make_button("Annuler", BUTTON_SIZE)
	cancel.pressed.connect(_on_cancel_pressed)
	column.add_child(cancel)


## Shows the choice for [param item] among [param players] ([code]{peer_id, name, color, spec_id}[/code]
## entries). [param can_receive], a [code]func(peer_id: int, item: ItemDef) -> bool[/code], greys the
## players it refuses (invalid: nobody is greyed). The [param marked] players are already proposed
## (vote mode): ticked, and clickable to take the proposal back.
func open(item: ItemDef, players: Array[Dictionary], can_receive: Callable, marked: Array[int] = []) -> void:
	_item_label.text = item.display_name
	ItemCard.clear(_row)
	for player: Dictionary in players:
		var peer_id: int = player["peer_id"]
		var color: Color = player["color"]
		var button: Button = ItemCard.make_button(("✓ " if marked.has(peer_id) else "") + str(player["name"]), BUTTON_SIZE)
		ItemCard.apply_frame(button, color)
		for theme_color: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color"]:
			button.add_theme_color_override(theme_color, color)
		button.disabled = not marked.has(peer_id) and can_receive.is_valid() and not can_receive.call(peer_id, item)
		button.pressed.connect(_on_player_pressed.bind(peer_id))
		_row.add_child(button)
	visible = true


## Hides the choice without emitting anything.
func close() -> void:
	visible = false


func _on_player_pressed(peer_id: int) -> void:
	close()
	chosen.emit(peer_id)


func _on_cancel_pressed() -> void:
	close()
	cancelled.emit()
