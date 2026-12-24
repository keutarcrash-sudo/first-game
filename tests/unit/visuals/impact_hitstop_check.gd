## Logic check for ImpactFeedback.set_hitstop_enabled: by default a big impact slows
## Engine.time_scale; disabled (co-op host) it never does, while the camera shake stays.
## Run with: godot --headless -s res://tests/unit/visuals/impact_hitstop_check.gd
## Prints "IMPACT HITSTOP OK" or "IMPACT HITSTOP FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const IMPACT_PATH := "res://assets/data/impact.json"


func _init() -> void:
	_start.call_deferred()


func _start() -> void:
	var failed: String = _run()
	Engine.time_scale = 1.0
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("IMPACT HITSTOP OK")
	else:
		print("IMPACT HITSTOP FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


## A fresh ImpactFeedback in the tree, during COMBAT, shaking [param camera].
func _make(stats: ImpactStats, camera: GameCamera) -> ImpactFeedback:
	var impact := ImpactFeedback.new()
	root.add_child(impact)
	impact.setup(stats, camera, GameState.new(0))
	return impact


func _big_impact(impact: ImpactFeedback) -> void:
	impact.shake(&"big")
	impact.hitstop()


func _run() -> String:
	var stats: ImpactStats = ImpactStats.load_from_file(IMPACT_PATH)
	if stats == null:
		return "real impact.json loads"
	var camera := GameCamera.new()
	root.add_child(camera)

	var normal: ImpactFeedback = _make(stats, camera)
	_big_impact(normal)
	if not is_equal_approx(Engine.time_scale, stats.hitstop_time_scale):
		return "default: a big impact slows the game (time_scale %s)" % Engine.time_scale
	normal.set_hitstop_enabled(false)
	if Engine.time_scale != 1.0:
		return "disabling during a hit-stop restores time_scale"
	normal.free()

	var local: ImpactFeedback = _make(stats, camera)
	local.set_hitstop_enabled(false)
	camera.offset = Vector2.ZERO
	_big_impact(local)
	if Engine.time_scale != 1.0:
		return "disabled: time_scale stays 1.0 (got %s)" % Engine.time_scale
	local._process(0.0)
	if camera.offset == Vector2.ZERO:
		return "disabled: the camera still shakes"
	local.set_hitstop_enabled(true)
	local.hitstop()
	if not is_equal_approx(Engine.time_scale, stats.hitstop_time_scale):
		return "enabled again: the hit-stop is back"
	local.free()
	camera.free()
	return ""
