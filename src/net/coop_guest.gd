## The co-op guest side (étape 2a): no simulation. It feeds a [WorldView] with the host's
## snapshots and events, copies the shared state ([GameState], the crystal, the local hero's hit
## points) from them, draws the other players' and the towers' shots as visual bullets, and sends
## the local hero's position and aim to the host 30 times a second.
## The local hero moves by itself (immediate response); its hit points only come from the host.
## Named "CoopNet" like the host's node (see [CoopNetBase]).
class_name CoopGuest
extends CoopNetBase

## The run is over (the crystal fell). Relayed from the host's [code]run_ended[/code] event.
signal run_ended(victory: bool, wave_number: int)

## Seconds between two inputs sent to the host (30 per second).
const SEND_INTERVAL := 1.0 / 30.0
## Seconds between two `_guest_ready` calls while no snapshot has arrived (the host's node may
## not exist yet when the first one is sent).
const READY_RETRY_INTERVAL := 0.5
## Seconds between two `[coop] tick` log lines (read by the browser test).
const LOG_INTERVAL := 2.0
## Radius of the visual bullets when none was given to [method set_shots].
const DEFAULT_BULLET_RADIUS := 5.0

var _view: WorldView
var _hero: Hero
var _state: GameState
var _crystal: Crystal
var _local_peer_id: int = -1
var _bullets_parent: Node
var _arena_rect: Rect2
var _bullet_radius: float = DEFAULT_BULLET_RADIUS
var _since_send: float = 0.0
var _got_snapshot := false
var _since_ready := 0.0
var _since_log := 0.0


func _init() -> void:
	name = NODE_NAME


## Gives the guest what it displays and updates. [param local_peer_id] is this peer's id (default:
## the multiplayer unique id, read when needed). The hero is made visual-only for its shots.
func setup(world_view: WorldView, local_hero: Hero, state: GameState, crystal: Crystal, local_peer_id: int = -1) -> void:
	_view = world_view
	_hero = local_hero
	_state = state
	_crystal = crystal
	_local_peer_id = local_peer_id
	_hero.set_visual_only_shots(true)


## Where the visual bullets of the other players and of the towers are added, the arena they stop
## at and their radius. Without it, [code]shot[/code] events are ignored.
func set_shots(bullets_parent: Node, arena_rect: Rect2, bullet_radius: float) -> void:
	_bullets_parent = bullets_parent
	_arena_rect = arena_rect
	_bullet_radius = bullet_radius


## Tells the host the view is ready: it then resends the path, the towers and the coins and starts
## sending snapshots. The call is repeated every [constant READY_RETRY_INTERVAL] seconds until the
## first snapshot arrives, so the host's node may be created after the guest's.
## Does nothing without a connection to the host.
func announce_ready() -> void:
	_since_ready = 0.0
	if _connected():
		send_ready()


func _process(delta: float) -> void:
	if not _got_snapshot:
		_since_ready += delta
		if _since_ready >= READY_RETRY_INTERVAL:
			announce_ready()
	_since_log += delta
	if _since_log >= LOG_INTERVAL:
		_since_log = 0.0
		_log_tick()
	if not is_instance_valid(_hero) or not _connected():
		return
	_since_send += delta
	if _since_send < SEND_INTERVAL:
		return
	_since_send = 0.0
	send_input(_hero.global_position, _hero.input().aim_point(), _hero.move_direction() != Vector2.ZERO)


func _log_tick() -> void:
	if not is_instance_valid(_view) or _state == null:
		return
	var counts: Dictionary = _view.counts()
	print("[coop] tick heroes=%d enemies=%d coins=%d towers=%d phase=%d wave=%d" % [
		int(counts["heroes"]) + 1, int(counts["enemies"]), int(counts["coins"]),
		int(counts["towers"]), int(_state.phase), _state.wave_number])


func _connected() -> bool:
	return is_inside_tree() and multiplayer.multiplayer_peer != null and multiplayer.get_peers().has(1)


func _peer_id() -> int:
	if _local_peer_id >= 0:
		return _local_peer_id
	return multiplayer.get_unique_id()


