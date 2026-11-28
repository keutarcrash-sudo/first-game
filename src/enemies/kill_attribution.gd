## Who killed an enemy (towers T2c, spec §4bis): the killing blow decides. A direct
## hit counts for its own source; a burn tick counts for whoever last lit or
## refreshed the burn. Pure logic, no scene tree.
class_name KillAttribution
extends RefCounted


## True when the killing blow counts as a tower kill. [param last_hit_by_tower]: the
## lethal hit came from a tower (ignored for a burn tick); [param burn_tick]: the lethal
## damage was the burn's own tick; [param burn_by_tower]: the burn was last set by a tower.
static func by_tower(last_hit_by_tower: bool, burn_tick: bool, burn_by_tower: bool) -> bool:
	if burn_tick:
		return burn_by_tower
	return last_hit_by_tower
