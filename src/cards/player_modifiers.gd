## What the player has gained from cards during this game (story 006): stacks
## per card and the resulting modifiers. Pure logic, no scene tree. Towers, the
## hero and the wave cycle share one instance and read it at use time, so a card
## acts at once on towers that are already placed.
class_name PlayerModifiers
extends RefCounted

## Emitted after a card is taken.
signal changed
## Emitted after a passive item is taken (before [signal changed]).
signal items_changed
## Emitted when a card asks the crystal to recover [param amount] hit points.
signal heal_requested(amount: float)
## Emitted when a card asks the hero to recover [param amount] hit points.
signal hero_heal_requested(amount: float)
## Emitted once each time a « free_tower » card is taken (Tour de renfort).
signal free_tower_requested
## Emitted after the set of unlocked towers changes ([method unlock_tower], [method set_starting_towers]).
signal towers_unlocked_changed
## Emitted once when the « field_kit » item is taken (Kit de terrain, towers T2c): one free
## base tower of each unlocked kind is due now (and again at each new world, see [method has_field_kit]).
signal field_kit_requested

## Cooldown reductions never go below this share of the base cooldown (-75 % at most).
const MIN_COOLDOWN_FACTOR := 0.25
## Effect types that are only flags (read through [method has_flag] and [method flag_value]).
const FLAG_EFFECTS: Array[String] = ["burst_on_crit", "ghost_arrows", "burning_vulnerability", "burn_spread_on_death", "wet_slow", "shatter_on_frozen_death", "second_chance"]
## Arbre B2 flag effects (also read through [method has_flag] and [method flag_value]).
## A web can give the same type twice; then, key by key, the strongest value wins
## (the largest, except [constant SMALLER_IS_STRONGER_KEYS] where the smallest wins),
## and [constant SUMMED_FLAG_KEYS] add up. The older [constant FLAG_EFFECTS] keep summing every key.
const NEW_FLAG_EFFECTS: Array[String] = ["charged_shot", "marked_crit_mult", "full_hp_crit", "execute", "ricochet", "volley", "adrenaline", "extra_arrows", "mark_transfer", "roll_trap", "marked_slow"]
## Keys of [constant NEW_FLAG_EFFECTS] that add up when the flag is given twice (more arrows, more bounces).
const SUMMED_FLAG_KEYS: Array[String] = ["count", "arrows"]
## Keys of [constant NEW_FLAG_EFFECTS] where a smaller value is stronger (shorter wait,
## more frequent volley, slower marked enemy): the smallest wins.
const SMALLER_IS_STRONGER_KEYS: Array[String] = ["still_time", "every", "factor"]

