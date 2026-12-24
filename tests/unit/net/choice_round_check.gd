## Logic check for ChoiceRound (waiting for the choice of every player between two waves).
## Run with: godot --headless -s res://tests/unit/net/choice_round_check.gd
## Prints "CHOICE ROUND OK" or "CHOICE ROUND FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

var _done_count: int = 0


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("CHOICE ROUND OK")
	else:
		print("CHOICE ROUND FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _on_done() -> void:
	_done_count += 1


## A round for [param peers] whose offers are "a<peer>", "b<peer>", "c<peer>"; [signal ChoiceRound.done] is counted.
func _round(peers: Array[int]) -> ChoiceRound:
	var offers: Dictionary = {}
	for peer: int in peers:
		offers[peer] = ["a%d" % peer, "b%d" % peer, "c%d" % peer]
	var round_: ChoiceRound = ChoiceRound.new()
	_done_count = 0
	round_.done.connect(_on_done)
	round_.begin(peers, offers)
	return round_


func _run() -> String:
	var round_: ChoiceRound = _round([3, 1, 2])
	if round_.pending() != [1, 2, 3]:
		return "pending is sorted"
	if round_.is_done() or _done_count != 0:
		return "a round with players is not done"
	if round_.offer_of(2) != ["a2", "b2", "c2"] or not round_.offer_of(9).is_empty():
		return "offer_of"
	if round_.resolve(2, "a1"):
		return "id from another player's offer refused"
	if round_.resolve(2, "zzz"):
		return "id outside the offer refused"
	if round_.pending() != [1, 2, 3]:
		return "refused choices leave the pair pending"
	if round_.resolve(9, "a9"):
		return "unknown peer refused"
	if not round_.resolve(2, "b2"):
		return "good id accepted"
	if round_.resolve(2, "a2"):
		return "second choice refused"
	if round_.pending() != [1, 3]:
		return "resolved peer leaves pending"
	round_.drop(3)
	if round_.pending() != [1] or _done_count != 0:
		return "drop removes a peer without ending the round"
	round_.drop(3)
	round_.drop(42)
	if round_.pending() != [1]:
		return "drop of an absent peer changes nothing"
	if not round_.resolve(1, "c1"):
		return "last choice accepted"
	if _done_count != 1 or not round_.is_done():
		return "done emitted once when the last one chooses"
	round_.drop(1)
	if round_.resolve(1, "a1") or _done_count != 1:
		return "nothing more after the end"
	# A drop that empties the list ends the round, once.
	round_ = _round([1, 2])
	round_.resolve(1, "a1")
	round_.drop(2)
	if _done_count != 1 or not round_.is_done():
		return "drop of the last pending peer ends the round"
	# Expiry: the first id of the offer decides for whoever is still pending.
	round_ = _round([1, 2, 3])
	round_.resolve(2, "b2")
	var decided: Dictionary = round_.expire()
	if decided != {1: "a1", 3: "a3"}:
		return "expire decides the first id (got %s)" % [decided]
	if not round_.is_done() or _done_count != 1 or not round_.pending().is_empty():
		return "expire ends the round once"
	if not round_.expire().is_empty() or _done_count != 1:
		return "second expire decides nothing"
	if round_.resolve(1, "a1"):
		return "choice after expire refused"
	# A pair with an empty offer is resolved by expire with "".
	var round_empty: ChoiceRound = ChoiceRound.new()
	round_empty.begin([1, 2], {1: ["a1"], 2: []})
	if round_empty.expire() != {1: "a1", 2: ""}:
		return "empty offer resolved with an empty id"
	# A reroll replaces what resolve accepts.
	round_ = _round([1])
	round_.set_offer(1, ["x", "y"])
	if round_.offer_of(1) != ["x", "y"]:
		return "set_offer replaces the offer"
	if round_.resolve(1, "a1"):
		return "old offer no longer accepted"
	if not round_.resolve(1, "y"):
		return "new offer accepted"
	round_ = _round([1])
	round_.set_offer(7, ["q"])
	if round_.pending() != [1] or not round_.offer_of(7).is_empty():
		return "set_offer for a peer outside the round ignored"
	# Nobody to wait for: done at once.
	var empty: ChoiceRound = ChoiceRound.new()
	_done_count = 0
	empty.done.connect(_on_done)
	empty.begin([], {})
	if _done_count != 1 or not empty.is_done():
		return "empty round is done at once"
	# A second begin starts a fresh round.
	empty.begin([5], {5: ["k"]})
	if empty.is_done() or empty.pending() != [5]:
		return "begin restarts the round"
	empty.resolve(5, "k")
	if _done_count != 2:
		return "restarted round emits done again"
	return ""
