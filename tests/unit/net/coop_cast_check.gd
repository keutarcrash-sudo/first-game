## Integration check for the guest's abilities (coop 2b, task 4): host + guest in one SceneTree over
## ENet on 127.0.0.1. The guest asks to cast; the host validates and casts with the guest hero's caster.
## Run with: godot --headless -s res://tests/unit/net/coop_cast_check.gd
## Prints "COOP CAST OK" or "COOP CAST FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const STATS_PATH := "res://assets/data/hero_stats.json"
const DEFENCE_PATH := "res://assets/data/defence_stats.json"
const PROCS_PATH := "res://assets/data/procs.json"
const SPECS_PATH := "res://assets/data/specializations.json"
const ABILITIES_PATH := "res://assets/data/abilities.json"
const CRYSTAL_AT := Vector2(100.0, 100.0)


## Minimal guest: records what the host sends.
class RecordingGuest:
	extends CoopNetBase
	var events: Array = []  # [name, args]

	func _on_event(event_name: StringName, args: Array) -> void:
		events.append([event_name, args])

	func count(event_name: StringName) -> int:
		var n := 0
		for e: Array in events:
			if e[0] == event_name:
				n += 1
		return n

	func last(event_name: StringName) -> Array:
		for i: int in range(events.size() - 1, -1, -1):
			if events[i][0] == event_name:
				return events[i][1]
		return []


var _stats: HeroStats
var _rules: ProcRules
var _field: Rect2
var _bullets: Node2D
var _enemies: Node2D
var _specs: SpecializationCatalog
var _abilities: AbilityCatalog
var _state: GameState
var _casters: Dictionary = {}  # Hero -> AbilityCaster


func _init() -> void:
	_main()


