## Logic check for the co-op team effects (coop 3, task 5): what a guest's card or item does to the
## team (host modifiers), to the guest's hero, and not to the host's hero.
## Run with: godot --headless -s res://tests/unit/net/coop_team_effects_check.gd
## Prints "COOP TEAM EFFECTS OK" or "COOP TEAM EFFECTS FAIL: <case>" then quits.
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const STATS_PATH := "res://assets/data/hero_stats.json"
const PROCS_PATH := "res://assets/data/procs.json"
const COOP_PATH := "res://assets/data/coop.json"
const ITEMS_PATH := "res://assets/data/items.json"
const RARITIES_PATH := "res://assets/data/card_rarities.json"
const SPECS_PATH := "res://assets/data/specializations.json"
const ABILITIES_PATH := "res://assets/data/abilities.json"


## A shop screen that draws nothing (the check has no tree).
class StubShop:
	extends ShopScreen

	func refresh(_gold: int, _crystal_full: bool) -> void:
		pass


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	print("COOP TEAM EFFECTS %s" % ("OK" if failed.is_empty() else "FAIL: " + failed))
	quit(0 if failed.is_empty() else 1)


func _card(id: String, effect: Dictionary) -> CardDef:
	var card := CardDef.new()
	card.id = id
	card.display_name = id
	card.rarity = &"common"
	card.effects.append(effect)
	return card


func _item(id: String, effect: Dictionary) -> ItemDef:
	var item := ItemDef.new()
	item.id = id
	item.display_name = id
	item.effects.append(effect)
	return item


func _hero(stats: HeroStats, rules: ProcRules, modifiers: PlayerModifiers) -> Hero:
	var hero := Hero.new()
	hero.setup(stats, Rect2(Vector2.ZERO, stats.arena_size), Node2D.new(), rules)
	hero.equip(SpecializationDef.new(), modifiers, RandomNumberGenerator.new())
	return hero


