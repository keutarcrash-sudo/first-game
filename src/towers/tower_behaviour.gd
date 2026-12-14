## What a placed [Tower] does (towers T2a): shooting, a frost aura… One small
## subclass per behaviour id of towers.json ([constant TowerStats.BEHAVIOUR_KEYS]),
## created by [method create]. The [Tower] node keeps the shared parts (halo, range
## ring, image) and calls [method physics_tick] every physics frame and
## [method draw] from its own [method CanvasItem._draw].
class_name TowerBehaviour
extends RefCounted

## What every behaviour may read, built once by the [TowerPlacer] and shared by all
## towers (never copied).
class TowerContext:
	extends RefCounted

	## Tuning values of the towers (shared blocks such as [code]freeze[/code]).
	var stats: TowerStats
	## Node holding the enemies.
	var enemies: Node2D
	## Node the shots are added to.
	var bullets: Node2D
	## Arena the shots must stay in.
	var arena_rect: Rect2
	## Combo rules handed to the shots.
	var rules: ProcRules
	## Card and item modifiers, read at use time.
	var modifiers: PlayerModifiers
	## Designator whose target is shot first when in range.
	var designator: TargetDesignator
	## Cap of the chain effects per frame ([TowerEffects]); may be null.
	var chain_limiter: ChainLimiter
	## Node of the damage numbers; may be null (the enemies show their own hits).
	var damage_numbers: Node
	## Game state: the mortar shells, announcements and craters vanish when the phase leaves COMBAT.
	var state: GameState
	## Ground layer under the characters (the hazards node) holding the mortar announcements
	## and craters; the wave end cancels the announcements found there. May be null: the
	## [member bullets] node is used instead.
	var ground: Node2D
	## The crystal the enemies attack (towers T2d, Artillerie céleste aims at the enemies nearest
	## to it). May be null.
	var crystal: Node2D
	## Called with a world position and the [TowerRecord] id of the asking tower, returns
	## the amplifier bonuses there, that amplifier left out ([AmplifierRules]: Dictionary
	## [code]damage[/code], [code]rate[/code], [code]state[/code]). Neutral until the
	## [TowerPlacer] sets it.
	var amp_at: Callable
	## Called with a [TowerRecord], returns its links (towers T2c, [method TowerPlacer.links_of]:
	## Array of [code]{ "link": Dictionary, "partner": int }[/code], one per link type). None until
	## the [TowerPlacer] sets it.
	var links_at: Callable
	## Called with a record id, returns its placed [Tower] node or null (towers T2c, Vapeur:
	## [method TowerPlacer.tower_of]). Always null until the [TowerPlacer] sets it.
	var tower_of: Callable
	## Called with a [TowerRecord], returns the factor of all its damage fixed at its placement
	## (towers T2c, Fondations renforcées: [method TowerPlacer.path_factor_of]). 1 until the
	## [TowerPlacer] sets it.
	var damage_factor_of: Callable
	## Called with a [TowerRecord], returns what the ultimate boost adds to one direct hit of
	## that tower right now (towers T2d, [method UltBoostRules.hit_effect], the crit rolled by the
	## tower), or an empty Dictionary when it is not boosted. None until the [TowerPlacer] sets it.
	var ult_effect_of: Callable

	func _init() -> void:
		amp_at = neutral_amp
		ult_effect_of = no_ult_effect
		links_at = neutral_links
		tower_of = no_tower
		damage_factor_of = neutral_factor

	## Bonuses of no amplifier: all zero.
	func neutral_amp(_at: Vector2, _self_id: int) -> Dictionary:
		return AmplifierRules.neutral()

	## Links of no tower: none.
	func neutral_links(_record: TowerRecord) -> Array[Dictionary]:
		var none: Array[Dictionary] = []
		return none

	## Tower of no record: none.
	func no_tower(_id: int) -> Tower:
		return null

	## Ultimate boost of no tower: none.
	func no_ult_effect(_record: TowerRecord) -> Dictionary:
		var none: Dictionary = {}
		return none

	## What the ultimate boost adds to one direct hit of the tower of [param record] right now,
	## or an empty Dictionary ([member ult_effect_of]).
	func ult_effect(record: TowerRecord) -> Dictionary:
		return ult_effect_of.call(record)

	## A direct tower hit of [param amount] on [param enemy] ([code]by_tower[/code],
	## [param source] picks the damage number colour) with the ultimate boost of the tower of
	## [param record] (towers T2d): x the crit factor shown as a yellow « N! » on a crit, then
	## its burn, wet state and slow. The record comes last so it can be bound.
	func tower_hit(enemy: Enemy, amount: float, source: StringName, record: TowerRecord) -> void:
		var effect: Dictionary = ult_effect(record)
		if effect.is_empty():
			enemy.take_damage(amount, false, source, false, true)
			return
		var crit: bool = effect["crit"]
		enemy.take_damage(amount * float(effect["crit_mult"]), false, source, crit, true)  # Not heavy: no hit-stop on tower crits.
		UltBoostRules.apply_after_hit(enemy, effect)

	## The continuous damage of a flame cone ([method Enemy.take_dot_damage]) with the ultimate
	## boost of the tower of [param record]: x the crit factor when the tick rolls one (no
	## yellow number: the dot numbers are grouped), then its burn, wet state and slow.
	func tower_dot_hit(enemy: Enemy, amount: float, source: StringName, record: TowerRecord) -> void:
		var effect: Dictionary = ult_effect(record)
		if effect.is_empty():
			enemy.take_dot_damage(amount, source, true)
			return
		enemy.take_dot_damage(amount * float(effect["crit_mult"]), source, true)
		UltBoostRules.apply_after_hit(enemy, effect)

	## Damage factor of no relic: 1.
	func neutral_factor(_record: TowerRecord) -> float:
		return 1.0

	## The damage factor fixed at the placement of the tower of [param record]
	## ([member damage_factor_of]).
	func damage_factor(record: TowerRecord) -> float:
		return float(damage_factor_of.call(record))

	## The data of the link of id [param link_id] (such as [code]"barrage"[/code]) that the tower
	## of [param record] has right now, or an empty Dictionary. Read at use time, so a tower
	## placed or taken back acts at once.
	func link_of(record: TowerRecord, link_id: String) -> Dictionary:
		var entries: Array = links_at.call(record)
		for entry: Dictionary in entries:
			var data: Dictionary = entry["link"]
			if String(data["id"]) == link_id:
				return data
		var none: Dictionary = {}
		return none


