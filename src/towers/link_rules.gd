## Pure rules of the links between neighbouring towers (towers T2c, spec §3 and §4bis):
## two placed towers of different kinds whose centres are at most [code]distance[/code]
## pixels apart form the link whose [code]towers[/code] pair matches their kinds
## ([code]"*"[/code] = any other kind). A tower profits only once from each link type:
## with several partners for the same link, the closest one counts (ties: the first in
## the [code]placed[/code] order).
## A placed tower is [code]{ "id": int, "kind": StringName, "position": Vector2 }[/code]; a
## link is the data of [member TowerStats.links] ([code]"id"[/code], [code]"towers"[/code]
## of two kinds, colour and values).
class_name LinkRules
extends RefCounted

## Kind wildcard in a link's [code]towers[/code] pair: any kind other than the other one.
const ANY := &"*"


## The links touching each tower of [param placed]: tower id -> [code]Array[Dictionary][/code]
## of [code]{ "link": <link data>, "partner": int }[/code], one per link type, in the order
## of [param links]. A tower with no link maps to an empty array.
static func compute(placed: Array[Dictionary], links: Array[Dictionary], distance: float) -> Dictionary:
	var result: Dictionary = {}
	for tower: Dictionary in placed:
		result[int(tower["id"])] = links_for(tower, placed, links, distance)
	return result


## The links [param tower] would have with the towers of [param placed] (itself, by id, left
## out): [code]{ "link": <link data>, "partner": int }[/code], one per link type, the closest
## partner each. Used by [method compute] and by the placement preview.
static func links_for(tower: Dictionary, placed: Array[Dictionary], links: Array[Dictionary], distance: float) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var id: int = int(tower["id"])
	var kind: StringName = tower["kind"]
	var at: Vector2 = tower["position"]
	var reach: float = distance * distance
	for link: Dictionary in links:
		var best_id: int = 0
		var best_distance: float = INF
		var has_best: bool = false
		for other: Dictionary in placed:
			var other_id: int = int(other["id"])
			if other_id == id:
				continue
			var other_kind: StringName = other["kind"]
			if not matches(link, kind, other_kind):
				continue
			var gap: float = at.distance_squared_to(other["position"] as Vector2)
			if gap <= reach and gap < best_distance:
				best_distance = gap
				best_id = other_id
				has_best = true
		if has_best:
			found.append({"link": link, "partner": best_id})
	return found


## True if two towers of kinds [param a] and [param b] form [param link]: different kinds,
## and the link's pair is [code]{a, b}[/code] in either order, [constant ANY] standing for
## any kind other than the other one.
static func matches(link: Dictionary, a: StringName, b: StringName) -> bool:
	if a == b:
		return false
	var pair: Array = link.get("towers", [])
	if pair.size() != 2:
		return false
	var first: StringName = StringName(String(pair[0]))
	var second: StringName = StringName(String(pair[1]))
	return (_fits(first, a) and _fits(second, b)) or (_fits(first, b) and _fits(second, a))


## The pairs of tower ids sharing at least one link in [param by_tower] (the result of
## [method compute]), each once, smaller id first ([code]x < y[/code]), for drawing.
static func pairs(by_tower: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for id: int in by_tower:
		var entries: Array[Dictionary] = by_tower[id]
		for entry: Dictionary in entries:
			var partner: int = int(entry["partner"])
			var pair := Vector2i(mini(id, partner), maxi(id, partner))
			if not result.has(pair):
				result.append(pair)
	return result


static func _fits(wanted: StringName, kind: StringName) -> bool:
	return wanted == ANY or wanted == kind
