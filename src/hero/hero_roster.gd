## The heroes of the game (coop 2a): one in solo, one per player online. Enemies, gold and
## towers ask it instead of holding a single hero. The first hero added is the local one.
class_name HeroRoster
extends RefCounted

## Emitted when a hero is added or removed.
signal changed

var _heroes: Array[Hero] = []


## Adds [param hero] (ignored if already there or null).
func add(hero: Hero) -> void:
	if hero == null or _heroes.has(hero):
		return
	_heroes.append(hero)
	changed.emit()


## Removes [param hero] (ignored if absent).
func remove(hero: Hero) -> void:
	if _heroes.has(hero):
		_heroes.erase(hero)
		changed.emit()


## Every hero still alive in memory (freed ones are skipped), in the order they were added.
func all() -> Array[Hero]:
	var result: Array[Hero] = []
	for hero: Hero in _heroes:
		if is_instance_valid(hero):
			result.append(hero)
	return result


## The first hero added (the one of this screen); null when empty or freed.
func local() -> Hero:
	if _heroes.is_empty() or not is_instance_valid(_heroes[0]):
		return null
	return _heroes[0]
