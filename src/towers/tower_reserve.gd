## The player's towers (towers T1): buying, gift towers, upgrades and the
## placed / in-reserve state. Pure logic: it never touches gold or nodes. The
## caller reads a price, asks for the purchase, then spends the price itself.
## Prices: (base cost + price_step x paid towers of that kind) x cost_factor,
## rounded; upgrades: upgrade_costs[level - 1] x cost_factor, rounded.
class_name TowerReserve
extends RefCounted

## Emitted after any change: purchase, gift, upgrade, evolution, placement or return.
signal changed

var _stats: TowerStats
var _records: Array[TowerRecord] = []
## Kind -> number of towers of that kind bought with gold.
var _paid_counts: Dictionary = {}
var _next_id: int = 1


## [param stats] gives base prices, the price step, upgrade costs and branches.
func _init(stats: TowerStats) -> void:
	_stats = stats


## The tower values this reserve was made with.
func stats() -> TowerStats:
	return _stats


## Gold price of the next paid tower of [param kind], after multiplying by
## [param cost_factor] (product of the discounts, 1.0 for none).
func price_of_next(kind: StringName, cost_factor: float) -> int:
	var paid: int = _paid_counts.get(kind, 0)
	return roundi((_stats.cost_of(kind) + _stats.price_step * paid) * cost_factor)


## Buys a tower of [param kind] into the reserve if [param gold_available]
## covers [method price_of_next]; returns it, or [code]null[/code] if not. The
## caller spends the price it read before calling. An unknown or legendary kind is refused.
func buy(kind: StringName, gold_available: int, cost_factor: float) -> TowerRecord:
	if not _is_normal(kind) or gold_available < price_of_next(kind, cost_factor):
		return null
	_paid_counts[kind] = int(_paid_counts.get(kind, 0)) + 1
	return _add(kind, false)


## Adds a gift tower of [param kind]; it does not raise later prices. Returns
## [code]null[/code] for an unknown or legendary kind.
func add_free(kind: StringName) -> TowerRecord:
	if not _is_normal(kind):
		return null
	return _add(kind, true)


## Kind with the fewest owned towers (paid and free) among [param unlocked]; the
## first of [param unlocked] on a tie, [code]&""[/code] when it is empty. Locked
## kinds are never returned, nor legendary ones (towers T2d): only normal towers count.
func least_owned_kind(unlocked: Array[StringName]) -> StringName:
	var best: StringName = &""
	var best_count: int = 0
	for kind: StringName in unlocked:
		if not _is_normal(kind):
			continue
		var count: int = _count_of(kind)
		if best == &"" or count < best_count:
			best = kind
			best_count = count
	return best


## Gold price of the next upgrade of [param record], or -1 at the top level or for a legendary.
func upgrade_cost(record: TowerRecord, cost_factor: float) -> int:
	if record.legendary or record.level >= TowerRecord.MAX_LEVEL:
		return -1
	return roundi(_stats.upgrade_costs[record.level - 1] * cost_factor)


## Upgrades [param record] one level and returns the price to spend, or -1 if
## refused (top level, not enough gold, unknown record, bad branch). Level 1 -> 2
## needs a branch of the record's kind; level 2 -> 3 keeps the branch, so
## [param branch] must be [code]&""[/code] or the current branch.
func try_upgrade(record: TowerRecord, branch: StringName, gold_available: int, cost_factor: float) -> int:
	if not _records.has(record):
		return -1
	var cost: int = upgrade_cost(record, cost_factor)
	if cost < 0 or gold_available < cost:
		return -1
	if record.level == 1:
		if not _stats.branch_ids(record.kind).has(branch):
			return -1
		record.branch = branch
	elif branch != &"" and branch != record.branch:
		return -1
	record.level += 1
	changed.emit()
	return cost


## Evolves [param record] (towers T2b): free and for life. Refused (false) for an
## unknown record, one already evolved, below level 3, or whose branch has no
## evolution. Whether the player owns the required item or card is checked by the
## caller ([method EvolutionRules.status]).
func evolve(record: TowerRecord) -> bool:
	if not _records.has(record) or record.legendary or record.evolved or record.level < TowerRecord.MAX_LEVEL:
		return false
	var def: TowerDef = _stats.def_of(record.kind)
	if def == null or not def.has_evolution(record.branch):
		return false
	record.evolved = true
	changed.emit()
	return true


## Fuses [param a] (the tower whose panel is open) and [param b] into a new legendary of
## [param legendary_id] (towers T2d): both records leave the reserve for good and one
## legendary record (free, top level, not placed) takes their place, remembering their kinds
## and branches in [member TowerRecord.fused_from]. The purchase counts (prices) do not move.
## Returns the new record, or [code]null[/code] when refused: unknown records, the same record
## twice, an unknown or normal legendary id, or a pair that [FusionRules] does not accept.
## The distance between the two towers is checked by the caller.
func fuse(a: TowerRecord, b: TowerRecord, legendary_id: StringName) -> TowerRecord:
	if a == null or b == null or a == b or not _records.has(a) or not _records.has(b):
		return null
	var def: TowerDef = _stats.def_of(legendary_id)
	if def == null or not def.legendary:
		return null
	var partners: Array[TowerRecord] = [b]
	var legendaries: Array[TowerDef] = [def]
	if FusionRules.options(a, partners, legendaries).is_empty():
		return null
	_records.erase(a)
	_records.erase(b)
	var record := TowerRecord.new()
	record.id = _next_id
	_next_id += 1
	record.kind = legendary_id
	record.is_free = true
	record.legendary = true
	record.level = TowerRecord.MAX_LEVEL
	record.fused_from = {"a": {"kind": a.kind, "branch": a.branch}, "b": {"kind": b.kind, "branch": b.branch}}
	_records.append(record)
	changed.emit()
	return record