var _rules: ProcRules
var _stacks: Dictionary = {}
var _taken: Array[CardDef] = []
var _team_cards: Dictionary = {}  # Co-op: card id -> how many times guests took it for the team.
var _team_items: Dictionary = {}
var _fire_rate_bonus := 0.0
var _damage_bonus := 0.0
var _slow_mult := 1.0
var _slow_floor := 0.0
var _range_bonus := 0.0
var _gold_bonus := 0
var _burn_duration := 0.0
var _burn_dps := 0.0
var _pierce_bonus := 0
var _crit_chance_bonus := 0.0
var _crit_mult_bonus := 0.0
var _mark_duration_bonus := 0.0
var _weapon_rate_bonus := 0.0
var _burn_dps_bonus := 0.0
var _burn_duration_bonus := 0.0
var _wet_duration_bonus := 0.0
var _freeze_duration_bonus := 0.0
var _freeze_base_duration := 0.0
var _freeze_cooldown := 0.0
var _frozen_vulnerability_bonus := 0.0
var _tier3_fire_rate_bonus := 0.0  # « Surcharge ».
var _hero_damage_bonus := 0.0
var _move_speed_bonus := 0.0
var _pickup_bonus := 0.0  # Sum of (multiplier - 1) over the cards taken.
var _gold_lifetime_bonus := 0.0
var _cards_offered_bonus := 0
var _cooldown_reduction: Dictionary = {}  # { ability id: summed reduction, 0.3 = -30 % }
var _value_mult_bonus: Dictionary = {}  # { "ability id/key": summed (multiplier - 1) }
var _value_bonus: Dictionary = {}  # { "ability id/key": summed flat bonus }
var _flags: Dictionary = {}  # { flag: { key: summed value } }
var _hero_max_hp_bonus := 0.0
var _hero_regen := 0.0
var _hero_heal_on_kill := 0.0
var _took_legendary := false
var _items: Array[ItemDef] = []
var _item_ids: Dictionary = {}
var _tower_range_bonus := 0.0
var _hero_heal_per_wave := 0.0
var _crystal_reduction := 0.0
var _tower_cost_mult := 1.0
var _upgrade_cost_mult := 1.0
var _gold_kill_mult := 1.0
var _twin_turrets := false  # Tourelles jumelles (towers T2c).
var _mortar_twin_offset := 0.0
var _ult_refund := 0.0  # Batterie: seconds off the R cooldown per tower kill.
var _gold_on_tower_kill := 0  # Recyclage.
var _path_damage_bonus := 0.0  # Fondations renforcées.
var _path_distance := 0.0
var _field_kit := false  # Kit de terrain.
var _unlocked_towers: Array[StringName] = []  # Tower ids the player can build, in unlock order.
# Arbre B1 (common paths): multipliers multiply, bonuses add.
var _tower_fire_rate_bonus := 0.0
var _tower_damage_mult := 1.0
var _hero_damage_mult := 1.0
var _tower_hp_mult := 1.0
var _revive_time_mult := 1.0
var _crystal_max_hp_mult := 1.0
var _crystal_heal_per_wave := 0.0
var _interest_per := 0  # Gold kept per +1 interest gold; 0 = no interest.
var _interest_max := 0
var _shop_price_mult := 1.0
var _treasure_choices_bonus := 0
var _cards_offered_malus := 0
# Arbre B2 (archer paths): multipliers multiply.
var _weapon_damage_mult := 1.0
var _weapon_rate_mult := 1.0
var _cooldown_global_mult := 1.0
var _adrenaline_kills: Array[float] = []  # Times (seconds, caller's clock) of the live Adrénaline stacks, oldest first.


## [param rules] receives the combos unlocked by cards.
func _init(rules: ProcRules) -> void:
	_rules = rules


## Sets the towers buildable from the start of the run ([member TowerStats.starting_unlocked]),
## replacing any previous set. Call once, before the first build.
func set_starting_towers(ids: Array[StringName]) -> void:
	_unlocked_towers = ids.duplicate()
	towers_unlocked_changed.emit()


## True if the tower [param id] can be built.
func is_tower_unlocked(id: StringName) -> bool:
	return _unlocked_towers.has(id)


## The tower ids the player can build, starting ones first, then in unlock order.
func unlocked_towers() -> Array[StringName]:
	return _unlocked_towers.duplicate()


## Unlocks the tower [param id]; ignored if it already is.
func unlock_tower(id: StringName) -> void:
	if _unlocked_towers.has(id):
		return
	_unlocked_towers.append(id)
	towers_unlocked_changed.emit()


## How many times the card [param card_id] has been taken.
func stacks_of(card_id: String) -> int:
	return _stacks.get(card_id, 0)


## True while [param card] has not reached its maximum number of stacks.
func can_take(card: CardDef) -> bool:
	return card.max_stacks < 0 or stacks_of(card.id) < card.max_stacks


## Takes [param card] once and applies its effects. Ignored if [method can_take] is false.
func take(card: CardDef) -> void:
	if not can_take(card):
		return
	if not _stacks.has(card.id):
		_taken.append(card)
	_stacks[card.id] = stacks_of(card.id) + 1
	if card.rarity == &"legendary":
		_took_legendary = true
	for effect: Dictionary in card.effects:
		_apply_effect(effect)
	changed.emit()


