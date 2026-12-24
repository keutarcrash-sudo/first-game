## Logic check for RoomCode (normalisation and validation of room codes).
## Run with: godot --headless -s res://tests/unit/net/room_code_check.gd
## Prints "ROOM CODE OK" or "ROOM CODE FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const NET_PATH := "res://assets/data/net.json"


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("ROOM CODE OK")
	else:
		print("ROOM CODE FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _run() -> String:
	var config: NetConfig = NetConfig.load_from_file(NET_PATH)
	if config == null:
		return "net.json loads"
	if RoomCode.normalize(" kx7q ") != "KX7Q":
		return "normalize lowercase and spaces"
	if RoomCode.normalize("k x 7 q") != "KX7Q":
		return "normalize inner spaces"
	if not RoomCode.is_valid("KX7Q", config):
		return "KX7Q is valid"
	for bad: String in ["KX0Q", "KXI1", "KX7", "KX7QQ", ""]:
		if RoomCode.is_valid(bad, config):
			return "'%s' is invalid" % bad
	return ""
