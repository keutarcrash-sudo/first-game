## Démocrachie at the shop: each voter gives a whole ballot [code]article -> number of copies[/code],
## replaced at each change. Pure data: [method ballots] goes to [MajorityVote]. A ballot is untrusted
## data: one damaged entry refuses it all. The static helpers name the shop's articles.
class_name BallotBox
extends RefCounted

## The article of the crystal repair.
const REPAIR := "repair"
const ITEM_PREFIX := "item:"

var _max_copies: Dictionary = {}  # article -> most copies one ballot may ask.
var _ballots: Dictionary = {}  # peer_id -> Dictionary (empty until the voter sends one).
var _gone: Array[int] = []  # Voters who left: nothing can be given to them any more.


## The article « give [param item_id] to [param peer_id] ».
static func item_article(item_id: String, peer_id: int) -> String:
	return "%s%s:%d" % [ITEM_PREFIX, item_id, peer_id]


## [code]{item_id, peer_id}[/code] of an [method item_article], empty for anything else.
static func parse_item(article: String) -> Dictionary:
	var parts: PackedStringArray = article.split(":")
	if parts.size() != 3 or not article.begins_with(ITEM_PREFIX) or not parts[2].is_valid_int():
		return {}
	return {"item_id": parts[1], "peer_id": parts[2].to_int()}


## Starts over: [param max_copies] is [code]{article: most copies}[/code] for the offered articles,
## [param voters] the peers, each with an empty ballot.
func begin(max_copies: Dictionary, voters: Array[int]) -> void:
	_max_copies = max_copies.duplicate()
	_ballots.clear()
	_gone.clear()
	for peer_id: int in voters:
		_ballots[peer_id] = {}


## Replaces the ballot of [param peer_id]. False, and nothing changes, for an unknown voter or a
## ballot with an article that is not offered or a count that is not an int in 0..its maximum.
## A count of 0 and an item for a player who left are not kept.
func cast(peer_id: int, ballot: Variant) -> bool:
	if not _ballots.has(peer_id) or not ballot is Dictionary or (ballot as Dictionary).size() > _max_copies.size():
		return false
	var kept: Dictionary = {}
	for article: Variant in ballot:
		var count: Variant = ballot[article]
		if not article is String or not _max_copies.has(article) or not count is int or count < 0 or count > int(_max_copies[article]):
			return false
		if count > 0 and not _is_for_gone(article):
			kept[article] = count
	_ballots[peer_id] = kept
	return true


## [param peer_id] left: his ballot and the items asked for him no longer count.
func drop(peer_id: int) -> void:
	_ballots.erase(peer_id)
	_gone.append(peer_id)
	for ballot: Dictionary in _ballots.values():
		for article: String in ballot.keys():
			if _is_for_gone(article):
				ballot.erase(article)


## One ballot per voter still there (empty when he sent nothing).
func ballots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for ballot: Dictionary in _ballots.values():
		out.append(ballot.duplicate())
	return out


## [code]{article: {peer_id: count}}[/code] of the articles asked.
func tally() -> Dictionary:
	var out: Dictionary = {}
	for peer_id: int in _ballots:
		for article: String in _ballots[peer_id]:
			if not out.has(article):
				out[article] = {}
			out[article][peer_id] = _ballots[peer_id][article]
	return out


func _is_for_gone(article: String) -> bool:
	var parsed: Dictionary = parse_item(article)
	return not parsed.is_empty() and _gone.has(parsed["peer_id"])
