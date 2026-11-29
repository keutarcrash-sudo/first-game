## Picks where an enemy appears (volet C1): on a circle around the crystal, but never so close
## to it that the enemy shows up on the cart. Pure and deterministic given the generator.
class_name SpawnPoint
extends RefCounted


## A point of [param field] at [param distance] pixels from [param center] in a random
## direction, clamped inside [param field]. A point closer than [param min_distance] to
## [param center] (the clamp pulled it in) is rejected and another direction is tried, up to
## [param attempts] tries (at least 1); when none is far enough, the farthest one tried is returned.
static func pick(center: Vector2, distance: float, min_distance: float, attempts: int, field: Rect2, rng: RandomNumberGenerator) -> Vector2:
	var best: Vector2 = center
	var best_distance: float = -1.0
	for i: int in maxi(attempts, 1):
		var point: Vector2 = center + Vector2.from_angle(rng.randf() * TAU) * distance
		point = point.clamp(field.position, field.end)
		var gap: float = point.distance_to(center)
		if gap >= min_distance:
			return point
		if gap > best_distance:
			best_distance = gap
			best = point
	return best
