## Logic check for NetConfig loading and validation (real net.json + in-memory variants).
## Run with: godot --headless -s res://tests/unit/net/net_config_check.gd
## Prints "NET CONFIG OK" or "NET CONFIG FAIL: <case>" then quits (exit 1 on failure).
## Errors printed while it runs are expected (invalid data cases).
extends SceneTree

const NET_PATH := "res://assets/data/net.json"


func _init() -> void:
	var failed: String = _run()
	if failed.is_empty():
		print("NET CONFIG OK")
	else:
		print("NET CONFIG FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _valid() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(NET_PATH))
	return (parsed as Dictionary).duplicate(true)


func _run() -> String:
	var config: NetConfig = NetConfig.load_from_file(NET_PATH)
	if config == null:
		return "real net.json loads"
	if config.max_players != 3:
		return "max_players is 3"
	if config.code_length != 4 or config.modes.size() != 2 or config.connect_timeout <= 0.0:
		return "other fields"
	if NetConfig.from_dict(_valid(), "mem") == null:
		return "valid dict accepted"
	var data: Dictionary = _valid()
	data.erase("signaling_url")
	if NetConfig.from_dict(data, "mem") != null:
		return "missing signaling_url rejected"
	data = _valid()
	data["max_players"] = 1
	if NetConfig.from_dict(data, "mem") != null:
		return "max_players 1 rejected"
	data = _valid()
	data["code_length"] = 0
	if NetConfig.from_dict(data, "mem") != null:
		return "code_length 0 rejected"
	data = _valid()
	data["modes"] = [{"id": "dictat"}]
	if NetConfig.from_dict(data, "mem") != null:
		return "mode without name rejected"
	if NetConfig.from_dict("nope", "mem") != null:
		return "non-dict rejected"
	return ""
