## Network settings for the online co-op lobby, loaded once from a JSON file
## (assets/data/net.json): signaling server URL, ICE servers, player limit,
## room-code format, direct-connection timeout and the selectable game modes.
class_name NetConfig
extends RefCounted

## WebSocket URL of the signaling server (e.g. [code]ws://localhost:8787[/code]).
var signaling_url: String
## ICE servers handed to every WebRTC connection (STUN, optional TURN).
var ice_servers: Array
## Maximum number of players in a room, host included (at least 2).
var max_players: int
## Number of characters in a room code.
var code_length: int
## Characters a room code may contain (no ambiguous ones).
var code_alphabet: String
## Seconds to wait for the direct connection before giving up.
var connect_timeout: float
## Game modes the host can pick: dictionaries with [code]id[/code] and [code]name[/code].
var modes: Array[Dictionary] = []
## Team colours, in the order of the sorted peer ids (host first): at least 3, one per player.
var team_colors: PackedColorArray = PackedColorArray()


## The 3 team colours used when [code]team_colors[/code] is missing from the file.
static func default_team_colors() -> PackedColorArray:
	return PackedColorArray([Color("#4aa3ff"), Color("#ff6b5a"), Color("#6fd36f")])


## The colour of the player of rank [param index] (0 = host); a rank past the end gets the last colour.
func team_color(index: int) -> Color:
	if team_colors.is_empty():
		return Color.WHITE
	return team_colors[clampi(index, 0, team_colors.size() - 1)]


## Reads and validates the JSON file at [param path]. Returns [code]null[/code]
## and prints an error naming the file and the faulty key if anything is wrong.
static func load_from_file(path: String) -> NetConfig:
	var text: String = FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("NetConfig: cannot read '%s' (%s)." % [path, error_string(FileAccess.get_open_error())])
		return null
	return from_dict(JSON.parse_string(text), path)


## Validates already-parsed JSON [param data] ([param source] names it in error
## messages). Returns [code]null[/code] and prints an error if anything is wrong.
static func from_dict(data: Variant, source: String) -> NetConfig:
	if not data is Dictionary:
		push_error("NetConfig: '%s' is not a valid JSON object." % source)
		return null
	var dict: Dictionary = data
	for key: String in ["signaling_url", "code_alphabet"]:
		var text_value: Variant = dict.get(key)
		if not text_value is String or (text_value as String).is_empty():
			push_error("NetConfig: key '%s' in '%s' must be a non-empty string (got %s)." % [key, source, text_value])
			return null
	var servers: Variant = dict.get("ice_servers")
	if not servers is Array:
		push_error("NetConfig: key 'ice_servers' in '%s' must be an array." % source)
		return null
	for server: Variant in servers:
		if not server is Dictionary or not (server as Dictionary).get("urls") is Array:
			push_error("NetConfig: each 'ice_servers' entry in '%s' must be an object with a 'urls' array." % source)
			return null
	var players: Variant = dict.get("max_players")
	if not (players is float or players is int) or players < 2:
		push_error("NetConfig: key 'max_players' in '%s' must be a number of 2 or more (got %s)." % [source, players])
		return null
	var length: Variant = dict.get("code_length")
	if not (length is float or length is int) or length < 1:
		push_error("NetConfig: key 'code_length' in '%s' must be a positive number (got %s)." % [source, length])
		return null
	var timeout: Variant = dict.get("connect_timeout")
	if not (timeout is float or timeout is int) or timeout <= 0:
		push_error("NetConfig: key 'connect_timeout' in '%s' must be a positive number (got %s)." % [source, timeout])
		return null
	var raw_modes: Variant = dict.get("modes")
	if not raw_modes is Array or (raw_modes as Array).is_empty():
		push_error("NetConfig: key 'modes' in '%s' must be a non-empty array." % source)
		return null
	var config := NetConfig.new()
	for mode: Variant in raw_modes:
		if not mode is Dictionary:
			push_error("NetConfig: each 'modes' entry in '%s' must be an object." % source)
			return null
		var mode_id: Variant = (mode as Dictionary).get("id")
		var mode_name: Variant = (mode as Dictionary).get("name")
		if not mode_id is String or (mode_id as String).is_empty() or not mode_name is String or (mode_name as String).is_empty():
			push_error("NetConfig: each 'modes' entry in '%s' needs a non-empty 'id' and 'name'." % source)
			return null
		config.modes.append({"id": mode_id, "name": mode_name})
	config.team_colors = default_team_colors()
	if dict.has("team_colors"):
		var raw_colors: Variant = dict["team_colors"]
		if not raw_colors is Array or (raw_colors as Array).size() != 3:
			push_error("NetConfig: key 'team_colors' in '%s' must be an array of 3 colours." % source)
			return null
		var parsed: PackedColorArray = PackedColorArray()
		for value: Variant in raw_colors:
			if not value is String or not _is_hex_color(value):
				push_error("NetConfig: each 'team_colors' entry in '%s' must be a '#rrggbb' string (got %s)." % [source, value])
				return null
			parsed.append(Color(value as String))
		config.team_colors = parsed
	config.signaling_url = dict["signaling_url"]
	config.ice_servers = (servers as Array).duplicate(true)
	config.max_players = roundi(players)
	config.code_length = roundi(length)
	config.code_alphabet = dict["code_alphabet"]
	config.connect_timeout = float(timeout)
	return config


static func _is_hex_color(text: String) -> bool:
	return text.length() == 7 and text.begins_with("#") and text.substr(1).is_valid_hex_number()