## Applies the skill web's card-type [param effects] (arbre A, [method SkillWeb.effects_for])
## at the hero's choice, then emits [signal changed] once. Not a card taken: no
## stack, no legendary flag, nothing added to the taken list.
func apply_tree_effects(effects: Array[Dictionary]) -> void:
	for effect: Dictionary in effects:
		_apply_effect(effect)
	changed.emit()


## Applies [param effects] as they are (co-op: the team share of a card or item a guest took),
## then emits [signal changed] once. Not a card taken: no stack, no taken list; use
## [method note_team_card] / [method note_team_item] for the evolution checks.
func apply_effects(effects: Array[Dictionary]) -> void:
	for effect: Dictionary in effects:
		_apply_effect(effect)
	changed.emit()


## Co-op: records that a guest took the card [param card_id] for the team, so that evolutions
## that require it ([method team_has_card]) work on the host's towers and the team's stack cap
## ([method team_stacks_of]) sees it. Gives no stack.
func note_team_card(card_id: String) -> void:
	_team_cards[card_id] = int(_team_cards.get(card_id, 0)) + 1


## Co-op: records that a guest took the item [param item_id] for the team ([method team_owns_item]).
func note_team_item(item_id: String) -> void:
	_team_items[item_id] = true


## True if the host has the card [param card_id], or a guest took it for the team.
func team_has_card(card_id: String) -> bool:
	return stacks_of(card_id) > 0 or _team_cards.has(card_id)


## Co-op: how many times the team took the card [param card_id]: the host's stacks plus the
## takes guests noted with [method note_team_card]. Meant for cards whose every effect is a team effect.
func team_stacks_of(card_id: String) -> int:
	return stacks_of(card_id) + int(_team_cards.get(card_id, 0))


## True if the host owns the item [param item_id], or a guest took it for the team.
func team_owns_item(item_id: String) -> bool:
	return owns_item(item_id) or _team_items.has(item_id)


## Takes the passive item [param item] and applies its effects. Ignored if already owned.
func take_item(item: ItemDef) -> void:
	if owns_item(item.id):
		return
	_item_ids[item.id] = true
	_items.append(item)
	for effect: Dictionary in item.effects:
		_apply_effect(effect)
	items_changed.emit()
	changed.emit()


## True once the item [param id] has been taken.
func owns_item(id: String) -> bool:
	return _item_ids.has(id)


## The items taken, in the order taken.
func owned_items() -> Array[ItemDef]:
	return _items


## Factor applied to the range of towers (1 + sum of the item bonuses).
func tower_range_factor() -> float:
	return 1.0 + _tower_range_bonus


## Price of a tower with base price [param base] after item discounts, rounded.
func tower_cost(base: int) -> int:
	return roundi(base * _tower_cost_mult)


## Factor applied to tower purchase prices (product of the item discounts,
## Plans d'ingénieur); 1.0 for none. Handed to [method TowerReserve.price_of_next].
func tower_cost_factor() -> float:
	return _tower_cost_mult


## Factor applied to tower upgrade prices: the purchase discounts times the card
## discounts (Ingénieur chevronné, [code]upgrade_cost_mult[/code]); 1.0 for none.
## Handed to [method TowerReserve.upgrade_cost] and [method TowerReserve.try_upgrade].
func upgrade_cost_factor() -> float:
	return _tower_cost_mult * _upgrade_cost_mult


## Factor applied to damage the crystal takes: 1 minus the item reductions, never below 0.1.
func crystal_damage_factor() -> float:
	return maxf(1.0 - _crystal_reduction, 0.1)


## Gold for one kill given the base amount [param base], after item multipliers, rounded.
func gold_per_kill(base: int) -> int:
	return roundi(base * _gold_kill_mult)


## Hero hit points recovered at the start of each wave.
func hero_heal_per_wave() -> float:
	return _hero_heal_per_wave


## Factor applied to the cannon's fire interval (1.0 = unchanged, below 1 = faster).
func cannon_interval_factor() -> float:
	return 1.0 / (1.0 + _fire_rate_bonus)


