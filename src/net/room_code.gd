## Room-code helpers (static): normalise what the player typed and check it
## against the format in [NetConfig].
class_name RoomCode
extends RefCounted


## Upper-cases [param raw] and removes every whitespace character.
static func normalize(raw: String) -> String:
	var out: String = ""
	for ch: String in raw.to_upper():
		if ch.strip_edges().is_empty():
			continue
		out += ch
	return out


## True if [param code] (already normalised) has exactly [member NetConfig.code_length]
## characters, all from [member NetConfig.code_alphabet].
static func is_valid(code: String, config: NetConfig) -> bool:
	if code.length() != config.code_length:
		return false
	for ch: String in code:
		if not config.code_alphabet.contains(ch):
			return false
	return true