func _main() -> void:
	var failed: String = await _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("COOP CAST OK")
	else:
		print("COOP CAST FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _make_hero(spec_id: String = "") -> Hero:
	var hero := Hero.new()
	_bullets.get_parent().add_child(hero)
	hero.setup(_stats, _field, _bullets, _rules)
	var modifiers := PlayerModifiers.new(_rules)
	for spec: SpecializationDef in _specs.specs:
		if spec.id == "archer":
			hero.equip(spec, modifiers, RandomNumberGenerator.new())
			hero.set_physics_process(false)  # No automatic shots; dashes are ended by hand.
	if spec_id == "archer":
		var caster := AbilityCaster.new()
		_bullets.get_parent().add_child(caster)
		caster.set_remote(true)
		caster.set_local_feedback(false)
		caster.setup(_state, hero, _enemies, _bullets, _field, modifiers, _rules)
		caster.equip(_abilities.for_spec("archer"))
		_casters[hero] = caster
	return hero


func _branch(branch_name: String, peer: ENetMultiplayerPeer) -> Node:
	var branch := Node2D.new()
	branch.name = branch_name
	root.add_child(branch)
	var api := SceneMultiplayer.new()
	set_multiplayer(api, NodePath("/root/" + branch_name))
	api.multiplayer_peer = peer
	return branch


func _arrows() -> Array[PiercingArrow]:
	var result: Array[PiercingArrow] = []
	for child: Node in _bullets.get_children():
		if child is PiercingArrow:
			result.append(child as PiercingArrow)
	return result


func _run() -> String:
	await process_frame
	_stats = HeroStats.load_from_file(STATS_PATH)
	var defence: DefenceStats = DefenceStats.load_from_file(DEFENCE_PATH)
	_rules = ProcRules.load_from_file(PROCS_PATH)
	if _stats == null or defence == null or _rules == null:
		return "load data"
	_field = Rect2(Vector2.ZERO, _stats.arena_size)
	_specs = SpecializationCatalog.load_from_file(SPECS_PATH, _rules)
	_abilities = AbilityCatalog.load_from_file(ABILITIES_PATH, _specs)
	if _abilities == null:
		return "load abilities"

	var port := 0
	var server := ENetMultiplayerPeer.new()
	for candidate in range(24700, 24800):
		if server.create_server(candidate, 3) == OK:
			port = candidate
			break
	if port == 0:
		return "no free port"
	var host_branch: Node = _branch("Host", server)
	var client := ENetMultiplayerPeer.new()
	if client.create_client("127.0.0.1", port) != OK:
		return "client create"
	var guest_branch: Node = _branch("Guest", client)
	var guest := RecordingGuest.new()
	guest.name = CoopNetBase.NODE_NAME
	guest_branch.add_child(guest)

	_enemies = Node2D.new()
	var towers := Node2D.new()
	var hazards := Node2D.new()
	_bullets = Node2D.new()
	for node: Node in [_enemies, towers, hazards, _bullets]:
		host_branch.add_child(node)
	var crystal := Crystal.new()
	host_branch.add_child(crystal)
	crystal.setup(defence, 0.0)
	crystal.global_position = CRYSTAL_AT
	_state = GameState.new(100)
	var gold_field := GoldField.new()
	host_branch.add_child(gold_field)
	var roster := HeroRoster.new()
	var host_hero: Hero = _make_hero()
	roster.add(host_hero)
	host_hero.global_position = CRYSTAL_AT + Vector2(0.0, 80.0)

	var waited := 0
	while client.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED and waited < 300:
		await process_frame
		waited += 1
	if client.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return "connect"
	var guest_id: int = client.get_unique_id()
	waited = 0
	while not host_branch.multiplayer.get_peers().has(guest_id) and waited < 300:
		await process_frame
		waited += 1

	var host := CoopHost.new()
	host.name = CoopNetBase.NODE_NAME
	host_branch.add_child(host)
	var players: Array[Dictionary] = [{"peer_id": 1, "spec_id": "archer"}, {"peer_id": guest_id, "spec_id": "archer"}]
	host.setup({
		"roster": roster, "crystal": crystal, "state": _state, "gold_field": gold_field,
		"hero_factory": _make_hero, "enemies_parent": _enemies, "towers_parent": towers,
		"hazards": hazards, "bullets_parent": _bullets,
		"caster_for": func(hero: Hero) -> AbilityCaster: return _casters.get(hero) as AbilityCaster,
	}, players)
	var guest_hero: Hero = host.hero_of(guest_id)
	var caster: AbilityCaster = _casters.get(guest_hero) as AbilityCaster
	if guest_hero == null or caster == null:
		return "guest hero and caster"
	var left: Array[Hero] = []
	host.guest_left.connect(func(hero: Hero) -> void: left.append(hero))
	guest.send_ready()
	await _wait(0.4)
	_state.begin_combat(1)

	# primary: an arrow leaves the guest's hero toward the aimed point; sent three times in a row,
	# only one is cast and the two others are rejected with their cooldown left.
	var aim: Vector2 = guest_hero.global_position + Vector2(300.0, 0.0)
	guest.send_cast(&"primary", aim)
	guest.send_cast(&"primary", aim)
	guest.send_cast(&"primary", aim)
	await _wait(0.4)
	var arrows: Array[PiercingArrow] = _arrows()
	if arrows.size() != 1:
		return "one arrow for three casts: %d" % arrows.size()
	if arrows[0].global_position.x <= guest_hero.global_position.x - 1.0 or absf(arrows[0].global_position.y - guest_hero.global_position.y) > 5.0:
		return "arrow goes toward the aim: %s from %s" % [str(arrows[0].global_position), str(guest_hero.global_position)]
	if guest.count(&"cast_rejected") != 2:
		return "two cast_rejected: %d" % guest.count(&"cast_rejected")
	var rejected: Array = guest.last(&"cast_rejected")
	if rejected.size() != 2 or rejected[0] != &"primary" or float(rejected[1]) <= 1.0:
		return "cast_rejected carries slot and cooldown: %s" % str(rejected)

	# A locked slot is refused (a is open only after wave 2), as is an unknown one.
	var rejected_before: int = guest.count(&"cast_rejected")
	guest.send_cast(&"a", aim)
	guest.send_cast(&"zzz", aim)
	await _wait(0.3)
	if guest.count(&"cast_rejected") != rejected_before + 2 or caster.cooldown_left(&"a") > 0.0 or guest_hero.is_dashing():
		return "locked and unknown slots refused"
	if not (guest.last(&"cast_rejected")[0] is StringName):
		return "cast_rejected slot is a StringName"

	# Hostile aim values are refused.
	guest.send_cast(&"primary", Vector2(NAN, 0.0))
	await _wait(0.2)
	if guest.count(&"cast_rejected") != rejected_before + 3 or _arrows().size() != 1:
		return "NaN aim ignored"

	# Nothing opens a by itself (the « Nouvelle compétence » card does, see coop_choice_check): once the
	# host unlocks it, the guest is told.
	if caster.is_unlocked(&"a"):
		return "a stays locked until a card opens it"
	var unlocked_before: int = guest.count(&"ability_unlocked")
	caster.unlock(&"a")
	await _wait(0.3)
	if not caster.is_unlocked(&"a") or caster.is_unlocked(&"e"):
		return "a unlocked and e still locked"
	var unlocked: Array = guest.last(&"ability_unlocked")
	if guest.count(&"ability_unlocked") != unlocked_before + 1 or unlocked.size() != 2 or int(unlocked[0]) != guest_id or unlocked[1] != &"a":
		return "ability_unlocked(peer, a): %s" % str(unlocked)

	# The roll: cast, then a 150 px step in 0.1 s is accepted (the roll's speed x 1.5), but not once
	# the roll is over, where it is refused.
	var start: Vector2 = guest_hero.global_position
	guest.send_cast(&"a", aim)
	await _wait(0.2)
	if not guest_hero.is_dashing():
		return "guest hero rolls on the host"
	if guest_hero.global_position.distance_to(start) > 0.5:
		return "the host does not move the rolling hero"
	var step: Vector2 = start + Vector2(150.0, 0.0)
	guest.send_input(step, aim, true)
	await _wait(0.3)
	if guest_hero.global_position.distance_to(step) > 0.5:
		return "roll step accepted: %s" % str(guest_hero.global_position)
	guest_hero.cancel_dash()
	await _wait(0.1)
	var far: Vector2 = step + Vector2(300.0, 0.0)
	guest.send_input(far, aim, true)
	await _wait(0.3)
	if guest_hero.global_position.distance_to(step) > 0.5:
		return "300 px step refused outside a roll: %s" % str(guest_hero.global_position)

	# Early casts (cooldown - 0.15 s) are tolerated but charged back: over N casts the average
	# period stays at the real cooldown or more; a refused cast leaves the cooldown alone.
	guest_hero.cancel_dash()
	var cooldown: float = caster.ability(&"primary").cooldown
	caster.correct_cooldown(&"primary", 0.0)
	var casts := 0
	var arrows_before: int = _arrows().size()
	var left_after_cast := 0.0
	for i in 4:
		caster.correct_cooldown(&"primary", CoopHost.CAST_COOLDOWN_TOLERANCE)  # 0.15 s early.
		guest.send_cast(&"primary", aim)
		var frames := 0
		while _arrows().size() < arrows_before + casts + 1 and frames < 300:
			await process_frame
			frames += 1
		if _arrows().size() == arrows_before + casts + 1:
			casts += 1
			left_after_cast = caster.cooldown_left(&"primary")  # Read as soon as the host cast.
	if casts != 4:
		return "early casts accepted: %d" % casts
	# Charged back: about cooldown + 0.15; without it, about cooldown (minus a frame or two).
	if left_after_cast < cooldown + 0.05:
		return "earliness charged back: %f" % left_after_cast
	var before_refusal: float = caster.cooldown_left(&"primary")
	guest.send_cast(&"primary", aim)
	await _wait(0.2)
	if caster.cooldown_left(&"primary") > before_refusal or caster.cooldown_left(&"primary") < before_refusal - 0.5:
		return "refused cast leaves the cooldown alone: %f -> %f" % [before_refusal, caster.cooldown_left(&"primary")]
	if _arrows().size() != arrows_before + 4:
		return "refused cast casts nothing"

	# A cast 0.4 s early (the host's clock lags during hit-stops) is accepted, and the next
	# cooldown is extended by that 0.4 s.
	caster.correct_cooldown(&"primary", 0.4)
	var arrows_early: int = _arrows().size()
	guest.send_cast(&"primary", aim)
	var early_frames := 0
	while _arrows().size() < arrows_early + 1 and early_frames < 300:
		await process_frame
		early_frames += 1
	if _arrows().size() != arrows_early + 1:
		return "cast 0.4 s early accepted"
	if absf(caster.cooldown_left(&"primary") - (cooldown + 0.4)) > 0.1:
		return "next cooldown extended by 0.4: %f (cooldown %f)" % [caster.cooldown_left(&"primary"), cooldown]

	# A guest that leaves is announced, for the game to drop its caster.
	client.close()
	await _wait(0.5)
	if left.size() != 1 or left[0] != guest_hero:
		return "guest_left emitted with the hero: %d" % left.size()
	return ""