## Factor applied to the towers' damage, before combo multipliers: the general bonus
## times [method tower_damage_factor] (Architecte, arbre B1).
func damage_multiplier() -> float:
	return (1.0 + _damage_bonus) * tower_damage_factor()


## Factor applied to the hero's shots and abilities, before combo multipliers: the
## general bonus times the hero-only bonus times [method hero_damage_factor] (arbre B1).
func hero_damage_multiplier() -> float:
	return (1.0 + _damage_bonus) * (1.0 + _hero_damage_bonus) * hero_damage_factor()


## Factor applied to the fire interval of every tower (arbre B1, Ingénieur):
## 1 / (1 + summed bonuses), below 1 = faster. 1 without the effect.
func tower_fire_rate_factor() -> float:
	return 1.0 / (1.0 + _tower_fire_rate_bonus)


## Product of the [code]tower_damage_mult[/code] effects (Architecte 1.5); 1 for none.
## Already included in [method damage_multiplier].
func tower_damage_factor() -> float:
	return _tower_damage_mult


## Product of the [code]hero_damage_mult[/code] effects (Architecte 0.7); 1 for none.
## Already included in [method hero_damage_multiplier].
func hero_damage_factor() -> float:
	return _hero_damage_mult


## Factor applied to every tower's maximum hit points ([method TowerStats.max_hp_for]),
## product of the [code]tower_hp_mult[/code] effects; 1 for none.
func tower_hp_factor() -> float:
	return _tower_hp_mult


## Factor applied to the time a wreck takes to be revived ([member TowerStats.revive_time]);
## product of the [code]revive_time_mult[/code] effects (Relève rapide 0.5); 1 for none.
func revive_time_factor() -> float:
	return _revive_time_mult


## Factor applied to the crystal's maximum hit points at the hero's choice, after the
## fixed bonuses (Bastion 2.0); 1 for none.
func crystal_max_hp_factor() -> float:
	return _crystal_max_hp_mult


## Fraction of the crystal's maximum hit points recovered at each wave won (Réparation 0.1); 0 for none.
func crystal_heal_per_wave() -> float:
	return _crystal_heal_per_wave


## Interest gold given at a wave won for [param gold] kept (Intérêts): +1 per
## [code]per[/code] gold, at most [code]max[/code]; 0 without the effect. Added after
## the gold multipliers, never multiplied by them.
func gold_interest(gold: int) -> int:
	if _interest_per <= 0 or gold <= 0:
		return 0
	return mini(floori(float(gold) / float(_interest_per)), _interest_max)


## Factor applied to the shop's item prices (Bon client 0.85); 1 for none.
func shop_price_factor() -> float:
	return _shop_price_mult


## Shop price of an item whose base price is [param base], after [method shop_price_factor],
## rounded and never below 1 (a base of 0 or less stays as it is).
func shop_price(base: int) -> int:
	if base <= 0:
		return base
	return maxi(roundi(base * _shop_price_mult), 1)


## Extra items offered by a treasure (Fouineur).
func treasure_choices_bonus() -> int:
	return _treasure_choices_bonus


## Cards taken off each choice (Avarice); [CardPool] never offers fewer than 1.
func cards_offered_malus() -> int:
	return _cards_offered_malus


## Total extra maximum hit points the hero got from cards.
func hero_max_hp_bonus() -> float:
	return _hero_max_hp_bonus


## Hero hit points regenerated per second.
func hero_regen() -> float:
	return _hero_regen


## Hero hit points recovered for each enemy killed.
func hero_heal_on_kill() -> float:
	return _hero_heal_on_kill


## Factor applied to the hero's walking speed.
func move_speed_factor() -> float:
	return 1.0 + _move_speed_bonus


## Factor applied to the gold pickup radius (bonuses of several cards add up).
func pickup_radius_factor() -> float:
	return 1.0 + _pickup_bonus


## Extra seconds gold stays on the ground.
func gold_lifetime_bonus() -> float:
	return _gold_lifetime_bonus


