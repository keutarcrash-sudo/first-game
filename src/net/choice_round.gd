## Waits for the choice of every player between two waves (card, treasure item).
## The host lists the peers it waits for and what each was offered; a choice is
## accepted once, only from a peer still awaited and only if the id is in that
## peer's own offer. The round ends when nobody is awaited any more. Pure logic.
class_name ChoiceRound
extends RefCounted

## Emitted once per round, when no peer is awaited any more.
signal done

var _pending: Array[int] = []
var _offers: Dictionary = {}  # { peer id: Array of offered ids }
var _finished := false


## Starts a round awaiting [param peers]; [param offers] maps each peer to the
## [Array] of ids it is offered. Emits [signal done] at once if [param peers] is empty.
func begin(peers: Array[int], offers: Dictionary) -> void:
	_pending.clear()
	_offers.clear()
	_finished = false
	for peer: int in peers:
		if not _pending.has(peer):
			_pending.append(peer)
			_offers[peer] = (offers.get(peer, []) as Array).duplicate()
	_pending.sort()
	_finish_if_empty()


## The ids offered to [param peer] (empty for a peer outside the round).
func offer_of(peer: int) -> Array:
	return (_offers.get(peer, []) as Array).duplicate()


## Replaces the offer of [param peer] by [param ids] (a reroll). Ignored for a peer
## that is not awaited.
func set_offer(peer: int, ids: Array) -> void:
	if _pending.has(peer):
		_offers[peer] = ids.duplicate()


## Records the choice [param id] of [param peer]. True only if the peer is still
## awaited and [param id] is in its own offer; otherwise nothing changes.
func resolve(peer: int, id: String) -> bool:
	if not _pending.has(peer) or not (_offers.get(peer, []) as Array).has(id):
		return false
	_pending.erase(peer)
	_finish_if_empty()
	return true


## Stops waiting for [param peer] (it left). Ignored if it is not awaited.
func drop(peer: int) -> void:
	if _pending.has(peer):
		_pending.erase(peer)
		_finish_if_empty()


## The peers still awaited, sorted.
func pending() -> Array[int]:
	return _pending.duplicate()


## True once nobody is awaited any more.
func is_done() -> bool:
	return _finished


## Ends the round: every peer still awaited is decided for with the first id of its
## offer ([code]""[/code] if its offer is empty). Returns { peer: id }.
func expire() -> Dictionary:
	var decided: Dictionary = {}
	for peer: int in _pending:
		var offer: Array = _offers.get(peer, [])
		decided[peer] = "" if offer.is_empty() else String(offer[0])
	_pending.clear()
	_finish_if_empty()
	return decided


func _finish_if_empty() -> void:
	if _pending.is_empty() and not _finished:
		_finished = true
		done.emit()
