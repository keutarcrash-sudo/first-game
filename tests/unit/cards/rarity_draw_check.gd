## Logic check for CardPool rarity draw and reroll. Run with:
## godot --headless -s res://tests/unit/cards/rarity_draw_check.gd
## Prints "RARITY OK" or "RARITY FAIL: <name>" then quits.
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const RARITIES_PATH := "res://assets/data/card_rarities.json"
const TOWERS_PATH := "res://assets/data/towers.json"
const COPIES := 10  # Cards per rarity in the big catalog.


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("RARITY OK")
	else:
		print("RARITY FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


## Share of rare, epic and legendary cards over many draws on [param wave].
func _high_share(rarities: CardRarities, wave: int) -> float:
	var pool: CardPool = _pool(_big_cards(), PlayerModifiers.new(null), rarities, func(_id: String) -> bool: return true)
	var high := 0
	var total := 0
	for i: int in 2000:
		for card: CardDef in pool.draw(wave):
			total += 1
			if card.rarity in [&"rare", &"epic", &"legendary"]:
				high += 1
	return float(high) / float(total)


func _card(id: String, rarity: StringName) -> CardDef:
	var card := CardDef.new()
	card.id = id
	card.display_name = id
	card.rarity = rarity
	return card


func _catalog(cards: Array[CardDef]) -> CardCatalog:
	var catalog := CardCatalog.new()
	catalog.offered_per_choice = 3
	catalog.cards = cards
	return catalog


func _big_cards() -> Array[CardDef]:
	var cards: Array[CardDef] = []
	for rarity: StringName in CardRarities.IDS:
		for i: int in COPIES:
			cards.append(_card("%s_%d" % [rarity, i], rarity))
	return cards


func _pool(cards: Array[CardDef], mods: PlayerModifiers, rarities: CardRarities, unlocked: Callable) -> CardPool:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	return CardPool.new(_catalog(cards), mods, rng, PackedStringArray(), 0, "", rarities, unlocked)


## Returns the name of the first failing check, or "" if all pass.
func _run() -> String:
	var rarities: CardRarities = CardRarities.load_from_file(RARITIES_PATH)
	if rarities == null:
		return "load_rarities"
	var always := func(_id: String) -> bool: return true
	var never := func(_id: String) -> bool: return false

	# No duplicate within an offer, and a full offer when the pool is large.
	var pool: CardPool = _pool(_big_cards(), PlayerModifiers.new(null), rarities, always)
	for i: int in 200:
		var offer: Array[CardDef] = pool.draw(1)
		if offer.size() != 3:
			return "full_offer_size"
		var seen: Dictionary = {}
		for card: CardDef in offer:
			if seen.has(card.id):
				return "duplicate_in_offer"
			seen[card.id] = true

	# Once a legendary is taken, none is offered again.
	var mods := PlayerModifiers.new(null)
	var big: Array[CardDef] = _big_cards()
	mods.take(big[big.size() - 1])
	if not mods.took_legendary():
		return "fixture_took_legendary"
	var no_legend_pool: CardPool = _pool(big, mods, rarities, always)
	for i: int in 200:
		for card: CardDef in no_legend_pool.draw(5):
			if card.rarity == &"legendary":
				return "legendary_after_taken"

	# A pool of 2 cards gives an offer of 2.
	var small: Array[CardDef] = [_card("a", &"common"), _card("b", &"rare")]
	if _pool(small, PlayerModifiers.new(null), rarities, always).draw(1).size() != 2:
		return "small_pool_offer"

	# Ability card absent while the ability is locked, present once unlocked.
	var skill: CardDef = _card("skill", &"common")
	skill.requires_ability = "wave"
	var skill_cards: Array[CardDef] = [skill, _card("other", &"common")]
	for i: int in 50:
		for card: CardDef in _pool(skill_cards, PlayerModifiers.new(null), rarities, never).draw(1):
			if card.id == "skill":
				return "ability_card_while_locked"
	var unlocked_ids: Array[String] = []
	for card: CardDef in _pool(skill_cards, PlayerModifiers.new(null), rarities, always).draw(1):
		unlocked_ids.append(card.id)
	if not unlocked_ids.has("skill"):
		return "ability_card_when_unlocked"

	# requires_card: only once the other card has been taken.
	var base: CardDef = _card("base", &"common")
	var follow: CardDef = _card("follow", &"common")
	follow.requires_card = "base"
	var chain: Array[CardDef] = [base, follow]
	for card: CardDef in _pool(chain, PlayerModifiers.new(null), rarities, always).draw(1):
		if card.id == "follow":
			return "requires_card_before_taken"
	var chain_mods := PlayerModifiers.new(null)
	chain_mods.take(base)
	var after: Array[String] = []
	for card: CardDef in _pool(chain, chain_mods, rarities, always).draw(1):
		after.append(card.id)
	if not after.has("follow"):
		return "requires_card_after_taken"

	# Reroll price rises by one step per reroll and resets with begin_choice().
	var cost_pool: CardPool = _pool(_big_cards(), PlayerModifiers.new(null), rarities, always)
	cost_pool.begin_choice()
	var first_cost: int = cost_pool.reroll_cost()
	cost_pool.reroll(1)
	if cost_pool.reroll_cost() != rarities.reroll_cost(1) or cost_pool.reroll_cost() <= first_cost:
		return "reroll_cost_rises"
	cost_pool.begin_choice()
	if cost_pool.reroll_cost() != first_cost:
		return "reroll_cost_resets"

	# Legendary taken: reroll() never offers one either.
	for i: int in 200:
		for card: CardDef in no_legend_pool.reroll(5):
			if card.rarity == &"legendary":
				return "legendary_after_taken_reroll"

	# Exclusions: other spec, locked by default, max_stacks reached.
	var other_spec: CardDef = _card("other_spec", &"common")
	other_spec.requires_spec = "mage"
	var locked: CardDef = _card("locked", &"common")
	locked.locked_by_default = true
	var maxed: CardDef = _card("maxed", &"common")
	maxed.max_stacks = 1
	var excl_mods := PlayerModifiers.new(null)
	excl_mods.take(maxed)
	var excl_cards: Array[CardDef] = [other_spec, locked, maxed, _card("fine", &"common")]
	var excl_pool: CardPool = _pool(excl_cards, excl_mods, rarities, always)  # spec id "" so "mage" is another spec.
	for i: int in 50:
		var ids: Array[String] = []
		for card: CardDef in excl_pool.draw(1):
			ids.append(card.id)
		if ids != ["fine"]:
			return "exclusions_%s" % str(ids)

	# Empty pool.
	var empty_pool: CardPool = _pool([], PlayerModifiers.new(null), rarities, always)
	if not empty_pool.draw(1).is_empty():
		return "empty_pool_draw"
	if empty_pool.can_draw(1):
		return "empty_pool_can_draw"

	# Wave growth: higher rarities are more frequent on wave 8 than on wave 1.
	if _high_share(rarities, 8) <= _high_share(rarities, 1):
		return "wave_growth"

	# Wave 1: commons are about half of the cards (weight 50 out of 100).
	var stats_pool: CardPool = _pool(_big_cards(), PlayerModifiers.new(null), rarities, always)
	var commons := 0
	var total := 0
	for i: int in 2000:
		for card: CardDef in stats_pool.draw(1):
			total += 1
			if card.rarity == &"common":
				commons += 1
	var share: float = float(commons) / float(total)
	if share < 0.45 or share > 0.55:
		return "common_share_%f" % share
	return _run_plans(rarities, always)


## Towers T2a « Plans » cards: min_wave, already unlocked tower, catalog validation.
func _run_plans(rarities: CardRarities, always: Callable) -> String:
	var plan: CardDef = _card("plans_tesla", &"uncommon")
	plan.max_stacks = 1
	plan.min_wave = 2
	plan.effects.append({"type": "unlock_tower", "tower_id": "tesla"})
	var plan_cards: Array[CardDef] = [plan, _card("filler", &"common")]
	var starting: Array[StringName] = [&"cannon", &"frost"]
	var mods := PlayerModifiers.new(null)
	mods.set_starting_towers(starting)
	var pool: CardPool = _pool(plan_cards, mods, rarities, always)
	for i: int in 50:
		for card: CardDef in pool.draw(1):
			if card.id == "plans_tesla":
				return "plan_on_wave_1"
	var wave_2: Array[String] = []
	for card: CardDef in pool.draw(2):
		wave_2.append(card.id)
	if not wave_2.has("plans_tesla"):
		return "plan_on_wave_2"
	if pool.plans_left() != [plan]:
		return "plans_left_before_unlock"
	mods.unlock_tower(&"tesla")  # As the treasure would, without taking the card.
	for i: int in 50:
		for card: CardDef in pool.draw(3):
			if card.id == "plans_tesla":
				return "plan_after_tower_unlocked"
	if not pool.plans_left().is_empty():
		return "plans_left_after_unlock"

	var towers: TowerStats = TowerStats.load_from_file(TOWERS_PATH)
	if towers == null:
		return "load_towers"
	var raw := {"id": "plans_x", "display_name": "Plans : X", "description": "x", "rarity": "uncommon", "max_stacks": 1, "min_wave": 2, "effects": [{"type": "unlock_tower", "tower_id": "tesla"}]}
	var parsed: CardDef = CardCatalog._parse_card(raw, 0, "test", null, null, rarities, null, towers)
	if parsed == null or parsed.min_wave != 2 or parsed.unlocked_tower() != &"tesla":
		return "catalog_accepts_known_tower"
	raw["effects"] = [{"type": "unlock_tower", "tower_id": "laser"}]
	if CardCatalog._parse_card(raw, 0, "test", null, null, rarities, null, towers) != null:
		return "catalog_refuses_unknown_tower"
	return ""
