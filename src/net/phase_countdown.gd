## The time left on the current decision screen of a co-op game (coop 4a). Pure logic: the caller
## gives the clock in milliseconds. Only one screen is counted at a time.
class_name PhaseCountdown
extends RefCounted

var _kind: StringName = &""
var _end_ms := 0
var _running := false


## Starts (or starts over) the countdown of the screen [param kind]: [param seconds] from [param now_ms].
func begin(kind: StringName, seconds: float, now_ms: int) -> void:
	_kind = kind
	_end_ms = now_ms + roundi(seconds * 1000.0)
	_running = true


## Nothing is counted any more.
func stop() -> void:
	_kind = &""
	_running = false


## Seconds left at [param now_ms], rounded up (never negative); -1 when nothing runs.
func seconds_left(now_ms: int) -> int:
	if not _running:
		return -1
	return ceili(maxi(_end_ms - now_ms, 0) / 1000.0)


## True once only, the first time [param now_ms] reaches the end; the countdown is then stopped.
func poll(now_ms: int) -> bool:
	if not _running or now_ms < _end_ms:
		return false
	_running = false
	return true


## The screen being counted (kept after [method poll] returned true), empty after [method stop].
func kind() -> StringName:
	return _kind
