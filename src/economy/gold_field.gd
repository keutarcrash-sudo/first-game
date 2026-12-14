## Gold on the ground (étape 2). Dead enemies drop coins here; a coin is picked
## up (gold added to the [GameState]) when any hero comes within the pickup
## radius, and disappears after its lifetime, blinking during the last seconds.
## Coins are plain data, drawn by this single node.
class_name GoldField
extends Node2D

## Emitted when the hero picks up a coin; [param world_position] is the coin's global position.
signal coin_collected(world_position: Vector2, amount: int)
## Emitted when a coin is dropped; [param id] is unique within this field (coop host, étape 2a).
signal coin_added(id: int, at: Vector2, amount: int)
## Emitted when a coin leaves the field: picked up, expired or cleared (coop host, étape 2a).
signal coin_removed(id: int)

const COIN_RADIUS := 7.0
const COIN_COLOR := Color(1.0, 0.85, 0.25)
const COIN_OUTLINE_COLOR := Color(1.0, 0.97, 0.7)
const BLINK_PERIOD := 0.25

var _state: GameState
var _roster: HeroRoster
var _economy: EconomyStats
var _modifiers: PlayerModifiers
var _coins: Array[Dictionary] = []  # { id: int, position: Vector2, amount: int, age: float }
var _next_id := 1


## Gives the field its dependencies; [param modifiers] adds the pickup radius and lifetime cards. Call once.
func setup(state: GameState, roster: HeroRoster, economy: EconomyStats, modifiers: PlayerModifiers) -> void:
	_modifiers = modifiers
	_state = state
	_roster = roster
	_economy = economy


func _physics_process(delta: float) -> void:
	if _economy == null or _coins.is_empty():
		return
	var hero_positions: Array[Vector2] = []
	var heroes: Array[Hero] = []
	if _roster != null:
		heroes = _roster.all()
	for hero: Hero in heroes:
		hero_positions.append(hero.global_position)
	var radius: float = _economy.pickup_radius * _modifiers.pickup_radius_factor()
	var radius_squared: float = radius * radius
	var kept: Array[Dictionary] = []
	var changed := false
	var lifetime: float = _lifetime()
	var blink_start: float = lifetime - _economy.gold_blink_time
	for coin: Dictionary in _coins:
		coin["age"] += delta
		var age: float = coin["age"]
		if age >= lifetime:
			changed = true
			coin_removed.emit(coin["id"])
			continue
		if _any_within(coin["position"], hero_positions, radius_squared):  # First hero in range picks it: gold added once.
			_state.add_gold(coin["amount"])
			coin_collected.emit(coin["position"], coin["amount"])  # Global position: the field stays at the origin.
			coin_removed.emit(coin["id"])
			changed = true
			continue
		if age >= blink_start:
			changed = true  # The blink phase may have flipped: redraw.
		kept.append(coin)
	_coins = kept
	if changed:
		queue_redraw()


func _any_within(at: Vector2, positions: Array[Vector2], radius_squared: float) -> bool:
	for position: Vector2 in positions:
		if at.distance_squared_to(position) <= radius_squared:
			return true
	return false


func _draw() -> void:
	if _economy == null:
		return
	var blink_start: float = _lifetime() - _economy.gold_blink_time
	for coin: Dictionary in _coins:
		var age: float = coin["age"]
		if age >= blink_start and int((age - blink_start) / (BLINK_PERIOD * 0.5)) % 2 == 1:
			continue
		var at: Vector2 = coin["position"]
		draw_circle(at, COIN_RADIUS, COIN_COLOR)
		draw_arc(at, COIN_RADIUS, 0.0, TAU, 24, COIN_OUTLINE_COLOR, 1.5)


## Seconds a coin stays on the ground, card bonus included.
func _lifetime() -> float:
	return _economy.gold_lifetime + _modifiers.gold_lifetime_bonus()


## Adds a coin worth [param amount] gold at [param at] (global position; this node stays at the origin).
func drop(at: Vector2, amount: int) -> void:
	var id: int = _next_id
	_next_id += 1
	_coins.append({"id": id, "position": at, "amount": amount, "age": 0.0})
	queue_redraw()
	coin_added.emit(id, at, amount)


## Removes every coin without giving gold.
func clear() -> void:
	if _coins.is_empty():
		return
	var gone: Array[Dictionary] = _coins
	_coins = []
	for coin: Dictionary in gone:
		coin_removed.emit(coin["id"])
	queue_redraw()


## Number of coins on the ground.
func count() -> int:
	return _coins.size()
