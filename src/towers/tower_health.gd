## Life of one placed tower during a fight (towers T3): hit points, the wreck state at
## 0 HP and the progress of the hero's revive. Pure rule, no node: the [Tower] node holds
## one while in COMBAT and drops it at the end of the wave. Values come from the
## [code]durability[/code] block of towers.json, read by [TowerStats].
class_name TowerHealth
extends RefCounted

## Current hit points, 0 to [method max_hp]; 0 means a wreck. Read only: change it
## through [method take_hit], [method tick_revive] and [method set_max_hp].
var hp: float = 0.0

var _max_hp: float = 0.0
var _revive_elapsed: float = 0.0  # Seconds the hero has stayed near this wreck without a break.
var _revive_time: float = 0.0  # Last revive_time given to tick_revive, for revive_progress.


## Starts at full life: [param start_max_hp] hit points (see [method TowerStats.max_hp_for]).
func _init(start_max_hp: float) -> void:
	_max_hp = maxf(start_max_hp, 0.0)
	hp = _max_hp


## Maximum hit points.
func max_hp() -> float:
	return _max_hp


## Hit points as a fraction of [method max_hp], 0 to 1 (0 for a wreck).
func fraction() -> float:
	if _max_hp <= 0.0:
		return 0.0
	return clampf(hp / _max_hp, 0.0, 1.0)


## True at 0 HP: the tower does nothing until the hero revives it.
func is_wrecked() -> bool:
	return hp <= 0.0


## True if the tower has lost life but still stands (its life bar shows).
func is_damaged() -> bool:
	return not is_wrecked() and hp < _max_hp


## Removes [param amount] hit points. Returns true only on the hit that turns the tower
## into a wreck; a hit on a wreck (or of 0 or less) does nothing and returns false.
func take_hit(amount: float) -> bool:
	if is_wrecked() or amount <= 0.0:
		return false
	hp = maxf(hp - amount, 0.0)
	if hp > 0.0:
		return false
	hp = 0.0
	_revive_elapsed = 0.0
	return true


## Advances the revive of a wreck by [param delta] seconds while [param hero_near] is true;
## the progress falls back to 0 as soon as it is false. After [param revive_time] seconds
## without a break the tower stands again with [param revive_fraction] of its maximum
## hit points, and this returns true (that frame only). A standing tower never progresses.
func tick_revive(hero_near: bool, delta: float, revive_time: float, revive_fraction: float) -> bool:
	_revive_time = revive_time
	if not is_wrecked() or not hero_near:
		_revive_elapsed = 0.0
		return false
	_revive_elapsed += delta
	if _revive_elapsed < revive_time:
		return false
	_revive_elapsed = 0.0
	hp = _max_hp * clampf(revive_fraction, 0.0, 1.0)
	return true


## Progress of the current revive, 0 to 1 (0 when nobody revives this tower).
func revive_progress() -> float:
	if _revive_time <= 0.0 or not is_wrecked():
		return 0.0
	return clampf(_revive_elapsed / _revive_time, 0.0, 1.0)


## Changes the maximum hit points to [param value] (evolution, fusion in COMBAT) while
## keeping the fraction of life: a wreck stays a wreck at 0 HP.
func set_max_hp(value: float) -> void:
	var kept: float = fraction()
	_max_hp = maxf(value, 0.0)
	hp = _max_hp * kept