## The behaviour of id [param behaviour] (the 6 legendary behaviours of
## [constant TowerStats.LEGENDARY_BEHAVIOUR_KEYS] included), or [code]null[/code] (after an
## error) if unknown.
static func create(behaviour: StringName) -> TowerBehaviour:
	match behaviour:
		&"shooter":
			return ShooterBehaviour.new()
		&"frost_aura":
			return FrostAuraBehaviour.new()
		&"chain_lightning":
			return ChainLightningBehaviour.new()
		&"flame_cone":
			return FlameConeBehaviour.new()
		&"mortar":
			return MortarBehaviour.new()
		&"amplifier":
			return AmplifierBehaviour.new()
		&"thermal_shock":
			return ThermalShockBehaviour.new()
		&"storm":
			return StormBehaviour.new()
		&"vortex":
			return VortexBehaviour.new()
		&"sky_artillery":
			return SkyArtilleryBehaviour.new()
		&"eruption":
			return EruptionBehaviour.new()
		&"network_core":
			return NetworkCoreBehaviour.new()
	push_error("TowerBehaviour: unknown behaviour '%s'." % behaviour)
	return null


## Gives the behaviour its [param tower] node (may be null for a range preview), its
## type [param def], its [param record] (shared, never copied: level and branch are read
## live) and the shared [param ctx]. Call once, before the first tick.
func setup(_tower: Tower, _def: TowerDef, _record: TowerRecord, _ctx: TowerContext) -> void:
	pass


## One physics frame of work.
func physics_tick(_delta: float) -> void:
	pass


## Extra drawing on [param canvas] (the tower node), after the halo and the range ring.
func draw(_canvas: CanvasItem) -> void:
	pass


## Range in pixels right now, card, item and branch bonuses included.
func range_now() -> float:
	return 0.0


## Coop: what a guest needs to redraw what this behaviour has just drawn on the tower canvas
## (a bolt, a fissure, a cone...), as plain numbers. Empty by default and when nothing is drawn.
func visual_state() -> Array:
	return []


## Coop: true when [method visual_state] is a lasting state (a cone that fires, a spiral): the host
## then repeats it now and then and announces its end with an empty state. Transient states
## (a bolt) are sent once.
func visual_continuous() -> bool:
	return false


## Coop, guest side: shows the [param state] built by [method visual_state] on the host. Does
## nothing by default.
func apply_visual_state(_state: Array) -> void:
	pass


## Coop, guest side: makes this instance a purely visual one for a tower of type [param def] and
## [param level] standing at [param at] (world position): it gets a stand-in tower node and no
## game context, so [method draw] works and nothing can touch an enemy. Never call
## [method physics_tick] on it. Pair with [method release_visual].
func setup_visual(def: TowerDef, level: int, at: Vector2 = Vector2.ZERO) -> void:
	var record := TowerRecord.new()
	record.kind = def.id
	record.level = level
	_visual_proxy = Tower.new()
	_visual_proxy.position = at
	_visual_proxy.attack_range = def.range  # Stateless auras draw at the base range.
	setup(_visual_proxy, def, record, null)


## Coop, guest side: ages the visual state by [param delta] seconds (a bolt fades...). Returns
## true while the canvas must be redrawn.
func visual_tick(_delta: float) -> bool:
	return false


## Frees the stand-in tower made by [method setup_visual].
func release_visual() -> void:
	if _visual_proxy != null and is_instance_valid(_visual_proxy):
		_visual_proxy.free()
	_visual_proxy = null


## Appends [param points] to [param out] as a count then x, y pairs ([method read_points] reads it back).
static func write_points(out: Array, points: PackedVector2Array) -> void:
	out.append(points.size())
	for point: Vector2 in points:
		out.append(point.x)
		out.append(point.y)


## Reads the points written by [method write_points] from [param state] at [param index]:
## [code][points, next_index][/code]; malformed input gives no points.
static func read_points(state: Array, index: int) -> Array:
	var points := PackedVector2Array()
	if index >= state.size():
		return [points, state.size()]
	var count: int = clampi(int(state[index]), 0, 64)
	var at: int = index + 1
	if at + count * 2 > state.size():
		return [points, state.size()]
	for i: int in count:
		points.append(Vector2(float(state[at]), float(state[at + 1])))
		at += 2
	return [points, at]


var _visual_proxy: Tower  # The stand-in tower of a visual instance (guest only).
