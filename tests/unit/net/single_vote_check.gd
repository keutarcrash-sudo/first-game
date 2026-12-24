## Logic check for SingleVote: majority among those who voted, ties drawn by the rng.
## Run with: godot --headless -s res://tests/unit/net/single_vote_check.gd
## Prints "SINGLE VOTE OK" or "SINGLE VOTE FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("SINGLE VOTE OK")
	else:
		print("SINGLE VOTE FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func _vote(options: Array, casts: Dictionary) -> SingleVote:
	var names: Array[String] = []
	names.assign(options)
	var voters: Array[int] = [1, 2, 3]
	var vote := SingleVote.new()
	vote.begin(names, voters)
	for peer_id: int in casts:
		vote.cast(peer_id, casts[peer_id])
	return vote


## Options drawn over 30 seeds; also checks that one seed gives one result.
func _drawn(vote: SingleVote) -> Array:
	var seen: Dictionary = {}
	for seed_value: int in 30:
		var result: Dictionary = vote.resolve(_rng(seed_value))
		if result != vote.resolve(_rng(seed_value)):
			return ["unstable"]
		seen[result["option"]] = result["tie"]
	var out: Array = seen.keys()
	out.sort()
	return out


func _run() -> String:
	var majority: SingleVote = _vote(["A", "B", "C"], {1: "A", 2: "B", 3: "A"})
	for seed_value: int in 30:
		if majority.resolve(_rng(seed_value)) != {"option": "A", "tie": false}:
			return "{A:2, B:1} gives A"
	# Two voters out of three: the one who did not vote does not count.
	var pair: SingleVote = _vote(["A", "B", "C"], {1: "A", 2: "B"})
	if _drawn(pair) != ["A", "B"]:
		return "{A:1, B:1} gives A or B: %s" % str(_drawn(pair))
	if not pair.resolve(_rng(1))["tie"]:
		return "a draw is a tie"
	var three: SingleVote = _vote(["A", "B", "C"], {1: "A", 2: "B", 3: "C"})
	if _drawn(three) != ["A", "B", "C"]:
		return "{A:1, B:1, C:1}: %s" % str(_drawn(three))
	var none: SingleVote = _vote(["A", "B", "C"], {})
	if _drawn(none) != ["A", "B", "C"]:
		return "no vote draws among every option: %s" % str(_drawn(none))
	var alone: SingleVote = _vote(["A", "B"], {2: "B"})
	if alone.resolve(_rng(1)) != {"option": "B", "tie": false}:
		return "one voter decides"

	# Same seed, same result, whatever the order of the options and of the votes.
	var forward: SingleVote = _vote(["A", "B", "C"], {1: "A", 2: "B", 3: "C"})
	var backward: SingleVote = _vote(["C", "B", "A"], {3: "C", 2: "B", 1: "A"})
	for seed_value: int in 30:
		if forward.resolve(_rng(seed_value)) != backward.resolve(_rng(seed_value)):
			return "same seed, other order (seed %d)" % seed_value

	var changed: SingleVote = _vote(["A", "B"], {1: "A"})
	if not changed.cast(1, "B"):
		return "a vote can change"
	if changed.tally() != {"B": [1]}:
		return "a changed vote counts once: %s" % str(changed.tally())

	var refused: SingleVote = _vote(["A", "B"], {1: "A"})
	if refused.cast(1, "Z") or refused.cast(9, "A"):
		return "unknown option or peer is refused"
	if refused.tally() != {"A": [1]}:
		return "a refused vote changes nothing: %s" % str(refused.tally())

	var left: SingleVote = _vote(["A", "B"], {1: "A", 2: "B", 3: "B"})
	left.drop(3)
	left.drop(2)
	if left.tally() != {"A": [1]} or left.resolve(_rng(1)) != {"option": "A", "tie": false}:
		return "drop removes the vote: %s" % str(left.tally())
	if left.cast(2, "B"):
		return "a dropped peer cannot vote"

	left.begin(["A"], [1])
	if not left.tally().is_empty():
		return "begin forgets the earlier votes"
	if _vote([], {}).resolve(_rng(1)) != {"option": "", "tie": false}:
		return "no option"
	return ""
