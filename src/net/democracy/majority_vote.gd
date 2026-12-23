## Démocrachie: majority per copy. Each voter gives a ballot `article -> number of copies`
## (an empty one if they sent nothing). The k-th copy of an article passes when more than half
## of the voters asked for at least k. Pure and static: the host resolves with its own rng.
class_name MajorityVote
extends RefCounted

## Highest number of copies one ballot can ask of one article (a ballot is untrusted data).
const MAX_COPIES: int = 99


## Returns the copies that have the majority, as `{article: String, copy: int, votes: int}`
## (copy starts at 1), sorted by article then copy. A count that is not a positive int is 0.
static func passing_copies(ballots: Array[Dictionary]) -> Array[Dictionary]:
	var asked: Dictionary = {}  # article -> Array of the counts asked, one per ballot naming it.
	for ballot: Dictionary in ballots:
		for article: Variant in ballot:
			var count: Variant = ballot[article]
			if not article is String or not count is int or (count as int) <= 0:
				continue
			if not asked.has(article):
				asked[article] = []
			(asked[article] as Array).append(mini(count as int, MAX_COPIES))
	var articles: Array = asked.keys()
	articles.sort()
	var passed: Array[Dictionary] = []
	for article: String in articles:
		var copy: int = 1
		while true:
			var votes: int = 0
			for count: int in asked[article]:
				if count >= copy:
					votes += 1
			if votes * 2 <= ballots.size():
				break
			passed.append({"article": article, "copy": copy, "votes": votes})
			copy += 1
	return passed


## Returns [param copies] in buying order: most votes first, ties drawn by [param rng],
## and for one article copy k always before copy k+1.
static func buy_order(copies: Array[Dictionary], rng: RandomNumberGenerator) -> Array[Dictionary]:
	var by_votes: Dictionary = {}  # votes -> Array of entries.
	for entry: Dictionary in copies:
		var votes: int = entry["votes"]
		if not by_votes.has(votes):
			by_votes[votes] = []
		(by_votes[votes] as Array).append(entry)
	var counts: Array = by_votes.keys()
	counts.sort()
	counts.reverse()
	var order: Array[Dictionary] = []
	for votes: int in counts:
		var group: Array = by_votes[votes]
		# Fisher-Yates on the article names: a name drawn gives that article's lowest copy left.
		var names: Array[String] = []
		var queues: Dictionary = {}  # article -> Array of its entries.
		for entry: Dictionary in group:
			var article: String = entry["article"]
			names.append(article)
			if not queues.has(article):
				queues[article] = []
			(queues[article] as Array).append(entry)
		for article: String in queues:
			(queues[article] as Array).sort_custom(
				func(a: Dictionary, b: Dictionary) -> bool: return a["copy"] < b["copy"])
		for i: int in range(names.size() - 1, 0, -1):
			var j: int = rng.randi_range(0, i)
			var held: String = names[i]
			names[i] = names[j]
			names[j] = held
		for article: String in names:
			order.append((queues[article] as Array).pop_front())
	return order


## Returns the copies bought, in order: the passing copies in [method buy_order], each bought
## while [param budget] covers it. [param price_of] is `func(article: String, copy: int) -> int`;
## -1 means impossible. A copy that is impossible or too expensive is skipped, not the rest.
static func resolve(ballots: Array[Dictionary], price_of: Callable, budget: int,
		rng: RandomNumberGenerator) -> Array[Dictionary]:
	var bought: Array[Dictionary] = []
	var left: int = budget
	for entry: Dictionary in buy_order(passing_copies(ballots), rng):
		var price: int = price_of.call(entry["article"], entry["copy"])
		if price < 0 or price > left:
			continue
		left -= price
		bought.append(entry)
	return bought
