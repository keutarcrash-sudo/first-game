## Logic check for GameVersion (real version.json + in-memory variants).
## Run with: godot --headless -s res://tests/unit/ui/game_version_check.gd
## Prints "GAME VERSION OK" or "GAME VERSION FAIL: <case>" then quits (exit 1 on failure).
## The JSON parse error printed while it runs is expected (broken-file case).
extends SceneTree


func _init() -> void:
	var failed: String = _run()
	if failed.is_empty():
		print("GAME VERSION OK")
	else:
		print("GAME VERSION FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _run() -> String:
	if GameVersion.read().is_empty():
		return "real version.json gives a text"
	if GameVersion.from_json('{"version": "v7"}') != "v7":
		return "reads the version"
	if GameVersion.from_json('{"version": "  v8 "}') != "v8":
		return "trims spaces"
	if GameVersion.from_json('{"version": ""}') != GameVersion.FALLBACK:
		return "empty version falls back"
	if GameVersion.from_json('{"version": 3}') != GameVersion.FALLBACK:
		return "non-text version falls back"
	if GameVersion.from_json("not json") != GameVersion.FALLBACK:
		return "broken file falls back"
	if GameVersion.read("res://does/not/exist.json") != GameVersion.FALLBACK:
		return "missing file falls back"
	if GameVersion.label_text("v12") != "Version v12":
		return "label text"
	return ""