## Extra cards offered at each choice (added to the skill web bonus).
func cards_offered_bonus() -> int:
	return _cards_offered_bonus


## Factor applied to the cooldown of [param ability_id] (1.0 = unchanged); reductions add up, never below [constant MIN_COOLDOWN_FACTOR].
func ability_cooldown_factor(ability_id: String) -> float:
	return maxf(1.0 - float(_cooldown_reduction.get(ability_id, 0.0)), MIN_COOLDOWN_FACTOR)


## The value [param key] of [param ability_id] given its base [param base]: base × multiplier + bonus.
func ability_value(ability_id: String, key: String, base: float) -> float:
	var full_key := "%s/%s" % [ability_id, key]
	return base * (1.0 + float(_value_mult_bonus.get(full_key, 0.0))) + float(_value_bonus.get(full_key, 0.0))


## True once a card of the flag effect [param flag] has been taken.
func has_flag(flag: StringName) -> bool:
	return _flags.has(flag)


## The number [param key] of the flag effect [param flag] (summed over stacks); 0 when the flag is off.
func flag_value(flag: StringName, key: String) -> float:
	return float((_flags.get(flag, {}) as Dictionary).get(key, 0.0))


## Product of the [code]weapon_damage_mult[/code] effects (Un seul tir 2.5, Tempête de flèches 0.4,
## Traqueur 0.75); 1 for none. Applies to the hero's normal weapon only ([method ArcherWeapon.damage],
## [method ElementalWeapon.damage]), on top of [method hero_damage_multiplier]; never to abilities.
func weapon_damage_factor() -> float:
	return _weapon_damage_mult


## Product of the [code]ability_cooldown_global_mult[/code] effects (Instinct 0.85, Traqueur 0.6);
## 1 for none. Applies to every ability, on top of [method ability_cooldown_factor].
func ability_cooldown_global_factor() -> float:
	return _cooldown_global_mult


## Adrénaline: records an enemy killed by the hero (not by a tower) at [param now] seconds
## (a monotonic clock chosen by the caller, the same as for [method tick]). Adds one stack,
## at most [code]max_stacks[/code]: past that, the oldest stack is dropped. Nothing without the effect.
func note_hero_kill(now: float) -> void:
	if not has_flag(&"adrenaline"):
		return
	tick(now)
	_adrenaline_kills.append(now)
	var max_stacks: int = maxi(roundi(flag_value(&"adrenaline", "max_stacks")), 1)
	while _adrenaline_kills.size() > max_stacks:
		_adrenaline_kills.pop_front()


## Drops the Adrénaline stacks that are [code]duration[/code] seconds old or more at [param now].
func tick(now: float) -> void:
	if _adrenaline_kills.is_empty():
		return
	var duration: float = flag_value(&"adrenaline", "duration")
	while not _adrenaline_kills.is_empty() and now - _adrenaline_kills[0] >= duration:
		_adrenaline_kills.pop_front()


## Live Adrénaline stacks (as of the last [method tick] or [method note_hero_kill]).
func adrenaline_stacks() -> int:
	return _adrenaline_kills.size()


## Forgets the combat-only state (Adrénaline stacks). Called when the phase leaves COMBAT.
func clear_combat_state() -> void:
	_adrenaline_kills.clear()


## True once a legendary card has been taken: no other legendary is offered afterwards.
func took_legendary() -> bool:
	return _took_legendary


