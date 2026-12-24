## Who of the players says « Prêt » on the current decision screen (coop 4a, without a countdown).
## Pure logic: the host keeps it, [CoopHost] decides when a screen starts.
class_name ReadyBoard
extends RefCounted

## Emitted when everybody is ready, at most once per [method begin].
signal all_became_ready

var _ready: Dictionary = {}  # peer_id -> bool
var _announced := false


## A new screen: [param peers] are awaited, none of them ready.
func begin(peers: Array[int]) -> void:
	_ready.clear()
	_announced = false
	for peer_id: int in peers:
		_ready[peer_id] = false


## [param peer_id] is (or is no longer) ready. False for a peer this screen does not await.
func set_ready(peer_id: int, ready: bool) -> bool:
	if not _ready.has(peer_id):
		return false
	_ready[peer_id] = ready
	_check()
	return true


## [param peer_id] left the game: the others may now all be ready.
func drop(peer_id: int) -> void:
	if _ready.erase(peer_id):
		_check()


## How many players are ready.
func ready_count() -> int:
	return _ready.values().count(true)


## How many players are awaited.
func total() -> int:
	return _ready.size()


## True when everybody is ready (false when nobody is awaited).
func all_ready() -> bool:
	return total() > 0 and ready_count() == total()


func _check() -> void:
	if not _announced and all_ready():
		_announced = true
		all_became_ready.emit()
