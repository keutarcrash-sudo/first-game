## Pure model of the online co-op lobby (no networking): who is in the room,
## which hero each player picked, who is ready, the chosen game mode and the
## countdown setting. The host owns the authoritative copy and sends it to the
## guests through [method to_dict] / [method from_dict].
class_name LobbyState
extends RefCounted

## Longest accepted player name.
const MAX_NAME_LENGTH := 16
## Name used when a player gives none.
const DEFAULT_NAME := "Joueur"

## Maximum number of players, host included.
var max_players: int
## Selected game mode id (one of the ids given at construction).
var mode_id: String
## Whether the host keeps the start countdown.
var countdown_enabled: bool = true

var _mode_ids: PackedStringArray
# peer_id -> {name: String, spec_id: String, ready: bool}
var _entries: Dictionary = {}


## Creates an empty lobby for [param max_players] players. The first of
## [param mode_ids] is the default mode.
func _init(max_players: int, mode_ids: PackedStringArray) -> void:
	self.max_players = max_players
	_mode_ids = mode_ids
	mode_id = mode_ids[0] if not mode_ids.is_empty() else ""


## Normalises a player name: stripped, at most 16 characters, "Joueur" if empty.
static func clean_name(raw: String) -> String:
	var name: String = raw.strip_edges()
	if name.is_empty():
		return DEFAULT_NAME
	return name.left(MAX_NAME_LENGTH).strip_edges()


## Adds a player with no hero. Returns false if the room is full or the id is taken.
func add_player(peer_id: int, name: String) -> bool:
	if _entries.has(peer_id) or _entries.size() >= max_players:
		return false
	_entries[peer_id] = {"name": clean_name(name), "spec_id": "", "ready": false}
	return true


## Removes a player and frees the seat (no-op for an unknown id).
func remove_player(peer_id: int) -> void:
	_entries.erase(peer_id)


## Renames a player. Returns false for an unknown player.
func set_name(peer_id: int, name: String) -> bool:
	if not _entries.has(peer_id):
		return false
	_entries[peer_id]["name"] = clean_name(name)
	return true


## Picks a hero for a player and clears their ready flag. Returns false for an
## unknown player or an empty hero id.
func set_spec(peer_id: int, spec_id: String) -> bool:
	if not _entries.has(peer_id) or spec_id.is_empty():
		return false
	_entries[peer_id]["spec_id"] = spec_id
	_entries[peer_id]["ready"] = false
	return true


## Marks a player ready or not. Returns false for an unknown player or one
## without a hero.
func set_ready(peer_id: int, ready: bool) -> bool:
	if not _entries.has(peer_id):
		return false
	if ready and (_entries[peer_id]["spec_id"] as String).is_empty():
		return false
	_entries[peer_id]["ready"] = ready
	return true


## Selects the game mode. Returns false if [param new_mode_id] is not offered.
func set_mode(new_mode_id: String) -> bool:
	if not _mode_ids.has(new_mode_id):
		return false
	mode_id = new_mode_id
	return true


## Turns the start countdown on or off.
func set_countdown(enabled: bool) -> void:
	countdown_enabled = enabled


## Players sorted by peer id, as [code]{peer_id, name, spec_id, ready}[/code].
func players() -> Array[Dictionary]:
	var ids: Array = _entries.keys()
	ids.sort()
	var result: Array[Dictionary] = []
	for id: int in ids:
		var entry: Dictionary = _entries[id]
		result.append({"peer_id": id, "name": entry["name"], "spec_id": entry["spec_id"], "ready": entry["ready"]})
	return result


## True with at least 2 players, all of them with a hero and ready.
func can_start() -> bool:
	if _entries.size() < 2:
		return false
	for entry: Dictionary in _entries.values():
		if not entry["ready"] or (entry["spec_id"] as String).is_empty():
			return false
	return true


## Snapshot made only of RPC-safe types (Dictionary, Array, String, int, bool).
func to_dict() -> Dictionary:
	var mode_list: Array = []
	for id: String in _mode_ids:
		mode_list.append(id)
	return {
		"max_players": max_players,
		"mode_ids": mode_list,
		"mode_id": mode_id,
		"countdown": countdown_enabled,
		"players": players(),
	}


## Rebuilds a lobby from [method to_dict] output. Returns null if [param data]
## is malformed (it comes from the network).
static func from_dict(data: Dictionary) -> LobbyState:
	var max_value: Variant = data.get("max_players")
	var modes_value: Variant = data.get("mode_ids")
	var players_value: Variant = data.get("players")
	if not max_value is int or not modes_value is Array or not players_value is Array:
		return null
	var ids := PackedStringArray()
	for id: Variant in modes_value:
		if not id is String:
			return null
		ids.append(id)
	var lobby := LobbyState.new(max_value, ids)
	if not data.get("mode_id") is String or not lobby.set_mode(data["mode_id"]) and not ids.is_empty():
		return null
	lobby.countdown_enabled = data.get("countdown", true) == true
	for entry: Variant in players_value:
		if not entry is Dictionary:
			return null
		var peer: Variant = entry.get("peer_id")
		var spec: Variant = entry.get("spec_id")
		if not peer is int or not entry.get("name") is String or not spec is String \
				or not lobby.add_player(peer, entry["name"]):
			return null
		if not (spec as String).is_empty():
			lobby.set_spec(peer, spec)
		lobby.set_ready(peer, entry.get("ready", false) == true)
	return lobby
