## Logic check for the co-op team effects (coop 3, task 5): what a guest's card or item does to the
## team (host modifiers), to the guest's hero, and not to the host's hero.
## Run with: godot --headless -s res://tests/unit/net/coop_team_effects_check.gd
## Prints "COOP TEAM EFFECTS OK" or "COOP TEAM EFFECTS FAIL: <case>" then quits.
extends SceneTree

const STATS_PATH := "res://assets/data/hero_stats.json"
const PROCS_PATH := "res://assets/data/procs.json"
const COOP_PATH := "res://assets/data/coop.json"


func _init() -> void:
	var failed: String = _run()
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
	var wired: String = _check_wiring(main, stats, procs)
	main.free()
	return wired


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
