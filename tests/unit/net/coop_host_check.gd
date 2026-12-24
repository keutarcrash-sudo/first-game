## Integration check for CoopHost: host + guest in one SceneTree over ENet on 127.0.0.1.
## Run with: godot --headless -s res://tests/unit/net/coop_host_check.gd
## Prints "COOP HOST OK" or "COOP HOST FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const STATS_PATH := "res://assets/data/hero_stats.json"
const DEFENCE_PATH := "res://assets/data/defence_stats.json"
const PROCS_PATH := "res://assets/data/procs.json"
const CRYSTAL_AT := Vector2(100.0, 100.0)
const SPECS_PATH := "res://assets/data/specializations.json"
const ABILITIES_PATH := "res://assets/data/abilities.json"
const CARDS_PATH := "res://assets/data/cards.json"
const RARITIES_PATH := "res://assets/data/card_rarities.json"
const TOWERS_PATH := "res://assets/data/towers.json"
const WEB_PATH := "res://assets/data/skill_web.json"
const COOP_PATH := "res://assets/data/coop.json"
## Archer web nodes: from the start to the crystal max HP (+10), the starting gold (+15) and the
## move speed (+3 %) nodes, each in a chain linked to the start.
const PROFILE_NODES: Array[String] = ["ar_critique_1", "ar_critique_2", "ar_cadence_1", "ar_cadence_2", "ce_prix_tours", "ce_cristal_1", "ce_bourse_1", "ce_peau_dure", "ce_pas_leger"]


## Minimal guest: records what the host sends.
class RecordingGuest:
	extends CoopNetBase
	var snapshots: Array[WorldSnapshot] = []
	var events: Array = []  # [name, args]

	func _on_snapshot(data: Array) -> void:
		var snap: WorldSnapshot = WorldSnapshot.from_wire(data)
		if snap != null:
			snapshots.append(snap)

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
var _specs: SpecializationCatalog


func _init() -> void:
	_main()


