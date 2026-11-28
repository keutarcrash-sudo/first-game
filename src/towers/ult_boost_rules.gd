## Pure rules of the boost of the towers by the hero's ultimate (towers T2d, spec §3): which
## placed towers the ultimate reaches, and what a direct hit of a boosted tower adds, per hero:
## Archer, a chance of critical hit; Maître du feu, a burn; Maître de l'eau, wet and a slow.
## The values come from the [code]ult_boost[/code] section of towers.json
## ([member TowerStats.ult_boost_heroes]).
class_name UltBoostRules
extends RefCounted

const ARCHER := &"archer"
const FIRE := &"maitre_feu"
const WATER := &"maitre_eau"


## The record ids of [param tower_positions] (Dictionary record id -> Vector2 centre) whose
## centre is at most [param radius] pixels from [param hero_position], in ascending id order.
static func boosted(tower_positions: Dictionary, hero_position: Vector2, radius: float) -> Array[int]:
	var found: Array[int] = []
	var reach: float = radius * radius
	for id: Variant in tower_positions:
		var at: Vector2 = tower_positions[id]
		if at.distance_squared_to(hero_position) <= reach:
			found.append(int(id))
	found.sort()
	return found


## What a direct hit of a tower boosted by the hero of [param spec_id] adds, with that hero's
## [param values] (its block of the [code]ult_boost[/code] section) and [param roll] in [0, 1)
## drawn by the tower: [code]crit[/code] (bool) and [code]crit_mult[/code] (the damage factor,
## 1 without a crit), [code]burn[/code] (Vector2: damage per second, seconds), [code]wet[/code]
## (seconds) and [code]slow[/code] (Vector2: speed factor, seconds). Zeros mean none.
static func hit_effect(spec_id: StringName, values: Dictionary, roll: float) -> Dictionary:
	var effect: Dictionary = neutral()
	match spec_id:
		ARCHER:
			if roll < float(values["crit_chance"]):
				effect["crit"] = true
				effect["crit_mult"] = float(values["crit_mult"])
		FIRE:
			effect["burn"] = Vector2(float(values["burn_dps"]), float(values["burn_duration"]))
		WATER:
			effect["wet"] = float(values["wet"])
			effect["slow"] = Vector2(float(values["slow"]), float(values["slow_duration"]))
	return effect


## The effect of a hit with no boost: no crit, nothing set.
static func neutral() -> Dictionary:
	return {"crit": false, "crit_mult": 1.0, "burn": Vector2.ZERO, "wet": 0.0, "slow": Vector2(1.0, 0.0)}


## Sets the burn, wet state and slow of [param effect] ([method hit_effect]) on [param enemy],
## after the hit; ignored on an enemy the hit killed. The burn is a tower's (kill attribution).
static func apply_after_hit(enemy: Enemy, effect: Dictionary) -> void:
	if effect.is_empty() or not is_instance_valid(enemy) or enemy.is_queued_for_deletion():
		return
	var burn: Vector2 = effect["burn"]
	if burn.y > 0.0:
		enemy.apply_burn(burn.y, burn.x, -1, 1.0, true)
	var wet: float = effect["wet"]
	if wet > 0.0:
		enemy.apply_wet(wet)
	var slow: Vector2 = effect["slow"]
	if slow.y > 0.0:
		enemy.apply_timed_slow(slow.x, slow.y)
