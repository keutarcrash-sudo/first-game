## The game's version text, read from assets/data/version.json.
## The file says "dev" in the repository; the automatic itch.io build writes
## the real number there (v1, v2, …) just before exporting.
class_name GameVersion
extends RefCounted

## Where the version file lives.
const PATH := "res://assets/data/version.json"
## Shown when the file is missing or unreadable.
const FALLBACK := "dev"


## The version text from the file at [param path], or [constant FALLBACK].
static func read(path: String = PATH) -> String:
	if not FileAccess.file_exists(path):
		return FALLBACK
	return from_json(FileAccess.get_file_as_string(path))


## The version text from JSON [param text], or [constant FALLBACK] when it has none.
static func from_json(text: String) -> String:
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		return FALLBACK
	var version: Variant = (parsed as Dictionary).get("version")
	if not version is String or (version as String).strip_edges().is_empty():
		return FALLBACK
	return (version as String).strip_edges()


## The label shown in the menu, e.g. « Version v12 ».
static func label_text(version: String) -> String:
	return "Version %s" % version
