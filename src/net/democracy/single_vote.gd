## Démocrachie: one choice among several (world map, rest). The option with more than half of
## the players who voted wins; otherwise the host draws among the most voted options. With no
## vote at all, every option is drawn. Pure: the host resolves with its own rng.
class_name SingleVote
extends RefCounted

var _options: Array[String] = []
var _voters: Array[int] = []
var _ballots: Dictionary = {}  # peer_id -> option.


## Opens a new vote on [param options] for [param voters]; earlier ballots are forgotten.
func begin(options: Array[String], voters: Array[int]) -> void:
	_options = options.duplicate()
	_voters = voters.duplicate()
	_ballots.clear()


## Records or replaces the vote of [param peer_id]. False for an unknown peer or option.
func cast(peer_id: int, option: String) -> bool:
	if not _voters.has(peer_id) or not _options.has(option):
		return false
	_ballots[peer_id] = option
	return true


## Removes [param peer_id] (it left): its vote no longer counts and it cannot vote again.
func drop(peer_id: int) -> void:
	_voters.erase(peer_id)
	_ballots.erase(peer_id)


## Returns the votes as `{option: Array[int]}` of peer ids; options with no vote are absent.
func tally() -> Dictionary:
	var out: Dictionary = {}
	for peer_id: int in _ballots:
		var option: String = _ballots[peer_id]
		if not out.has(option):
			var peers: Array[int] = []
			out[option] = peers
		(out[option] as Array[int]).append(peer_id)
	return out


## Returns `{option: String, tie: bool}`. [param rng] is only used to draw when no option has
## the majority; tie is true then. With no option at all, returns `{option: "", tie: false}`.
func resolve(rng: RandomNumberGenerator) -> Dictionary:
	var votes: Dictionary = tally()
	var best: Array[String] = []
	var most: int = 0
	for option: String in _options:
		var count: int = (votes.get(option, []) as Array).size()
		if count > most:
			most = count
			best.clear()
		if count == most:
			best.append(option)
	if best.is_empty():
		return {"option": "", "tie": false}
	if best.size() == 1:  # A majority always leaves a single best option.
		return {"option": best[0], "tie": false}
	# Sorted so that one seed gives one result whatever the order of the options.
	best.sort()
	return {"option": best[rng.randi_range(0, best.size() - 1)], "tie": true}
