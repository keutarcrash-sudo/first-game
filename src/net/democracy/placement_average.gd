## Where a tower goes in Démocrachie: the mean of the players' spots, or the nearest valid
## spot when the mean is not. Pure logic, no randomness.
class_name PlacementAverage
extends RefCounted


## Mean of the finite [param points]; [code]Vector2.INF[/code] when there is none.
static func mean(points: Array[Vector2]) -> Vector2:
	var sum := Vector2.ZERO
	var count: int = 0
	for point: Vector2 in points:
		if point.is_finite():
			sum += point
			count += 1
	return sum / count if count > 0 else Vector2.INF


## [param target] if [param is_valid] ([code]func(spot: Vector2) -> bool[/code]) accepts it,
## else the first accepted spot on rings around it, every [param step] pixels up to
## [param max_distance]; points of a ring are at most [param step] apart. Returns
## [code]Vector2.INF[/code] when nothing is accepted. [param _radius] is the body radius of the
## tower; the rule that uses it is inside [param is_valid].
static func nearest_valid(target: Vector2, _radius: float, is_valid: Callable, step: float, max_distance: float) -> Vector2:
	if not target.is_finite():
		return Vector2.INF
	if is_valid.call(target):
		return target
	if step <= 0.0:
		return Vector2.INF
	for ring: int in range(1, floori(max_distance / step) + 1):
		var distance: float = ring * step
		var count: int = ceili(TAU * distance / step)
		for i: int in count:
			var spot: Vector2 = target + Vector2.from_angle(TAU * i / count) * distance
			if is_valid.call(spot):
				return spot
	return Vector2.INF
