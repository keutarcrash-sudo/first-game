## Logic check for NetConfig loading and validation (real net.json + in-memory variants).
## Run with: godot --headless -s res://tests/unit/net/net_config_check.gd
## Prints "NET CONFIG OK" or "NET CONFIG FAIL: <case>" then quits (exit 1 on failure).
## Errors printed while it runs are expected (invalid data cases).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const NET_PATH := "res://assets/data/net.json"


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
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
	if config.team_colors.size() != 3:
		return "real net.json has 3 team colors"
	data = _valid()
	data.erase("team_colors")
	var fallback: NetConfig = NetConfig.from_dict(data, "mem")
	if fallback == null or fallback.team_colors.size() != 3 or fallback.team_colors != NetConfig.default_team_colors():
		return "missing team_colors gives the 3 defaults"
	data = _valid()
	data["team_colors"] = ["#ff0000", "rouge", "#0000ff"]
	if NetConfig.from_dict(data, "mem") != null:
		return "'rouge' rejected"
	data = _valid()
	data["team_colors"] = ["#ff0000", "#00ff00"]
	if NetConfig.from_dict(data, "mem") != null:
		return "2 team colors rejected"
	data = _valid()
	data["team_colors"] = ["#ff0000", "#00ff00", "#0000ff"]
	var custom: NetConfig = NetConfig.from_dict(data, "mem")
	if custom == null or custom.team_colors[0] != Color("#ff0000") or custom.team_color(2) != Color("#0000ff") or custom.team_color(5) != Color("#0000ff"):
		return "custom team colors parsed, index clamped"
	if NetConfig.from_dict("nope", "mem") != null:
		return "non-dict rejected"
	return ""
