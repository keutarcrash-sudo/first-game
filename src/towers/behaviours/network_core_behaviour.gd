## Cœur du réseau, legendary of an evolved amplifier + any other evolved tower (towers T2d,
## spec §2.2 and §2.4): it does not shoot. It is a GLOBAL amplifier: every placed tower,
## wherever it stands, gets its bonuses ([method boost]): +[code]damage_bonus[/code] damage
## (its own value), plus the evolution of the amplifier fused into it, read in
## [member TowerRecord.fused_from] (side a or b): Surrégime, the evolved Cadence rate bonus of
## the amplifier data; Nexus, the sharing of the states ([method nexus_values], the Catalyseur
## evolution values). The [TowerPlacer] combines it with the other amplifiers by maximum, bonus
## by bonus, and never boosts it (an amplifier is never amplified). Drawn as a pulsing ring
## that spreads around the tower.
class_name NetworkCoreBehaviour
extends AmplifierBehaviour

const AMPLIFIER := &"amplifier"
const CORE_PULSE_SECONDS := 1.6  # One ring spreads over this time.
const CORE_RING_RADIUS := 70.0  # The ring spreads up to this distance (visual only).
const CORE_RING_COLOR := Color(0.9, 0.6, 1.0)
const CORE_RING_WIDTH := 3.0
const CORE_RING_POINTS := 48

var _pulse := 0.0  # Seconds into the current ring.


## No range ring: it covers the whole field.
func range_now() -> float:
	return 0.0


## The bonuses every placed tower gets: [code]{ "damage", "rate", "state" }[/code].
func boost() -> Dictionary:
	var damage_value: Variant = _def.value("damage_bonus", _record.branch, _record.level)
	var rate: float = 0.0
	if _source_branch() == CADENCE:  # Surrégime: the evolved Cadence rate bonus.
		var amplifier: TowerDef = _amplifier_def()
		if amplifier != null:
			var rate_bonus: Variant = amplifier.value("rate_bonus", CADENCE, TowerRecord.MAX_LEVEL)
			var rate_mult: Variant = amplifier.value("rate_mult", CADENCE, TowerRecord.MAX_LEVEL, true)
			rate = (0.0 if rate_bonus == null else float(rate_bonus)) * (1.0 if rate_mult == null else float(rate_mult))
	return {"damage": 0.0 if damage_value == null else float(damage_value), "rate": rate, "state": 0.0}


## True when the amplifier fused into it was a Nexus.
func is_nexus() -> bool:
	return _source_branch() == CATALYSEUR


## The Nexus evolution values ([constant NexusRules.KEYS]) of the amplifier data when the
## fused amplifier was a Nexus, else empty.
func nexus_values() -> Dictionary:
	var values: Dictionary = {}
	var amplifier: TowerDef = _amplifier_def()
	if not is_nexus() or amplifier == null:
		return values
	for key: String in NexusRules.KEYS:
		values[key] = amplifier.value(key, CATALYSEUR, TowerRecord.MAX_LEVEL, true)
	return values


## Advances the ring.
func physics_tick(delta: float) -> void:
	_pulse = fmod(_pulse + delta, CORE_PULSE_SECONDS)
	_tower.queue_redraw()


## Advances the rings of a visual instance (drawn without any state).
func visual_tick(delta: float) -> bool:
	_pulse = fmod(_pulse + delta, CORE_PULSE_SECONDS)
	return true


## Two rings spreading from the tower and fading, half a pulse apart.
func draw(canvas: CanvasItem) -> void:
	for offset: float in [0.0, 0.5]:
		var progress: float = fmod(_pulse / CORE_PULSE_SECONDS + offset, 1.0)
		var color := Color(CORE_RING_COLOR, 0.6 * (1.0 - progress))
		canvas.draw_arc(Vector2.ZERO, CORE_RING_RADIUS * progress, 0.0, TAU, CORE_RING_POINTS, color, CORE_RING_WIDTH, true)


## Branch of the amplifier fused into it ([member TowerRecord.fused_from], side a or b), or
## empty when none.
func _source_branch() -> StringName:
	for side: String in ["a", "b"]:
		var source: Variant = _record.fused_from.get(side)
		if source is Dictionary and StringName((source as Dictionary).get("kind", &"")) == AMPLIFIER:
			return StringName((source as Dictionary).get("branch", &""))
	return &""


## The amplifier tower data, or null (after an error).
func _amplifier_def() -> TowerDef:
	var amplifier: TowerDef = _ctx.stats.def_of(AMPLIFIER) if _ctx.stats != null else null
	if amplifier == null:
		push_error("NetworkCoreBehaviour: tower '%s' is missing from towers.json." % AMPLIFIER)
	return amplifier
