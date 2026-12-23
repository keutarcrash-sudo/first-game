## Check of the shop's « Pour qui ? » (coop 4a): the picker alone, then the shop screen in solo and in
## co-op (the item stays on the stall until really given).
## Run with: godot --headless -s res://tests/unit/world/recipient_picker_check.gd
## Prints "RECIPIENT PICKER OK" or "RECIPIENT PICKER FAIL: <case>" then quits.
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const PROCS_PATH := "res://assets/data/procs.json"
const SPECS_PATH := "res://assets/data/specializations.json"
const ABILITIES_PATH := "res://assets/data/abilities.json"
const RARITIES_PATH := "res://assets/data/card_rarities.json"
const ITEMS_PATH := "res://assets/data/items.json"


func _init() -> void:
	_main()


func _main() -> void:
	var failed: String = await _run()
	failed = _errors.verdict(failed)
	print("RECIPIENT PICKER %s" % ("OK" if failed.is_empty() else "FAIL: " + failed))
	quit(0 if failed.is_empty() else 1)


func _buttons(node: Node) -> Array[Button]:
	var found: Array[Button] = []
	for child: Node in node.get_children():
		if child.is_queued_for_deletion():
			continue
		if child is Button:
			found.append(child)
		found.append_array(_buttons(child))
	return found


func _button(node: Node, text: String) -> Button:
	for button: Button in _buttons(node):
		if button.text == text:
			return button
	return null


func _run() -> String:
	await process_frame
	var rules: ProcRules = ProcRules.load_from_file(PROCS_PATH)
	var rarities: CardRarities = CardRarities.load_from_file(RARITIES_PATH)
	var specs: SpecializationCatalog = SpecializationCatalog.load_from_file(SPECS_PATH, rules)
	var abilities: AbilityCatalog = AbilityCatalog.load_from_file(ABILITIES_PATH, specs)
	var items: ItemCatalog = ItemCatalog.load_from_file(ITEMS_PATH, rarities, specs, rules, abilities)
	if items == null:
		return "load items"
	var common: ItemDef = null
	var archer_item: ItemDef = null
	for item: ItemDef in items.all():
		if common == null and item.requires_spec.is_empty():
			common = item
		if archer_item == null and item.requires_spec == "archer":
			archer_item = item
	if common == null or archer_item == null:
		return "a common and an archer item"
	var players: Array[Dictionary] = [
		{"peer_id": 1, "name": "Hôte", "color": Color.RED, "spec_id": "archer"},
		{"peer_id": 7, "name": "Zoé", "color": Color.GREEN, "spec_id": "maitre_feu"},
		{"peer_id": 9, "name": "Max", "color": Color.BLUE, "spec_id": "maitre_eau"}]
	var modifiers: Dictionary = {1: PlayerModifiers.new(rules), 7: PlayerModifiers.new(rules), 9: PlayerModifiers.new(rules)}
	(modifiers[7] as PlayerModifiers).take_item(common)
	var check: Callable = func(peer_id: int, item: ItemDef) -> bool:
		for player: Dictionary in players:
			if player["peer_id"] == peer_id:
				return CoopHost.eligible(item, modifiers[peer_id], player["spec_id"])
		return false

	# The picker alone.
	var picker := RecipientPicker.new()
	root.add_child(picker)
	var chosen: Array[int] = []
	var cancelled: Array[int] = [0]
	picker.chosen.connect(func(peer_id: int) -> void: chosen.append(peer_id))
	picker.cancelled.connect(func() -> void: cancelled[0] += 1)
	if picker.visible:
		return "closed at first"
	picker.open(common, players, check)
	if not picker.visible or _buttons(picker).size() != 4:
		return "three players and « Annuler »: %d" % _buttons(picker).size()
	if _button(picker, "Hôte").disabled or not _button(picker, "Zoé").disabled or _button(picker, "Max").disabled:
		return "only the player who has the item is greyed"
	if _button(picker, "Max").get_theme_color(&"font_color") != Color.BLUE:
		return "team colour"
	_button(picker, "Annuler").pressed.emit()
	if picker.visible or not chosen.is_empty() or cancelled[0] != 1:
		return "« Annuler » gives nothing"
	picker.open(archer_item, players, check)
	if _button(picker, "Hôte").disabled or not _button(picker, "Zoé").disabled or not _button(picker, "Max").disabled:
		return "an archer item greys the fire and water heroes"
	_button(picker, "Hôte").pressed.emit()
	if picker.visible or chosen != [1]:
		return "a click chooses: %s" % str(chosen)
	picker.queue_free()

	# The shop, solo: bought at once, as before.
	var shop := ShopScreen.new()
	root.add_child(shop)
	shop.setup(rarities)
	var bought: Array = []
	shop.item_bought.connect(func(item: ItemDef, peer_id: int) -> void: bought.append([item.id, peer_id]))
	var stall: Array[ItemDef] = [common]
	shop.open(stall, items, 1000, true)
	var picked: RecipientPicker = shop.get("_picker")
	shop.call("_on_item_pressed", common)
	if bought != [[common.id, 1]] or picked.visible or not (shop.get("_items") as Array).is_empty():
		return "solo: bought by peer 1 and off the stall: %s" % str(bought)

	# Co-op: the click asks first, and the item stays until really given.
	bought.clear()
	shop.set_recipients(players)
	shop.set_can_receive(check)
	shop.open(stall, items, 1000, true)
	shop.call("_on_item_pressed", common)
	if not picked.visible or not bought.is_empty():
		return "co-op: the click opens « Pour qui ? »"
	_button(picked, "Annuler").pressed.emit()
	if (shop.get("_items") as Array).size() != 1 or not bought.is_empty():
		return "« Annuler » keeps the item on the stall"
	shop.call("_on_item_pressed", common)
	_button(picked, "Max").pressed.emit()
	if bought != [[common.id, 9]] or (shop.get("_items") as Array).size() != 1:
		return "chosen: emitted, still on the stall: %s" % str(bought)
	shop.remove_item(common)
	if not (shop.get("_items") as Array).is_empty():
		return "given: off the stall"

	# A player leaves, or the shop closes: the choice closes.
	shop.open(stall, items, 1000, true)
	shop.call("_on_item_pressed", common)
	shop.set_recipients(players.slice(0, 2))
	if picked.visible:
		return "a departure closes the choice"
	shop.call("_on_item_pressed", common)
	if _button(picked, "Max") != null:
		return "the departed player has no button"
	shop.close()
	if picked.visible:
		return "close() closes the choice"
	shop.open(stall, items, 1000, true)
	if picked.visible:
		return "a reopened shop has no choice open"
	return ""
