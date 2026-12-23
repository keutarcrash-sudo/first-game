## Logic check for PhaseCountdown (coop 4a).
## Run with: godot --headless -s res://tests/unit/net/phase_countdown_check.gd
## Prints "PHASE COUNTDOWN OK" or "PHASE COUNTDOWN FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("PHASE COUNTDOWN OK")
	else:
		print("PHASE COUNTDOWN FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _run() -> String:
	var countdown := PhaseCountdown.new()
	if countdown.seconds_left(0) != -1 or countdown.poll(0) or countdown.kind() != &"":
		return "idle: -1, never expires, no kind"
	countdown.begin(&"map", 45.0, 0)
	if countdown.kind() != &"map":
		return "kind"
	if countdown.seconds_left(0) != 45:
		return "45 at the start: %d" % countdown.seconds_left(0)
	if countdown.seconds_left(44_100) != 1:
		return "rounded up: %d" % countdown.seconds_left(44_100)
	if countdown.seconds_left(45_000) != 0 or countdown.seconds_left(99_000) != 0:
		return "0 at the end, never negative"
	if countdown.poll(0) or countdown.poll(44_999):
		return "not expired before the end"
	if not countdown.poll(45_000):
		return "expires at the end"
	if countdown.poll(45_000) or countdown.poll(60_000):
		return "expires once only"
	if countdown.seconds_left(60_000) != -1:
		return "nothing runs after it expired"
	countdown.begin(&"build", 10.0, 1000)
	countdown.stop()
	if countdown.seconds_left(1000) != -1 or countdown.poll(99_000) or countdown.kind() != &"":
		return "stopped: -1, never expires, no kind"
	countdown.begin(&"place", 45.0, 100_000)
	if countdown.seconds_left(100_000) != 45 or countdown.poll(100_001):
		return "a new begin starts over"
	countdown.begin(&"place", 45.0, 130_000)
	if countdown.seconds_left(130_000) != 45 or countdown.poll(145_000):
		return "begin while running starts over"
	return ""
