## Check of the effects channel (coop 2b, task 5): [FxCodec] round trips of every transmitted effect
## class, the visual copies' harmlessness, the hit aggregation and the guest's stale-batch rule.
## Run with: godot --headless -s res://tests/unit/net/fx_codec_check.gd
## Prints "FX CODEC OK" or "FX CODEC FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const DEFENCE_PATH := "res://assets/data/defence_stats.json"


func _init() -> void:
	_main()


func _main() -> void:
	var failed: String = await _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("FX CODEC OK")
	else:
		print("FX CODEC FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _def(values: Dictionary) -> AbilityDef:
	var def := AbilityDef.new()
	def.values = values
	return def


## One original of each transmitted class, added under [param parent] at a distinct place.
func _originals(parent: Node2D, enemies: Node2D) -> Dictionary:
	var made: Dictionary = {}  # key -> node
	var fireball := Fireball.new()
	fireball.setup(_def({"speed": 300.0, "range": 500.0, "radius": 8.0, "explosion_radius": 60.0}), Vector2.RIGHT, Rect2(0, 0, 2000, 2000), enemies, 10.0, 2.0, 3.0)
	made[&"fireball"] = fireball
	var arrow := PiercingArrow.new()
	arrow.setup(_def({"speed": 600.0, "range": 700.0, "radius": 5.0}), Vector2.DOWN, Rect2(0, 0, 2000, 2000), 5.0, 2.0)
	made[&"arrow"] = arrow
	var wave := WaterWave.new()
	wave.setup(_def({"range": 150.0, "angle_degrees": 90.0, "push_distance": 40.0, "push_duration": 0.2}), Vector2.LEFT, enemies, 4.0, 2.0)
	made[&"wave"] = wave
	var meteor := Meteor.new()
	meteor.setup(null, 90.0, 1.2, 50.0, 2.0, 3.0, enemies)
	made[&"meteor"] = meteor
	var zone := GroundZone.new()
	zone.setup_circle(70.0, 4.0, Color(1.0, 0.5, 0.1), null, enemies)
	made[&"ground_zone"] = zone
	var pop := PopBurst.new()
	pop.setup("POW !", Color.ORANGE, 55.0)
	made[&"pop"] = pop
	var shell := MortarShell.new()
	shell.ground = parent
	shell.from = Vector2(100.0, 100.0)
	shell.to = Vector2(400.0, 300.0)
	shell.flight = 1.5
	shell.blast_radius = 80.0
	made[&"mortar_shell"] = shell
	var steam := SteamCloud.new()
	steam.setup(60.0, 3.0, 0.7, 1.0, null, enemies)
	made[&"steam"] = steam
	var lava := LavaPool.new()
	lava.setup(50.0, 3.0, 20.0, null, enemies)
	made[&"lava"] = lava
	var crater := Crater.new()
	crater.setup(45.0, 3.0, 0.6, null, enemies)
	made[&"crater"] = crater
	var tele := TelegraphZone.new()
	tele.setup(65.0, 1.0, null, null, Color(0.2, 0.9, 1.0))
	made[&"zone"] = tele
	var hop := Line2D.new()
	hop.set_meta(&"fx_hop", true)
	made[&"hop"] = hop
	var index := 0
	for key: StringName in made:
		var node: Node2D = made[key]
		parent.add_child(node)
		index += 1
		if key != &"mortar_shell":  # The shell places itself at its launch point.
			node.global_position = Vector2(150.0 + 37.0 * index, 90.0 + 21.0 * index)
	(made[&"hop"] as Line2D).points = PackedVector2Array([Vector2(10.0, 20.0), Vector2(200.0, 80.0)])
	return made


func _run() -> String:
	await process_frame
	var defence: DefenceStats = DefenceStats.load_from_file(DEFENCE_PATH)
	if defence == null:
		return "load data"
	var crystal := Crystal.new()
	root.add_child(crystal)
	crystal.setup(defence, 0.0)
	var source := Node2D.new()
	root.add_child(source)
	var dest := Node2D.new()
	root.add_child(dest)
	var empty := Node2D.new()
	root.add_child(empty)
	var originals: Dictionary = _originals(source, empty)
	await physics_frame

	# Every class: key, params, and a recreated node of the same class at the same place.
	if FxCodec.key_of(Node2D.new()) != &"":
		return "untransmitted node has no key"
	var red := TelegraphZone.new()
	red.setup(30.0, 1.0, null)
	if FxCodec.key_of(red) != &"":
		return "red zones travel as zone_started, not fx"
	for key: StringName in originals:
		var node: Node2D = originals[key]
		if FxCodec.key_of(node) != key:
			return "key_of %s" % key
		var params: Array = FxCodec.params_of(node)
		if params.size() < 2:
			return "params_of %s" % key
		var copy: Node2D = FxCodec.spawn(key, dest, params, empty)
		if copy == null:
			return "spawn %s" % key
		if copy.get_script() != node.get_script() and not (key == &"hop" and copy is Line2D):
			return "same class %s" % key
		if key != &"hop" and key != &"ground_zone" and copy.global_position.distance_to(node.global_position) > 0.01:
			return "same position %s (%s vs %s)" % [key, copy.global_position, node.global_position]
		if key == &"ground_zone" and copy.global_position.distance_to(node.global_position) > 0.01:
			return "same position ground_zone"
		# Truncated or malformed parameters: null, no error.
		if FxCodec.spawn(key, dest, params.slice(0, 1), empty) != null:
			return "truncated params %s" % key
		if FxCodec.spawn(key, dest, ["x", "y"], empty) != null:
			return "malformed params %s" % key
	if FxCodec.spawn(&"nope", dest, [1.0, 2.0], empty) != null:
		return "unknown key"
	# A segment zone keeps its shape.
	var seg := GroundZone.new()
	seg.setup_segment(Vector2(10.0, 10.0), Vector2(110.0, 10.0), 30.0, 2.0, Color.RED, null, empty)
	source.add_child(seg)
	var seg_copy: GroundZone = FxCodec.spawn(&"ground_zone", dest, FxCodec.params_of(seg), empty) as GroundZone
	if seg_copy == null or seg_copy.global_position.distance_to(Vector2(10.0, 10.0)) > 0.01:
		return "segment zone copy"

	# A recreated fireball crossing a real enemy never hurts it (the enemy is not in the empty parent).
	var enemy := Enemy.new()
	enemy.setup(defence, 100.0, Vector2(900.0, 900.0), crystal)
	root.add_child(enemy)
	var fb := FxCodec.spawn(&"fireball", dest, [880.0, 900.0, 300.0, 0.0, 500.0, 8.0, 60.0], empty) as Fireball
	if fb == null:
		return "fireball spawn on the enemy's route"
	var ended := false
	for i: int in 40:
		await physics_frame
		if i == 5:
			FxCodec.end(fb, Vector2(900.0, 900.0))
	ended = not is_instance_valid(fb) or fb.is_queued_for_deletion()
	if enemy.hp_ratio() < 0.999:
		return "visual fireball hurt a real enemy"
	if not ended:
		return "fireball ends on fx_end"
	var arrow_copy := FxCodec.spawn(&"arrow", dest, [880.0, 900.0, 1.0, 0.0, 600.0, 700.0, 5.0], empty) as PiercingArrow
	for i: int in 4:
		await physics_frame
	FxCodec.end(arrow_copy, Vector2(900.0, 900.0))
	await process_frame
	await process_frame
	if enemy.hp_ratio() < 0.999:
		return "visual arrow hurt a real enemy"
	if is_instance_valid(arrow_copy) and not arrow_copy.is_queued_for_deletion():
		return "arrow ends on fx_end"

	# Hit aggregation: 200 hits on 5 enemies fold into at most 10 entries, under 8 KB.
	var hits: Array = []
	var total := 0.0
	for i: int in 200:
		hits.append([1 + i % 5, 2.5, &"a" if i % 2 == 0 else &"b", i % 7 == 0])
		total += 2.5
	var folded: Array = FxCodec.aggregate_hits(hits)
	if folded.size() > 10 or folded.is_empty():
		return "200 hits fold to <= 10 entries (got %d)" % folded.size()
	var sum := 0.0
	for entry: Array in folded:
		sum += float(entry[1])
	if not is_equal_approx(sum, total):
		return "folded damage is conserved"
	var many: Array = []
	for i: int in 300:
		many.append([i + 1, 1.0 + float(i), &"a", false])
	var capped: Array = FxCodec.aggregate_hits(many)
	if capped.size() != FxCodec.MAX_HIT_ENTRIES:
		return "hit cap at %d (got %d)" % [FxCodec.MAX_HIT_ENTRIES, capped.size()]
	var batch: Array = []
	for entry: Array in capped:
		batch.append([&"hit", entry])
	if var_to_bytes(batch).size() >= 8192:
		return "batch under 8 KB"

	# The guest ignores a batch dated more than 500 ms before its last snapshot.
	var bullets := Node2D.new()
	root.add_child(bullets)
	var guest := CoopGuest.new()
	root.add_child(guest)
	guest.set_clock(func() -> int: return 20000)
	guest.set_shots(bullets, Rect2(0, 0, 2000, 2000), 5.0)
	var snap := WorldSnapshot.new()
	snap.t = 10000
	snap.crystal = [0.0, 0.0, 10.0, 10.0]
	snap.state = [GameState.Phase.COMBAT, 1, 0]
	guest._on_snapshot(snap.to_wire())
	var spawn_args: Array = [7, &"pop", 10.0, 10.0, "POW", Color.RED, 30.0]
	guest._on_fx([[&"t", [9400]], [&"fx_spawn", spawn_args]])
	if bullets.get_child_count() != 0:
		return "stale batch ignored"
	guest._on_fx([[&"t", [9900]], [&"mystery", [1]], [&"fx_spawn", spawn_args]])
	if bullets.get_child_count() != 1:
		return "fresh batch applied, unknown kind ignored"
	guest._on_fx([[&"t", [10000]], [&"fx_spawn", [8, &"nope", 1.0, 1.0]], [&"fx_end", [99, 1.0, 1.0]], [&"fx_spawn", [9]]])
	if bullets.get_child_count() != 1:
		return "unknown class / unknown id / short args ignored"
	return ""
