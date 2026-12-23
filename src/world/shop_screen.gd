## Shop screen (étape 5a, spec §7.1): the items on sale side by side (each at the
## price of its rarity), a crystal repair button and « Partir ». An item too dear
## and an impossible repair (not enough gold, or crystal full) are greyed. A
## bought item leaves the stall. Owns no game state: it emits signals and the
## caller spends the gold, then calls [method refresh].
## In co-op ([method set_recipients]) a click first asks « Pour qui ? » and the item stays on the
## stall until the caller really gave it ([method remove_item]).
class_name ShopScreen
extends CanvasLayer

## Emitted when the player clicks an affordable item ([param peer_id] 1), or in co-op once he chose who
## gets it. In solo the item has already left the stall; in co-op it has not (see [method remove_item]).
## The caller takes the gold and gives the item, then calls [method refresh].
signal item_bought(item: ItemDef, peer_id: int)
## Emitted when the player clicks the crystal repair. The screen stays open; the
## caller takes the gold, repairs, then calls [method refresh].
signal repair_requested
## Emitted when the player clicks « Partir ». The screen hides itself first.
signal left

const ACTION_BUTTON_SIZE := Vector2(320.0, 56.0)

var _items: Array[ItemDef] = []
var _catalog: ItemCatalog
var _price_of_base: Callable  # func(base: int) -> int, the shop discount (arbre B1); invalid = none.
var _rarities: CardRarities
var _gold := 0
var _crystal_full := false
var _gold_label: Label
var _row: HBoxContainer
var _repair_button: Button
var _recipients: Array[Dictionary] = []  # Co-op players; empty in solo.
var _can_receive: Callable = Callable()  # func(peer_id: int, item: ItemDef) -> bool.
var _picker: RecipientPicker
var _picked_item: ItemDef  # The item « Pour qui ? » is about.
var _notice: Label  # Who got what: the HUD banner is under this screen.


func _init() -> void:
	layer = ItemCard.SCREEN_LAYER
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS  # Works while the game is paused.


func _ready() -> void:
	var column: VBoxContainer = ItemCard.build_overlay(self, "Magasin")
	_gold_label = ItemCard.make_label("", ItemCard.PRICE_FONT_SIZE, ItemCard.PRICE_COLOR)
	_gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gold_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	column.add_child(_gold_label)
	_notice = ItemCard.make_label("", ItemCard.PRICE_FONT_SIZE, ItemCard.NAME_COLOR)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.autowrap_mode = TextServer.AUTOWRAP_OFF
	_notice.visible = false
	column.add_child(_notice)
	_row = ItemCard.make_row()
	column.add_child(_row)
	var actions: HBoxContainer = ItemCard.make_row()
	column.add_child(actions)
	_repair_button = ItemCard.make_button("", ACTION_BUTTON_SIZE)
	_repair_button.pressed.connect(func() -> void: repair_requested.emit())
	actions.add_child(_repair_button)
	var leave_button: Button = ItemCard.make_button("Partir", ACTION_BUTTON_SIZE)
	leave_button.pressed.connect(_on_leave_pressed)
	actions.add_child(leave_button)
	_picker = RecipientPicker.new()
	_picker.chosen.connect(_on_recipient_chosen)
	add_child(_picker)  # Last: above the stall.


## Gives the screen the rarities (frame colours and labels). Call once before
## [method open].
func setup(rarities: CardRarities) -> void:
	_rarities = rarities


## Opens the shop with [param items] on sale (drawn once on entry, spec §8bis),
## prices and repair numbers from [param catalog], the player's [param gold] and
## whether the crystal is at full health ([param crystal_full]). [param price_of_base], a
## [code]func(base: int) -> int[/code] such as [method PlayerModifiers.shop_price], turns
## each catalog price into the price shown and charged (Bon client, arbre B1); left empty,
## the catalog price is used. The screen must be in the tree.
func open(items: Array[ItemDef], catalog: ItemCatalog, gold: int, crystal_full: bool, price_of_base: Callable = Callable()) -> void:
	_items.assign(items)
	_catalog = catalog
	_price_of_base = price_of_base
	_picker.close()
	_notice.visible = false
	refresh(gold, crystal_full)
	visible = true


## Hides the screen without emitting anything (the co-op host decides at zero).
func close() -> void:
	_picker.close()
	visible = false


## Co-op: the players an item can go to ([code]{peer_id, name, color, spec_id}[/code] entries, the
## host included). Empty (solo): a click buys at once. A change closes an open « Pour qui ? ».
func set_recipients(players: Array[Dictionary]) -> void:
	_recipients.assign(players)
	_picker.close()


## Co-op: [param check], a [code]func(peer_id: int, item: ItemDef) -> bool[/code], tells who may
## receive an item (the others are greyed).
func set_can_receive(check: Callable) -> void:
	_can_receive = check


## Takes [param item] off the stall (co-op: once really given).
func remove_item(item: ItemDef) -> void:
	_items.erase(item)
	_rebuild_stall()


## Shows [param text] under the gold until the shop is opened again.
func show_notice(text: String) -> void:
	_notice.text = text
	_notice.visible = true


## Redraws the stall and the repair button for [param gold] and [param crystal_full]
## (after a purchase or a repair).
func refresh(gold: int, crystal_full: bool) -> void:
	_gold = gold
	_crystal_full = crystal_full
	_gold_label.text = "Or : %d" % gold
	_rebuild_stall()
	var cost: int = _repair_price()
	var can_pay: bool = gold >= cost
	_repair_button.text = "Réparer le cristal : +%d PV (%d or)" % [roundi(_catalog.crystal_repair_hp), cost]
	_repair_button.disabled = not can_pay or crystal_full
	_repair_button.add_theme_color_override(&"font_disabled_color", ItemCard.UNAFFORDABLE_COLOR if not can_pay else ItemCard.DISABLED_COLOR)


func _rebuild_stall() -> void:
	ItemCard.clear(_row)
	for item: ItemDef in _items:
		var price: int = _price(item)
		var card: Button = ItemCard.build(item, _rarities, price, price <= _gold)
		card.pressed.connect(_on_item_pressed.bind(item))
		_row.add_child(card)


func _on_item_pressed(item: ItemDef) -> void:
	if _price(item) > _gold or not _items.has(item):
		return
	if not _recipients.is_empty():
		_picked_item = item
		_picker.open(item, _recipients, _can_receive)
		return
	remove_item(item)
	item_bought.emit(item, 1)


func _on_recipient_chosen(peer_id: int) -> void:
	if _items.has(_picked_item):
		item_bought.emit(_picked_item, peer_id)


func _price(item: ItemDef) -> int:
	return _shown_price(_catalog.price_of(item))


# Crystal repair price, discounted like the items (Bon client, arbre B1).
func _repair_price() -> int:
	return _shown_price(_catalog.crystal_repair_cost)


func _shown_price(base: int) -> int:
	if not _price_of_base.is_valid():
		return base
	return int(_price_of_base.call(base))


func _on_leave_pressed() -> void:
	visible = false
	left.emit()