func _apply_effect(effect: Dictionary) -> void:
	match String(effect["type"]):
		"cannon_fire_rate_bonus":
			_fire_rate_bonus += float(effect["value"])
		"damage_bonus":
			_damage_bonus += float(effect["value"])
		"frost_slow_factor_mult":
			_slow_mult *= float(effect["value"])
			_slow_floor = float(effect["min_factor"])
		"frost_range_bonus":
			_range_bonus += float(effect["value"])
		"heal_crystal":
			heal_requested.emit(float(effect["value"]))
		"hero_heal":
			hero_heal_requested.emit(float(effect["value"]))
		"hero_max_hp_bonus":
			_hero_max_hp_bonus += float(effect["value"])
		"hero_regen":
			_hero_regen += float(effect["value"])
		"hero_heal_on_kill":
			_hero_heal_on_kill += float(effect["value"])
		"gold_per_kill_bonus":
			_gold_bonus += int(effect["value"])
		"cannon_burn":
			_burn_duration = float(effect["duration"])
			_burn_dps = float(effect["damage_per_second"])
		"unlock_combo":
			_rules.activate(String(effect["combo_id"]))
		"pierce_bonus":
			_pierce_bonus += roundi(effect["value"])
		"crit_chance_bonus":
			_crit_chance_bonus += float(effect["value"])
		"crit_multiplier_bonus":
			_crit_mult_bonus += float(effect["value"])
		"mark_duration_bonus":
			_mark_duration_bonus += float(effect["value"])
		"weapon_fire_rate_bonus":
			_weapon_rate_bonus += float(effect["value"])
		"burn_dps_bonus":
			_burn_dps_bonus += float(effect["value"])
		"burn_duration_bonus":
			_burn_duration_bonus += float(effect["value"])
		"wet_duration_bonus":
			_wet_duration_bonus += float(effect["value"])
		"freeze_duration_bonus":
			_freeze_duration_bonus += float(effect["value"])
		"frozen_vulnerability_bonus":
			_frozen_vulnerability_bonus += float(effect["value"])
		"free_tower":
			free_tower_requested.emit()
		"unlock_tower":
			unlock_tower(StringName(String(effect["tower_id"])))
		"tier3_fire_rate_bonus":
			_tier3_fire_rate_bonus += float(effect["value"])
		"hero_damage_bonus":
			_hero_damage_bonus += float(effect["value"])
		"move_speed_bonus":
			_move_speed_bonus += float(effect["value"])
		"pickup_radius_mult":
			_pickup_bonus += float(effect["value"]) - 1.0
		"gold_lifetime_bonus":
			_gold_lifetime_bonus += float(effect["value"])
		"cards_offered_bonus":
			_cards_offered_bonus += roundi(effect["value"])
		"ability_cooldown_mult":
			var ability_id := String(effect["ability_id"])
			_cooldown_reduction[ability_id] = float(_cooldown_reduction.get(ability_id, 0.0)) + 1.0 - float(effect["value"])
		"ability_value_mult":
			var mult_key := "%s/%s" % [effect["ability_id"], effect["key"]]
			_value_mult_bonus[mult_key] = float(_value_mult_bonus.get(mult_key, 0.0)) + float(effect["value"]) - 1.0
		"ability_value_bonus":
			var bonus_key := "%s/%s" % [effect["ability_id"], effect["key"]]
			_value_bonus[bonus_key] = float(_value_bonus.get(bonus_key, 0.0)) + float(effect["value"])
		"tower_range_bonus":
			_tower_range_bonus += float(effect["value"])
		"hero_heal_per_wave":
			_hero_heal_per_wave += float(effect["value"])
		"crystal_damage_reduction":
			_crystal_reduction += float(effect["value"])
		"tower_cost_mult":
			_tower_cost_mult *= float(effect["value"])
		"upgrade_cost_mult":
			_upgrade_cost_mult *= float(effect["value"])
		"gold_per_kill_mult":
			_gold_kill_mult *= float(effect["value"])
		"twin_turrets":
			_twin_turrets = true
		"mortar_twin_offset":
			_mortar_twin_offset = maxf(_mortar_twin_offset, float(effect["value"]))
		"ult_refund_on_tower_kill":
			_ult_refund += float(effect["value"])
		"gold_on_tower_kill":
			_gold_on_tower_kill += roundi(effect["value"])
		"path_tower_damage_bonus":
			_path_damage_bonus += float(effect["value"])
		"path_distance":
			_path_distance = maxf(_path_distance, float(effect["value"]))
		"field_kit":
			_field_kit = true
			field_kit_requested.emit()
		"tower_fire_rate_bonus":
			_tower_fire_rate_bonus += float(effect["value"])
		"tower_damage_mult":
			_tower_damage_mult *= float(effect["value"])
		"hero_damage_mult":
			_hero_damage_mult *= float(effect["value"])
		"tower_hp_mult":
			_tower_hp_mult *= float(effect["value"])
		"revive_time_mult":
			_revive_time_mult *= float(effect["value"])
		"crystal_max_hp_mult":
			_crystal_max_hp_mult *= float(effect["value"])
		"crystal_heal_per_wave":
			_crystal_heal_per_wave += float(effect["value"])
		"gold_interest":
			# Several Intérêts effects: the smallest step and the summed cap.
			var per: int = roundi(effect["per"])
			_interest_per = per if _interest_per <= 0 else mini(_interest_per, per)
			_interest_max += roundi(effect["max"])
		"shop_price_mult":
			_shop_price_mult *= float(effect["value"])
		"treasure_choices_bonus":
			_treasure_choices_bonus += roundi(effect["value"])
		"cards_offered_malus":
			_cards_offered_malus += roundi(effect["value"])
		"weapon_damage_mult":
			_weapon_damage_mult *= float(effect["value"])
		"weapon_fire_rate_mult":
			_weapon_rate_mult *= float(effect["value"])
		"ability_cooldown_global_mult":
			_cooldown_global_mult *= float(effect["value"])
		_:
			if FLAG_EFFECTS.has(String(effect["type"])):
				_add_flag(StringName(String(effect["type"])), effect)
			elif NEW_FLAG_EFFECTS.has(String(effect["type"])):
				_merge_flag(StringName(String(effect["type"])), effect)


