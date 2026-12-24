## Logic check for TowerLabels: numbering of the towers per kind.
## Run with: godot --headless -s res://tests/unit/net/tower_labels_check.gd
## Prints "TOWER LABELS OK" or "TOWER LABELS FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const NAMES := {&"cannon": "Canon", &"frost": "Glace"}


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("TOWER LABELS OK")
	else:
		print("TOWER LABELS FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _record(id: int, kind: StringName) -> TowerRecord:
	var record := TowerRecord.new()
	record.id = id
	record.kind = kind
	return record


func _run() -> String:
	var records: Array[TowerRecord] = [_record(9, &"cannon"), _record(6, &"frost"), _record(4, &"cannon")]
	var labels: Dictionary = TowerLabels.labels(records, NAMES)
	if labels != {4: "Canon 1", 9: "Canon 2", 6: "Glace 1"}:
		return "labels: %s" % str(labels)
	if records[0].id != 9:
		return "the given records keep their order"
	if TowerLabels.next_label(&"cannon", records, 1, NAMES) != "Canon 4":
		return "next cannon after one planned"
	if TowerLabels.next_label(&"frost", records, 0, NAMES) != "Glace 2":
		return "next frost"
	if TowerLabels.next_label(&"mortar", records, 0, {&"mortar": "Mortier"}) != "Mortier 1":
		return "first of a kind"

	var stats: TowerStats = TowerStats.load_from_file("res://assets/data/towers.json")
	if stats == null:
		return "load towers"
	var names: Dictionary = TowerLabels.names_of(stats)
	for def: TowerDef in stats.defs() + stats.legendary_defs():
		if names.get(def.id) != def.label:
			return "name of %s" % def.id
	if stats.legendary_defs().is_empty():
		return "there are legendaries"
	return ""
