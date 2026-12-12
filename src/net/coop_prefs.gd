## Local co-op preferences kept in [code]user://coop.cfg[/code] (section
## [code]player[/code]): for now only the player's name.
class_name CoopPrefs
extends RefCounted

const PATH := "user://coop.cfg"
const SECTION := "player"
const KEY_NAME := "name"

## The player's name, always valid (see [method LobbyState.clean_name]).
var name: String = "Joueur"


## Loads the preferences; defaults when the file is missing or unreadable.
static func load_prefs() -> CoopPrefs:
	var prefs := CoopPrefs.new()
	var file := ConfigFile.new()
	if file.load(PATH) == OK:
		prefs.name = LobbyState.clean_name(str(file.get_value(SECTION, KEY_NAME, "Joueur")))
	return prefs


## Writes the preferences to disk (a failure is only a warning).
func save() -> void:
	var file := ConfigFile.new()
	file.set_value(SECTION, KEY_NAME, name)
	if file.save(PATH) != OK:
		push_warning("CoopPrefs: cannot save '%s'." % PATH)