func _run() -> String:
	var stats: HeroStats = HeroStats.load_from_file(STATS_PATH)
	var procs: ProcRules = ProcRules.load_from_file(PROCS_PATH)
	var coop: CoopRules = CoopRules.load_from(COOP_PATH)
	if stats == null or procs == null or coop == null:
		return "load data"
	var main: Node = (load("res://src/game/main.gd") as GDScript).new()  # Not in the tree: no _ready.
	var host_mods := PlayerModifiers.new(procs)
	var guest_mods := PlayerModifiers.new(procs)
	var host_hero: Hero = _hero(stats, procs, host_mods)
	var guest_hero: Hero = _hero(stats, procs, guest_mods)
	main.set("_modifiers", host_mods)
	main.set("_coop_rules", coop)
	main.set("_hero", host_hero)

	# A tower cost card lowers the host's price (the towers read it); the counter stays with the guest.
	var before: int = host_mods.tower_cost(100)
	main.call("apply_guest_card", guest_hero, _card("ingenieur", {"type": "tower_cost_mult", "value": 0.8}))
	if host_mods.tower_cost(100) >= before:
		return "tower cost card lowers the host's price"
	if guest_mods.stacks_of("ingenieur") != 1 or host_mods.stacks_of("ingenieur") != 0:
		return "stack kept on the guest only"

	# A plan unlocks the tower for the team.
	if host_mods.is_tower_unlocked(&"tesla"):
		return "tesla locked at first"
	main.call("apply_guest_card", guest_hero, _card("plans_tesla", {"type": "unlock_tower", "tower_id": "tesla"}))
	if not host_mods.is_tower_unlocked(&"tesla"):
		return "plan unlocks the tower for the team"

	# A speed card: the guest's hero goes faster, the host's does not.
	main.call("apply_guest_card", guest_hero, _card("pas_leger", {"type": "move_speed_bonus", "value": 0.1}))
	if absf(guest_mods.move_speed_factor() - 1.1) > 0.0001 or host_mods.move_speed_factor() != 1.0:
		return "speed card for the guest hero only"

	# damage_bonus is a hero effect: the host's damage_multiplier does not move.
	var damage_before: float = host_mods.damage_multiplier()
	main.call("apply_guest_card", guest_hero, _card("puissance", {"type": "damage_bonus", "value": 0.5}))
	if host_mods.damage_multiplier() != damage_before or guest_mods.damage_multiplier() <= damage_before:
		return "damage_bonus stays on the guest"

	# Max HP: the guest's hero gets the bonus once its modifiers change; the host's hero none.
	var guest_max: float = guest_hero.health().max_hp
	var host_max: float = host_hero.health().max_hp
	main.call("_apply_hero_survival", guest_hero, guest_mods)  # Already applied: nothing yet.
	main.call("apply_guest_card", guest_hero, _card("costaud", {"type": "hero_max_hp_bonus", "value": 20.0}))
	main.call("_apply_hero_survival", guest_hero, guest_mods)
	main.call("_apply_hero_survival", guest_hero, guest_mods)  # Twice: the bonus is given once.
	if absf(guest_hero.health().max_hp - (guest_max + 20.0)) > 0.001 or host_hero.health().max_hp != host_max:
		return "max hp bonus once, on the guest hero: %f" % guest_hero.health().max_hp

	# The crystal heal of a guest's card reaches the host's modifiers signal (the crystal).
	var healed: Array[float] = []
	host_mods.heal_requested.connect(func(amount: float) -> void: healed.append(amount))
	main.call("apply_guest_card", guest_hero, _card("reparation", {"type": "heal_crystal", "value": 30.0}))
	if healed != [30.0]:
		return "heal_crystal of a guest heals the crystal once: %s" % str(healed)

	# An evolution key: no stack on the host, but the evolution check sees the card as owned.
	if host_mods.team_has_card("condensateur"):
		return "evolution card not owned at first"
	main.call("apply_guest_card", guest_hero, _card("condensateur", {"type": "evolution_key"}))
	if not host_mods.team_has_card("condensateur") or host_mods.stacks_of("condensateur") != 0:
		return "evolution card counts for the team without a stack"
	# Same for an item.
	main.call("apply_guest_item", guest_hero, _item("tresor", {"type": "crystal_damage_reduction", "value": 0.2}))
	if not host_mods.team_owns_item("tresor") or host_mods.crystal_damage_factor() >= 1.0 or not guest_mods.owns_item("tresor") or host_mods.owns_item("tresor"):
		return "item: team effect on the host, ownership for the evolutions, item on the guest"
	var capped: String = _check_team_caps(main, procs, stats, coop, host_mods, host_hero, guest_hero, guest_mods)
	if not capped.is_empty():
		return capped
	var wired: String = _check_wiring(main, stats, procs)
	if wired.is_empty():
		wired = _check_rest_and_shop(main, procs, host_hero, guest_hero, host_mods, guest_mods)
	main.free()
	return wired


