## Pure rule of a valid tower spot, shared by the [TowerPlacer] and the co-op build plan
## (Démocrachie).
class_name PlacementRules
extends RefCounted


## True when a tower body of [param radius] at [param spot] is fully inside [param field_rect]
## and overlaps neither the crystal nor a placed tower. [param occupied] lists the placed
## towers as [code][position, radius][/code] pairs. Touching bodies do not overlap.
static func is_spot_valid(spot: Vector2, radius: float, field_rect: Rect2, crystal_pos: Vector2, crystal_radius: float, occupied: Array) -> bool:
	if not field_rect.grow(-radius).has_point(spot):
		return false
	var crystal_gap: float = crystal_radius + radius
	if spot.distance_squared_to(crystal_pos) < crystal_gap * crystal_gap:
		return false
	for entry: Array in occupied:
		var tower_gap: float = float(entry[1]) + radius
		if spot.distance_squared_to(entry[0]) < tower_gap * tower_gap:
			return false
	return true
