## Angles of one Archer shot (arbre B2): the main arrow, the Tempête de flèches fan
## ([code]extra_arrows[/code]) and the Rafale fan ([code]volley[/code]) every n-th shot.
## Pure rules, no scene tree.
class_name ArcherShotPlan
extends RefCounted

const DUPLICATE_EPSILON := 0.0001  # Radians: two angles closer than this are one arrow.


## Angles in radians of every arrow of the shot, the main arrow first, no duplicate.
## The main arrow and its [param extra] arrows ([code]extra + 1[/code] in all) are spaced
## [param extra_spread_deg] apart and centred on [param base_angle]; the main arrow is the
## one nearest the base (on it for an odd count). When [param volley_shot], each of them
## becomes a fan of [param volley_arrows] spaced [param volley_spread_deg] apart, centred on
## it (its own angle first). Negative counts are read as 0.
static func angles(base_angle: float, extra: int, extra_spread_deg: float, volley_arrows: int, volley_spread_deg: float, volley_shot: bool) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	var per_arrow: int = maxi(volley_arrows, 1) if volley_shot else 1
	for fan_angle: float in _fan(base_angle, maxi(extra, 0) + 1, deg_to_rad(extra_spread_deg)):
		for angle: float in _fan(fan_angle, per_arrow, deg_to_rad(volley_spread_deg)):
			if not _contains(result, angle):
				result.append(angle)
	return result


## True on every [param every]-th shot ([param shot_index] counts from 1); never when [param every] <= 0.
static func volley_now(shot_index: int, every: int) -> bool:
	if every <= 0 or shot_index <= 0:
		return false
	return shot_index % every == 0


## [param count] angles spaced [param spread] radians apart and centred on [param centre],
## nearest to the centre first.
static func _fan(centre: float, count: int, spread: float) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	if count <= 1:
		result.append(centre)
		return result
	var middle: float = float(count - 1) * 0.5
	# Nearest to the centre first: index ceil(middle), then outward alternating above / below.
	var high: int = ceili(middle)
	var low: int = high - 1
	while high < count or low >= 0:
		if high < count:
			result.append(centre + (float(high) - middle) * spread)
			high += 1
		if low >= 0:
			result.append(centre + (float(low) - middle) * spread)
			low -= 1
	return result


static func _contains(angles_so_far: PackedFloat32Array, angle: float) -> bool:
	for existing: float in angles_so_far:
		if absf(existing - angle) < DUPLICATE_EPSILON:
			return true
	return false