func _add_flag(flag: StringName, effect: Dictionary) -> void:
	var values: Dictionary = _flags.get(flag, {})
	for key: String in CardCatalog.EFFECT_NUMBER_KEYS[String(flag)]:
		values[key] = float(values.get(key, 0.0)) + float(effect[key])
	_flags[flag] = values


## Arbre B2 merge rule (see [constant NEW_FLAG_EFFECTS]): the first effect sets the keys;
## a second one keeps, key by key, the strongest value, or the sum for [constant SUMMED_FLAG_KEYS].
func _merge_flag(flag: StringName, effect: Dictionary) -> void:
	var first: bool = not _flags.has(flag)
	var values: Dictionary = _flags.get(flag, {})
	for key: String in CardCatalog.EFFECT_NUMBER_KEYS[String(flag)]:
		var added: float = float(effect[key])
		if first:
			values[key] = added
			continue
		var old: float = float(values.get(key, 0.0))
		if SUMMED_FLAG_KEYS.has(key):
			values[key] = old + added
		elif SMALLER_IS_STRONGER_KEYS.has(key):
			values[key] = minf(old, added)
		else:
			values[key] = maxf(old, added)
	_flags[flag] = values


## The frost slow factor to use given the tower's base [param base] (lower = slower), never below the card floor.
func frost_slow_factor(base: float) -> float:
	return minf(base, maxf(base * _slow_mult, _slow_floor))


## Factor applied to the frost tower's range.
func frost_range_factor() -> float:
	return 1.0 + _range_bonus


## Extra gold per enemy killed.
func gold_per_kill_bonus() -> int:
	return _gold_bonus


## Burn duration in seconds given to cannon shots; 0 when no card makes them burn.
func burn_duration() -> float:
	return _burn_duration


## Burn damage per second.
func burn_damage_per_second() -> float:
	return _burn_dps


## Extra enemies an Archer arrow passes through.
func pierce_bonus() -> int:
	return _pierce_bonus


## Added to the Archer's critical hit chance (0.1 = +10 %).
func crit_chance_bonus() -> float:
	return _crit_chance_bonus


## Added to the Archer's critical hit damage multiplier.
func crit_multiplier_bonus() -> float:
	return _crit_mult_bonus