## The whole reserve as plain data (RPC): [code][next_id, {kind: paid count}, rows][/code], a row
## being [code][id, kind, level, branch, placed, is_free, evolved, legendary, fused_from][/code] and
## [code]fused_from[/code] [code]{"a"/"b": [kind, branch]}[/code]. See [method from_wire].
func to_wire() -> Array:
	var paid: Dictionary = {}
	for kind: StringName in _paid_counts:
		paid[String(kind)] = _paid_counts[kind]
	var rows: Array = []
	for record: TowerRecord in _records:
		var sources: Dictionary = {}
		for side: String in record.fused_from:
			var source: Dictionary = record.fused_from[side]
			sources[side] = [String(source["kind"]), String(source["branch"])]
		rows.append([record.id, String(record.kind), record.level, String(record.branch), record.placed,
				record.is_free, record.evolved, record.legendary, sources])
	return [_next_id, paid, rows]


## A reserve rebuilt from [method to_wire] data on [param stats], or [code]null[/code] when the
## data is damaged (wrong types, unknown tower or branch, repeated id, impossible state).
static func from_wire(data: Array, stats: TowerStats) -> TowerReserve:
	if stats == null or data.size() != 3 or not data[0] is int or not data[1] is Dictionary or not data[2] is Array:
		return null
	var reserve := TowerReserve.new(stats)
	reserve._next_id = data[0]
	var paid: Dictionary = data[1]
	for kind: Variant in paid:
		if not kind is String or not reserve._is_normal(StringName(kind)) or not paid[kind] is int or int(paid[kind]) <= 0:
			return null
		reserve._paid_counts[StringName(kind)] = paid[kind]
	var ids: Dictionary = {}
	for row: Variant in data[2]:
		var record: TowerRecord = _record_from_wire(row, stats)
		if record == null or record.id >= reserve._next_id or ids.has(record.id):
			return null
		ids[record.id] = true
		reserve._records.append(record)
	return reserve


## An independent copy: what happens to it never touches this reserve.
func copy() -> TowerReserve:
	return TowerReserve.from_wire(to_wire(), _stats)


static func _record_from_wire(row: Variant, stats: TowerStats) -> TowerRecord:
	if not row is Array or row.size() != 9 or not row[0] is int or not row[1] is String or not row[2] is int or not row[3] is String \
			or not row[4] is bool or not row[5] is bool or not row[6] is bool or not row[7] is bool or not row[8] is Dictionary:
		return null
	var record := TowerRecord.new()
	record.id = row[0]
	record.kind = StringName(row[1])
	record.level = row[2]
	record.branch = StringName(row[3])
	record.placed = row[4]
	record.is_free = row[5]
	record.evolved = row[6]
	record.legendary = row[7]
	var def: TowerDef = stats.def_of(record.kind)
	if def == null or def.legendary != record.legendary or record.id <= 0 or record.level < 1 or record.level > TowerRecord.MAX_LEVEL:
		return null
	if record.legendary:
		if record.level != TowerRecord.MAX_LEVEL or record.branch != &"" or record.evolved:
			return null
	elif record.branch != &"":
		if record.level == 1 or not stats.branch_ids(record.kind).has(record.branch):
			return null
	elif record.level > 1 and not stats.branch_ids(record.kind).is_empty():
		return null
	if record.evolved and (record.level != TowerRecord.MAX_LEVEL or not def.has_evolution(record.branch)):
		return null
	var sources: Dictionary = row[8]
	if not record.legendary and not sources.is_empty():
		return null
	for side: Variant in sources:
		var source: Variant = sources[side]
		if not side is String or (side != "a" and side != "b") or not source is Array or source.size() != 2 \
				or not source[0] is String or not source[1] is String:
			return null
		var kind := StringName(source[0])
		var branch := StringName(source[1])
		if stats.def_of(kind) == null or stats.is_legendary(kind) or (branch != &"" and not stats.branch_ids(kind).has(branch)):
			return null
		record.fused_from[side] = {"kind": kind, "branch": branch}
	return record


## Every owned tower, placed or not, in purchase order.
func records() -> Array[TowerRecord]:
	return _records.duplicate()


## Owned towers waiting in the reserve (not placed).
func available() -> Array[TowerRecord]:
	var waiting: Array[TowerRecord] = []
	for record: TowerRecord in _records:
		if not record.placed:
			waiting.append(record)
	return waiting


## Marks [param record] as standing on the map.
func mark_placed(record: TowerRecord) -> void:
	if record.placed:
		return
	record.placed = true
	changed.emit()


## Puts [param record] back in the reserve; it keeps its level and branch.
func mark_returned(record: TowerRecord) -> void:
	if not record.placed:
		return
	record.placed = false
	changed.emit()


## Puts every placed tower back in the reserve (end of wave).
func return_all() -> void:
	var any: bool = false
	for record: TowerRecord in _records:
		if record.placed:
			record.placed = false
			any = true
	if any:
		changed.emit()


func _add(kind: StringName, is_free: bool) -> TowerRecord:
	var record := TowerRecord.new()
	record.id = _next_id
	_next_id += 1
	record.kind = kind
	record.is_free = is_free
	_records.append(record)
	changed.emit()
	return record


## True if [param kind] is a known tower type that is not legendary.
func _is_normal(kind: StringName) -> bool:
	var def: TowerDef = _stats.def_of(kind)
	return def != null and not def.legendary


func _count_of(kind: StringName) -> int:
	var count: int = 0
	for record: TowerRecord in _records:
		if record.kind == kind:
			count += 1
	return count
