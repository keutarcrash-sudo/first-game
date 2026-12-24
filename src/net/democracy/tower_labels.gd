## Names of the towers in Démocrachie ("Canon 1", "Canon 2", "Glace 1"): numbered per kind in
## ascending record id, so every player reads the same ones. Pure logic.
class_name TowerLabels
extends RefCounted


## Display name of every tower type of [param stats], legendaries included: kind -> label.
static func names_of(stats: TowerStats) -> Dictionary:
	var names: Dictionary = {}
	for def: TowerDef in stats.defs() + stats.legendary_defs():
		names[def.id] = def.label
	return names


## Label of each of [param records]: id -> "Canon 1". [param names] maps a kind to its
## display name ([method names_of]).
static func labels(records: Array[TowerRecord], names: Dictionary) -> Dictionary:
	var sorted: Array[TowerRecord] = records.duplicate()
	sorted.sort_custom(func(a: TowerRecord, b: TowerRecord) -> bool: return a.id < b.id)
	var counts: Dictionary = {}
	var found: Dictionary = {}
	for record: TowerRecord in sorted:
		counts[record.kind] = int(counts.get(record.kind, 0)) + 1
		found[record.id] = _label(record.kind, counts[record.kind], names)
	return found


## Label of a tower of [param kind] still to be bought, after the owned [param records] and
## [param extra_of_kind] other planned towers of that kind.
static func next_label(kind: StringName, records: Array[TowerRecord], extra_of_kind: int, names: Dictionary) -> String:
	var owned: int = 0
	for record: TowerRecord in records:
		if record.kind == kind:
			owned += 1
	return _label(kind, owned + extra_of_kind + 1, names)


static func _label(kind: StringName, number: int, names: Dictionary) -> String:
	return "%s %d" % [names.get(kind, String(kind)), number]
