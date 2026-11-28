## Saboteur behaviour (towers T3, spec §3), owned by an [Enemy] of behaviour "saboteur".
## The saboteur picks the nearest standing [Tower] among the children of the towers node,
## keeps it while it stands, walks to it and strikes it: once at the first contact, then
## every strike_interval seconds. With no standing tower it is a plain goblin (the enemy
## walks to the crystal). Every tower reference is checked each frame: towers are freed at
## the end of the wave and can be wrecked by another saboteur in the same frame.
class_name SaboteurBehaviour
extends RefCounted

var _tower_damage: float
var _strike_interval: float
var _outline_color: Color
var _towers: Node2D
var _target: Tower  # Tower kept while it is valid and standing; null = none.
var _striking := false  # True once _target was struck: the strike timer runs.
var _strike_left := 0.0  # Seconds before the next strike on _target.


## [param type] is a validated saboteur entry of [EnemyTypes] (tower_damage, strike_interval,
## outline_color as 3 numbers).
func _init(type: Dictionary) -> void:
	_tower_damage = type["tower_damage"]
	_strike_interval = type["strike_interval"]
	var rgb: Array = type["outline_color"]
	_outline_color = Color(float(rgb[0]), float(rgb[1]), float(rgb[2]))


## Gives the node whose [Tower] children are the possible targets. Without it the
## saboteur never has a target.
func set_towers(towers: Node2D) -> void:
	_towers = towers


## The tower to attack from [param from] (global position): the current target while it
## is valid and standing, otherwise the nearest standing tower ([method nearest_standing]),
## which resets the strike timer. Null when no tower stands.
func target(from: Vector2) -> Tower:
	if _is_standing(_target):
		return _target
	_target = null
	_striking = false
	if _towers == null or not is_instance_valid(_towers):
		return null
	var towers: Array[Tower] = []
	var candidates: Array[Dictionary] = []
	for child: Node in _towers.get_children():
		var tower: Tower = child as Tower
		if tower == null or tower.is_queued_for_deletion():
			continue
		towers.append(tower)
		candidates.append({"position": tower.global_position, "wrecked": tower.is_wrecked()})
	var index: int = nearest_standing(from, candidates)
	if index >= 0:
		_target = towers[index]
	return _target


## Called every physics frame while the saboteur touches [param tower] and may act (not
## frozen, not stunned): strikes at once on the first contact with a target, then every
## strike_interval seconds. Striking another tower than the last one restarts the timer.
func tick_strike(tower: Tower, delta: float) -> void:
	if not _is_standing(tower):
		return
	if not is_instance_valid(_target) or tower != _target:
		_target = tower
		_striking = false
	if not _striking:
		_striking = true
		_strike_left = _strike_interval
		tower.take_tower_damage(_tower_damage)
		return
	_strike_left -= delta
	while _strike_left <= 0.0 and _is_standing(tower):
		_strike_left += _strike_interval
		tower.take_tower_damage(_tower_damage)


## Colour of the saboteur's outline (enemy_types.json, outline_color); the enemy pulses it.
func outline_color() -> Color:
	return _outline_color


## Index in [param candidates] ([code]{ "position": Vector2, "wrecked": bool }[/code]) of the
## nearest one that is not wrecked, from [param from]; the first in the list on a tie;
## -1 when the list is empty or every candidate is wrecked.
static func nearest_standing(from: Vector2, candidates: Array[Dictionary]) -> int:
	var best := -1
	var best_distance_sq := INF
	for i: int in candidates.size():
		var candidate: Dictionary = candidates[i]
		if bool(candidate["wrecked"]):
			continue
		var position: Vector2 = candidate["position"]
		var distance_sq: float = from.distance_squared_to(position)
		if distance_sq < best_distance_sq:
			best = i
			best_distance_sq = distance_sq
	return best


# Variant on purpose: a freed tower passed to a Tower-typed parameter is an error in debug builds.
func _is_standing(tower: Variant) -> bool:
	if not is_instance_valid(tower):
		return false
	var standing: Tower = tower as Tower
	return standing != null and not standing.is_queued_for_deletion() and not standing.is_wrecked()
