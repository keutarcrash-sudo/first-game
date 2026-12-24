## Shop screen (étape 5a, spec §7.1): the items on sale side by side (each at the
## price of its rarity), a crystal repair button and « Partir ». An item too dear
## and an impossible repair (not enough gold, or crystal full) are greyed. A
## bought item leaves the stall. Owns no game state: it emits signals and the
## caller spends the gold, then calls [method refresh].
## In co-op ([method set_recipients]) a click first asks « Pour qui ? » and the item stays on the
## stall until the caller really gave it ([method remove_item]).
## In vote mode ([method open_vote], co-op Démocrachie) nothing is bought: the clicks only change this
## player's ballot ([signal ballot_changed]), each card shows the proposals and their voters' dots, and
## « Partir » says « Prêt » ([signal ready_requested]).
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
## Vote mode: this player's ballot changed ([code]article -> copies[/code], see [BallotBox]).
signal ballot_changed(ballot: Dictionary)
## Vote mode: « Partir » was clicked (« Prêt » or no longer).
signal ready_requested

const ACTION_BUTTON_SIZE := Vector2(320.0, 56.0)
const REMOVE_BUTTON_SIZE := Vector2(72.0, 56.0)
const VOTE_TEXT := "Votez !"
## Vote mode is taller (proposals under the cards): tighter rows, a narrower « Partir » and a blank on
## the right that keeps the buttons clear of « Prêt » and « Forcer ».
const VOTE_COLUMN_SPACING := 8
const VOTE_LEAVE_SIZE := Vector2(200.0, 56.0)
const VOTE_ACTIONS_BLANK := 260.0
const MINE_MARK := "✓ "
const VOTES_TEXT := "Voix : %d"
const REPAIR_VOTES_TEXT := " · %d demandée(s) par toi"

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
var _voting := false
var _my_peer := 1
var _vote_seq := -1  # Number of the screen voted on.
var _ballot: Dictionary = {}  # Vote mode: this player's ballot.
var _adopt_ballot := false  # Just opened: the first votes received give back the ballot the host has.
var _tally: Dictionary = {}  # article -> {peer_id: copies}
var _dots: Dictionary = {}  # article -> Array[Color]
var _prices: Dictionary = {}  # Vote mode: item id -> the host's price.
var _vote_repair_cost := 0
var _vote_repair_hp := 0.0
var _column: VBoxContainer
var _blank: Control
var _leave_button: Button
var _leave_shown := true
var _remove_repair_button: Button
var _repair_dots: VoteDots
var _repair_votes: Label


func _init() -> void:
	layer = ItemCard.SCREEN_LAYER
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS  # Works while the game is paused.


func _ready() -> void:
	var column: VBoxContainer = ItemCard.build_overlay(self, "Magasin")
	_column = column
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
	var repair_box := VBoxContainer.new()
	repair_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actions.add_child(repair_box)
	var repair_row := HBoxContainer.new()
	repair_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	repair_box.add_child(repair_row)
	_repair_button = ItemCard.make_button("", ACTION_BUTTON_SIZE)
	_repair_button.pressed.connect(_on_repair_pressed)
	repair_row.add_child(_repair_button)
	_remove_repair_button = ItemCard.make_button("−1", REMOVE_BUTTON_SIZE)
	_remove_repair_button.pressed.connect(_on_remove_repair_pressed)
	_remove_repair_button.visible = false
	repair_row.add_child(_remove_repair_button)
	_repair_dots = VoteDots.new()
	repair_box.add_child(_repair_dots)
	_repair_votes = ItemCard.make_label("", ItemCard.TEXT_FONT_SIZE, ItemCard.TEXT_COLOR)
	_repair_votes.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_repair_votes.autowrap_mode = TextServer.AUTOWRAP_OFF
	repair_box.add_child(_repair_votes)
	_leave_button = ItemCard.make_button("Partir", ACTION_BUTTON_SIZE)
	_leave_button.pressed.connect(_on_leave_pressed)
	_leave_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	actions.add_child(_leave_button)
	_blank = Control.new()
	_blank.custom_minimum_size.x = VOTE_ACTIONS_BLANK
	_blank.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blank.visible = false
	actions.add_child(_blank)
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
	_voting = false
	_ballot = {}
	_tally = {}
	_dots = {}
	_prices = {}
	_leave_shown = true
	_set_layout(false)
	refresh(gold, crystal_full)
	visible = true