## The rest heals every hero of the team by the fraction of its own maximum; the shop gives to the host.
func _check_rest_and_shop(main: Node, procs: ProcRules, host_hero: Hero, guest_hero: Hero, host_mods: PlayerModifiers, guest_mods: PlayerModifiers) -> String:
	var rarities: CardRarities = CardRarities.load_from_file(RARITIES_PATH)
	var specs: SpecializationCatalog = SpecializationCatalog.load_from_file(SPECS_PATH, procs)
	var abilities: AbilityCatalog = AbilityCatalog.load_from_file(ABILITIES_PATH, specs)
	var items: ItemCatalog = ItemCatalog.load_from_file(ITEMS_PATH, rarities, specs, procs, abilities)
	if items == null:
		return "load items"
	var roster := HeroRoster.new()
	roster.add(host_hero)
	roster.add(guest_hero)
	var state := GameState.new(100)
	state.begin_map()
	state.begin_place()
	var coop_host := CoopHost.new()
	main.set("_roster", roster)
	main.set("_state", state)
	main.set("_item_catalog", items)
	main.set("_coop_host", coop_host)
	guest_hero.health().add_max(60.0)
	var fraction: float = items.rest_hero_heal_fraction
	host_hero.health().current = 10.0
	guest_hero.health().current = 10.0
	if main.call("_heroes_full"):
		return "the rest sees hurt heroes"
	main.call("_on_rest_hero_chosen")
	var host_max: float = host_hero.health().max_hp
	var guest_max: float = guest_hero.health().max_hp
	if absf(host_hero.health().current - minf(10.0 + host_max * fraction, host_max)) > 0.01:
		return "the rest heals the host's hero: %f" % host_hero.health().current
	if absf(guest_hero.health().current - minf(10.0 + guest_max * fraction, guest_max)) > 0.01:
		return "the rest heals the guest's hero by its own maximum: %f" % guest_hero.health().current
	if state.phase != GameState.Phase.BUILD:
		return "the rest ends the place"
	host_hero.health().current = host_max
	guest_hero.health().current = guest_max - 1.0
	if main.call("_heroes_full"):
		return "one hurt hero: the rest is not full"
	guest_hero.health().current = guest_max
	if not main.call("_heroes_full"):
		return "every hero full: the rest is full"
	# The shop is the host's: the item goes to his hero, paid by the pot.
	var shop := StubShop.new()
	main.set("_shop_screen", shop)
	main.set("_crystal", Crystal.new())
	state.add_gold(1000)
	var item: ItemDef = items.all()[0]
	var gold_before: int = state.gold
	main.set("_coop_host", null)  # The solo purchase; the co-op gift is in coop_shop_check.
	main.call("_on_item_bought", item, 1)
	if not host_mods.owns_item(item.id) or guest_mods.owns_item(item.id) or state.gold >= gold_before:
		return "a purchase goes to the host's hero and the pot pays"
	main.set("_coop_host", null)
	coop_host.free()
	shop.free()
	return ""


## Regeneration of a guest hero over a simulated wave, then a guest that leaves: its freed hero
## must not be reached by the signals (no script error; the check also reads the error-free exit).
func _check_wiring(main: Node, stats: HeroStats, procs: ProcRules) -> String:
	var spawner := WaveSpawner.new()
	main.set("_spawner", spawner)
	var mods := PlayerModifiers.new(procs)
	var hero: Hero = _hero(stats, procs, mods)
	main.call("_wire_guest_hero", hero, mods)
	main.call("apply_guest_card", hero, _card("regen", {"type": "hero_regen", "value": 2.0}))
	hero.health().current = 10.0
	hero.health().tick(1.0)
	if hero.health().current != 10.0:
		return "no regeneration between waves"
	spawner.wave_started.emit(1)
	hero.health().tick(1.0)
	if absf(hero.health().current - 12.0) > 0.001:
		return "guest regeneration runs during a wave: %f" % hero.health().current
	spawner.wave_finished.emit(1)
	hero.health().tick(1.0)
	if absf(hero.health().current - 12.0) > 0.001:
		return "guest regeneration stops after the wave"
	mods.apply_effects([{"type": "hero_heal_on_kill", "value": 3.0}])
	spawner.enemy_killed.emit(Vector2.ZERO)
	if absf(hero.health().current - 15.0) > 0.001:
		return "guest heals on kill: %f" % hero.health().current
	# The guest leaves: nothing connected to its hero stays.
	main.call("_on_guest_left", hero)
	hero.free()
	spawner.enemy_killed_by_tower.emit(Vector2.ZERO)
	spawner.enemy_killed.emit(Vector2.ZERO)
	spawner.wave_started.emit(2)
	spawner.wave_finished.emit(2)
	mods.apply_effects([{"type": "hero_max_hp_bonus", "value": 5.0}])
	mods.items_changed.emit()
	if spawner.enemy_killed_by_tower.get_connections().size() != 0 or mods.changed.get_connections().size() != 0:
		return "connections cut when the guest leaves"
	spawner.free()
	return ""