## Extra seconds an enemy stays marked.
func mark_duration_bonus() -> float:
	return _mark_duration_bonus


## Factor applied to the chosen specialization's weapon fire rate (story 009); the cannon is not affected.
## (1 + summed bonuses) × product of [code]weapon_fire_rate_mult[/code] (Un seul tir 0.5)
## × (1 + live Adrénaline stacks × [code]per_kill[/code]); see [method tick].
func weapon_fire_rate_factor() -> float:
	var adrenaline: float = float(_adrenaline_kills.size()) * flag_value(&"adrenaline", "per_kill")
	return (1.0 + _weapon_rate_bonus) * _weapon_rate_mult * (1.0 + adrenaline)


## Extra burn damage per second on the specialization weapon's burn.
func burn_dps_bonus() -> float:
	return _burn_dps_bonus


## Extra seconds of burning on the specialization weapon's burn.
func burn_duration_bonus() -> float:
	return _burn_duration_bonus


## Extra seconds an enemy stays wet.
func wet_duration_bonus() -> float:
	return _wet_duration_bonus


## Switches on the « trempé + glace = gelé » conversion (story 009): frost towers
## freeze wet enemies for [param duration] seconds, then the enemy cannot be
## frozen again for [param cooldown] seconds. Called once, when the chosen
## specialization has freeze data.
func enable_freeze(duration: float, cooldown: float) -> void:
	_freeze_base_duration = duration
	_freeze_cooldown = cooldown


## Seconds a freeze lasts, card bonus included; 0 while the conversion is off.
func freeze_duration() -> float:
	if _freeze_base_duration <= 0.0:
		return 0.0
	return _freeze_base_duration + _freeze_duration_bonus


## Seconds after a freeze during which the enemy cannot be frozen again.
func freeze_cooldown() -> float:
	return _freeze_cooldown


## Extra damage fraction taken by a frozen enemy, on top of the towers' base value
## (« Gel mordant »: 0.25 = +25 % more). 0 without the card.
func frozen_vulnerability_bonus() -> float:
	return _frozen_vulnerability_bonus


## Extra seconds given to every freeze by « Gel profond » alone (the frost towers add it
## to their own freeze; [method freeze_duration] already includes it). 0 without the card.
func freeze_duration_bonus() -> float:
	return _freeze_duration_bonus


## Factor applied to the fire interval of level 3 towers that shoot (the cannon),
## « Surcharge »: 1 / 1.2 = 20 % faster. 1 without the card.
func tier3_fire_rate_factor() -> float:
	return 1.0 / (1.0 + _tier3_fire_rate_bonus)


## One entry per card taken, in the order taken, such as "Canon rapide ×2".
func owned_labels() -> PackedStringArray:
	var labels := PackedStringArray()
	for card: CardDef in _taken:
		var count: int = stacks_of(card.id)
		labels.append(card.display_name if count == 1 else "%s ×%d" % [card.display_name, count])
	return labels


## True once Tourelles jumelles is owned: the cannon and the mortar fire two shells (towers T2c).
func twin_turrets() -> bool:
	return _twin_turrets


## Pixels further the mortar's second shell lands with Tourelles jumelles (0 = none).
func mortar_twin_offset() -> float:
	return _mortar_twin_offset


## Seconds taken off the ultimate's (R) cooldown per tower kill (Batterie; 0 = none).
func ult_refund_on_tower_kill() -> float:
	return _ult_refund


## Gold added after the gold multipliers for each tower kill (Recyclage; 0 = none).
func gold_on_tower_kill() -> int:
	return _gold_on_tower_kill


## Damage bonus of towers placed near the wave path (Fondations renforcées; 0.2 = +20 %).
func path_tower_damage_bonus() -> float:
	return _path_damage_bonus


## Distance in pixels to the wave path under which a tower gets [method path_tower_damage_bonus].
func path_distance() -> float:
	return _path_distance


## True once Kit de terrain is owned: free base towers at each new world.
func has_field_kit() -> bool:
	return _field_kit