## Vote mode: opens the stall for the player [param my_peer] with the host's [param prices]
## ([code]item id -> price[/code]) and repair numbers, the same on every screen. The ballot starts
## empty and the first [method set_votes] gives back what the host already has of it; the same
## [param seq] again while open (a player left, a resync) keeps the ballot and « Pour qui ? ». The
## screen must be in the tree.
func open_vote(items: Array[ItemDef], catalog: ItemCatalog, gold: int, crystal_full: bool, my_peer: int, prices: Dictionary, repair_cost: int, repair_hp: float, seq: int = -1) -> void:
	var again: bool = visible and _voting and seq == _vote_seq
	_vote_seq = seq
	_items.assign(items)
	_catalog = catalog
	_price_of_base = Callable()
	_voting = true
	_my_peer = my_peer
	if not again:
		_picker.close()
		_ballot = {}
		_adopt_ballot = true
		_tally = {}
		_dots = {}
	_prices = prices.duplicate()
	_vote_repair_cost = repair_cost
	_vote_repair_hp = repair_hp
	_notice.visible = false
	_set_layout(true)
	refresh(gold, crystal_full)
	visible = true


## True when the screen is opened as a vote.
func is_voting() -> bool:
	return _voting


## This player's ballot (vote mode).
func ballot() -> Dictionary:
	return _ballot.duplicate()


## Vote mode: [param tally] is [code]{article: {peer_id: copies}}[/code], [param dots] the matching
## [code]{article: Array[Color]}[/code]. Ignored outside an open vote.
func set_votes(tally: Dictionary, dots: Dictionary) -> void:
	if not _voting or not visible:
		return
	_tally = tally.duplicate(true)
	_dots = dots.duplicate()
	if _adopt_ballot:
		_adopt_ballot = false
		for article: Variant in _tally:
			if article is String and _tally[article] is Dictionary and _tally[article].get(_my_peer) is int:
				_ballot[article] = _tally[article][_my_peer]
	refresh(_gold, _crystal_full)


## Vote mode: « Partir » is shown only when there is a « Prêt » to say ([param shown]), marked when
## this player is [param ready].
func set_leave_state(shown: bool, ready: bool) -> void:
	_leave_shown = shown
	_leave_button.visible = shown
	_leave_button.text = "Partir ✓" if ready else "Partir"


## Hides the screen without emitting anything (the co-op host decides at zero).
func close() -> void:
	_picker.close()
	visible = false


## True when the item [param item_id] is still on the stall.
func has_item(item_id: String) -> bool:
	return _items.any(func(item: ItemDef) -> bool: return item.id == item_id)


## The items on the stall.
func items() -> Array[ItemDef]:
	return _items.duplicate()


## Co-op: the players an item can go to ([code]{peer_id, name, color, spec_id}[/code] entries, the
## host included). Empty (solo): a click buys at once. A change closes an open « Pour qui ? »; in vote
## mode it stays open with the new list, and the proposals for a player no longer listed are dropped.
func set_recipients(players: Array[Dictionary]) -> void:
	_recipients.assign(players)
	if not _voting:
		_picker.close()
		return
	var peers: Array = _recipients.map(func(player: Dictionary) -> int: return player["peer_id"])
	for article: String in _ballot.keys():
		var parsed: Dictionary = BallotBox.parse_item(article)
		if not parsed.is_empty() and not peers.has(parsed["peer_id"]):
			_ballot.erase(article)
	if _picker.visible:
		_open_picker(_picked_item)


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


## The crystal's state last given to the screen.
func crystal_full() -> bool:
	return _crystal_full


## Redraws the stall and the repair button for [param gold] and [param crystal_full]
## (after a purchase or a repair).
func refresh(gold: int, crystal_full: bool) -> void:
	_gold = gold
	_crystal_full = crystal_full
	_gold_label.text = "Or : %d · %s" % [gold, VOTE_TEXT] if _voting else "Or : %d" % gold
	_rebuild_stall()
	var cost: int = _repair_price()
	var mine: int = int(_ballot.get(BallotBox.REPAIR, 0))
	var can_pay: bool = gold >= (cost * (mine + 1) if _voting else cost)
	var hp: float = _vote_repair_hp if _voting else _catalog.crystal_repair_hp
	_repair_button.text = "Réparer le cristal : +%d PV (%d or)" % [roundi(hp), cost]
	_repair_button.disabled = not can_pay or crystal_full or mine >= MajorityVote.MAX_COPIES
	_repair_button.add_theme_color_override(&"font_disabled_color", ItemCard.UNAFFORDABLE_COLOR if not can_pay else ItemCard.DISABLED_COLOR)
	_remove_repair_button.visible = _voting and mine > 0
	var colors: Array[Color] = []
	colors.assign(_dots.get(BallotBox.REPAIR, []))
	_repair_dots.set_colors(colors)
	_repair_dots.visible = _voting
	_repair_votes.visible = _voting
	_repair_votes.text = VOTES_TEXT % colors.size() + (REPAIR_VOTES_TEXT % mine if mine > 0 else "")
	_leave_button.visible = _leave_shown
	if not _voting:
		_leave_button.text = "Partir"