## A card whose every effect is a team effect counts its stack cap against the team: a guest's pool does not
## offer it once the team holds it at its maximum, and a guest taking it counts for the host's own pool too.
## A hero card still caps on the hero taking it.
func _check_team_caps(main: Node, procs: ProcRules, stats: HeroStats, coop: CoopRules, host_mods: PlayerModifiers, host_hero: Hero, guest_hero: Hero, guest_mods: PlayerModifiers) -> String:
	var rarities: CardRarities = CardRarities.load_from_file(RARITIES_PATH)
	if rarities == null:
		return "load rarities"
	var cannon: CardDef = _card("canon_test", {"type": "cannon_fire_rate_bonus", "value": 0.25})
	cannon.max_stacks = 2
	var mixed: CardDef = _card("mixte_test", {"type": "cannon_fire_rate_bonus", "value": 0.25})
	mixed.effects.append({"type": "damage_bonus", "value": 0.1})
	mixed.max_stacks = 1
	var hero_card: CardDef = _card("heros_test", {"type": "damage_bonus", "value": 0.1})
	hero_card.max_stacks = 2
	if not coop.all_team_effects(cannon.effects) or coop.all_team_effects(mixed.effects) or coop.all_team_effects(hero_card.effects):
		return "all_team_effects: only a card with team effects alone"
	var catalog := CardCatalog.new()
	catalog.cards = [cannon, mixed, hero_card] as Array[CardDef]
	var is_team: Callable = func(card: CardDef) -> bool: return coop.all_team_effects(card.effects)
	var team_stacks: Callable = func(id: String) -> int: return host_mods.team_stacks_of(id)
	var no_ability: Callable = func(_id: String) -> bool: return true
	var make_pool: Callable = func(mods: PlayerModifiers) -> CardPool:
		var pool := CardPool.new(catalog, mods, RandomNumberGenerator.new(), PackedStringArray(), 0, "", rarities, no_ability)
		pool.set_team_stacks(is_team, team_stacks)
		return pool
	var guest_pool: CardPool = make_pool.call(guest_mods)
	var host_pool: CardPool = make_pool.call(host_mods)
	main.set("_card_pool", host_pool)
	if not guest_pool.draw(1).has(cannon):
		return "team card offered below the team maximum"
	# The host holds one stack, a guest takes one: the team is at its maximum of 2.
	host_mods.take(cannon)
	main.call("apply_guest_card", guest_hero, cannon)
	if host_mods.team_stacks_of("canon_test") != 2 or guest_mods.stacks_of("canon_test") != 1:
		return "the guest's take counts for the team: %d" % host_mods.team_stacks_of("canon_test")
	if guest_pool.draw(1).has(cannon) or host_pool.draw(1).has(cannon):
		return "team card not offered once the team holds it at the maximum"
	main.call("apply_guest_card", guest_hero, cannon)  # A stale offer: refused.
	if host_mods.team_stacks_of("canon_test") != 2:
		return "a team card past the team maximum is refused: %d" % host_mods.team_stacks_of("canon_test")
	# A card with a hero effect keeps its cap on the hero that takes it (the guest has none of it yet).
	main.call("apply_guest_card", guest_hero, mixed)
	if guest_pool.draw(1).has(mixed) or not host_pool.draw(1).has(mixed):
		return "mixed card caps on the hero who took it"
	main.call("apply_guest_card", guest_hero, hero_card)
	main.call("apply_guest_card", guest_hero, hero_card)
	if guest_pool.draw(1).has(hero_card) or not host_pool.draw(1).has(hero_card):
		return "hero card caps on the guest's own hero"
	return ""
