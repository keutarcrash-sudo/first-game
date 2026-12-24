## Check of CoopGuest and GuestBanner without a network: the reception methods are called
## directly with fabricated snapshots and events.
## Run with: godot --headless -s res://tests/unit/net/coop_guest_check.gd
## Prints "COOP GUEST OK" or "COOP GUEST FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const STATS_PATH := "res://assets/data/hero_stats.json"
const DEFENCE_PATH := "res://assets/data/defence_stats.json"
const PROCS_PATH := "res://assets/data/procs.json"
const LOCAL_PEER := 2
const OTHER_PEER := 3


## A target on the enemies layer that records any damage it receives.
class Dummy:
	extends StaticBody2D
	var hits: int = 0

	func take_damage(_amount: float) -> void:
		hits += 1


## Records the pickups it is asked to play.
class RecordingGoldFx:
	extends GoldPickupFx
	var played: Array = []

	func play(world_position: Vector2, amount: int) -> void:
		played.append([world_position, amount])


## Records the shakes it is asked to play.
class RecordingImpact:
	extends ImpactFeedback
	var shakes: Array[StringName] = []

	func shake(kind: StringName) -> void:
		shakes.append(kind)


func _init() -> void:
	_main()


func _main() -> void:
	var failed: String = await _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("COOP GUEST OK")
	else:
		print("COOP GUEST FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _snap(t: int, phase: int, wave: int, gold: int, crystal_hp: float, hero_hp: float) -> WorldSnapshot:
	var s := WorldSnapshot.new()
	s.t = t
	s.heroes = [[LOCAL_PEER, 10.0, 10.0, 50.0, 10.0, hero_hp, 100.0, 0]]
	s.enemies = []
	s.crystal = [300.0, 400.0, crystal_hp, 500.0]
	s.state = [phase, wave, gold]
	return s


func _run() -> String:
	await process_frame
	var stats: HeroStats = HeroStats.load_from_file(STATS_PATH)
	var defence: DefenceStats = DefenceStats.load_from_file(DEFENCE_PATH)
	var rules: ProcRules = ProcRules.load_from_file(PROCS_PATH)
	if stats == null or defence == null or rules == null:
		return "load data"
	var field := Rect2(Vector2.ZERO, stats.arena_size)
	var bullets := Node2D.new()
	root.add_child(bullets)
	var hero := Hero.new()
	root.add_child(hero)
	hero.setup(stats, field, bullets, rules)
	var crystal := Crystal.new()
	root.add_child(crystal)
	crystal.setup(defence, 0.0)
	var state := GameState.new(0)
	var view := WorldView.new()
	root.add_child(view)
	view.setup(null, {}, {}, {}, LOCAL_PEER)
	var guest := CoopGuest.new()
	root.add_child(guest)
	view.set_crystal(crystal)  # The view moves the crystal (interpolated); the guest only copies its HP.
	guest.setup(view, hero, state, crystal, LOCAL_PEER)
	guest.set_shots(bullets, field, stats.bullet_radius)
	if guest.name != CoopNetBase.NODE_NAME:
		return "node name"

	# A snapshot updates the state, the crystal and the local hero's hit points.
	guest._on_snapshot(_snap(1000, GameState.Phase.BUILD, 3, 120, 350.0, 40.0).to_wire())
	if state.phase != GameState.Phase.BUILD:
		return "phase copied"
	if state.wave_number != 3:
		return "wave copied"
	if state.gold != 120:
		return "gold copied"
	if not is_equal_approx(crystal.current_hp, 350.0) or not is_equal_approx(crystal.max_hp, 500.0):
		return "crystal hp copied"
	if crystal.global_position.distance_to(Vector2(300.0, 400.0)) > 0.01:
		return "crystal position copied"
	if not is_equal_approx(hero.health().current, 40.0) or not is_equal_approx(hero.health().max_hp, 100.0):
		return "hero hp copied"
	guest._on_snapshot(_snap(1100, GameState.Phase.COMBAT, 3, 90, 350.0, 40.0).to_wire())
	if state.gold != 90:
		return "gold decreases"
	if state.phase != GameState.Phase.COMBAT:
		return "phase to combat"
	# Before wave 1 the host counts no completed wave: the guest's HUD must read « 1/8 » like his.
	var opening: WorldSnapshot = _snap(1200, GameState.Phase.BUILD, 1, 90, 350.0, 40.0)
	opening.state = [GameState.Phase.BUILD, 1, 90, -1, 0]
	guest._on_snapshot(opening.to_wire())
	if state.waves_completed != 0:
		return "no wave completed before wave 1: %d" % state.waves_completed
	guest._on_snapshot(_snap(1300, GameState.Phase.COMBAT, 3, 90, 350.0, 40.0).to_wire())
	guest._on_snapshot([1, 2, 3])  # Malformed: ignored.
	if state.wave_number != 3:
		return "malformed ignored"

	# The banner: visible on the map, hidden in combat and build.
	var banner := GuestBanner.new()
	root.add_child(banner)
	banner.setup(state)
	if banner.visible:
		return "banner hidden in combat"
	state.begin_map()
	if not banner.visible:
		return "banner visible on map"
	state.begin_build()
	if banner.visible:
		return "banner hidden in build"
	state.begin_card_choice()
	if not banner.visible or banner.shown_text() != GuestBanner.TEXT:
		return "banner visible in card choice with the usual text"
	state.begin_map()
	if banner.shown_text() != "L'hôte choisit la suite…":
		return "banner on the map: %s" % banner.shown_text()
	state.begin_place()
	if not banner.visible or banner.shown_text() != GuestBanner.HOST_CHOOSES_TEXT:
		return "banner in a place"
	banner.set_screen_open(true)
	if banner.visible:
		return "banner hidden while the guest's own treasure screen is open"
	banner.set_waiting(true)
	if not banner.visible or banner.shown_text() != GuestBanner.WAITING_TEXT:
		return "waiting wins over the open screen"
	banner.set_waiting(false)
	banner.set_screen_open(false)
	if not banner.visible or banner.shown_text() != GuestBanner.HOST_CHOOSES_TEXT:
		return "banner back once the screen is closed"
	state.begin_build()

	# The treasure of the guest: the offer fills its screen, a pick is sent, the host's item_taken gives it.
	var rarities: CardRarities = CardRarities.load_from_file("res://assets/data/card_rarities.json")
	var specs: SpecializationCatalog = SpecializationCatalog.load_from_file("res://assets/data/specializations.json", rules)
	var abilities: AbilityCatalog = AbilityCatalog.load_from_file("res://assets/data/abilities.json", specs)
	var items: ItemCatalog = ItemCatalog.load_from_file("res://assets/data/items.json", rarities, specs, rules, abilities)
	var towers: TowerStats = TowerStats.load_from_file("res://assets/data/towers.json")
	var cards: CardCatalog = CardCatalog.load_from_file("res://assets/data/cards.json", rules, specs, rarities, abilities, towers)
	if items == null or cards == null:
		return "load catalogs"
	var treasure := TreasureScreen.new()
	root.add_child(treasure)
	treasure.setup(rarities)
	guest.set_banner(banner)
	guest.set_treasure_screen(treasure, items, cards)
	var received: Array[String] = []
	guest.item_received.connect(func(item: ItemDef) -> void: received.append(item.id))
	state.begin_map()
	state.begin_place()
	var two: Array = [items.all()[0].id, items.all()[1].id]
	guest._on_event(&"treasure_offered", [two, ""])
	if not treasure.visible or banner.visible:
		return "the offer opens the treasure screen and hides the banner"
	guest._on_event(&"item_taken", [OTHER_PEER, two[0]])
	if not treasure.visible or not received.is_empty():
		return "the item of another player changes nothing here"
	guest._on_event(&"item_taken", [LOCAL_PEER, two[1]])
	if treasure.visible or received != [two[1]] or not banner.visible:
		return "item_taken gives the item and closes the screen: %s" % str(received)
	guest._on_event(&"treasure_offered", [[], ""])
	if treasure.visible:
		return "an empty offer opens nothing"
	guest._on_event(&"treasure_offered", [two, ""])
	state.begin_build()
	if treasure.visible:
		return "the treasure screen closes when the place ends"

	# A shot of another player: a visual bullet that never hurts an enemy on its way.
	var dummy := Dummy.new()
	dummy.collision_layer = HeroBullet.ENEMY_LAYER
	dummy.collision_mask = 0
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 20.0
	shape.shape = circle
	dummy.add_child(shape)
	root.add_child(dummy)
	dummy.global_position = Vector2(400.0, 300.0)
	guest._on_event(&"shot", [OTHER_PEER, "bullet", 300.0, 300.0, 1.0, 0.0, 600.0, 400.0, Color.RED])
	if bullets.get_child_count() != 1:
		return "visual bullet created"
	var bullet: HeroBullet = bullets.get_child(0) as HeroBullet
	if bullet == null:
		return "bullet type"
	for i: int in 30:
		await physics_frame
	if dummy.hits != 0:
		return "visual bullet hurt an enemy"
	if bullet.global_position.x <= 310.0:
		return "visual bullet moves"
	# Its own shot is not drawn twice (the local hero draws it).
	var before: int = bullets.get_child_count()
	guest._on_event(&"shot", [LOCAL_PEER, "bullet", 300.0, 300.0, 1.0, 0.0, 600.0, 400.0, Color.RED])
	if bullets.get_child_count() != before:
		return "own shot ignored"
	# A normal bullet in the same place does hurt (the dummy is a valid target).
	var real := HeroBullet.new()
	real.configure(1.0, 600.0, 400.0, 5.0, Vector2.RIGHT, field)
	bullets.add_child(real)
	real.global_position = Vector2(300.0, 300.0)
	for i: int in 30:
		await physics_frame
	if dummy.hits == 0:
		return "control: a real bullet hurts"

	# The local hero's own shots are visual only after set_visual_only_shots.
	hero.set_visual_only_shots(true)
	for child: Node in bullets.get_children():
		child.queue_free()
	await process_frame
	var spec_catalog: SpecializationCatalog = SpecializationCatalog.load_from_file("res://assets/data/specializations.json", rules)
	if spec_catalog == null or spec_catalog.specs.is_empty():
		return "load specs"
	hero.equip(spec_catalog.specs[0], PlayerModifiers.new(rules), RandomNumberGenerator.new())
	hero.global_position = Vector2(300.0, 300.0)
	dummy.hits = 0
	for i: int in 60:
		await physics_frame
	if bullets.get_child_count() == 0:
		return "hero fired visual shots"
	if dummy.hits != 0:
		return "own visual shots never hurt"

	# hero_respawned for the local peer moves the local hero; for another peer, nothing.
	guest._on_event(&"hero_respawned", [OTHER_PEER, 700.0, 700.0])
	var other_before: Vector2 = hero.global_position
	guest._on_event(&"hero_respawned", [OTHER_PEER, 900.0, 900.0])
	if hero.global_position != other_before:
		return "respawn of another ignored"
	guest._on_event(&"hero_respawned", [LOCAL_PEER, 800.0, 600.0])
	if hero.global_position.distance_to(Vector2(800.0, 600.0)) > 1.0:
		return "own respawn teleports"

	# respawn_paid: the banner text on every screen, with the crystal part only when it paid.
	var banners: Array[String] = []
	guest.respawn_announced.connect(func(text: String) -> void: banners.append(text))
	guest.set_players([{"peer_id": OTHER_PEER, "name": "Zoé"}] as Array[Dictionary])
	guest._on_event(&"respawn_paid", [OTHER_PEER, 40, 0.0])
	guest._on_event(&"respawn_paid", [OTHER_PEER, 12, 7.5])
	guest._on_event(&"respawn_paid", [OTHER_PEER])  # Malformed: ignored.
	if banners != ["Zoé revient : −40 or", "Zoé revient : −12 or · −8 PV cristal"]:
		return "respawn banners: %s" % str(banners)

	# A local hero at 0 HP in a snapshot dies on the guest: death clip, no input, no shot, until hero_respawned.
	guest._on_snapshot(_snap(1200, GameState.Phase.COMBAT, 3, 90, 350.0, 0.0).to_wire())
	if not hero.is_dead():
		return "guest hero dies at 0 HP"
	if guest.input_allowed():
		return "no input sent while dead"
	for child: Node in bullets.get_children():
		child.queue_free()
	await process_frame
	for i: int in 60:
		await physics_frame
	if bullets.get_child_count() != 0:
		return "no shot while dead"
	guest._on_snapshot(_snap(1250, GameState.Phase.COMBAT, 3, 90, 350.0, 0.0).to_wire())  # Again: still just dead.
	guest._on_event(&"hero_respawned", [LOCAL_PEER, 800.0, 600.0])
	if hero.is_dead() or not guest.input_allowed():
		return "alive and input restored after hero_respawned"
	guest._on_snapshot(_snap(1300, GameState.Phase.COMBAT, 3, 90, 350.0, 50.0).to_wire())
	for i: int in 60:
		await physics_frame
	if bullets.get_child_count() == 0:
		return "shots restored after hero_respawned"

	# run_ended is relayed.
	var result: Array = []
	guest.run_ended.connect(func(victory: bool, wave: int) -> void: result.assign([victory, wave]))
	guest._on_event(&"run_ended", [false, 5])
	if result != [false, 5]:
		return "run_ended relayed"
	var feedback: String = await _check_feedback()
	if not feedback.is_empty():
		return feedback
	var crystals: String = await _check_crystals()
	if not crystals.is_empty():
		return crystals
	return await _check_link()


## wave_won is relayed; a card offer received during the crystal banner opens only after it.
func _check_crystals() -> String:
	var stats: HeroStats = HeroStats.load_from_file(STATS_PATH)
	var rules: ProcRules = ProcRules.load_from_file(PROCS_PATH)
	var bullets := Node2D.new()
	root.add_child(bullets)
	var hero := Hero.new()
	root.add_child(hero)
	hero.setup(stats, Rect2(Vector2.ZERO, stats.arena_size), bullets, rules)
	var crystal := Crystal.new()
	root.add_child(crystal)
	crystal.setup(DefenceStats.load_from_file(DEFENCE_PATH), 0.0)
	var state := GameState.new(0)
	var view := WorldView.new()
	root.add_child(view)
	view.setup(null, {}, {}, {}, LOCAL_PEER)
	var guest := CoopGuest.new()
	root.add_child(guest)
	guest.setup(view, hero, state, crystal, LOCAL_PEER)
	var got: Array = []
	guest.wave_won_received.connect(func(wave: int, ratio: float) -> void: got.append([wave, ratio]))
	guest._on_event(&"wave_won", [3, 0.8])
	if got != [[3, 0.8]]:
		return "wave_won relayed: %s" % str(got)
	var screen := CardChoiceScreen.new()
	root.add_child(screen)
	var rarities: CardRarities = CardRarities.load_from_file("res://assets/data/card_rarities.json")
	var specs: SpecializationCatalog = SpecializationCatalog.load_from_file("res://assets/data/specializations.json", rules)
	var abilities: AbilityCatalog = AbilityCatalog.load_from_file("res://assets/data/abilities.json", specs)
	var towers: TowerStats = TowerStats.load_from_file("res://assets/data/towers.json")
	var cards: CardCatalog = CardCatalog.load_from_file("res://assets/data/cards.json", rules, specs, rarities, abilities, towers)
	if cards == null:
		return "crystals: cards"
	screen.setup(rarities, abilities, rules)
	guest.set_card_screen(screen, cards)
	guest.set_offer_delay(0.3)
	guest._on_event(&"wave_won", [4, 1.0])
	var ids: Array = ["canon_rapide"]
	guest._on_event(&"cards_offered", [ids, 5, true])
	if screen.visible:
		return "offer held while the banner is up"
	await create_timer(0.6).timeout
	if not screen.visible:
		return "offer shown after the banner"
	screen.visible = false
	guest._on_event(&"cards_offered", [ids, 5, true])  # No wave_won just now: shown at once.
	if not screen.visible:
		return "offer without banner shown at once"
	return ""


## The link watch with an injected clock: banner, resync after a gap, rate limit, host silence.
func _check_link() -> String:
	var stats: HeroStats = HeroStats.load_from_file(STATS_PATH)
	var rules: ProcRules = ProcRules.load_from_file(PROCS_PATH)
	var field := Rect2(Vector2.ZERO, stats.arena_size)
	var bullets := Node2D.new()
	root.add_child(bullets)
	var hero := Hero.new()
	root.add_child(hero)
	hero.setup(stats, field, bullets, rules)
	var crystal := Crystal.new()
	root.add_child(crystal)
	crystal.setup(DefenceStats.load_from_file(DEFENCE_PATH), 0.0)
	var state := GameState.new(0)
	state.begin_build()
	var view := WorldView.new()
	root.add_child(view)
	view.setup(null, {}, {}, {}, LOCAL_PEER)
	var banner := GuestBanner.new()
	root.add_child(banner)
	banner.setup(state)
	var clock: Array[int] = [1000]
	var guest := CoopGuest.new()
	guest.set_clock(func() -> int: return clock[0])
	root.add_child(guest)
	guest.setup(view, hero, state, crystal, LOCAL_PEER)
	guest.set_banner(banner)
	guest.set_shots(bullets, field, stats.bullet_radius)
	var silent: Array[int] = [0]
	guest.host_silent.connect(func() -> void: silent[0] += 1)

	# No snapshot yet: the banner shows after 1.5 s of silence, and not before.
	clock[0] = 2400
	guest.check_link(clock[0])
	if banner.is_connecting() or banner.visible:
		return "no banner before 1.5 s"
	clock[0] = 2600
	guest.check_link(clock[0])
	if not banner.is_connecting() or not banner.visible or banner.shown_text() != GuestBanner.CONNECTING_TEXT:
		return "banner after 1.5 s without snapshot"
	# The first snapshot hides it, with no resync (nothing was lost yet).
	guest._on_snapshot(_snap(100, GameState.Phase.BUILD, 1, 0, 100.0, 100.0).to_wire())
	if banner.is_connecting() or banner.visible:
		return "banner hidden by a snapshot"
	if guest.resync_count() != 0:
		return "no resync on the first snapshot"
	# A normal pace never resyncs; a coin is shown.
	clock[0] = 3000
	guest._on_snapshot(_snap(150, GameState.Phase.BUILD, 1, 0, 100.0, 100.0).to_wire())
	view.on_event(&"coin_dropped", [1, 5.0, 5.0, 1])
	view.on_event(&"tower_placed", [2, "arrow", 5.0, 5.0, 1])
	if guest.resync_count() != 0:
		return "no resync at a normal pace"
	# A 2 s gap clears what the events built, drops the visual shots and asks for the world again.
	guest._on_event(&"shot", [OTHER_PEER, "bullet", 300.0, 300.0, 1.0, 0.0, 600.0, 400.0, Color.RED])
	var shots_before: int = bullets.get_child_count()
	clock[0] = 5000
	guest._on_snapshot(_snap(200, GameState.Phase.BUILD, 1, 0, 100.0, 100.0).to_wire())
	if guest.resync_count() != 1:
		return "resync after a 2 s gap (got %d)" % guest.resync_count()
	if view.counts()["coins"] != 0 or view.counts()["towers"] != 0:
		return "views cleared by the resync"
	await process_frame
	if bullets.get_child_count() >= shots_before:
		return "visual bullets cleared by the resync"
	# Rate limit: no second request within a second.
	guest._resync(5500)
	if guest.resync_count() != 1:
		return "resync rate limited"
	guest._resync(6100)
	if guest.resync_count() != 2:
		return "resync allowed again after a second"
	# A frozen frame (hidden tab) is a gap too.
	clock[0] = 8000
	guest._on_snapshot(_snap(250, GameState.Phase.BUILD, 1, 0, 100.0, 100.0).to_wire())  # gap 3 s: 3rd resync
	if guest.resync_count() != 3:
		return "third resync"
	clock[0] = 8100
	guest._process(0.016)
	clock[0] = 9400  # 1.3 s without a frame
	guest._process(0.016)
	if guest.resync_count() != 4:
		return "frame gap resync (got %d)" % guest.resync_count()
	# The host's own silence only counts from the guest's running time: no host_silent yet.
	if silent[0] != 0:
		return "host_silent not emitted after a frame gap"
	# Long silence ends with host_silent, once.
	guest._on_snapshot(_snap(300, GameState.Phase.BUILD, 1, 0, 100.0, 100.0).to_wire())
	var last: int = clock[0]
	guest.check_link(last + 14000)
	if silent[0] != 0:
		return "host_silent not before 15 s"
	guest.check_link(last + 16000)
	guest.check_link(last + 17000)
	if silent[0] != 1:
		return "host_silent once after 15 s (got %d)" % silent[0]
	return ""


## Hits, deaths and pickups of the effects batch (coop 2b, task 7).
func _check_feedback() -> String:
	var stats: HeroStats = HeroStats.load_from_file(STATS_PATH)
	var rules: ProcRules = ProcRules.load_from_file(PROCS_PATH)
	var field := Rect2(Vector2.ZERO, stats.arena_size)
	var bullets := Node2D.new()
	root.add_child(bullets)
	var hero := Hero.new()
	root.add_child(hero)
	hero.setup(stats, field, bullets, rules)
	var crystal := Crystal.new()
	root.add_child(crystal)
	crystal.setup(DefenceStats.load_from_file(DEFENCE_PATH), 0.0)
	var state := GameState.new(0)
	var sheet: SpriteSheet = SpriteSheet.load_from_dir("res://assets/sprites/goblin")
	if sheet == null:
		return "feedback: sheet"
	var view := WorldView.new()
	root.add_child(view)
	view.setup(null, {7: {"sheet": sheet, "height": 64.0}}.merged({}), {}, {}, LOCAL_PEER)
	var guest := CoopGuest.new()
	root.add_child(guest)
	guest.setup(view, hero, state, crystal, LOCAL_PEER)
	var model: DamageNumberModel = DamageNumberModel.load_from_file("res://assets/data/damage_numbers.json")
	var numbers := DamageNumbers.new()
	root.add_child(numbers)
	numbers.setup(model, state)
	var gold_fx := RecordingGoldFx.new()
	root.add_child(gold_fx)
	var impact := RecordingImpact.new()
	root.add_child(impact)
	guest.set_feedback(numbers, gold_fx, impact)
	var snap := _snap(2000, GameState.Phase.COMBAT, 3, 90, 350.0, 50.0)
	snap.enemies = [[7, 7, 200.0, 220.0, 1.0, 0]]
	guest._on_snapshot(snap.to_wire())
	if not view.has_enemy(7):
		return "feedback: enemy shown"
	var batch_t: int = 2000
	var header: Array = [&"t", [batch_t]]

	# A hit: a critical number of 12 above the enemy, and its hit pose.
	guest._on_fx([header, [&"hit", [7, 12.0, &"hero", true]]])
	var shown: Array[Dictionary] = model.numbers()
	if shown.size() != 1 or shown[0]["text"] != "12!":
		return "feedback: critical 12 shown"
	if (shown[0]["position"] as Vector2).y >= 220.0:
		return "feedback: number above the enemy"
	if not (view._enemies[7] as EnemyView).is_hit_posing():
		return "feedback: hit pose"
	# A hit on an unknown enemy is ignored.
	guest._on_fx([header, [&"hit", [99, 5.0, &"hero", false]]])
	if model.numbers().size() != 1:
		return "feedback: unknown enemy hit ignored"

	# A heavy death: a DeathEffect at its position, a shake, the view gone at once.
	var effects_before: int = _count_death_effects(view)
	guest._on_fx([header, [&"enemy_died", [7, 210.0, 230.0, 7, true, 0.5]]])
	if _count_death_effects(view) != effects_before + 1:
		return "feedback: death effect"
	for child: Node in view.get_children():
		if child is DeathEffect and (child as DeathEffect).position != Vector2(210.0, 230.0):
			return "feedback: death effect position"
	if guest.shake_count() != 1 or impact.shakes != [&"small"]:
		return "feedback: heavy shake"
	if view.has_enemy(7):
		return "feedback: view removed at once"
	guest._on_fx([header, [&"enemy_died", [8, 10.0, 10.0, 7, false, 0.0]]])
	if guest.shake_count() != 1:
		return "feedback: light death does not shake"

	# A pickup.
	guest._on_fx([header, [&"coin_picked", [300.0, 310.0, 5]]])
	if gold_fx.played != [[Vector2(300.0, 310.0), 5]]:
		return "feedback: gold pickup"
	return ""


func _count_death_effects(view: Node) -> int:
	var count := 0
	for child: Node in view.get_children():
		if child is DeathEffect:
			count += 1
	return count