func _set_layout(voting: bool) -> void:
	_column.add_theme_constant_override(&"separation", VOTE_COLUMN_SPACING if voting else ItemCard.COLUMN_SPACING)
	_leave_button.custom_minimum_size = VOTE_LEAVE_SIZE if voting else ACTION_BUTTON_SIZE
	_blank.visible = voting


func _rebuild_stall() -> void:
	ItemCard.clear(_row)
	for item: ItemDef in _items:
		var price: int = _price(item)
		var affordable: bool = price <= _gold or _has_proposal(item.id)  # His own can be taken back.
		var card: Button = ItemCard.build(item, _rarities, price, affordable)
		card.pressed.connect(_on_item_pressed.bind(item))
		if not _voting:
			_row.add_child(card)
			continue
		var box := VBoxContainer.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_theme_constant_override(&"separation", 0)
		box.add_child(card)
		_add_proposals(box, item)
		_row.add_child(box)


## Under the card: one line per player the item is proposed for (mine marked), and the total.
func _add_proposals(box: VBoxContainer, item: ItemDef) -> void:
	var total := 0
	for player: Dictionary in _recipients:
		var article: String = BallotBox.item_article(item.id, player["peer_id"])
		var colors: Array[Color] = []
		colors.assign(_dots.get(article, []))
		var mine: bool = _ballot.has(article)
		if colors.is_empty() and not mine:
			continue
		total += colors.size()
		var line := HBoxContainer.new()
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label: Label = ItemCard.make_label((MINE_MARK if mine else "") + "pour " + str(player["name"]), ItemCard.TEXT_FONT_SIZE, player["color"])
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		line.add_child(label)
		var dots := VoteDots.new()
		dots.custom_minimum_size.x = VoteDots.SPACING * float(colors.size())
		dots.set_colors(colors)
		line.add_child(dots)
		box.add_child(line)
	if total > 0:
		var votes: Label = ItemCard.make_label(VOTES_TEXT % total, ItemCard.TEXT_FONT_SIZE, ItemCard.TEXT_COLOR)
		votes.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(votes)


func _has_proposal(item_id: String) -> bool:
	for player: Dictionary in _recipients:
		if _ballot.has(BallotBox.item_article(item_id, player["peer_id"])):
			return true
	return false


func _on_item_pressed(item: ItemDef) -> void:
	if not _items.has(item) or (_price(item) > _gold and not (_voting and _has_proposal(item.id))):
		return
	if not _recipients.is_empty():
		_open_picker(item)
		return
	remove_item(item)
	item_bought.emit(item, 1)


## « Pour qui ? » for [param item], his own proposals ticked (vote mode).
func _open_picker(item: ItemDef) -> void:
	_picked_item = item
	var marked: Array[int] = []
	for player: Dictionary in _recipients:
		if _voting and _ballot.has(BallotBox.item_article(item.id, player["peer_id"])):
			marked.append(player["peer_id"])
	_picker.open(item, _recipients, _can_receive, marked)


func _on_recipient_chosen(peer_id: int) -> void:
	if not _items.has(_picked_item):
		return
	if not _voting:
		item_bought.emit(_picked_item, peer_id)
		return
	var article: String = BallotBox.item_article(_picked_item.id, peer_id)
	if _ballot.has(article):
		_ballot.erase(article)
	else:
		_ballot[article] = 1
	_send_ballot()


func _on_repair_pressed() -> void:
	if not _voting:
		repair_requested.emit()
		return
	_ballot[BallotBox.REPAIR] = int(_ballot.get(BallotBox.REPAIR, 0)) + 1
	_send_ballot()


func _on_remove_repair_pressed() -> void:
	var left_copies: int = int(_ballot.get(BallotBox.REPAIR, 0)) - 1
	if left_copies > 0:
		_ballot[BallotBox.REPAIR] = left_copies
	else:
		_ballot.erase(BallotBox.REPAIR)
	_send_ballot()


func _send_ballot() -> void:
	_adopt_ballot = false
	refresh(_gold, _crystal_full)
	ballot_changed.emit(_ballot.duplicate())


func _price(item: ItemDef) -> int:
	if _voting:
		return int(_prices.get(item.id, 0))
	return _shown_price(_catalog.price_of(item))


# Crystal repair price, discounted like the items (Bon client, arbre B1).
func _repair_price() -> int:
	if _voting:
		return _vote_repair_cost
	return _shown_price(_catalog.crystal_repair_cost)


func _shown_price(base: int) -> int:
	if not _price_of_base.is_valid():
		return base
	return int(_price_of_base.call(base))


func _on_leave_pressed() -> void:
	if _voting:
		ready_requested.emit()
		return
	visible = false
	left.emit()
