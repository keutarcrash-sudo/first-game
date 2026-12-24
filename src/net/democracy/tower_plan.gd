## Démocrachie: what one player wants to do with the towers before the next wave: purchases,
## upgrades, evolutions, fusions and where each tower stands. Pure data, sent whole to the host at
## each change. The wire form is untrusted: one damaged entry refuses it all.
class_name TowerPlan
extends RefCounted

## Most entries of one part of a plan.
const MAX_ENTRIES := 256
## Longest text (article or tower label) of a plan.
const MAX_TEXT := 64
const BUY_PREFIX := "buy:"
const UP_PREFIX := "up:"
const EVOLVE_PREFIX := "evolve:"
const FUSE_PREFIX := "fuse:"
## Gold given to the trial copy of [method cost], above any price.
const _NO_LIMIT := 1 << 60

## Tower kind (String) -> number of copies to buy.
var buys: Dictionary = {}
## [method up_article] -> number of levels (always 1).
var ups: Dictionary = {}
## Ids of the records to evolve.
var evolves: Array[int] = []
## [method fuse_article] of each fusion wanted.
var fuses: Array[String] = []
## Tower label ("Canon 1", [TowerLabels]) -> spot (Vector2).
var spots: Dictionary = {}


## « One level on tower [param record_id] »; [param branch] is empty for level 3.
static func up_article(record_id: int, branch: StringName) -> String:
	return "%s%d:%s" % [UP_PREFIX, record_id, branch]


## The fusion of towers [param a] and [param b] into [param legendary_id]. The lower id comes
## first, so both sides of the pair name the same article.
static func fuse_article(a: int, b: int, legendary_id: StringName) -> String:
	return "%s%d:%d:%s" % [FUSE_PREFIX, mini(a, b), maxi(a, b), legendary_id]


## [code]{id, branch}[/code] of an [method up_article], empty for anything else.
static func parse_up(article: String) -> Dictionary:
	var parts: PackedStringArray = article.split(":")
	if parts.size() != 3 or not article.begins_with(UP_PREFIX) or not _is_id(parts[1]):
		return {}
	return {"id": parts[1].to_int(), "branch": StringName(parts[2])}


## [code]{a, b, legendary}[/code] of a fusion article, empty for anything else.
static func parse_fuse(article: String) -> Dictionary:
	var parts: PackedStringArray = article.split(":")
	if parts.size() != 4 or not article.begins_with(FUSE_PREFIX) or not _is_id(parts[1]) or not _is_id(parts[2]) \
			or parts[1].to_int() == parts[2].to_int() or parts[3].is_empty():
		return {}
	return {"a": parts[1].to_int(), "b": parts[2].to_int(), "legendary": StringName(parts[3])}


## Gold the purchases then the upgrades of this plan cost, tried on a copy of [param reserve]
## (which does not change); -1 when one of them is impossible. Only towers already owned can be
## upgraded. [param cost_factor] and [param upgrade_factor] are the discounts
## ([method PlayerModifiers.tower_cost_factor], [method PlayerModifiers.upgrade_cost_factor]).
func cost(reserve: TowerReserve, cost_factor: float, upgrade_factor: float) -> int:
	var trial: TowerReserve = reserve.copy()
	if trial == null:
		return -1
	var owned: Dictionary = {}
	for record: TowerRecord in trial.records():
		owned[record.id] = record
	var total: int = 0
	for kind: String in buys:
		for i: int in int(buys[kind]):
			var price: int = trial.price_of_next(StringName(kind), cost_factor)
			if trial.buy(StringName(kind), _NO_LIMIT, cost_factor) == null:
				return -1
			total += price
	# The branches first: level 3 follows the level 2 that chose one.
	var articles: Array = ups.keys()
	articles.sort_custom(func(a: String, b: String) -> bool: return not a.ends_with(":") and b.ends_with(":"))
	for article: String in articles:
		var up: Dictionary = parse_up(article)
		if up.is_empty() or not owned.has(up["id"]):
			return -1
		for i: int in int(ups[article]):
			var price: int = trial.try_upgrade(owned[up["id"]], up["branch"], _NO_LIMIT, upgrade_factor)
			if price < 0:
				return -1
			total += price
	return total


## This plan as votes, [code]article -> number[/code] ([MajorityVote]).
func ballot() -> Dictionary:
	var out: Dictionary = {}
	for kind: String in buys:
		out[BUY_PREFIX + kind] = buys[kind]
	for article: String in ups:
		out[article] = ups[article]
	for id: int in evolves:
		out[EVOLVE_PREFIX + str(id)] = 1
	for article: String in fuses:
		var fuse: Dictionary = parse_fuse(article)
		if not fuse.is_empty():
			out[fuse_article(fuse["a"], fuse["b"], fuse["legendary"])] = 1
	return out


## [code][buys, ups, evolves, fuses, spots][/code], plain data (RPC).
func to_wire() -> Array:
	return [buys.duplicate(), ups.duplicate(), Array(evolves), Array(fuses), spots.duplicate()]


## The plan of [method to_wire] data, or [code]null[/code] when it is damaged.
static func from_wire(data: Array) -> TowerPlan:
	if data.size() != 5 or not data[0] is Dictionary or not data[1] is Dictionary or not data[2] is Array \
			or not data[3] is Array or not data[4] is Dictionary:
		return null
	for part: Variant in data:
		if part.size() > MAX_ENTRIES:
			return null
	var plan := TowerPlan.new()
	for kind: Variant in data[0]:
		if not _is_text(kind) or (kind as String).contains(":") or not _is_count(data[0][kind], MajorityVote.MAX_COPIES):
			return null
		plan.buys[kind] = data[0][kind]
	# One level per article (level 2 names its branch, level 3 is « up:<id>: ») and one branch per tower.
	var branched: Dictionary = {}  # Record id -> true.
	for article: Variant in data[1]:
		if not _is_text(article) or parse_up(article).is_empty() or not _is_count(data[1][article], 1):
			return null
		var up: Dictionary = parse_up(article)
		if up["branch"] != &"":
			if branched.has(up["id"]):
				return null
			branched[up["id"]] = true
		plan.ups[article] = data[1][article]
	for id: Variant in data[2]:
		if not id is int or id <= 0 or plan.evolves.has(id):
			return null
		plan.evolves.append(id)
	for article: Variant in data[3]:
		if not _is_text(article) or parse_fuse(article).is_empty() or plan.fuses.has(article):
			return null
		plan.fuses.append(article)
	for label: Variant in data[4]:
		var spot: Variant = data[4][label]
		if not _is_text(label) or not spot is Vector2 or not (spot as Vector2).is_finite():
			return null
		plan.spots[label] = spot
	return plan


static func _is_text(value: Variant) -> bool:
	return value is String and not (value as String).is_empty() and (value as String).length() <= MAX_TEXT


static func _is_count(value: Variant, most: int) -> bool:
	return value is int and value >= 1 and value <= most


static func _is_id(text: String) -> bool:
	return text.is_valid_int() and text.to_int() > 0