func _main() -> void:
	var failed: String = await _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("COOP HOST OK")
	else:
		print("COOP HOST FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _wait_real(seconds: float) -> void:
	await create_timer(seconds, true, false, true).timeout


func _make_hero(spec_id: String = "") -> Hero:
	var hero := Hero.new()
	_bullets.get_parent().add_child(hero)
	hero.setup(_stats, _field, _bullets, _rules)
	for spec: SpecializationDef in _specs.specs:
		if spec.id == "archer":
			hero.equip(spec, PlayerModifiers.new(_rules), RandomNumberGenerator.new())
			hero.set_physics_process(false)  # Only the modifiers are wanted: no automatic shots.
	return hero


func _branch(branch_name: String, peer: ENetMultiplayerPeer) -> Node:
	var branch := Node2D.new()
	branch.name = branch_name
	root.add_child(branch)
	var api := SceneMultiplayer.new()
	set_multiplayer(api, NodePath("/root/" + branch_name))
	api.multiplayer_peer = peer
	return branch


func _run() -> String:
	await process_frame  # Let the tree start, so nodes added later are ready at once.
	_stats = HeroStats.load_from_file(STATS_PATH)
	var defence: DefenceStats = DefenceStats.load_from_file(DEFENCE_PATH)
	_rules = ProcRules.load_from_file(PROCS_PATH)
	if _stats == null or defence == null or _rules == null:
		return "load data"
	_field = Rect2(Vector2.ZERO, _stats.arena_size)
	var rarities: CardRarities = CardRarities.load_from_file(RARITIES_PATH)
	var tower_stats: TowerStats = TowerStats.load_from_file(TOWERS_PATH)
	_specs = SpecializationCatalog.load_from_file(SPECS_PATH, _rules)
	var abilities: AbilityCatalog = AbilityCatalog.load_from_file(ABILITIES_PATH, _specs)
	var cards: CardCatalog = CardCatalog.load_from_file(CARDS_PATH, _rules, _specs, rarities, abilities, tower_stats)
	var web: SkillWeb = SkillWeb.load_from_file(WEB_PATH, cards, _specs, _rules, abilities)
	if web == null:
		return "load skill web"

	var port := 0
	var server := ENetMultiplayerPeer.new()
	for candidate in range(24600, 24700):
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

	# A reduced world on the host side.
	var enemies := Node2D.new()
	var towers := Node2D.new()
	var hazards := Node2D.new()
	_bullets = Node2D.new()
	for node: Node in [enemies, towers, hazards, _bullets]:
		host_branch.add_child(node)
	var crystal := Crystal.new()
	host_branch.add_child(crystal)
	crystal.setup(defence, 0.0)
	crystal.global_position = CRYSTAL_AT
	var state := GameState.new(100)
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
	var players: Array[Dictionary] = [{"peer_id": 1, "name": "Hôte", "spec_id": "archer"}, {"peer_id": guest_id, "name": "Zoé", "spec_id": "archer"}]
	var deaths: Array[int] = []
	host.guest_hero_died.connect(func(peer: int) -> void: deaths.append(peer))
	var designator := TargetDesignator.new()
	host_branch.add_child(designator)
	designator.setup(state, enemies, tower_stats)
	var team_colors: PackedColorArray = NetConfig.default_team_colors()
	var coop_rules: CoopRules = CoopRules.load_from(COOP_PATH)
	if coop_rules == null or abilities == null:
		return "load coop rules"
	var casters: Dictionary = {}  # Hero -> AbilityCaster, made on first use
	var caster_for: Callable = func(hero: Hero) -> AbilityCaster:
		if not casters.has(hero):
			var caster := AbilityCaster.new()
			host_branch.add_child(caster)
			caster.setup(state, hero, enemies, _bullets, _field, PlayerModifiers.new(_rules), _rules)
			caster.set_remote(true)
			caster.set_local_feedback(false)
			caster.equip(abilities.for_spec("archer"))
			casters[hero] = caster
		return casters[hero]
	var pays: Array = []
	host.respawn_paid.connect(func(peer: int, gold: int, crystal_hp: float) -> void: pays.append([peer, gold, crystal_hp]))
	host.setup({
		"rules": coop_rules, "caster_for": caster_for,
		"designator": designator, "team_colors": team_colors,
		"roster": roster, "crystal": crystal, "state": state, "gold_field": gold_field,
		"hero_factory": _make_hero, "enemies_parent": enemies, "towers_parent": towers,
		"hazards": hazards, "bullets_parent": _bullets, "web": web,
	}, players)
	var guest_hero: Hero = host.hero_of(guest_id)
	if guest_hero == null or roster.all().size() != 2:
		return "guest hero added to the roster"

	# Nothing is sent before the guest says it is ready; the path announced meanwhile is resent once.
	await _wait(0.3)
	if guest.snapshots.size() != 0:
		return "no snapshot before ready: %d" % guest.snapshots.size()
	var path := CrystalPath.new()
	path.points = PackedVector2Array([Vector2(0.0, 0.0), Vector2(100.0, 100.0)])
	host.announce_path(path)
	# A resync asked before being ready is ignored.
	guest.send_resync()
	await _wait(0.2)
	if guest.count(&"world_reset") != 0 or guest.count(&"path_set") != 0:
		return "resync ignored before ready"
	var profile_failed: String = await _check_profile(host, guest, host_hero, guest_hero, crystal, state, web)
	if not profile_failed.is_empty():
		return profile_failed
	# An input sent before ready (from the guest's solo start, on the host's hero) is ignored.
	guest.send_input(host_hero.global_position, host_hero.global_position, false)
	await _wait(0.1)
	guest.send_ready()
	guest.send_ready()
	await _wait(0.1)
	guest.send_ready()
	await _wait(0.2)
	if guest.count(&"path_set") != 1:
		return "ready honoured once: path_set x%d" % guest.count(&"path_set")
	# Becoming ready places the guest's hero at its slot (not on top of the host's).
	var placement: Array = guest.last(&"hero_respawned")
	if guest.count(&"hero_respawned") != 1 or placement.size() != 3 or int(placement[0]) != guest_id:
		return "initial placement sent once: %s" % str(placement)
	if Vector2(float(placement[1]), float(placement[2])).distance_to(guest_hero.global_position) > 0.5:
		return "initial placement is the guest hero's position"
	if guest_hero.global_position.distance_to(host_hero.global_position) < 20.0:
		return "guest hero does not start on the host's"

	# Snapshots with 2 heroes arrive.
	await _wait(0.4)
	if guest.snapshots.size() < 5:
		return "snapshots received: %d" % guest.snapshots.size()
	var snap: WorldSnapshot = guest.snapshots[guest.snapshots.size() - 1]
	if snap.heroes.size() != 2 or snap.heroes[0][0] != 1 or snap.heroes[1][0] != guest_id:
		return "snapshot heroes: %s" % str(snap.heroes)
	if snap.crystal[0] != CRYSTAL_AT.x or int(snap.crystal[3]) != int(crystal.max_hp):
		return "snapshot crystal: %s" % str(snap.crystal)

	# A valid position moves the guest's hero on the host.
	var start: Vector2 = guest_hero.global_position
	var step: Vector2 = start + Vector2(20.0, 0.0)
	guest.send_input(step, step + Vector2(100.0, 0.0), true)
	await _wait(0.3)
	if guest_hero.global_position.distance_to(step) > 0.5:
		return "valid pos applied: %s -> %s" % [str(start), str(guest_hero.global_position)]
	var row: Array = guest.snapshots[guest.snapshots.size() - 1].heroes[1]
	if absf(row[3] - (step.x + 100.0)) > 0.5 or row[7] != 1:
		return "aim and moving in the snapshot: %s" % str(row)
	# The hero's move direction follows the guest's movement, without making it walk by itself.
	if guest_hero.move_direction().distance_to(Vector2.RIGHT) > 0.01:
		return "guest hero move_direction: %s" % str(guest_hero.move_direction())
	guest.send_input(step, step + Vector2(100.0, 0.0), false)
	await _wait(0.3)
	if guest_hero.move_direction() != Vector2.ZERO:
		return "move_direction back to zero"
	if guest_hero.global_position.distance_to(step) > 0.5:
		return "remote hero does not walk by itself: %s" % str(guest_hero.global_position)

	# A position outside the playfield is clamped.
	await _wait(1.0)
	guest.send_input(Vector2(-500.0, step.y), Vector2.ZERO, false)
	await _wait(0.3)
	var clamped: Vector2 = guest_hero.global_position
	if clamped.x < 0.0 or clamped.x > _stats.hero_radius + 0.5:
		return "pos clamped into the field: %s" % str(clamped)

	# A 2000 px jump is ignored, and the guest is told where its hero really is (once, rate limited).
	var respawns_before: int = guest.count(&"hero_respawned")
	guest.send_input(clamped + Vector2(2000.0, 0.0), Vector2.ZERO, false)
	guest.send_input(clamped + Vector2(2100.0, 0.0), Vector2.ZERO, false)
	await _wait(0.3)
	if guest_hero.global_position.distance_to(clamped) > 0.5:
		return "2000 px jump ignored: %s" % str(guest_hero.global_position)
	if guest.count(&"hero_respawned") != respawns_before + 1:
		return "one correction after a rejected jump: %d -> %d" % [respawns_before, guest.count(&"hero_respawned")]
	var correction: Array = guest.last(&"hero_respawned")
	if int(correction[0]) != guest_id or Vector2(float(correction[1]), float(correction[2])).distance_to(clamped) > 0.5:
		return "correction carries the host position: %s" % str(correction)
	# The elapsed time of the speed check is capped: after 1.7 s of silence a 2.5 s run is refused.
	await _wait(1.7)
	var far: Vector2 = clamped + Vector2(guest_hero.move_speed() * 2.5, 0.0)
	guest.send_input(far, Vector2.ZERO, true)
	await _wait(0.3)
	if guest_hero.global_position.distance_to(clamped) > 0.5:
		return "elapsed capped at 1 s: %s" % str(guest_hero.global_position)
	guest.send_input(Vector2(NAN, 0.0), Vector2.ZERO, false)
	await _wait(0.2)
	if guest_hero.global_position.distance_to(clamped) > 0.5:
		return "NaN position ignored"

	# A coin dropped on the host is announced.
	gold_field.drop(Vector2(50.0, 60.0), 3)
	await _wait(0.3)
	var coin: Array = guest.last(&"coin_dropped")
	if coin.size() != 4 or coin[1] != 50.0 or coin[2] != 60.0 or coin[3] != 3:
		return "coin_dropped: %s" % str(coin)
	gold_field.clear()
	await _wait(0.3)
	if guest.count(&"coin_gone") != 1:
		return "coin_gone"

	# A hero shot and an announced zone are announced.
	var bullet := HeroBullet.new()
	bullet.configure(1.0, 700.0, 600.0, 8.0, Vector2.RIGHT, _field)
	_bullets.add_child(bullet)
	bullet.global_position = guest_hero.global_position
	bullet.owner_peer = guest_id
	var zone := TelegraphZone.new()
	zone.setup(70.0, 5.0, state)
	hazards.add_child(zone)
	zone.global_position = Vector2(300.0, 400.0)
	await _wait(0.3)
	var shot: Array = guest.last(&"shot")
	if shot.size() != 9 or shot[0] != guest_id or shot[6] != 700.0:
		return "shot: %s" % str(shot)
	var zone_event: Array = guest.last(&"zone_started")
	if zone_event.size() != 6 or zone_event[3] != 70.0 or zone_event[5] != 0:
		return "zone_started: %s" % str(zone_event)
	if guest.count(&"shot") < 1:
		return "shot arrives on its own unreliable RPC"
	# The source is the bullet's owner, not the nearest hero: a bullet of the guest fired 10 px from the host's hero.
	if host_hero.net_peer_id != 1 or guest_hero.net_peer_id != guest_id:
		return "heroes know their peer id"
	var near := HeroBullet.new()
	near.configure(1.0, 650.0, 600.0, 8.0, Vector2.LEFT, _field)
	near.owner_peer = guest_id
	_bullets.add_child(near)
	near.global_position = host_hero.global_position + Vector2(10.0, 0.0)
	await _wait(0.3)
	var near_shot: Array = guest.last(&"shot")
	if near_shot.size() != 9 or near_shot[0] != guest_id or near_shot[6] != 650.0:
		return "shot source is the owner, not the nearest hero: %s" % str(near_shot)
	var tower_bullet := HeroBullet.new()
	tower_bullet.configure(1.0, 640.0, 600.0, 8.0, Vector2.LEFT, _field)
	_bullets.add_child(tower_bullet)
	tower_bullet.global_position = guest_hero.global_position
	await _wait(0.3)
	var tower_shot: Array = guest.last(&"shot")
	if tower_shot.size() != 9 or tower_shot[0] != 0 or tower_shot[6] != 640.0:
		return "a bullet without an owner is a tower's: %s" % str(tower_shot)
	var design_failed: String = await _check_designation(host, guest, designator, enemies, defence, crystal, host_hero, guest_hero, team_colors)
	if not design_failed.is_empty():
		return design_failed
	# A ready guest can resync: reset, path, coins, towers and the zone with its elapsed time.
	gold_field.drop(Vector2(70.0, 80.0), 2)
	await _wait(0.3)
	var coins_sent: int = guest.count(&"coin_dropped")
	var paths_sent: int = guest.count(&"path_set")
	guest.send_resync()
	await _wait(0.3)
	if guest.count(&"world_reset") != 1 or guest.count(&"path_set") != paths_sent + 1 or guest.count(&"coin_dropped") != coins_sent + 1:
		return "resync answers with the world: reset=%d" % guest.count(&"world_reset")
	var resent: Array = guest.last(&"zone_started")
	if resent.size() != 7 or resent[0] != zone_event[0] or float(resent[6]) < 0.2 or float(resent[6]) > 3.0:
		return "resync resends the zone with elapsed: %s" % str(resent)
	# A second request within a second is ignored; after a second it is honoured again.
	guest.send_resync()
	await _wait(0.2)
	if guest.count(&"world_reset") != 1:
		return "resync rate limited"
	await _wait(1.0)
	guest.send_resync()
	await _wait(0.3)
	if guest.count(&"world_reset") != 2:
		return "resync honoured again after 1 s"
	gold_field.clear()
	await _wait(0.2)
	# Snapshots keep their real-time pace while the game time is almost stopped (hit-stop).
	var snaps_before: int = guest.snapshots.size()
	Engine.time_scale = 0.05
	await _wait_real(0.5)
	Engine.time_scale = 1.0
	if guest.snapshots.size() - snaps_before < 6:
		return "snapshots in real time under hit-stop: %d" % (guest.snapshots.size() - snaps_before)
	zone.cancel()
	await _wait(0.3)
	if guest.count(&"zone_ended") != 1:
		return "zone_ended"

	# The guest's hero at 0 HP comes back at the crystal with half its HP.
	guest_hero.hurt(1000.0)
	await _wait(0.4)
	var health: HeroHealth = guest_hero.health()
	if absf(health.current - health.max_hp * 0.5) > 0.01:
		return "respawn with 50%% HP: %f/%f" % [health.current, health.max_hp]
	if guest_hero.global_position.distance_to(CRYSTAL_AT) > 120.0:
		return "respawn at the crystal: %s" % str(guest_hero.global_position)
	if deaths != [guest_id] or guest.count(&"hero_respawned") != respawns_before + 3:  # + 2 corrections (jump, capped run) + the death
		return "guest_hero_died / hero_respawned: %s %d" % [str(deaths), guest.count(&"hero_respawned")]
	if guest.count(&"run_ended") != 0:
		return "a hero death does not end the run"

	# A death costs the team (coop 3): the pot pays first, the crystal only bleeds for what is missing.
	var pay_failed: String = await _check_death_cost(host, guest, state, crystal, guest_hero, host_hero, casters, pays, guest_id, coop_rules)
	if not pay_failed.is_empty():
		return pay_failed

	# The crystal falling ends the run.
	state.wave_number = 4
	crystal.take_damage(1000000.0)
	await _wait(0.3)
	var ended: Array = guest.last(&"run_ended")
	if ended != [false, 4]:
		return "run_ended: %s" % str(ended)
	# A guest that becomes ready later gets the stored result, not the current wave.
	state.wave_number = 9
	var ends_before: int = guest.count(&"run_ended")
	host._guests[guest_id]["ready"] = false
	guest.send_ready()
	await _wait(0.3)
	if guest.count(&"run_ended") != ends_before + 1 or guest.last(&"run_ended") != [false, 4]:
		return "late-ready guest gets the stored result: %s" % str(guest.last(&"run_ended"))
	var won_failed: String = await _check_wave_won(host, guest, crystal)
	if not won_failed.is_empty():
		return won_failed
	return await _check_guest_leaves(host, roster, guest_hero, guest_id, client, state)


## The guest designates an enemy (coop 2b): same effect as a host click, the last designation wins,
## the snapshot carries bit 16 on it only, a dead enemy leaves no bit, an unknown id is ignored; the
## guest's hero carries a name tag in its team colour, the host's own hero none.
func _check_designation(host: CoopHost, guest: RecordingGuest, designator: TargetDesignator, enemies: Node2D, defence: DefenceStats, crystal: Crystal, host_hero: Hero, guest_hero: Hero, team_colors: PackedColorArray) -> String:
	var e3 := Enemy.new()
	e3.setup(defence, 100.0, Vector2(400.0, 300.0), crystal)
	enemies.add_child(e3)
	var e4 := Enemy.new()
	e4.setup(defence, 100.0, Vector2(450.0, 300.0), crystal)
	enemies.add_child(e4)
	var id3: int = host._ids.id_of(e3)
	var id4: int = host._ids.id_of(e4)
	guest.send_designate(id3)
	await _wait(0.3)
	if designator.target() != e3:
		return "guest designation reaches the designator"
	var rows: Dictionary = _enemy_rows(guest)
	if rows.is_empty() or not rows.has(id3) or (int(rows[id3][5]) & WorldSnapshot.FLAG_DESIGNATED) == 0:
		return "snapshot has bit 16 on the designated enemy: %s" % str(rows.get(id3))
	if (int(rows[id4][5]) & WorldSnapshot.FLAG_DESIGNATED) != 0:
		return "other enemy has no bit 16"
	designator.designate(e4)
	await _wait(0.3)
	rows = _enemy_rows(guest)
	if designator.target() != e4 or (int(rows[id4][5]) & WorldSnapshot.FLAG_DESIGNATED) == 0 or (int(rows[id3][5]) & WorldSnapshot.FLAG_DESIGNATED) != 0:
		return "the host designation after the guest's wins"
	guest.send_designate(99999)
	await _wait(0.2)
	if designator.target() != e4:
		return "unknown enemy id ignored"
	guest.send_designate(id3)
	await _wait(0.2)
	if designator.target() != e3:
		return "the guest designation after the host's wins"
	e3.free()
	await _wait(0.3)
	rows = _enemy_rows(guest)
	for id: int in rows:
		if (int(rows[id][5]) & WorldSnapshot.FLAG_DESIGNATED) != 0:
			return "dead designated enemy leaves no bit 16"
	e4.queue_free()
	await _wait(0.1)
	var tag := _tag_of(guest_hero)
	if tag == null or tag.player_name() != "Zoé" or tag.color() != team_colors[1]:
		return "guest hero has a name tag in its team colour"
	if _tag_of(host_hero) != null:
		return "no name tag above the host's own hero"
	guest_hero.health().current = guest_hero.health().max_hp * 0.5
	await _wait(0.2)
	if absf(tag.health_ratio() - guest_hero.health().current / guest_hero.health().max_hp) > 0.01:
		return "name tag health follows the hero: %f" % tag.health_ratio()
	guest_hero.health().current = guest_hero.health().max_hp
	return ""


func _tag_of(hero: Hero) -> NameTag:
	for child: Node in hero.get_children():
		if child is NameTag:
			return child
	return null


func _enemy_rows(guest: RecordingGuest) -> Dictionary:
	var rows: Dictionary = {}
	if guest.snapshots.is_empty():
		return rows
	for row: Array in guest.snapshots[guest.snapshots.size() - 1].enemies:
		rows[int(row[0])] = row
	return rows


## The guest's saved progression (coop 2b): applied once, before ready, only if well formed and for
## the lobby's hero; the host's own hero is untouched.
func _check_profile(host: CoopHost, guest: RecordingGuest, host_hero: Hero, guest_hero: Hero, crystal: Crystal, state: GameState, web: SkillWeb) -> String:
	var max_hp_before: float = crystal.max_hp
	var gold_before: int = state.gold
	var speed_before: float = guest_hero.move_speed()
	# Malformed profiles: not a dictionary, nodes not a list, an unknown node, another hero's profile.
	host._on_guest_profile(host.guest_peers()[0], "abc")
	guest.send_profile({"spec_id": "archer", "earned": 200, "nodes": "abc"})
	guest.send_profile({"spec_id": "archer", "earned": 200, "nodes": ["no_such_node"]})
	guest.send_profile({"spec_id": "maitre_feu", "earned": 200, "nodes": PROFILE_NODES})
	guest.send_profile({"spec_id": "archer", "earned": "x", "nodes": PROFILE_NODES})
	await _wait(0.3)
	if guest_hero.modifiers().move_speed_factor() != 1.0 or crystal.max_hp != max_hp_before or state.gold != gold_before:
		return "malformed profiles ignored"
	# The profile also holds the path to the Bastion keystone: the crystal max HP is doubled once.
	var nodes: Array[String] = PROFILE_NODES.duplicate()
	for id: String in _path_to(web, "archer", "ga_bastion"):
		if not nodes.has(id):
			nodes.append(id)
	var expected_progress: SaveProgress = SaveProgress.from_profile({"spec_id": "archer", "earned": 5000, "nodes": nodes}, "archer", web)
	if expected_progress == null or web.effects_for("archer", expected_progress).size() == 0:
		return "bastion profile is valid"
	var expected_max: float = (max_hp_before + web.crystal_max_hp_bonus("archer", expected_progress)) * 2.0
	guest.send_profile({"spec_id": "archer", "earned": 5000, "nodes": nodes})
	await _wait(0.3)
	if absf(guest_hero.modifiers().crystal_max_hp_factor() - 2.0) > 0.0001:
		return "bastion in the guest modifiers: %f" % guest_hero.modifiers().crystal_max_hp_factor()
	if absf(crystal.max_hp - expected_max) > 0.001:
		return "guest bastion doubles the crystal max hp once: %f, expected %f" % [crystal.max_hp, expected_max]
	if absf(guest_hero.modifiers().move_speed_factor() - 1.03) > 0.0001 or guest_hero.move_speed() <= speed_before:
		return "profile speed node applied to the guest hero: %f" % guest_hero.modifiers().move_speed_factor()
	if host_hero.modifiers().move_speed_factor() != 1.0:
		return "profile does not touch the host hero"
	if state.gold != gold_before + 15:
		return "starting gold bonus added: %d -> %d" % [gold_before, state.gold]
	# A second profile of the same peer is ignored.
	guest.send_profile({"spec_id": "archer", "earned": 200, "nodes": PROFILE_NODES})
	await _wait(0.3)
	if absf(crystal.max_hp - expected_max) > 0.001 or state.gold != gold_before + 15:
		return "second profile ignored"
	if web.placed_ids("archer", SaveProgress.new()).size() != 1:
		return "web sanity"
	return ""


## Web node ids of the shortest chain from the start of [param spec_id] to [param target] (BFS on links).
func _path_to(web: SkillWeb, spec_id: String, target: String) -> Array[String]:
	var start: String = web.start_of(spec_id).id
	var came: Dictionary = {start: ""}
	var queue: Array[String] = [start]
	while not queue.is_empty():
		var current: String = queue.pop_front()
		for next: String in web.node(current).links:
			if not came.has(next):
				came[next] = current
				queue.append(next)
	var chain: Array[String] = []
	var at: String = target
	while came.has(at) and not at.is_empty():
		chain.append(at)
		at = came[at]
	return chain


## The cost of a death: price from the pot, crystal bleeding for the rest (ignoring its damage
## factor), the cooldowns restarted, a single defeat, nobody back after it.
func _check_death_cost(host: CoopHost, guest: RecordingGuest, state: GameState, crystal: Crystal, guest_hero: Hero, host_hero: Hero, casters: Dictionary, pays: Array, guest_id: int, rules: CoopRules) -> String:
	if host.deaths() != 1:
		return "deaths counts the first death: %d" % host.deaths()
	if pays.is_empty() or pays[0][0] != guest_id or pays[0][2] != 0.0:
		return "first death paid by the pot alone: %s" % str(pays)
	var pot_before: int = int(pays[0][1]) + state.gold  # The profile may have added gold.
	if pays[0][1] != RespawnCost.price(0, pot_before, rules):
		return "first death priced on the pot: %s of %d" % [str(pays[0]), pot_before]
	# Reset the scene: death number 0 again, a pot of 200.
	host._deaths = 0
	pays.clear()
	state.gold = 200
	crystal.set_damage_factor(0.5)
	var crystal_before: float = crystal.current_hp
	var guest_caster: AbilityCaster = casters[guest_hero]
	guest_caster.unlock(&"r")
	guest_caster.correct_cooldown(&"r", 0.0)
	var log_before: int = guest.count(&"respawn_paid")
	await _wait(1.5)  # The hit invulnerability of the first death is over.
	guest_hero.hurt(1000.0)
	await _wait(0.4)
	if state.gold != 160 or crystal.current_hp != crystal_before:
		return "pot pays 40, crystal untouched: gold %d crystal %f" % [state.gold, crystal.current_hp]
	if pays != [[guest_id, 40, 0.0]] or guest.last(&"respawn_paid") != [guest_id, 40, 0.0] or guest.count(&"respawn_paid") != log_before + 1:
		return "respawn_paid: %s / %s" % [str(pays), str(guest.last(&"respawn_paid"))]
	if guest_caster.cooldown_left(&"r") <= 0.0:
		return "the returning hero's abilities recharge"
	if guest_hero.is_dead():
		return "paid return revives"
	# Second death of the game (the host's hero): 35 % of 160.
	await _wait(1.5)
	host_hero.hurt(1000.0)
	await _wait(0.4)
	if state.gold != 104 or pays.back() != [1, 56, 0.0]:
		return "second death -56: gold %d %s" % [state.gold, str(pays.back())]
	if host.deaths() != 2:
		return "deaths counts two"
	# An empty pot: the crystal bleeds, at 0.5 HP per gold, the damage factor ignored.
	state.gold = 0
	await _wait(1.5)
	guest_hero.hurt(1000.0)
	await _wait(0.4)
	var expected: float = rules.respawn_min_gold * rules.crystal_hp_per_gold
	if pays.back() != [guest_id, 0, expected] or absf(crystal_before - crystal.current_hp - expected) > 0.001:
		return "empty pot: crystal pays %f (got %f)" % [expected, crystal_before - crystal.current_hp]
	# Pot 4 and crystal at 3 HP: the pot empties, the crystal falls once, nobody returns.
	state.gold = 4
	crystal.current_hp = 3.0
	state.wave_number = 4
	var destroyed: Array[int] = [0]
	crystal.destroyed.connect(func() -> void: destroyed[0] += 1)
	var respawns: int = guest.count(&"hero_respawned")
	var ends: int = guest.count(&"run_ended")
	await _wait(1.5)
	guest_hero.hurt(1000.0)
	await _wait(0.4)
	if state.gold != 0 or destroyed[0] != 1 or guest.count(&"run_ended") != ends + 1:
		return "defeat once: gold %d destroyed %d" % [state.gold, destroyed[0]]
	if guest.count(&"hero_respawned") != respawns or not guest_hero.is_dead():
		return "nobody returns after the defeat"
	# Two heroes down in the same frame, crystal at 6 HP, empty pot: the first pays 7.5 and loses; the
	# second does not return. (The run is declared open again for the case.)
	host._ended = false
	crystal.current_hp = 6.0
	state.gold = 0
	guest_hero.revive(1.0)
	host_hero.revive(1.0)
	await _wait(1.5)  # The hit invulnerability is over.
	respawns = guest.count(&"hero_respawned")
	ends = guest.count(&"run_ended")
	destroyed[0] = 0
	host_hero.hurt(1000.0)
	guest_hero.hurt(1000.0)
	await _wait(0.4)
	if destroyed[0] != 1 or guest.count(&"run_ended") != ends + 1:
		return "same-frame deaths: one defeat (%d)" % destroyed[0]
	if guest.count(&"hero_respawned") != respawns or not guest_hero.is_dead() or not host_hero.is_dead():
		return "same-frame deaths: nobody returns"
	return ""


## The wave won is announced once to the guests with the crystal's life ratio.
func _check_wave_won(host: CoopHost, guest: RecordingGuest, crystal: Crystal) -> String:
	crystal.max_hp = 100.0
	crystal.current_hp = 80.0
	var before: int = guest.count(&"wave_won")
	host.announce_wave_won(3)
	host.announce_wave_won(3)  # The same wave twice: once.
	await _wait(0.3)
	if guest.count(&"wave_won") != before + 1:
		return "wave_won sent once: %d -> %d" % [before, guest.count(&"wave_won")]
	var args: Array = guest.last(&"wave_won")
	if args.size() != 2 or int(args[0]) != 3 or absf(float(args[1]) - 0.8) > 0.001:
		return "wave_won args: %s" % str(args)
	host.announce_wave_won(4)
	await _wait(0.3)
	if guest.count(&"wave_won") != before + 2:
		return "wave_won for the next wave"
	return ""


## The guest's connection drops: its hero leaves the roster and is freed.
func _check_guest_leaves(host: CoopHost, roster: HeroRoster, guest_hero: Hero, guest_id: int, client: ENetMultiplayerPeer, state: GameState) -> String:
	# The guest's hero dies and the guest leaves in the same frame: the deferred return is not paid for.
	host._ended = false
	guest_hero.revive(1.0)
	state.gold = 200
	await _wait(1.5)  # The hit invulnerability is over.
	var deaths_before: int = host.deaths()
	host._on_peer_disconnected(guest_id)
	# The deferred return of the death runs while the freed hero is still valid (queued for deletion), as when the
	# death comes from a physics step: it must not pay.
	host._respawn(guest_hero, guest_id)
	await _wait(0.4)
	if state.gold != 200 or host.deaths() != deaths_before:
		return "a guest who left in the same frame as his death is not paid for: gold %d" % state.gold
	client.close()
	await _wait(0.5)
	if roster.all().size() != 1 or host.hero_of(guest_id) != null:
		return "guest hero removed from the roster on disconnect"
	if is_instance_valid(guest_hero) and not guest_hero.is_queued_for_deletion():
		return "guest hero freed on disconnect"
	return ""
