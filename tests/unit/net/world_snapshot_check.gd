## Logic check for WorldSnapshot and NetIds.
## Run with: godot --headless -s res://tests/unit/net/world_snapshot_check.gd
## Prints "WORLD SNAPSHOT OK" or "WORLD SNAPSHOT FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("WORLD SNAPSHOT OK")
	else:
		print("WORLD SNAPSHOT FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _sample() -> WorldSnapshot:
	var s := WorldSnapshot.new()
	s.t = 12345
	s.heroes = [[1, 10.5, 20.0, 30.0, 40.0, 80.0, 100.0, 2], [7, 1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 0]]
	s.enemies = [[3, 1, 100.0, 200.0, 0.5, 5], [4, 2, 0.0, 0.0, 1.0, 0]]
	s.crystal = [320.0, 240.0, 900.0, 1000.0]
	s.state = [1, 3, 150, 12]
	return s


func _run() -> String:
	var snap: WorldSnapshot = _sample()
	var back: WorldSnapshot = WorldSnapshot.from_wire(snap.to_wire())
	if back == null:
		return "round trip not null"
	if back.t != snap.t or back.heroes != snap.heroes or back.enemies != snap.enemies \
			or back.crystal != snap.crystal or back.state != snap.state:
		return "round trip identical"
	if back.state[3] != 12:
		return "countdown round trip"
	var old: Array = snap.to_wire()
	old[4] = [1, 3, 150]
	var from_old: WorldSnapshot = WorldSnapshot.from_wire(old)
	if from_old == null or from_old.state != [1, 3, 150, -1]:
		return "a state row of 3 values reads countdown -1"
	for damaged: Variant in [12.5, 12.0, "12", null, -7]:
		var broken: Array = snap.to_wire()
		(broken[4] as Array)[3] = damaged
		var read: WorldSnapshot = WorldSnapshot.from_wire(broken)
		if read == null or read.state != [1, 3, 150, -1]:
			return "a countdown that is not a valid int reads -1: %s" % str(damaged)
	var five: Array = snap.to_wire()
	(five[4] as Array).append(2)
	var with_waves: WorldSnapshot = WorldSnapshot.from_wire(five)
	if with_waves == null or with_waves.state != [1, 3, 150, 12, 2]:
		return "a state row of 5 values keeps the waves completed"
	for size: int in [2, 6]:
		var wrong: Array = snap.to_wire()
		(wrong[4] as Array).resize(size)
		if size == 6:
			(wrong[4] as Array)[4] = 0
			(wrong[4] as Array)[5] = 0
		if WorldSnapshot.from_wire(wrong) != null:
			return "a state row of %d values is null" % size
	var wire: Array = snap.to_wire()
	if WorldSnapshot.from_wire(wire.slice(0, 3)) != null:
		return "truncated array is null"
	if WorldSnapshot.from_wire("hello") != null:
		return "string is null"
	if WorldSnapshot.from_wire(null) != null:
		return "null is null"
	var bad: Array = snap.to_wire()
	(bad[2] as Array)[0] = [3, 1, 100.0, 200.0, 0.5]
	if WorldSnapshot.from_wire(bad) != null:
		return "enemy with 5 fields is null"
	var bad_type: Array = snap.to_wire()
	(bad_type[1] as Array)[0][1] = "x"
	if WorldSnapshot.from_wire(bad_type) != null:
		return "hero with string field is null"
	var floaty: Array = snap.to_wire()
	floaty[0] = 12345.0
	(floaty[2] as Array)[0][0] = 3.0
	var f: WorldSnapshot = WorldSnapshot.from_wire(floaty)
	if f == null or typeof(f.enemies[0][0]) != TYPE_INT or typeof(f.t) != TYPE_INT:
		return "floats accepted and ints converted"
	if WorldSnapshot.flags_for(true, false, true, false, false) != 5:
		return "flags_for burning+frozen"
	if WorldSnapshot.flags_for(false, true, false, true, true) != 26:
		return "flags_for wet+marked+designated"
	var ids := NetIds.new()
	var a := Node.new()
	var b := Node.new()
	if NetIds.peek(a) != 0:
		return "peek of fresh node is 0"
	var ida: int = ids.id_of(a)
	var idb: int = ids.id_of(b)
	if ida == 0 or ida == idb:
		return "distinct ids"
	if ids.id_of(a) != ida or NetIds.peek(a) != ida:
		return "same node keeps id"
	a.free()
	b.free()
	return ""