## A snapshot arrived: it feeds the view and updates the state, the crystal and the local hero's hit points.
func _on_snapshot(data: Array) -> void:
	var snap: WorldSnapshot = WorldSnapshot.from_wire(data)
	if snap == null:
		return
	_got_snapshot = true
	if is_instance_valid(_view):
		_view.push_snapshot(snap, Time.get_ticks_msec())
	_apply_state(snap.state)
	_apply_crystal(snap.crystal)
	_apply_hero(snap.heroes)


## An event arrived: shots and the guest's own respawn are handled here, the end of the run is
## relayed, everything else goes to the view.
func _on_event(event_name: StringName, args: Array) -> void:
	match event_name:
		&"shot":
			_spawn_shot(args)
		&"hero_respawned":
			if args.size() >= 3 and int(args[0]) == _peer_id() and is_instance_valid(_hero):
				_hero.cancel_dash()
				_hero.set_remote_position(Vector2(float(args[1]), float(args[2])))
		&"run_ended":
			if args.size() >= 2:
				run_ended.emit(bool(args[0]), int(args[1]))
		_:
			if is_instance_valid(_view):
				_view.on_event(event_name, args)


func _apply_state(row: Array) -> void:
	if _state == null:
		return
	var phase: int = int(row[0])
	var wave: int = int(row[1])
	var gold: int = int(row[2])
	if phase < 0 or phase > GameState.Phase.PLACE:
		return
	# The wave counter reads « completed + 1 » outside COMBAT, so keep it consistent.
	_state.waves_completed = maxi(wave - 1, 0) if phase == GameState.Phase.COMBAT else maxi(wave, 0)
	if wave != _state.wave_number:
		_state.wave_number = wave
		_state.wave_changed.emit(wave)
	if gold > _state.gold:
		_state.add_gold(gold - _state.gold)
	elif gold < _state.gold:
		_state.spend_gold(_state.gold - gold)
	match phase:
		GameState.Phase.COMBAT:
			_state.begin_combat(wave)
		GameState.Phase.BUILD:
			_state.begin_build()
		GameState.Phase.CARD_CHOICE:
			_state.begin_card_choice()
		GameState.Phase.SPEC_CHOICE:
			_state.begin_spec_choice()
		GameState.Phase.MAP:
			_state.begin_map()
		GameState.Phase.PLACE:
			_state.begin_place()


func _apply_crystal(row: Array) -> void:
	if not is_instance_valid(_crystal):
		return
	_crystal.global_position = Vector2(float(row[0]), float(row[1]))
	var hp: float = float(row[2])
	var max_hp: float = float(row[3])
	if not is_equal_approx(hp, _crystal.current_hp) or not is_equal_approx(max_hp, _crystal.max_hp):
		_crystal.current_hp = hp
		_crystal.max_hp = max_hp
		_crystal.health_changed.emit(hp, max_hp)


func _apply_hero(rows: Array) -> void:
	if not is_instance_valid(_hero) or _hero.health() == null:
		return
	for row: Array in rows:
		if int(row[0]) != _peer_id():
			continue
		var health: HeroHealth = _hero.health()
		var hp: float = float(row[5])
		var max_hp: float = float(row[6])
		if not is_equal_approx(hp, health.current) or not is_equal_approx(max_hp, health.max_hp):
			health.current = hp
			health.max_hp = max_hp
			health.changed.emit(hp, max_hp)
		return


## [code]shot(peer_or_0, kind, x, y, dir_x, dir_y, speed, range, color)[/code]: a visual bullet,
## except for this guest's own shots (its hero already draws them).
func _spawn_shot(args: Array) -> void:
	if args.size() < 9 or _bullets_parent == null or not is_instance_valid(_bullets_parent):
		return
	if int(args[0]) == _peer_id():
		return
	var direction := Vector2(float(args[4]), float(args[5]))
	if direction.length_squared() < 0.0001 or not (args[8] is Color):
		return
	var bullet := HeroBullet.new()
	bullet.configure(0.0, float(args[6]), float(args[7]), _bullet_radius, direction.normalized(), _arena_rect)
	bullet.set_color(args[8])
	bullet.set_visual_only(true)
	_bullets_parent.add_child(bullet)
	bullet.global_position = Vector2(float(args[2]), float(args[3]))
