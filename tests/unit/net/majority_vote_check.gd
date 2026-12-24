## Logic check for MajorityVote: majority per copy, buy order (ties drawn by the rng), budget.
## Run with: godot --headless -s res://tests/unit/net/majority_vote_check.gd
## Prints "MAJORITY VOTE OK" or "MAJORITY VOTE FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("MAJORITY VOTE OK")
	else:
		print("MAJORITY VOTE FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func _ballots(list: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.assign(list)
	return out


func _names(copies: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for entry: Dictionary in copies:
		out.append("%s#%d" % [entry["article"], entry["copy"]])
	return out


func _sorted_names(copies: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = _names(copies)
	out.sort()
	return out


func _flat_price(_article: String, _copy: int) -> int:
	return 60


func _run() -> String:
	# The spec's example, three voters.
	var spec: Array[Dictionary] = _ballots([
		{"cannon": 2, "frost": 1}, {"cannon": 1, "frost": 1}, {"mortar": 1}])
	var passed: Array[Dictionary] = MajorityVote.passing_copies(spec)
	if _sorted_names(passed) != ["cannon#1", "frost#1"]:
		return "spec example: %s" % str(passed)
	for entry: Dictionary in passed:
		if entry["votes"] != 2:
			return "spec example votes: %s" % str(entry)

	var half: Array[Dictionary] = MajorityVote.passing_copies(_ballots([{"cannon": 2}, {"cannon": 1}]))
	if _names(half) != ["cannon#1"]:
		return "half is not a majority: %s" % str(half)

	if not MajorityVote.passing_copies(_ballots([])).is_empty():
		return "no ballot"
	# An empty ballot still counts as a voter.
	if not MajorityVote.passing_copies(_ballots([{"cannon": 1}, {}])).is_empty():
		return "empty ballot counts as a voter"

	var junk: Array[Dictionary] = MajorityVote.passing_copies(_ballots([
		{"a": -3, "b": 1.5, "c": "2", "d": null, 7: 1, "e": 1.0},
		{"a": -3, "b": 1.5, "c": "2", "d": null, 7: 1, "e": true}]))
	if not junk.is_empty():
		return "invalid counts count as 0: %s" % str(junk)
	var huge: Array[Dictionary] = MajorityVote.passing_copies(_ballots([{"cannon": 2000000000}]))
	if huge.size() != MajorityVote.MAX_COPIES:
		return "huge count is capped: %d" % huge.size()

	# Order: votes descending, copy k before k+1.
	var order: Array[Dictionary] = MajorityVote.buy_order(MajorityVote.passing_copies(_ballots([
		{"a": 2, "b": 1}, {"a": 2, "b": 1}, {"b": 1}])), _rng(1))
	if _names(order) != ["b#1", "a#1", "a#2"]:
		return "order by votes then copy: %s" % str(_names(order))
	for seed_value: int in 30:
		var tied: Array[Dictionary] = MajorityVote.buy_order(MajorityVote.passing_copies(
			_ballots([{"a": 3, "b": 3}])), _rng(seed_value))
		var next_copy: Dictionary = {}
		for entry: Dictionary in tied:
			if entry["copy"] != next_copy.get(entry["article"], 1):
				return "copy order with seed %d: %s" % [seed_value, str(_names(tied))]
			next_copy[entry["article"]] = (entry["copy"] as int) + 1
		if tied.size() != 6:
			return "buy_order keeps every copy"

	# Budget: two tied copies at 60 with 100, one bought, the seed decides which.
	var two: Array[Dictionary] = _ballots([{"a": 1, "b": 1}, {"a": 1, "b": 1}])
	var seen: Dictionary = {}
	for seed_value: int in 30:
		var bought: Array[Dictionary] = MajorityVote.resolve(two, _flat_price, 100, _rng(seed_value))
		if bought.size() != 1:
			return "budget: %s" % str(bought)
		if _names(bought) != _names(MajorityVote.resolve(two, _flat_price, 100, _rng(seed_value))):
			return "same seed, same result (seed %d)" % seed_value
		seen[bought[0]["article"]] = true
	if seen.size() != 2:
		return "the tie depends on the seed: %s" % str(seen)

	# -1 is skipped and the next one is bought; too expensive is skipped too.
	var prices := func(article: String, _copy: int) -> int:
		return {"a": -1, "b": 90, "c": 40}[article]
	var three: Array[Dictionary] = _ballots([{"a": 1, "b": 1, "c": 1}, {"a": 1, "b": 1, "c": 1}, {"a": 1, "b": 1}])
	var skipped: Array[Dictionary] = MajorityVote.resolve(three, prices, 50, _rng(2))
	if _names(skipped) != ["c#1"]:
		return "skips -1 and too expensive: %s" % str(_names(skipped))
	if MajorityVote.resolve(three, prices, 130, _rng(2)).size() != 2:
		return "exact budget"
	return ""
