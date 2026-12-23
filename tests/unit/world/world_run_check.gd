## Logic check for WorldRun and the "world" block of waves.json (étape 5a, spec §5). Run with:
## godot --headless -s res://tests/unit/world/world_run_check.gd
## Prints "WORLD_RUN OK" or "WORLD_RUN FAIL: <name>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const WAVES_PATH := "res://assets/data/waves.json"
const WAVES_PER_WORLD := 8
const FINAL_COUNT_MULT := 1.15


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("WORLD_RUN OK")
	else:
		print("WORLD_RUN FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _run() -> String:
	var curve: WaveCurve = WaveCurve.load_from_file(WAVES_PATH)
	if curve == null:
		return "the shipped waves.json loads"
	if curve.waves_per_world != WAVES_PER_WORLD or not is_equal_approx(curve.final_count_mult, FINAL_COUNT_MULT):
		return "waves.json world block is 8 waves, x1.15 final wave"

	var run := WorldRun.new(WAVES_PER_WORLD)
	if run.world != 1 or run.column != -1:
		return "a run starts in world 1 at the start"
	if run.world_of(1) != 1 or run.world_of(8) != 1 or run.world_of(9) != 2 or run.world_of(16) != 2 or run.world_of(17) != 3:
		return "world_of"
	if run.wave_in_world(1) != 1 or run.wave_in_world(8) != 8 or run.wave_in_world(9) != 1 or run.wave_in_world(16) != 8:
		return "wave_in_world"
	if not run.is_final_wave(8) or not run.is_final_wave(16) or run.is_final_wave(7) or run.is_final_wave(9):
		return "is_final_wave"
	if not run.reachable().is_empty() or run.move_to(0):
		return "nothing reachable before a map is set"

	# Two lanes: 0 -> 0 and 1 -> 1, then the flag.
	var map := WorldMap.new()
	var first: Array[Dictionary] = [
		WorldMap.make_place(WorldMap.SHOP, PackedInt32Array([0])),
		WorldMap.make_place(WorldMap.TREASURE, PackedInt32Array([1])),
	]
	var last: Array[Dictionary] = [
		WorldMap.make_place(WorldMap.REST, PackedInt32Array()),
		WorldMap.make_place(WorldMap.SHOP, PackedInt32Array()),
	]
	map.columns.append(first)
	map.columns.append(last)
	run.start_world(map)
	if run.reachable() != PackedInt32Array([0, 1]):
		return "from the start, all of column 0 is reachable"
	if run.undo_move():
		return "nothing to undo before any move"
	if run.choices_before_last_move() != 0:
		return "no choice count before any move"
	if not run.move_to(1):
		return "moving into column 0 before an undo"
	if run.choices_before_last_move() != 2 or run.node != 1 or run.column != 0:
		return "choices_before_last_move counts the start's two places and leaves the position"
	if not run.undo_move() or run.column != -1 or run.node != -1 or not run.visited.is_empty():
		return "undo_move puts the player back at the start"
	if run.undo_move():
		return "undo_move undoes one move only"
	if run.reachable() != PackedInt32Array([0, 1]):
		return "after an undo, all of column 0 is reachable again"
	if run.move_to(2) or run.column != -1:
		return "a place outside column 0 is refused"
	if not run.move_to(0) or run.column != 0 or run.node != 0:
		return "moving into column 0"
	if run.move_to(1) or run.column != 0:
		return "a place not linked to the current one is refused"
	if not run.move_to(0) or run.column != 1 or run.visited != PackedInt32Array([0, 0]):
		return "moving along a link"
	if not run.reachable().is_empty() or run.move_to(0):
		return "nothing after the last column"
	if not run.undo_move() or run.column != 0 or run.node != 0 or run.visited != PackedInt32Array([0]):
		return "undo_move goes back one column along the path"
	if not run.move_to(0) or run.column != 1 or run.visited != PackedInt32Array([0, 0]):
		return "move_to works again after an undo"
	run.world += 1
	run.start_world(map)
	if run.column != -1 or run.node != -1 or not run.visited.is_empty() or run.world != 2:
		return "start_world puts the player back at the start"
	if run.reachable().size() != 2:
		return "start_world makes column 0 reachable again"
	if run.undo_move():
		return "start_world clears the undo"
	return _check_wire(map)


## Wire round trip (coop 4a): [world, column, node, visited] applied on the guest's run.
func _check_wire(map: WorldMap) -> String:
	var run := WorldRun.new(WAVES_PER_WORLD)
	run.start_world(map)
	run.world = 3
	run.move_to(1)
	run.move_to(1)
	var wire: Array = run.to_wire()
	if wire != [3, 1, 1, PackedInt32Array([1, 1])]:
		return "wire: [world, column, node, visited]: %s" % str(wire)
	var copy := WorldRun.new(WAVES_PER_WORLD)
	copy.start_world(map)
	if not copy.apply_wire(bytes_to_var(var_to_bytes(wire)) as Array):
		return "wire: apply accepts its own data"
	if copy.world != 3 or copy.column != 1 or copy.node != 1 or copy.visited != run.visited:
		return "wire: round trip"
	if copy.undo_move():
		return "wire: nothing to undo on a copy"
	if not copy.apply_wire([1, -1, -1, PackedInt32Array()]) or copy.column != -1:
		return "wire: the start"
	var bad: Array = [[], [1, -1, -1], ["1", -1, -1, PackedInt32Array()], [0, -1, -1, PackedInt32Array()],
		[1, 2, 0, PackedInt32Array([0, 0, 0])], [1, -2, -1, PackedInt32Array()], [1, -1, 0, PackedInt32Array()],
		[1, 0, 2, PackedInt32Array([2])], [1, 0, -1, PackedInt32Array([0])], [1, 0, 0, PackedInt32Array()],
		[1, 0, 0, PackedInt32Array([1])], [1, 1, 0, PackedInt32Array([5, 0])], [1, 0, 0, [0]]]
	for data: Array in bad:
		if copy.apply_wire(data):
			return "wire: refuses %s" % str(data)
	if copy.world != 1 or copy.column != -1:
		return "wire: a refusal changes nothing"
	if WorldRun.new(WAVES_PER_WORLD).apply_wire([1, -1, -1, PackedInt32Array()]):
		return "wire: refused without a map"
	return ""
