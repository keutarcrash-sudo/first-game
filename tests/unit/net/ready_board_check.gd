## Check of [ReadyBoard] (coop 4a): who is ready, when everybody is, a player who leaves.
## Run with: godot --headless -s res://tests/unit/net/ready_board_check.gd
## Prints "READY BOARD OK" or "READY BOARD FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	print("READY BOARD %s" % ("OK" if failed.is_empty() else "FAIL: " + failed))
	quit(0 if failed.is_empty() else 1)


func _run() -> String:
	var board := ReadyBoard.new()
	var fired: Array[int] = []
	board.all_became_ready.connect(func() -> void: fired.append(1))
	if board.all_ready() or board.total() != 0:
		return "empty board: nobody is ready"
	board.begin([1, 2, 3])
	if board.total() != 3 or board.ready_count() != 0:
		return "3 players, none ready"
	if not board.set_ready(1, true) or not board.set_ready(2, true):
		return "known players accepted"
	if board.all_ready() or board.ready_count() != 2 or not fired.is_empty():
		return "2 of 3 is not all"
	board.set_ready(3, true)
	if not board.all_ready() or fired.size() != 1:
		return "3 of 3: fired once"
	board.set_ready(3, false)
	if board.all_ready() or board.ready_count() != 2:
		return "a second click unsubscribes"
	board.set_ready(3, true)
	if fired.size() != 1:
		return "never twice in the same begin"
	if board.set_ready(9, true) or board.total() != 3:
		return "unknown peer refused"
	board.begin([1, 2])
	if board.ready_count() != 0:
		return "a new screen: nobody ready"
	board.set_ready(1, true)
	board.drop(9)
	if fired.size() != 1:
		return "dropping an unknown peer does nothing"
	board.drop(2)
	if fired.size() != 2 or board.total() != 1:
		return "the only one not ready leaves: all ready"
	board.drop(1)
	if board.all_ready() or board.total() != 0 or fired.size() != 2:
		return "nobody left: not all ready"
	return ""
