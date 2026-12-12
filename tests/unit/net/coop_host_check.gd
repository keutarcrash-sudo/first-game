## Integration check for CoopHost: host + guest in one SceneTree over ENet on 127.0.0.1.
## Run with: godot --headless -s res://tests/unit/net/coop_host_check.gd
## Prints "COOP HOST OK" or "COOP HOST FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const STATS_PATH := "res://assets/data/hero_stats.json"
const DEFENCE_PATH := "res://assets/data/defence_stats.json"
const PROCS_PATH := "res://assets/data/procs.json"
const CRYSTAL_AT := Vector2(100.0, 100.0)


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


func _init() -> void:
	_main()


func _main() -> void:
	var failed: String = await _run()
	if failed.is_empty():
		print("COOP HOST OK")
	else:
		print("COOP HOST FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _make_hero(_spec_id: String = "") -> Hero:
	var hero := Hero.new()
	_bullets.get_parent().add_child(hero)
	hero.setup(_stats, _field, _bullets, _rules)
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
	var players: Array[Dictionary] = [{"peer_id": 1, "spec_id": "archer"}, {"peer_id": guest_id, "spec_id": "archer"}]
	var deaths: Array[int] = []
	host.guest_hero_died.connect(func(peer: int) -> void: deaths.append(peer))
	host.setup({
		"roster": roster, "crystal": crystal, "state": state, "gold_field": gold_field,
		"hero_factory": _make_hero, "enemies_parent": enemies, "towers_parent": towers,
		"hazards": hazards, "bullets_parent": _bullets,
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
	guest.send_ready()
	guest.send_ready()
	await _wait(0.1)
	guest.send_ready()
	await _wait(0.2)
	if guest.count(&"path_set") != 1:
		return "ready honoured once: path_set x%d" % guest.count(&"path_set")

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

	# A position outside the playfield is clamped.
	await _wait(1.0)
	guest.send_input(Vector2(-500.0, step.y), Vector2.ZERO, false)
	await _wait(0.3)
	var clamped: Vector2 = guest_hero.global_position
	if clamped.x < 0.0 or clamped.x > _stats.hero_radius + 0.5:
		return "pos clamped into the field: %s" % str(clamped)

	# A 2000 px jump is ignored.
	guest.send_input(clamped + Vector2(2000.0, 0.0), Vector2.ZERO, false)
	await _wait(0.3)
	if guest_hero.global_position.distance_to(clamped) > 0.5:
		return "2000 px jump ignored: %s" % str(guest_hero.global_position)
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
	if deaths != [guest_id] or guest.count(&"hero_respawned") != 1:
		return "guest_hero_died / hero_respawned: %s" % str(deaths)
	if guest.count(&"run_ended") != 0:
		return "a hero death does not end the run"

	# The crystal falling ends the run.
	crystal.take_damage(1000000.0)
	await _wait(0.3)
	var ended: Array = guest.last(&"run_ended")
	if ended != [false, state.wave_number]:
		return "run_ended: %s" % str(ended)
	return await _check_guest_leaves(host, roster, guest_hero, guest_id, client)


## The guest's connection drops: its hero leaves the roster and is freed.
func _check_guest_leaves(host: CoopHost, roster: HeroRoster, guest_hero: Hero, guest_id: int, client: ENetMultiplayerPeer) -> String:
	client.close()
	await _wait(0.5)
	if roster.all().size() != 1 or host.hero_of(guest_id) != null:
		return "guest hero removed from the roster on disconnect"
	if is_instance_valid(guest_hero) and not guest_hero.is_queued_for_deletion():
		return "guest hero freed on disconnect"
	return ""
