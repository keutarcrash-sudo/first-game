## Price of a hero's return to the crystal after a death in co-op, and how it is
## split between the team's gold pot and the crystal's hit points. Pure functions.
class_name RespawnCost
extends RefCounted


## Gold price of the return for the death number [param death_index] of the game
## (0-based, the whole team counted) with [param pot] gold in the pot:
## [code]max(respawn_min_gold, round(pot * fraction))[/code], the fraction being the
## [param death_index]th of [member CoopRules.respawn_cost_fractions] (the last one repeats).
static func price(death_index: int, pot: int, rules: CoopRules) -> int:
	var fractions: PackedFloat32Array = rules.respawn_cost_fractions
	var fraction: float = fractions[clampi(death_index, 0, fractions.size() - 1)]
	return maxi(rules.respawn_min_gold, roundi(pot * fraction))


## Splits [param price] between the pot and the crystal: [code]{"gold": int, "crystal_hp": float}[/code].
## The pot pays what it can; each missing gold costs [member CoopRules.crystal_hp_per_gold] crystal hit points.
static func split(price: int, pot: int, rules: CoopRules) -> Dictionary:
	var paid: int = clampi(pot, 0, maxi(price, 0))
	var missing: int = maxi(price, 0) - paid
	return {"gold": paid, "crystal_hp": missing * rules.crystal_hp_per_gold}
