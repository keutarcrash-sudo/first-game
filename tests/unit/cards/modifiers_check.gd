## Logic check for PlayerModifiers card effects. Run with:
## godot --headless -s res://tests/unit/cards/modifiers_check.gd
## Prints "MODIFIERS OK" or "MODIFIERS FAIL: <name>" then quits.
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("MODIFIERS OK")
	else:
		print("MODIFIERS FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _card(id: String, effect: Dictionary, rarity: StringName = &"common") -> CardDef:
	var card := CardDef.new()
	card.id = id
	card.display_name = id
	card.rarity = rarity
	card.effects.append(effect)
	return card


## Returns the name of the first failing check, or "" if all pass.
func _run() -> String:
	var mods := PlayerModifiers.new(null)  # No unlock_combo card is used here.
	var pas_leger: CardDef = _card("pas_leger", {"type": "move_speed_bonus", "value": 0.1})
	var jet: CardDef = _card("jet_puissant", {"type": "hero_damage_bonus", "value": 0.25})
	var aimant: CardDef = _card("aimant", {"type": "pickup_radius_mult", "value": 1.4})
	var esquive: CardDef = _card("esquive", {"type": "ability_cooldown_mult", "ability_id": "roulade", "value": 0.7})
	var pointe: CardDef = _card("pointe_acier", {"type": "ability_value_mult", "ability_id": "fleche_perforante", "key": "damage", "value": 1.5})
	var rafale: CardDef = _card("tir_en_rafale", {"type": "burst_on_crit", "chance": 0.3}, &"epic")
	for card: CardDef in [pas_leger, jet, aimant, esquive, esquive, pointe, rafale]:
		mods.take(card)
	if not is_equal_approx(mods.move_speed_factor(), 1.1):
		return "move_speed_factor"
	if not is_equal_approx(mods.hero_damage_multiplier(), 1.25):
		return "hero_damage_multiplier"
	if not is_equal_approx(mods.damage_multiplier(), 1.0):
		return "cannon_damage_unchanged"
	if not is_equal_approx(mods.pickup_radius_factor(), 1.4):
		return "pickup_radius_factor"
	if not is_equal_approx(mods.ability_cooldown_factor("roulade"), 0.4):
		return "cooldown_factor_two_stacks"
	if not is_equal_approx(mods.ability_cooldown_factor("glissade"), 1.0):
		return "cooldown_other_ability"
	if not is_equal_approx(mods.ability_value("fleche_perforante", "damage", 42.0), 63.0):
		return "ability_value_mult"
	if not mods.has_flag(&"burst_on_crit") or not is_equal_approx(mods.flag_value(&"burst_on_crit", "chance"), 0.3):
		return "flag_burst_on_crit"
	if mods.has_flag(&"ghost_arrows"):
		return "flag_off_by_default"
	if mods.took_legendary():
		return "no_legendary_yet"
	var floor_mods := PlayerModifiers.new(null)
	for i: int in 4:
		floor_mods.take(esquive)  # No max_stacks set on this test card: unlimited.
	if not is_equal_approx(floor_mods.ability_cooldown_factor("roulade"), 0.25):
		return "cooldown_floor"
	var surv := PlayerModifiers.new(null)
	var healed: Array[float] = []
	surv.hero_heal_requested.connect(func(amount: float) -> void: healed.append(amount))
	surv.take(_card("bandage", {"type": "hero_heal", "value": 30}))
	if healed.size() != 1 or not is_equal_approx(healed[0], 30.0):
		return "hero_heal_requested"
	var peau: CardDef = _card("peau_dure", {"type": "hero_max_hp_bonus", "value": 25}, &"uncommon")
	surv.take(peau)
	surv.take(peau)
	if not is_equal_approx(surv.hero_max_hp_bonus(), 50.0):
		return "hero_max_hp_bonus_two_stacks"
	surv.take(_card("regeneration", {"type": "hero_regen", "value": 1.0}, &"rare"))
	if not is_equal_approx(surv.hero_regen(), 1.0):
		return "hero_regen"
	surv.take(_card("vampirisme", {"type": "hero_heal_on_kill", "value": 1.0}, &"epic"))
	if not is_equal_approx(surv.hero_heal_on_kill(), 1.0):
		return "hero_heal_on_kill"
	# Towers T2a: a « Plans » card unlocks its tower and says so.
	var plan_mods := PlayerModifiers.new(null)
	var starting: Array[StringName] = [&"cannon", &"frost"]
	plan_mods.set_starting_towers(starting)
	var unlock_signals: Array[int] = [0]
	plan_mods.towers_unlocked_changed.connect(func() -> void: unlock_signals[0] += 1)
	if plan_mods.is_tower_unlocked(&"tesla"):
		return "tesla_locked_at_start"
	var plans_tesla: CardDef = _card("plans_tesla", {"type": "unlock_tower", "tower_id": "tesla"}, &"uncommon")
	if plans_tesla.unlocked_tower() != &"tesla":
		return "plan_unlocked_tower"
	plan_mods.take(plans_tesla)
	if not plan_mods.is_tower_unlocked(&"tesla"):
		return "plan_unlocks_tower"
	if unlock_signals[0] != 1:
		return "plan_emits_towers_unlocked_changed"
	if plan_mods.unlocked_towers() != [&"cannon", &"frost", &"tesla"]:
		return "plan_unlock_order"
	return _run_items()


func _item(id: String, effect: Dictionary) -> ItemDef:
	var item := ItemDef.new()
	item.id = id
	item.display_name = id
	item.effects.append(effect)
	return item


## Passive items: each reader, the second take ignored, and the second_chance flag.
func _run_items() -> String:
	var mods := PlayerModifiers.new(null)
	var changes: Array[int] = [0, 0]
	mods.items_changed.connect(func() -> void: changes[0] += 1)
	mods.changed.connect(func() -> void: changes[1] += 1)
	if not is_equal_approx(mods.tower_range_factor(), 1.0) or mods.tower_cost(50) != 50 or mods.gold_per_kill(15) != 15 or not is_equal_approx(mods.crystal_damage_factor(), 1.0):
		return "item_readers_default"
	var bourse: ItemDef = _item("bourse_percee", {"type": "gold_per_kill_mult", "value": 1.2})
	var plans: ItemDef = _item("plans_ingenieur", {"type": "tower_cost_mult", "value": 0.8})
	var oeil: ItemDef = _item("oeil_de_faucon", {"type": "tower_range_bonus", "value": 0.2})
	var bouclier: ItemDef = _item("bouclier_cristal", {"type": "crystal_damage_reduction", "value": 0.15})
	var pansement: ItemDef = _item("pansement_dore", {"type": "hero_heal_per_wave", "value": 10})
	var seconde: ItemDef = _item("seconde_chance", {"type": "second_chance", "hp_fraction": 0.3})
	for item: ItemDef in [bourse, plans, oeil, bouclier, pansement, seconde, bourse]:
		mods.take_item(item)  # The last one is a second take of the same item.
	if mods.gold_per_kill(15) != 18:
		return "gold_per_kill_item"
	if mods.tower_cost(50) != 40:
		return "tower_cost_item"
	if not is_equal_approx(mods.tower_cost_factor(), 0.8) or not is_equal_approx(mods.upgrade_cost_factor(), 0.8):
		return "tower_cost_factors_item"
	if not is_equal_approx(mods.tower_range_factor(), 1.2):
		return "tower_range_factor_item"
	if not is_equal_approx(mods.crystal_damage_factor(), 0.85):
		return "crystal_damage_factor_item"
	if not is_equal_approx(mods.hero_heal_per_wave(), 10.0):
		return "hero_heal_per_wave_item"
	if not mods.owns_item("bourse_percee") or mods.owns_item("lunette"):
		return "owns_item"
	if mods.owned_items().size() != 6:
		return "owned_items_second_take_ignored"
	if changes[0] != 6 or changes[1] != 6:
		return "items_changed_signals"
	if not mods.has_flag(&"second_chance") or not is_equal_approx(mods.flag_value(&"second_chance", "hp_fraction"), 0.3):
		return "flag_second_chance"
	mods.take(_card("ingenieur_chevronne", {"type": "upgrade_cost_mult", "value": 0.75}))
	if not is_equal_approx(mods.tower_cost_factor(), 0.8) or not is_equal_approx(mods.upgrade_cost_factor(), 0.6):
		return "upgrade_cost_factor_card"
	if not is_equal_approx(mods.tier3_fire_rate_factor(), 1.0) or not is_equal_approx(mods.frozen_vulnerability_bonus(), 0.0):
		return "tower_card_readers_default"
	mods.take(_card("surcharge", {"type": "tier3_fire_rate_bonus", "value": 0.2}, &"rare"))
	if not is_equal_approx(mods.tier3_fire_rate_factor(), 1.0 / 1.2):
		return "tier3_fire_rate_factor"
	mods.take(_card("gel_mordant", {"type": "frozen_vulnerability_bonus", "value": 0.25}, &"uncommon"))
	if not is_equal_approx(mods.frozen_vulnerability_bonus(), 0.25):
		return "frozen_vulnerability_bonus_card"
	var free_count: Array[int] = [0]
	mods.free_tower_requested.connect(func() -> void: free_count[0] += 1)
	var renfort: CardDef = _card("tour_de_renfort", {"type": "free_tower"}, &"rare")
	mods.take(renfort)
	mods.take(renfort)
	if free_count[0] != 2:
		return "free_tower_requested_per_take"
	var heavy := PlayerModifiers.new(null)
	for i: int in 3:
		heavy.take_item(_item("shield_%d" % i, {"type": "crystal_damage_reduction", "value": 0.5}))
	if not is_equal_approx(heavy.crystal_damage_factor(), 0.1):
		return "crystal_damage_floor"
	return _run_relics()


## Towers T2c relics: each reader gives its value; Mécano multiplies with Plans d'ingénieur.
func _run_relics() -> String:
	var mods := PlayerModifiers.new(null)
	if mods.twin_turrets() or mods.has_field_kit() or mods.gold_on_tower_kill() != 0 or not is_equal_approx(mods.ult_refund_on_tower_kill(), 0.0):
		return "relic_readers_default"
	var mecano: ItemDef = _item("mecano", {"type": "upgrade_cost_mult", "value": 0.7})
	mods.take_item(mecano)
	if not is_equal_approx(mods.upgrade_cost_factor(), 0.7) or not is_equal_approx(mods.tower_cost_factor(), 1.0):
		return "mecano_alone"
	mods.take_item(_item("plans_ingenieur", {"type": "tower_cost_mult", "value": 0.8}))
	if not is_equal_approx(mods.upgrade_cost_factor(), 0.7 * 0.8):
		return "mecano_with_plans"
	var twin: ItemDef = _item("tourelles_jumelles", {"type": "twin_turrets"})
	twin.effects.append({"type": "mortar_twin_offset", "value": 40})
	mods.take_item(twin)
	if not mods.twin_turrets() or not is_equal_approx(mods.mortar_twin_offset(), 40.0):
		return "tourelles_jumelles"
	mods.take_item(_item("batterie", {"type": "ult_refund_on_tower_kill", "value": 0.5}))
	if not is_equal_approx(mods.ult_refund_on_tower_kill(), 0.5):
		return "batterie"
	mods.take_item(_item("recyclage", {"type": "gold_on_tower_kill", "value": 1}))
	if mods.gold_on_tower_kill() != 1:
		return "recyclage"
	var fondations: ItemDef = _item("fondations", {"type": "path_tower_damage_bonus", "value": 0.2})
	fondations.effects.append({"type": "path_distance", "value": 100})
	mods.take_item(fondations)
	if not is_equal_approx(mods.path_tower_damage_bonus(), 0.2) or not is_equal_approx(mods.path_distance(), 100.0):
		return "fondations"
	var kits: Array[int] = [0]
	mods.field_kit_requested.connect(func() -> void: kits[0] += 1)
	var kit: ItemDef = _item("kit_de_terrain", {"type": "field_kit"})
	mods.take_item(kit)
	mods.take_item(kit)  # Second take ignored: no second kit now.
	if not mods.has_field_kit() or kits[0] != 1:
		return "kit_de_terrain"
	return _run_common_paths()


## Arbre B1 common paths: the new effect types are valid, multipliers multiply,
## Intérêts per 50 at most 10, and the cards malus never drops an offer below 1.
func _run_common_paths() -> String:
	var new_effects: Array[Dictionary] = [
		{"type": "tower_fire_rate_bonus", "value": 0.05},
		{"type": "tower_damage_mult", "value": 1.5},
		{"type": "hero_damage_mult", "value": 0.7},
		{"type": "tower_hp_mult", "value": 1.05},
		{"type": "revive_time_mult", "value": 0.5},
		{"type": "crystal_max_hp_mult", "value": 2.0},
		{"type": "crystal_heal_per_wave", "value": 0.1},
		{"type": "gold_interest", "per": 50, "max": 10},
		{"type": "shop_price_mult", "value": 0.85},
		{"type": "treasure_choices_bonus", "value": 1},
		{"type": "cards_offered_malus", "value": 1},
	]
	for effect: Dictionary in new_effects:
		if not CardCatalog.is_effect_valid(effect, "effect", "modifiers_check", null, null):
			return "new_effect_valid_%s" % effect["type"]
	var mods := PlayerModifiers.new(null)
	if not is_equal_approx(mods.tower_fire_rate_factor(), 1.0) or not is_equal_approx(mods.tower_hp_factor(), 1.0) or mods.gold_interest(1000) != 0:
		return "common_paths_defaults"
	var architecte: Array[Dictionary] = [{"type": "tower_damage_mult", "value": 1.5}, {"type": "hero_damage_mult", "value": 0.7}]
	mods.apply_tree_effects(architecte)
	if not is_equal_approx(mods.tower_damage_factor(), 1.5) or not is_equal_approx(mods.hero_damage_factor(), 0.7):
		return "architecte_factors"
	if not is_equal_approx(mods.damage_multiplier(), 1.5) or not is_equal_approx(mods.hero_damage_multiplier(), 0.7):
		return "architecte_in_multipliers"
	var gardien: Array[Dictionary] = [{"type": "tower_hp_mult", "value": 1.05}, {"type": "tower_hp_mult", "value": 1.05}, {"type": "revive_time_mult", "value": 0.5}]
	mods.apply_tree_effects(gardien)
	if not is_equal_approx(mods.tower_hp_factor(), 1.1025):
		return "tower_hp_mult_multiply"
	if not is_equal_approx(mods.revive_time_factor(), 0.5):
		return "revive_time_mult"
	var surchauffe: Array[Dictionary] = [{"type": "tower_fire_rate_bonus", "value": 0.05}, {"type": "tower_fire_rate_bonus", "value": 0.05}]
	mods.apply_tree_effects(surchauffe)
	if not is_equal_approx(mods.tower_fire_rate_factor(), 1.0 / 1.1):
		return "tower_fire_rate_bonus_adds"
	var interets: Array[Dictionary] = [{"type": "gold_interest", "per": 50, "max": 10}]
	mods.apply_tree_effects(interets)
	if mods.gold_interest(49) != 0 or mods.gold_interest(50) != 1 or mods.gold_interest(1000) != 10:
		return "gold_interest"
	var client: Array[Dictionary] = [{"type": "shop_price_mult", "value": 0.85}]
	mods.apply_tree_effects(client)
	if mods.shop_price(100) != 85 or mods.shop_price(1) != 1:
		return "shop_price"
	var avarice: Array[Dictionary] = [{"type": "cards_offered_malus", "value": 1}]
	mods.apply_tree_effects(avarice)
	var catalog := CardCatalog.new()
	catalog.offered_per_choice = 3
	var rng := RandomNumberGenerator.new()
	if CardPool.new(catalog, mods, rng, PackedStringArray(), 0, "", null, Callable()).offer_size() != 2:
		return "cards_offered_malus"
	catalog.offered_per_choice = 1
	if CardPool.new(catalog, mods, rng, PackedStringArray(), 0, "", null, Callable()).offer_size() != 1:
		return "cards_offered_malus_floor"
	return _run_archer_paths()


## Arbre B2 archer paths: weapon and cooldown multipliers multiply, Adrénaline stacks
## are capped and expire, the new types need their keys, repeated flags merge.
func _run_archer_paths() -> String:
	var mods := PlayerModifiers.new(null)
	if not is_equal_approx(mods.weapon_damage_factor(), 1.0) or not is_equal_approx(mods.weapon_fire_rate_factor(), 1.0) or not is_equal_approx(mods.ability_cooldown_global_factor(), 1.0):
		return "archer_paths_defaults"
	var weapon_damage: Array[Dictionary] = [{"type": "weapon_damage_mult", "value": 2.5}, {"type": "weapon_damage_mult", "value": 0.4}]
	mods.apply_tree_effects(weapon_damage)
	if not is_equal_approx(mods.weapon_damage_factor(), 1.0):
		return "weapon_damage_mult_multiply"
	if not is_equal_approx(mods.hero_damage_multiplier(), 1.0):
		return "weapon_damage_mult_not_in_hero_multiplier"
	var weapon_rate: Array[Dictionary] = [{"type": "weapon_fire_rate_mult", "value": 0.5}]
	mods.apply_tree_effects(weapon_rate)
	if not is_equal_approx(mods.weapon_fire_rate_factor(), 0.5):
		return "weapon_fire_rate_mult"
	var cooldowns: Array[Dictionary] = [{"type": "ability_cooldown_global_mult", "value": 0.85}, {"type": "ability_cooldown_global_mult", "value": 0.6}]
	mods.apply_tree_effects(cooldowns)
	if not is_equal_approx(mods.ability_cooldown_global_factor(), 0.51):
		return "ability_cooldown_global_mult_multiply"
	var rush := PlayerModifiers.new(null)
	rush.note_hero_kill(0.0)
	if rush.adrenaline_stacks() != 0:
		return "adrenaline_off_without_effect"
	var adrenaline: Array[Dictionary] = [{"type": "adrenaline", "per_kill": 0.05, "duration": 3, "max_stacks": 5}]
	rush.apply_tree_effects(adrenaline)
	for i: int in 7:
		rush.note_hero_kill(0.0)
	if not is_equal_approx(rush.weapon_fire_rate_factor(), 1.25):
		return "adrenaline_capped_at_max_stacks"
	rush.tick(3.1)
	if not is_equal_approx(rush.weapon_fire_rate_factor(), 1.0):
		return "adrenaline_expires"
	rush.note_hero_kill(0.0)
	rush.note_hero_kill(2.0)
	rush.tick(3.1)
	if not is_equal_approx(rush.weapon_fire_rate_factor(), 1.05):
		return "adrenaline_each_stack_expires_alone"
	rush.clear_combat_state()
	if not is_equal_approx(rush.weapon_fire_rate_factor(), 1.0):
		return "adrenaline_cleared_out_of_combat"
	var keyed: Array[Dictionary] = [
		{"type": "weapon_damage_mult", "value": 2.5},
		{"type": "weapon_fire_rate_mult", "value": 0.5},
		{"type": "ability_cooldown_global_mult", "value": 0.85},
		{"type": "charged_shot", "still_time": 1.0, "mult": 2.0},
		{"type": "marked_crit_mult", "value": 1.5},
		{"type": "full_hp_crit"},
		{"type": "execute", "threshold": 0.1},
		{"type": "ricochet", "count": 1, "range": 200},
		{"type": "volley", "every": 5, "arrows": 3, "spread_deg": 12},
		{"type": "adrenaline", "per_kill": 0.05, "duration": 3, "max_stacks": 5},
		{"type": "extra_arrows", "count": 3, "spread_deg": 10},
		{"type": "mark_transfer", "range": 300},
		{"type": "roll_trap", "damage": 40, "radius": 70, "lifetime": 10},
		{"type": "marked_slow", "factor": 0.75},
	]
	for effect: Dictionary in keyed:
		var type: String = effect["type"]
		if not CardCatalog.is_effect_valid(effect, "effect", "modifiers_check", null, null):
			return "archer_effect_valid_%s" % type
		for key: String in effect:
			if key == "type":
				continue
			var missing: Dictionary = effect.duplicate()
			missing.erase(key)
			if CardCatalog.is_effect_valid(missing, "effect", "modifiers_check", null, null):
				return "archer_effect_needs_%s_%s" % [type, key]
	var flags := PlayerModifiers.new(null)
	flags.apply_tree_effects(keyed)
	for flag: StringName in [&"charged_shot", &"marked_crit_mult", &"full_hp_crit", &"execute", &"ricochet", &"volley", &"extra_arrows", &"mark_transfer", &"roll_trap", &"marked_slow"]:
		if not flags.has_flag(flag):
			return "archer_flag_%s" % flag
	if not is_equal_approx(flags.flag_value(&"roll_trap", "damage"), 40.0) or not is_equal_approx(flags.flag_value(&"charged_shot", "mult"), 2.0):
		return "archer_flag_values"
	var twice: Array[Dictionary] = [
		{"type": "extra_arrows", "count": 1, "spread_deg": 15},
		{"type": "execute", "threshold": 0.05},
		{"type": "marked_slow", "factor": 0.9},
		{"type": "charged_shot", "still_time": 0.5, "mult": 1.5},
	]
	flags.apply_tree_effects(twice)
	if not is_equal_approx(flags.flag_value(&"extra_arrows", "count"), 4.0) or not is_equal_approx(flags.flag_value(&"extra_arrows", "spread_deg"), 15.0):
		return "archer_flag_merge_count_adds"
	if not is_equal_approx(flags.flag_value(&"execute", "threshold"), 0.1) or not is_equal_approx(flags.flag_value(&"marked_slow", "factor"), 0.75):
		return "archer_flag_merge_strongest"
	if not is_equal_approx(flags.flag_value(&"charged_shot", "still_time"), 0.5) or not is_equal_approx(flags.flag_value(&"charged_shot", "mult"), 2.0):
		return "archer_flag_merge_per_key"
	return ""
