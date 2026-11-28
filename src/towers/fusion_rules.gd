## Pure rules of the fusions of two evolved towers into a legendary (towers T2d, spec §2.1
## and §2.4): the record and its partner must both be evolved, not legendary, and match the
## exact pair of a legendary's [member TowerDef.fusion] in either order. A side whose
## [code]kind[/code] is [constant TowerStats.FUSION_ANY] takes any kind other than the other
## side's; a [code]branch[/code] of [constant TowerStats.FUSION_ANY] takes any branch. The
## distance (at most the link distance) is checked by the [TowerPlacer], which passes only
## the close neighbours.
class_name FusionRules
extends RefCounted


## Every fusion possible for [param record] with one of [param neighbours] (itself left out):
## [code]{ "legendary": StringName, "partner": TowerRecord }[/code], in the order of
## [param legendaries] then of [param neighbours]. None for a legendary or a tower not evolved.
static func options(record: TowerRecord, neighbours: Array[TowerRecord], legendaries: Array[TowerDef]) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if not can_fuse(record):
		return found
	for def: TowerDef in legendaries:
		if not def.fusion.has("a") or not def.fusion.has("b"):
			continue
		var a: Dictionary = def.fusion["a"]
		var b: Dictionary = def.fusion["b"]
		for partner: TowerRecord in neighbours:
			if partner == record or not can_fuse(partner):
				continue
			if (_fits(record, a, b) and _fits(partner, b, a)) or (_fits(record, b, a) and _fits(partner, a, b)):
				found.append({"legendary": def.id, "partner": partner})
	return found


## True if [param record] may take part in a fusion: evolved and not legendary.
static func can_fuse(record: TowerRecord) -> bool:
	return record != null and record.evolved and not record.legendary


## The kinds the tower of [param record] counts as for the links: its own kind, or for a
## legendary the kinds of its two source towers ([member TowerRecord.fused_from]); without
## them, the [member TowerDef.link_kinds] of [param def] that are not wildcards.
static func link_kinds(record: TowerRecord, def: TowerDef) -> Array[StringName]:
	var kinds: Array[StringName] = []
	if not record.legendary:
		kinds.append(record.kind)
		return kinds
	for side: String in ["a", "b"]:
		var source: Dictionary = record.fused_from.get(side, {})
		var kind: StringName = StringName(source.get("kind", &""))
		if kind != &"" and not kinds.has(kind):
			kinds.append(kind)
	if kinds.is_empty() and def != null:
		for kind: StringName in def.link_kinds:
			if kind != TowerStats.FUSION_ANY and not kinds.has(kind):
				kinds.append(kind)
	return kinds


## True if [param record] fits the fusion side [param side]; [param other] is the other
## side (a wildcard kind excludes the other side's kind).
static func _fits(record: TowerRecord, side: Dictionary, other: Dictionary) -> bool:
	var kind: StringName = side.get("kind", &"")
	var branch: StringName = side.get("branch", &"")
	if kind == TowerStats.FUSION_ANY:
		if record.kind == StringName(other.get("kind", &"")):
			return false
	elif record.kind != kind:
		return false
	return branch == TowerStats.FUSION_ANY or record.branch == branch
