## The host side of a co-op game (coop 2a). Node named "CoopNet" (same path as the guest's
## CoopGuest, see [CoopNetBase]). The host runs the real game; this node
##  - adds one [Hero] per guest, driven by the position the guest reports (validated here),
##  - sends a [WorldSnapshot] 20 times a second (unreliable) and the events the guests need
##    (reliable): coins, towers, announced zones, path, end of the run; shots go on their own
##    unreliable RPC; a guest that lost the stream can ask for a resync,
##  - applies the provisional coop death rule: a hero at 0 HP comes back at the crystal with
##    half its HP; only the crystal falling ends the game.
## Nothing here runs in solo: main.gd only creates this node for a co-op game.
##
## Ids: enemies, towers and zones get a [NetIds] id (meta `net_id`); coins use the id of
## [GoldField]. The enemy `type_id` of the snapshot is the index of the enemy's type in
## [method EnemyTypes.all] (0 when unknown).
class_name CoopHost
extends CoopNetBase

## Démocrachie: a BUILD screen opened for plans; [param offer] is the [code]plan_open[/code]
## arguments sent to the guests ([method PlanBox.args]).
signal plan_opened(offer: Array)

## Emitted when the hero of guest [param peer_id] reached 0 HP (it respawns right after).
signal guest_hero_died(peer_id: int)

## Emitted when the hero of [param peer_id] (the host's own included) came back at the crystal and
## the team paid for it: [param gold] from the pot and [param crystal_hp] hit points of the crystal.
signal respawn_paid(peer_id: int, gold: int, crystal_hp: float)

## Emitted once when the countdown of the decision screen [param kind] reaches zero: the caller
## applies that screen's default choice.
signal countdown_expired(kind: StringName)

## Emitted when every player said « Prêt » on the decision screen [param kind] (countdown off): the
## caller applies that screen's default choice.
signal all_ready(kind: StringName)

## Démocrachie: the votes of the open screen [param kind] changed; [param tally] is
## [code]{option: [peer_id, ...]}[/code].
signal votes_changed(kind: StringName, tally: Dictionary)

## Emitted once when every awaited player has chosen his card (or was decided for, or left).
signal card_round_done

## Emitted when the host's own choice was not made in time: [param card_id] is the first card of
## his offer, the caller applies it and closes his screen.
signal host_choice_expired(card_id: String)

## Emitted once when every awaited player has taken his treasure (or was decided for, or left).
signal treasure_round_done

## Emitted when the host's own treasure pick was not made in time: [param id] is the first of his
## offer (an item id, or the plan's), the caller applies it and closes his screen.
signal host_treasure_expired(id: String)

## Emitted when the treasure of guest [param peer_id] had nothing to offer and [param gold] went to
## the pot instead (the caller shows the banner).
signal treasure_fallback(peer_id: int, gold: int)

## Emitted after a reroll of a guest: the pot changed, so the host's own reroll button must be
## refreshed (the other guests are told here).
signal pot_spent_in_round

## Emitted each time the awaited players change; [param pending] are their peer ids (1 = the host).
signal card_round_waiting(pending: Array[int])

## Emitted when guest [param hero] left the game (before it is freed): its caster can go too.
signal guest_left(hero: Hero)

## Seconds between two snapshots (20 per second).
const SNAPSHOT_INTERVAL := 0.05
## A guest may move at most its speed times this, over the elapsed time.
const SPEED_TOLERANCE := 1.5
## The elapsed time used to validate a step is never smaller than this (network jitter).
const MIN_ELAPSED := 0.1
## ... and never larger than this: after a long silence a guest would otherwise be allowed a huge
## jump.
const MAX_ELAPSED := 1.0
## Minimum milliseconds between two resyncs of the same guest.
const RESYNC_MIN_MS := 1000
## Minimum milliseconds between two position corrections sent to the same guest.
const CORRECTION_MIN_MS := 250
## A guest's cast is accepted when its cooldown has at most this many seconds left (latency, and the
## host's game clock running slower than real time during hit-stops or low fps). The earliness is
## charged back onto the next cooldown, so the average period never drops below the real cooldown.
const CAST_COOLDOWN_TOLERANCE := 0.5
## After a cast that makes a guest hero roll, its steps are checked against the roll's speed for
## this many milliseconds (the guest's roll started a little before the host heard of it).
const ROLL_GRACE_MS := 400
## Share of its HP a hero gets back when it respawns.
const RESPAWN_FRACTION := 0.5
## Gap below the crystal where a hero respawns, added to the two radii.
const RESPAWN_GAP := 10.0
## Seconds between two `[coop] tick` log lines (read by the browser test).
const LOG_INTERVAL := 2.0
## Minimum milliseconds between two `map_hover` events (10 per second).
const MAP_HOVER_MIN_MS := 100
## Most entries (other than hits) of one effects batch.
const MAX_FX_ENTRIES := 256
## Milliseconds between two repeats of a lasting tower state (a lost packet shows again).
const TOWER_FX_REPEAT_MS := 1000
## Tolerance on a tower's life fraction before a change is announced.
const TOWER_HP_STEP := 0.01

var _caster_for: Callable = Callable()  # Callable(hero: Hero) -> AbilityCaster (the guests' casters)
var _roster: HeroRoster
var _crystal: Crystal
var _last_wave_won := 0  # Last wave announced by announce_wave_won.
var _state: GameState
var _gold_field: GoldField
var _hero_factory: Callable
var _enemy_types: EnemyTypes
var _web: SkillWeb
var _enemies_parent: Node
var _towers_parent: Node
var _hazards_parent: Node
var _bullets_parent: Node
var _ids := NetIds.new()
var _guests: Dictionary = {}  # peer_id -> {hero, input, last_ms, last_pos, moving, fresh, ready}
var _hero_peers: Dictionary = {}  # Hero -> peer_id (the host's own hero included)
var _coins: Dictionary = {}  # coin id -> [x, y, amount]
var _towers: Dictionary = {}  # net id -> Tower
var _tower_sent: Dictionary = {}  # net id -> [level, hp_step, wrecked]
var _zones: Dictionary = {}  # net id -> [x, y, radius, duration, follow_id, started_ms] while announced
var _type_index: Dictionary = {}  # type id (String) -> int
var _last_path: PackedVector2Array = PackedVector2Array()
var _last_snapshot_ms: int = -1
var _log_elapsed := 0.0
var _ended := false
var _rules: CoopRules  # Prices and waits of the co-op (optional: without it a return is free).
var _countdown := PhaseCountdown.new()
var _countdown_rules: CoopRules
var _countdown_enabled := false
var _countdown_label: CountdownLabel  # The host's own number (optional).
var _map_args: Array = []  # The `map_shown` arguments while the map is open, [] otherwise.
var _hover_wanted := -1  # Place the host hovers on that map (-1: none).
var _hover_sent := -1  # Last value sent to the guests.
var _hover_ms: int = -MAP_HOVER_MIN_MS
var _ready_board := ReadyBoard.new()
var _ready_kind: StringName = &""  # The screen awaiting « Prêt », empty: none.
var _ready_seq := 0  # Number of the latest decision screen: a guest's « Prêt » or vote carries it.
var _ready_phase := -1  # [enum GameState.Phase] of that screen.
var _ready_button: ReadyButton  # The host's own button (optional).
var _democracy := false  # Mode Démocrachie: the decision screens are voted.
var _vote := SingleVote.new()
var _vote_kind: StringName = &""  # The open vote (&"map", &"rest" or &"shop"), empty: none.
var _rest_args: Array = []  # The `rest_shown` arguments while the rest is open, [] otherwise.
var _shop_args: Array = []  # The `shop_shown` arguments while the voted shop is open, [] otherwise.
var _ballots := BallotBox.new()  # The shop's vote.
var _plan_box := PlanBox.new()  # Démocrachie: the tower plans of the BUILD screen.
var _plans_offered := false  # The world gave a reserve, the modifiers and the tower values.
var _team_modifiers: PlayerModifiers  # The host's: what the team owns (towers are shared).
var _tower_stats: TowerStats
var _host_evolution_status: Callable  # Callable(TowerRecord) -> StringName, with the host's hero.
var _deaths := 0  # Deaths of the game so far (the whole team), the index into the price fractions.
var _names: Dictionary = {}  # peer_id -> pseudo
var _result_victory := false
var _result_wave := 0
var _clock: Callable = Callable()
var _main: Node  # The enemies' parent: its direct children (PopBurst, ice hops) are forwarded too.
var _placer: TowerPlacer  # Source of the links between towers (optional).
var _links_sent: Array = []  # Last [id, id] pairs announced with links_set.
var _tower_fx_sent: Dictionary = {}  # net id -> [last state sent, msec of that send].
var _card_pool_factory: Callable = Callable()  # Callable(hero, spec_id, progress: SaveProgress) -> CardPool
var _unlock_card: Callable = Callable()  # Callable(hero) -> CardDef: « Nouvelle compétence » when due, else null.
var _apply_card: Callable = Callable()  # Callable(hero, card): applies a card taken by a guest.
var _item_pool_factory: Callable = Callable()  # Callable(hero, spec_id) -> ItemPool
var _treasure_offer: Callable = Callable()  # Callable(hero, ItemPool, CardPool) -> {items: Array[ItemDef], plan: CardDef or null}
var _apply_item: Callable = Callable()  # Callable(hero, item): applies an item taken by a guest.
var _treasure_fallback_gold := 0
var _round_kind: StringName = &"card"  # What the round waits for: &"card" or &"treasure".
var _round := ChoiceRound.new()  # The wait for the choices of the players (cards, then treasure).
var _round_active := false
var _round_deadline_ms := 0
var _host_offer: Array[CardDef] = []  # What the host's own screen shows.
var _fx_batch: Array = []  # [kind, args] queued for the next snapshot (see queue_fx).
var _designator: TargetDesignator  # Holds the designated enemy, the host's and the guests' alike (optional).
var _team_colors: PackedColorArray = PackedColorArray()  # Colour of the rank-n player (peers sorted).
var _ranks: Array[int] = []  # The lobby's peer ids, sorted.
var _spec_ids: Dictionary = {}  # peer_id -> specialization id
var _item_catalog: ItemCatalog  # The shop's items (optional).
var _shop_price: Callable = Callable()  # Callable(item: ItemDef) -> int, what the shop charges.
var _tags: Dictionary = {}  # peer_id -> NameTag above that guest hero.
var _fx_sent := 0  # Effect entries (hits excluded) sent since the start, for the `fx=` log field.
var _hits_sent := 0  # Hit entries sent since the start (`hits=`).
var _casts_ok := 0  # Guest casts accepted since the start (`casts=`).
var _fx_hits: Array = []  # Raw [enemy_id, amount, source, crit], folded at send time.


## Wires the host to the running game. [param world] keys: [code]roster[/code] ([HeroRoster]),
## [code]crystal[/code], [code]state[/code] ([GameState]), [code]gold_field[/code],
## [code]hero_factory[/code] (Callable(spec_id: String) -> [Hero] already set up, equipped and in the
## tree; null skips that guest), [code]enemies_parent[/code], [code]towers_parent[/code],
## [code]hazards[/code] and [code]bullets_parent[/code] (the nodes whose children are watched),
## [code]enemy_types[/code] ([EnemyTypes], optional), [code]web[/code] ([SkillWeb], optional: without
## it the guests' profiles are ignored). [code]spawner[/code] and [code]placer[/code]
## are accepted for later steps. Démocrachie's tower plans also need [code]reserve[/code]
## ([TowerReserve]), [code]modifiers[/code] ([PlayerModifiers]), [code]tower_stats[/code] ([TowerStats])
## and [code]evolution_status[/code] (Callable(record) -> StringName, optional). [param players] are [method LobbyState.players] entries
## ({peer_id, spec_id, ...}); every peer other than 1 gets a hero.
func setup(world: Dictionary, players: Array[Dictionary]) -> void:
	name = NODE_NAME
	_roster = world["roster"]
	_crystal = world["crystal"]
	_state = world["state"]
	_gold_field = world.get("gold_field")
	_hero_factory = world["hero_factory"]
	_enemy_types = world.get("enemy_types")
	_caster_for = world.get("caster_for", Callable())
	_web = world.get("web") as SkillWeb
	_rules = world.get("rules") as CoopRules
	_card_pool_factory = world.get("card_pool_factory", Callable())
	_unlock_card = world.get("unlock_card", Callable())
	_apply_card = world.get("apply_card", Callable())
	_item_pool_factory = world.get("item_pool_factory", Callable())
	_treasure_offer = world.get("treasure_offer", Callable())
	_apply_item = world.get("apply_item", Callable())
	_treasure_fallback_gold = int(world.get("treasure_fallback_gold", 0))
	_item_catalog = world.get("item_catalog") as ItemCatalog
	_shop_price = world.get("shop_price", Callable())
	_enemies_parent = world.get("enemies_parent")
	_towers_parent = world.get("towers_parent")
	_hazards_parent = world.get("hazards")
	_bullets_parent = world.get("bullets_parent")
	_placer = world.get("placer") as TowerPlacer
	_designator = world.get("designator") as TargetDesignator
	var reserve := world.get("reserve") as TowerReserve
	var modifiers := world.get("modifiers") as PlayerModifiers
	var tower_stats := world.get("tower_stats") as TowerStats
	_plans_offered = reserve != null and modifiers != null and tower_stats != null
	if _plans_offered:
		_team_modifiers = modifiers
		_tower_stats = tower_stats
		_host_evolution_status = world.get("evolution_status", Callable())
		_plan_box.setup(reserve, modifiers, tower_stats, team_evolution_status,
				_placer.field_rect() if _placer != null else Rect2())
	var colors: Variant = world.get("team_colors")
	_team_colors = colors if colors is PackedColorArray else NetConfig.default_team_colors()
	for player: Dictionary in players:
		_ranks.append(int(player["peer_id"]))
		_names[int(player["peer_id"])] = str(player.get("name", ""))
		_spec_ids[int(player["peer_id"])] = str(player.get("spec_id", ""))
	_ranks.sort()
	if _enemy_types != null:
		var index := 0
		for type: Dictionary in _enemy_types.all():
			_type_index[str(type["id"])] = index
			index += 1
	var local: Hero = _roster.local()
	if local != null:
		_watch_hero(local, 1)
	var slot := 0
	for player: Dictionary in players:
		var peer_id: int = int(player["peer_id"])
		if peer_id == 1 or _guests.has(peer_id):
			continue
		var hero: Hero = _hero_factory.call(str(player.get("spec_id", ""))) as Hero
		if hero == null:
			continue
		var input := RemoteHeroInput.new()
		input.walks = false  # Placed by the guest's reports; `move` only tells where it goes.
		hero.set_input(input)
		_roster.add(hero)
		slot += 1
		hero.global_position = _respawn_position(hero, slot)
		input.aim = hero.global_position
		_guests[peer_id] = {"hero": hero, "input": input, "last_ms": _now_ms(), "last_pos": hero.global_position, "moving": false, "fresh": true, "ready": false, "profiled": false, "spec_id": str(player.get("spec_id", "")), "slot": slot, "resync_ms": -RESYNC_MIN_MS, "correct_ms": -CORRECTION_MIN_MS, "roll_until": 0, "roll_speed": 0.0, "pool": _make_pool(hero, str(player.get("spec_id", "")), SaveProgress.new()), "offer": [], "items": _make_item_pool(hero, str(player.get("spec_id", ""))), "t_items": [], "t_plan": null}
		_watch_hero(hero, peer_id)
		var tag := NameTag.new()
		tag.name = "NameTag"
		tag.position = Vector2(0.0, -hero.body_radius() - 30.0)
		tag.setup(str(player.get("name", "")), _color_of(peer_id))
		hero.add_child(tag)
		_tags[peer_id] = tag
		var caster: AbilityCaster = _caster_of(hero)
		if caster != null:
			caster.slot_unlocked.connect(_on_guest_slot_unlocked.bind(peer_id))
	_ready_board.all_became_ready.connect(_on_all_became_ready)
	_crystal.destroyed.connect(_on_crystal_destroyed)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	if _gold_field != null:
		_gold_field.coin_added.connect(_on_coin_added)
		_gold_field.coin_removed.connect(_on_coin_removed)
		_gold_field.coin_collected.connect(_on_coin_collected)
	_watch(_enemies_parent, _on_enemy_entered, Callable())
	_watch(_towers_parent, _on_tower_entered, _on_tower_exiting)
	_watch(_hazards_parent, _on_zone_entered, _on_zone_exiting)
	_watch(_bullets_parent, _on_bullet_entered, Callable())
	_main = _enemies_parent.get_parent() if _enemies_parent != null else null
	_watch(_main, _on_main_child_entered, Callable())


## Replaces the millisecond clock (default [method Time.get_ticks_msec]) used for the snapshot
## cadence, the speed check and the rate limits. For tests.
func set_clock(clock: Callable) -> void:
	_clock = clock


## Gives the lengths of the countdowns ([param rules]) and whether the lobby left them on
## ([param enabled], [member LobbyState.countdown_enabled]). Off: nothing is ever counted.
func set_countdown(rules: CoopRules, enabled: bool) -> void:
	_countdown_rules = rules
	_countdown_enabled = enabled
	if not enabled:
		stop_countdown()


## The host's own on-screen number, kept up to date by this node.
func set_countdown_label(label: CountdownLabel) -> void:
	_countdown_label = label
	_update_countdown_label()


## The host's own « Prêt » button, shown and fed by this node; its clicks come back here.
func set_ready_button(button: ReadyButton) -> void:
	_ready_button = button
	button.toggled.connect(host_set_ready)
	button.force_pressed.connect(host_force)


## The host's own « Prêt » button, or null (countdown on, or not set).
func ready_button() -> ReadyButton:
	return _ready_button if is_instance_valid(_ready_button) else null


## The lobby's mode: [param democracy] true for Démocrachie (the players vote), false for Dictat pur.
func set_democracy(democracy: bool) -> void:
	_democracy = democracy


## True in Démocrachie.
func mode_is_democracy() -> bool:
	return _democracy


## Opens the vote [param kind] ([code]&"map"[/code] or [code]&"rest"[/code]; see [method begin_shop_vote]) on [param options] for
## the connected players, once its screen is shown (after [method begin_countdown], which numbers
## it), and tells everyone ([code]votes(seq, tally)[/code]).
func begin_vote(kind: StringName, options: Array[String]) -> void:
	var voters: Array[int] = [1]
	voters.append_array(guest_peers())
	_vote.begin(options, voters)
	_vote_kind = kind
	_set_force_visible(true)
	_publish_votes()


## The open vote, empty when none.
func vote_kind() -> StringName:
	return _vote_kind


## The host votes (or changes its vote) for [param option]. Ignored when no vote is open.
func host_vote(option: String) -> void:
	_cast_vote(1, option)


## « Forcer »: the host decides the open vote (or the tower plans of BUILD) now, as if everybody
## were ready (countdown off only).
func host_force() -> void:
	if _ready_kind == &"" or (_vote_kind == &"" and not (_ready_kind == &"build" and _plan_box.is_open())):
		return
	print("[coop] force kind=%s" % (_ready_kind if _vote_kind == &"" else _vote_kind))
	all_ready.emit(_ready_kind)


## Closes the open vote and tells everyone its result ([code]vote_resolved(kind, option, tie)[/code]);
## [param rng] draws the ties. Returns [method SingleVote.resolve]'s result, empty when no vote is open.
func resolve_vote(rng: RandomNumberGenerator) -> Dictionary:
	if _vote_kind == &"" or _vote_kind == &"shop":
		return {}
	var result: Dictionary = _vote.resolve(rng)
	var kind: String = String(_vote_kind)
	_close_vote()
	print("[coop] vote_resolved kind=%s result=%s tie=%s" % [kind, result["option"], str(result["tie"])])
	_send_event(&"vote_resolved", [kind, result["option"], result["tie"]])
	return result


## Démocrachie: the guests open their rest screen (same amounts and full targets as the host's).
func announce_rest(hero_heal: float, crystal_heal: float, hero_full: bool, crystal_full: bool) -> void:
	_rest_args = [hero_heal, crystal_heal, hero_full, crystal_full]
	_send_event(&"rest_shown", _rest_args)


## The rest is over: the guests close theirs. Nothing when none was open.
func announce_rest_closed() -> void:
	if _rest_args.is_empty():
		return
	_rest_args = []
	_send_event(&"rest_closed", [])


## Démocrachie: the guests open the voted shop with the items [param item_ids] still on the stall, their
## [param prices], the repair numbers and who may receive each item. Sent again when a guest leaves.
func announce_shop(item_ids: Array, prices: Array, repair_cost: int, repair_hp: float, crystal_full: bool) -> void:
	_shop_args = [_ready_seq, item_ids, repair_cost, repair_hp, crystal_full, prices, [], {}]
	_refresh_shop_args()
	_send_event(&"shop_shown", _shop_args)


## The voted shop is over: the guests close theirs. Nothing when none was open.
func announce_shop_closed() -> void:
	if _shop_args.is_empty():
		return
	_shop_args = []
	_send_event(&"shop_closed", [])


## Opens the shop's vote for the connected players, after [method announce_shop]: the articles are the
## items on sale for each player and, unless the crystal is full, the repair.
func begin_shop_vote() -> void:
	if _shop_args.is_empty():
		return
	var offered: Dictionary = {}
	for item_id: String in _shop_args[1]:
		for peer_id: int in _shop_args[6]:
			offered[BallotBox.item_article(item_id, peer_id)] = 1
	if not _shop_args[4]:
		offered[BallotBox.REPAIR] = MajorityVote.MAX_COPIES
	var voters: Array[int] = [1]
	voters.append_array(guest_peers())
	_ballots.begin(offered, voters)
	_vote_kind = &"shop"
	_set_force_visible(true)
	_publish_votes()


## The host's own ballot at the shop. Ignored when no shop vote is open.
func host_ballot(ballot: Dictionary) -> void:
	_cast_ballot(1, ballot)


## Closes the shop's vote and returns the copies that have the majority, in buying order
## ([method MajorityVote.buy_order], ties drawn by [param rng]). The caller buys them one by one,
## as far as the pot goes, then calls [method announce_shop_result]. Empty when no shop vote is open.
func take_shop_order(rng: RandomNumberGenerator) -> Array[Dictionary]:
	if _vote_kind != &"shop":
		return []
	var order: Array[Dictionary] = MajorityVote.buy_order(MajorityVote.passing_copies(_ballots.ballots()), rng)
	_close_vote()
	return order


## Tells everyone what the shop vote bought ([code]vote_resolved("shop", "article,article", tie)[/code]).
func announce_shop_result(bought: PackedStringArray, tie: bool) -> void:
	var result: String = ",".join(bought)
	print("[coop] vote_resolved kind=shop result=%s tie=%s" % [result, str(tie)])
	_send_event(&"vote_resolved", ["shop", result, tie])


## Démocrachie: the latest tower plan of every player still there, the host (1) included:
## peer id -> [TowerPlan], empty for one who planned nothing. Empty outside a BUILD screen.
func plans() -> Dictionary:
	return _plan_box.plans()


## The host's own plan (replaces his previous one). False when refused ([method PlanBox.cast]).
func host_plan(plan: TowerPlan) -> bool:
	return _cast_plan(1, plan.to_wire())


## Démocrachie: closes the plans of the BUILD screen and returns them ([method plans]), to be
## resolved once: a second call, in the same frame or later, gets an empty Dictionary.
func take_plans() -> Dictionary:
	var taken: Dictionary = _plan_box.plans()
	if not taken.is_empty():
		_plan_box.clear()
		_set_force_visible(false)
	return taken


## Démocrachie: tells the guests what the plans did ([code]plan_resolved(summary)[/code]).
func announce_plan_resolved(summary: String) -> void:
	_send_event(&"plan_resolved", [summary])


## Démocrachie: the towers belong to the team, so [constant EvolutionRules.READY] when the hero of
## any connected player (host or guest) may evolve [param record] with the team's items and cards or
## his own; else what the host's own hero gets ([param world] [code]evolution_status[/code]).
func team_evolution_status(record: TowerRecord) -> StringName:
	var status: StringName = EvolutionRules.MISSING
	if _host_evolution_status.is_valid():
		status = _host_evolution_status.call(record)
	if status == EvolutionRules.READY or _tower_stats == null:
		return status
	var def: TowerDef = _tower_stats.def_of(record.kind)
	if def == null:
		return status
	for peer_id: int in _guests:
		var hero := _guests[peer_id]["hero"] as Hero
		var own: PlayerModifiers = hero.modifiers() if is_instance_valid(hero) else null
		var has_item: Callable = func(id: String) -> bool:
			return _team_modifiers.team_owns_item(id) or (own != null and own.owns_item(id))
		var has_card: Callable = func(id: String) -> bool:
			return _team_modifiers.team_has_card(id) or (own != null and own.stacks_of(id) > 0)
		if EvolutionRules.status(record, def, has_item, has_card, def.requirement_spec(record.branch),
				StringName(_guests[peer_id]["spec_id"])) == EvolutionRules.READY:
			return EvolutionRules.READY
	return status


## The host is (or is no longer) ready. Ignored outside a screen awaiting « Prêt ».
func host_set_ready(ready: bool) -> void:
	_set_ready(1, ready)


## A decision screen of kind [param kind] ([code]&"map"[/code], [code]&"place"[/code] or
## [code]&"build"[/code]) was entered: its countdown starts over, or without a countdown everybody
## is « not ready » again.
func begin_countdown(kind: StringName) -> void:
	_countdown.stop()
	_ready_kind = &""
	_close_vote()
	_plan_box.clear()
	if not _ended:
		_ready_seq += 1
	if not _countdown_enabled and not _ended:
		_ready_kind = kind
		_ready_phase = int(_state.phase)
		var peers: Array[int] = [1]
		peers.append_array(guest_peers())
		_ready_board.begin(peers)
		if is_instance_valid(_ready_button):
			_ready_button.show_for_screen()
	_publish_ready()
	if kind == &"build" and _democracy and _plans_offered and not _ended:
		var voters: Array[int] = [1]
		voters.append_array(guest_peers())
		_plan_box.begin(voters)
		var offer: Array = _plan_box.args(_ready_seq, _state.gold)
		_send_event(&"plan_open", offer)
		_set_force_visible(true)
		plan_opened.emit(offer)
	var seconds: float = 0.0 if not _countdown_enabled or _countdown_rules == null or _ended else _countdown_rules.countdown_seconds(kind)
	if seconds > 0.0:
		_countdown.begin(kind, seconds, _now_ms())
		print("[coop] countdown kind=%s left=%d" % [kind, countdown_left()])
	_update_countdown_label()


## Nothing to decide any more (combat, cards, treasure, end of the run).
func stop_countdown() -> void:
	_countdown.stop()
	_ready_kind = &""
	_close_vote()
	_plan_box.clear()
	_publish_ready()
	_update_countdown_label()


## Seconds left to decide, -1 when no countdown runs.
func countdown_left() -> int:
	return _countdown.seconds_left(_now_ms())


## The lobby's peer ids, sorted: a player's rank gives its colour.
func ranks() -> Array[int]:
	return _ranks.duplicate()


## Peers (other than the host) that have a hero, in join order.
func guest_peers() -> Array[int]:
	var result: Array[int] = []
	for peer_id: int in _guests:
		result.append(peer_id)
	return result


## The pseudo of [param peer_id] as given at the lobby (empty when unknown).
func name_of(peer_id: int) -> String:
	return str(_names.get(peer_id, ""))


## The hero of guest [param peer_id], or null.
func hero_of(peer_id: int) -> Hero:
	if not _guests.has(peer_id):
		return null
	return _guests[peer_id]["hero"] as Hero


## The players a shop item can go to, the host first: [code]{peer_id, name, color, spec_id}[/code]
## entries (see [method ShopScreen.set_recipients]). A guest who left is not listed.
func shop_recipients() -> Array[Dictionary]:
	var peers: Array[int] = [1]
	peers.append_array(guest_peers())
	peers.sort()
	var result: Array[Dictionary] = []
	for peer_id: int in peers:
		result.append({"peer_id": peer_id, "name": name_of(peer_id), "color": _color_of(peer_id), "spec_id": str(_spec_ids.get(peer_id, ""))})
	return result


## True when a hero with these [param modifiers] and the specialization [param spec_id] may get
## [param item]: not owned yet, and not reserved to another specialization.
static func eligible(item: ItemDef, modifiers: PlayerModifiers, spec_id: String) -> bool:
	return item != null and modifiers != null and not modifiers.owns_item(item.id) and (item.requires_spec.is_empty() or item.requires_spec == spec_id)


## True when the player [param peer_id] (1: the host) may receive [param item] now. A guest must
## still be connected and ready. An item whose every effect is a team effect belongs to the team:
## nobody gets it once the host or a guest has it ([method PlayerModifiers.team_owns_item]).
func can_receive(peer_id: int, item: ItemDef) -> bool:
	if item == null or _team_has_item(item):
		return false
	var hero: Hero = null
	if peer_id == 1:
		hero = _roster.local()
	elif _ready_peers().has(peer_id):
		hero = hero_of(peer_id)
	return is_instance_valid(hero) and eligible(item, hero.modifiers(), str(_spec_ids.get(peer_id, "")))


func _team_has_item(item: ItemDef) -> bool:
	var local: Hero = _roster.local()
	if _rules == null or local == null or local.modifiers() == null:
		return false
	return _rules.all_team_effects(item.effects) and local.modifiers().team_owns_item(item.id)


## The host gives the shop item [param item_id] to [param peer_id]: the pot pays the shop price, the
## hero gets it and every screen is told ([code]shop_given(peer_id, item_id)[/code]). False, with
## nothing spent or given, outside a place, when he may not receive it or the pot is too small.
func give_shop_item(peer_id: int, item_id: String) -> bool:
	if _ended or _state.phase != GameState.Phase.PLACE or _item_catalog == null or not _shop_price.is_valid():
		return false
	var item: ItemDef = _item_catalog.get_item(item_id)
	if not can_receive(peer_id, item) or not _state.spend_gold(int(_shop_price.call(item))):
		return false
	if peer_id == 1:
		_roster.local().modifiers().take_item(item)
	elif _apply_item.is_valid():
		_apply_item.call(hero_of(peer_id), item)
		_send_event(&"item_taken", [peer_id, item_id])
	_send_event(&"shop_given", [peer_id, item_id])
	print("[coop] shop_give peer=%d item=%s" % [peer_id, item_id])
	return true


## How many heroes died so far in this game (the whole team, the host included): each death
## moves the price of the next return one step up.
func deaths() -> int:
	return _deaths


## Tells the guests the crystal path of the wave being prepared (kept to be resent to a guest that
## becomes ready later). Called by main.gd when a wave is prepared.
func announce_path(path: CrystalPath) -> void:
	_last_path = path.points
	_send_event(&"path_set", [_last_path])


## The host's map is shown (coop 4a): the guests open it read only. Kept to be sent again to a
## guest who arrives or resyncs while it is open.
func announce_map(run: WorldRun, preview: String, choosing: bool) -> void:
	_map_args = [run.map.to_wire(), run.to_wire(), preview, choosing]
	_hover_wanted = -1
	_hover_sent = -1
	_send_event(&"map_shown", _map_args)


## The host hovers place [param index] of the open map (-1: none, see
## [signal WorldMapScreen.place_hovered]). Sent at most 10 times a second; the last value always is.
func announce_map_hover(index: int) -> void:
	if _map_args.is_empty():
		return
	_hover_wanted = index
	_flush_map_hover()


## The map is not shown any more: the guests close theirs. Nothing when none was open.
func announce_map_closed() -> void:
	if _map_args.is_empty():
		return
	_map_args = []
	_hover_wanted = -1
	_hover_sent = -1
	_send_event(&"map_closed", [])


## Ends the run for every guest: [param victory] and the current wave number. Sent once.
func announce_run_end(victory: bool) -> void:
	if _ended:
		return
	_ended = true
	stop_countdown()
	announce_map_closed()
	announce_rest_closed()
	announce_shop_closed()
	_result_victory = victory
	_result_wave = _state.wave_number
	_send_event(&"run_ended", [victory, _result_wave])


## Builds the snapshot of the world as it is now.
func build_snapshot() -> WorldSnapshot:
	var snap := WorldSnapshot.new()
	snap.t = _now_ms()
	for hero: Hero in _roster.all():
		if _hero_peers.has(hero):
			snap.heroes.append(_hero_row(hero, int(_hero_peers[hero])))
	if _enemies_parent != null:
		for child: Node in _enemies_parent.get_children():
			var enemy := child as Enemy
			if enemy == null or enemy.is_queued_for_deletion():
				continue
			snap.enemies.append(_enemy_row(enemy))
	snap.crystal = [_crystal.global_position.x, _crystal.global_position.y, _crystal.current_hp, _crystal.max_hp]
	snap.state = [int(_state.phase), _state.wave_number, _state.gold, countdown_left(), _state.waves_completed]
	return snap


## Sends one snapshot to every guest now (also called 20 times a second by the node itself),
## and announces the towers whose level or life changed.
func send_snapshot() -> void:
	if _ended or not _has_peers():
		return
	_refresh_towers()
	var snap: WorldSnapshot = build_snapshot()
	var wire: Array = snap.to_wire()
	var peers: Array[int] = _ready_peers()
	for peer_id: int in peers:
		_snapshot.rpc_id(peer_id, wire)
	var fx: Array = _take_fx(snap.t)
	if not fx.is_empty():
		for peer_id: int in peers:
			_fx.rpc_id(peer_id, fx)


func _process(delta: float) -> void:
	if _round_active and _round_deadline_ms > 0 and _now_ms() >= _round_deadline_ms:
		_expire_round()
	if _countdown.poll(_now_ms()):
		var kind: StringName = _countdown.kind()
		print("[coop] countdown_expired kind=%s" % kind)
		countdown_expired.emit(kind)  # May start the next screen's countdown.
	_update_countdown_label()
	_flush_map_hover()
	_log_elapsed += delta
	_update_tags()
	if _log_elapsed >= LOG_INTERVAL:
		_log_elapsed = 0.0
		_log_tick()
	# Real time, not the scaled delta: a hit-stop (time scale near 0) must not skip snapshots.
	var now: int = _now_ms()
	if _last_snapshot_ms < 0:
		_last_snapshot_ms = now
	var interval_ms: int = roundi(SNAPSHOT_INTERVAL * 1000.0)
	if now - _last_snapshot_ms >= interval_ms:
		# Keep the cadence, but never try to catch up on a long pause.
		_last_snapshot_ms = now if now - _last_snapshot_ms >= 2 * interval_ms else _last_snapshot_ms + interval_ms
		send_snapshot()


func _set_ready(peer_id: int, ready: bool) -> bool:
	if _ready_kind == &"" or _state.phase not in [GameState.Phase.MAP, GameState.Phase.PLACE, GameState.Phase.BUILD]:
		return false
	if not _ready_board.set_ready(peer_id, ready):
		return false
	_publish_ready()
	return true


## [ready, total, seq, phase] of the current screen (the arguments of [code]ready_count[/code]),
## [0, 0, seq, -1] when nothing awaits « Prêt ».
func _ready_args() -> Array:
	if _ready_kind == &"":
		return [0, 0, _ready_seq, -1]
	return [_ready_board.ready_count(), _ready_board.total(), _ready_seq, _ready_phase]


func _publish_ready() -> void:
	var args: Array = _ready_args()
	if is_instance_valid(_ready_button):
		if _ready_kind == &"":
			_ready_button.hide_button()
		else:
			_ready_button.set_count(args[0], args[1])
	_send_event(&"ready_count", args)


func _on_all_became_ready() -> void:
	if _ready_kind == &"":
		return
	var kind: StringName = _ready_kind
	_publish_ready()  # « 2/2 » is seen before the next screen.
	print("[coop] all_ready kind=%s" % kind)
	all_ready.emit(kind)  # May start the next screen.


## The players still there and, for each item, who may receive it, into the `shop_shown` arguments.
func _refresh_shop_args() -> void:
	var peers: Array = []
	peers.append(1)
	peers.append_array(guest_peers())
	var receivers: Dictionary = {}
	for item_id: String in _shop_args[1]:
		var item: ItemDef = _item_catalog.get_item(item_id) if _item_catalog != null else null
		receivers[item_id] = peers.filter(func(peer_id: int) -> bool: return can_receive(peer_id, item))
	_shop_args[6] = peers
	_shop_args[7] = receivers


func _cast_ballot(peer_id: int, ballot: Variant) -> bool:
	if _vote_kind != &"shop" or not _ballots.cast(peer_id, ballot):
		return false
	var articles: PackedStringArray = []
	for article: String in ballot:
		articles.append("%sx%d" % [article, ballot[article]])
	print("[coop] vote peer=%d kind=shop option=%s" % [peer_id, ",".join(articles)])
	_publish_votes()
	return true


func _cast_plan(peer_id: int, data: Variant) -> bool:
	if _state.phase != GameState.Phase.BUILD or not _plan_box.cast(peer_id, data):
		return false
	var plan: TowerPlan = _plan_box.plans()[peer_id]
	var bought := 0
	for count: int in plan.buys.values():
		bought += count
	var at: PackedStringArray = []
	for label: String in plan.spots:
		var spot: Vector2 = plan.spots[label]
		at.append("%s:%.0f,%.0f" % [label, spot.x, spot.y])
	print("[coop] plan peer=%d buys=%d spots=%d at=%s" % [peer_id, bought, plan.spots.size(), ";".join(at)])
	return true


func _cast_vote(peer_id: int, option: String) -> bool:
	if _vote_kind == &"" or _vote_kind == &"shop" or not _vote.cast(peer_id, option):
		return false
	print("[coop] vote peer=%d kind=%s option=%s" % [peer_id, _vote_kind, option])
	_publish_votes()
	return true


## The arguments of the [code]votes[/code] event: the screen number and the tally (plain arrays).
func _votes_args() -> Array:
	if _vote_kind == &"shop":
		return [_ready_seq, _ballots.tally()]
	var tally: Dictionary = _vote.tally()
	var plain: Dictionary = {}
	for option: String in tally:
		var peers: Array = []
		peers.assign(tally[option])
		plain[option] = peers
	return [_ready_seq, plain]


func _publish_votes() -> void:
	var args: Array = _votes_args()
	votes_changed.emit(_vote_kind, args[1])
	_send_event(&"votes", args)


func _close_vote() -> void:
	_vote_kind = &""
	_set_force_visible(false)


func _set_force_visible(shown: bool) -> void:
	if is_instance_valid(_ready_button):
		_ready_button.set_force_visible(shown)


func _flush_map_hover() -> void:
	if _map_args.is_empty() or _hover_wanted == _hover_sent or _now_ms() - _hover_ms < MAP_HOVER_MIN_MS:
		return
	_hover_sent = _hover_wanted
	_hover_ms = _now_ms()
	_send_event(&"map_hover", [_hover_sent])


func _update_countdown_label() -> void:
	if is_instance_valid(_countdown_label):
		_countdown_label.show_seconds(countdown_left())


func _color_of(peer_id: int) -> Color:
	return _team_colors[clampi(_ranks.find(peer_id), 0, _team_colors.size() - 1)]


func _update_tags() -> void:
	for peer_id: int in _tags:
		var tag: NameTag = _tags[peer_id]
		var hero: Hero = _guests[peer_id]["hero"] if _guests.has(peer_id) else null
		if is_instance_valid(tag) and is_instance_valid(hero):
			var health: HeroHealth = hero.health()
			tag.set_health(health.current / maxf(health.max_hp, 1.0))


func _now_ms() -> int:
	return int(_clock.call()) if _clock.is_valid() else Time.get_ticks_msec()


# --- Guest input ---------------------------------------------------------------------------------

func _on_guest_input(peer_id: int, pos: Vector2, aim: Vector2, moving: bool) -> void:
	if not _guests.has(peer_id) or not _is_sane(pos) or not _is_sane(aim):
		return
	var guest: Dictionary = _guests[peer_id]
	if not guest["ready"]:
		return  # Inputs sent before the ready handshake start from the wrong spot.
	var hero: Hero = guest["hero"]
	if not is_instance_valid(hero) or hero.health().current <= 0.0:
		return
	var input: RemoteHeroInput = guest["input"]
	input.aim = aim
	guest["moving"] = moving
	var now: int = _now_ms()
	var before: Vector2 = hero.global_position
	hero.set_remote_position(pos)  # Clamped into the hero's playfield.
	var after: Vector2 = hero.global_position
	if not guest["fresh"]:
		var elapsed: float = clampf(float(now - int(guest["last_ms"])) / 1000.0, MIN_ELAPSED, MAX_ELAPSED)
		var allowed: float = hero.move_speed() * SPEED_TOLERANCE * elapsed
		if hero.is_dashing() or now < int(guest["roll_until"]):
			allowed = maxf(allowed, float(guest["roll_speed"]) * SPEED_TOLERANCE * elapsed)  # Rolling: faster.
		var from: Vector2 = guest["last_pos"]
		if from.distance_to(after) > allowed:
			hero.global_position = before  # Too fast: ignored, the reference stays where it was.
			input.move = Vector2.ZERO
			_correct(peer_id, guest, before, now)
			return
	var step: Vector2 = after - (guest["last_pos"] as Vector2)
	if not moving:
		input.move = Vector2.ZERO
	elif step.length_squared() > 0.01:
		input.move = step.normalized()
	guest["fresh"] = false
	guest["last_ms"] = now
	guest["last_pos"] = after


## Tells guest [param peer_id] where its hero really is (it sent a jump the host refused), at most
## every [constant CORRECTION_MIN_MS]: its hero snaps back instead of drifting away for good.
func _correct(peer_id: int, guest: Dictionary, at: Vector2, now: int) -> void:
	if now - int(guest["correct_ms"]) < CORRECTION_MIN_MS or not _ready_peers().has(peer_id):
		return
	guest["correct_ms"] = now
	_event.rpc_id(peer_id, &"hero_respawned", [peer_id, at.x, at.y])


static func _is_sane(v: Vector2) -> bool:
	return is_finite(v.x) and is_finite(v.y)


## The guest's saved progression for its hero (coop 2b). Applied once per guest and only before it
## is ready: the guest sends it (reliable) before its first ready, and both go through the same
## ordered channel, so it arrives first; a profile that arrives after the ready (or a second one)
## is ignored. The host recomputes everything with its own [SkillWeb] ([method SaveProgress.from_profile]):
## the hero's modifiers get the web effects, and the crystal max HP and the starting gold get the
## bonuses added on top of the host's own (common effects add up). A malformed profile, or one for
## another hero than the lobby's, is ignored: the guest's hero gets no bonus.
func _on_guest_profile(peer_id: int, data: Variant) -> void:
	if _web == null or not _guests.has(peer_id):
		return
	var guest: Dictionary = _guests[peer_id]
	if guest["profiled"] or guest["ready"]:
		return
	var hero: Hero = guest["hero"]
	if not is_instance_valid(hero) or hero.modifiers() == null:
		return
	var spec_id: String = guest["spec_id"]
	var progress: SaveProgress = SaveProgress.from_profile(data, spec_id, _web)
	if progress == null:
		return
	guest["profiled"] = true
	guest["pool"] = _make_pool(hero, spec_id, progress)  # With the cards and the offer bonus of its web.
	hero.modifiers().apply_tree_effects(_web.effects_for(spec_id, progress))
	_crystal.add_max_hp(_web.crystal_max_hp_bonus(spec_id, progress))
	# Bastion (arbre B1) of the guest: its factor after the fixed bonuses, once.
	_crystal.add_max_hp(_crystal.max_hp * (hero.modifiers().crystal_max_hp_factor() - 1.0))
	_state.add_gold(_web.starting_gold_bonus(spec_id, progress))


## A guest casts [param slot] toward [param aim]. Refused (a [code]cast_rejected[/code] event with
## the cooldown left, 0 when the slot is not open) when the guest is unknown or not ready, its hero
## is dead, the slot is locked, unknown or cooling down by more than [constant CAST_COOLDOWN_TOLERANCE],
## or the host's caster says no (not in combat, rolling). Otherwise the guest hero's caster casts it
## aimed at [param aim]. The result is logged: `[coop] cast peer=%d slot=%s ok=%s`.
func _on_guest_cast(peer_id: int, slot: StringName, aim: Vector2) -> void:
	if not _guests.has(peer_id) or not _guests[peer_id]["ready"]:
		return
	var guest: Dictionary = _guests[peer_id]
	var hero: Hero = guest["hero"]
	var caster: AbilityCaster = _caster_of(hero)
	var ok := false
	var cooldown_left := 0.0
	if _is_sane(aim) and caster != null and is_instance_valid(hero) and hero.health().current > 0.0 and caster.is_unlocked(slot):
		cooldown_left = caster.cooldown_left(slot)
		if cooldown_left <= CAST_COOLDOWN_TOLERANCE:
			# An early cast is allowed (latency) but its earliness is charged back onto the new
			# cooldown, so the average period never drops below the real cooldown.
			var early: float = cooldown_left
			caster.correct_cooldown(slot, 0.0)
			(guest["input"] as RemoteHeroInput).aim = aim
			ok = caster.cast_slot(slot)
			if ok:
				caster.correct_cooldown(slot, caster.cooldown_left(slot) + early)
				cooldown_left = caster.cooldown_left(slot)
			else:
				caster.correct_cooldown(slot, early)  # A failed cast leaves the cooldown as it was.
		if ok and hero.is_dashing():
			guest["roll_until"] = _now_ms() + ROLL_GRACE_MS
			guest["roll_speed"] = hero.dash_speed()
	if ok:
		_casts_ok += 1
	print("[coop] cast peer=%d slot=%s ok=%s" % [peer_id, slot, str(ok)])
	if not ok and _ready_peers().has(peer_id):
		_event.rpc_id(peer_id, &"cast_rejected", [slot, cooldown_left])


## A ready guest designates the enemy [param enemy_id] during combat: same effect as a click of the
## host (the last designation wins). An unknown or dead enemy is ignored.
func _on_guest_designate(peer_id: int, enemy_id: int) -> void:
	if _designator == null or not _guests.has(peer_id) or not _guests[peer_id]["ready"] or _state.phase != GameState.Phase.COMBAT:
		return
	if enemy_id <= 0 or _enemies_parent == null:
		return
	for child: Node in _enemies_parent.get_children():
		var enemy := child as Enemy
		if enemy != null and NetIds.peek(enemy) == enemy_id:
			_designator.designate(enemy)
			return


func _caster_of(hero: Hero) -> AbilityCaster:
	if not _caster_for.is_valid() or not is_instance_valid(hero):
		return null
	return _caster_for.call(hero) as AbilityCaster


## A slot of guest [param peer_id] opened: it is told ([code]ability_unlocked(peer_id, slot)[/code]).
func _on_guest_slot_unlocked(slot: StringName, peer_id: int) -> void:
	if _ready_peers().has(peer_id):
		_event.rpc_id(peer_id, &"ability_unlocked", [peer_id, slot])


func _on_guest_ready(peer_id: int) -> void:
	if not _guests.has(peer_id) or _guests[peer_id]["ready"]:
		return  # Unknown, or already served: the guest repeats its call until a snapshot arrives.
	var guest: Dictionary = _guests[peer_id]
	guest["ready"] = true
	# Its hero starts at its own slot, not on top of the host's.
	var hero: Hero = guest["hero"]
	if is_instance_valid(hero):
		hero.global_position = _respawn_position(hero, int(guest["slot"]))
		guest["fresh"] = false  # Inputs still in flight from the old spot are refused, then corrected.
		guest["last_pos"] = hero.global_position
		guest["last_ms"] = _now_ms()
		_event.rpc_id(peer_id, &"hero_respawned", [peer_id, hero.global_position.x, hero.global_position.y])
	_send_world_to(peer_id)
	if _ended:
		_event.rpc_id(peer_id, &"run_ended", [_result_victory, _result_wave])


## A ready guest lost part of the stream: it gets the world again, after a [code]world_reset[/code]
## event that makes it forget the coins, towers and zones it still shows. At most once per
## [constant RESYNC_MIN_MS] per guest; ignored for an unknown or not yet ready peer.
func _on_guest_resync(peer_id: int) -> void:
	if not _guests.has(peer_id) or not _guests[peer_id]["ready"]:
		return
	var guest: Dictionary = _guests[peer_id]
	var now: int = _now_ms()
	if now - int(guest["resync_ms"]) < RESYNC_MIN_MS:
		return
	guest["resync_ms"] = now
	if not _ready_peers().has(peer_id):
		return
	_event.rpc_id(peer_id, &"world_reset", [])
	_send_world_to(peer_id)
	if _ended:
		_event.rpc_id(peer_id, &"run_ended", [_result_victory, _result_wave])
	print("[coop] resync peer=%d" % peer_id)


## Sends one guest the open map, the path, the towers, the coins and the announced zones as they are
## now.
func _send_world_to(peer_id: int) -> void:
	var caster: AbilityCaster = _caster_of(hero_of(peer_id))
	if caster != null:
		for slot: StringName in AbilityCatalog.UNLOCK_SLOTS:
			if caster.is_unlocked(slot):
				_event.rpc_id(peer_id, &"ability_unlocked", [peer_id, slot])
	_event.rpc_id(peer_id, &"ready_count", _ready_args())
	if not _map_args.is_empty():
		_event.rpc_id(peer_id, &"map_shown", _map_args)
		_event.rpc_id(peer_id, &"map_hover", [_hover_sent])
	if not _rest_args.is_empty():
		_event.rpc_id(peer_id, &"rest_shown", _rest_args)
	if not _shop_args.is_empty():
		_event.rpc_id(peer_id, &"shop_shown", _shop_args)
	if _vote_kind != &"":
		_event.rpc_id(peer_id, &"votes", _votes_args())
	if _plan_box.is_open():
		_event.rpc_id(peer_id, &"plan_open", _plan_box.args(_ready_seq, _state.gold))
	if not _last_path.is_empty():
		_event.rpc_id(peer_id, &"path_set", [_last_path])
	for id: int in _towers:
		var tower: Tower = _towers[id]
		_event.rpc_id(peer_id, &"tower_placed", _tower_placed_args(id, tower))
		if is_instance_valid(tower) and tower.record() != null:
			var key: Array = _tower_key(tower)
			_event.rpc_id(peer_id, &"tower_changed", [id, key[0], tower.life_fraction(), key[2]])
	if not _links_sent.is_empty():
		_event.rpc_id(peer_id, &"links_set", [_links_sent])
	for id: int in _coins:
		var coin: Array = _coins[id]
		_event.rpc_id(peer_id, &"coin_dropped", [id, coin[0], coin[1], coin[2]])
	var now: int = _now_ms()
	for id: int in _zones:
		var zone: Array = _zones[id]
		_event.rpc_id(peer_id, &"zone_started", [id, zone[0], zone[1], zone[2], zone[3], zone[4], float(now - int(zone[5])) / 1000.0])


## A guest left: its hero leaves the roster and the world; the game goes on for the others.
func _on_peer_disconnected(peer_id: int) -> void:
	if not _guests.has(peer_id):
		return
	_round.drop(peer_id)
	_after_round_change()
	var hero: Hero = _guests[peer_id]["hero"]
	_guests.erase(peer_id)
	_tags.erase(peer_id)
	if is_instance_valid(hero):
		guest_left.emit(hero)
		_hero_peers.erase(hero)
		_roster.remove(hero)
		hero.queue_free()
	# Its vote goes before it can end the screen below.
	_vote.drop(peer_id)
	_ballots.drop(peer_id)
	_plan_box.drop(peer_id)
	if not _shop_args.is_empty():
		_refresh_shop_args()
		_send_event(&"shop_shown", _shop_args)
	if _vote_kind != &"":
		_publish_votes()
	# Last: everybody may now be ready, and the screen moves on without him.
	_ready_board.drop(peer_id)
	_publish_ready()
	print("[coop] guest left peer=%d heroes=%d" % [peer_id, _roster.all().size()])


func _log_tick() -> void:
	if not _has_peers():
		return
	# `guests=` (peer:x,y;peer:x,y) lets the browser test see where each guest hero is on the host.
	var guest_pos: PackedStringArray = []
	for peer_id: int in _guests:
		var hero: Hero = _guests[peer_id]["hero"]
		if is_instance_valid(hero):
			guest_pos.append("%d:%d,%d" % [peer_id, roundi(hero.global_position.x), roundi(hero.global_position.y)])
	var designated := -1
	if _designator != null and is_instance_valid(_designator.target()):
		designated = NetIds.peek(_designator.target())
	print("[coop] tick heroes=%d enemies=%d coins=%d towers=%d phase=%d wave=%d guests=%s fx=%d hits=%d casts=%d designated=%d gold=%d" % [
		_roster.all().size(),
		_enemies_parent.get_child_count() if _enemies_parent != null else 0,
		_coins.size(), _towers.size(), int(_state.phase), _state.wave_number, ";".join(guest_pos),
		_fx_sent, _hits_sent, _casts_ok, designated, _state.gold])


# --- The card of each player (coop 3) -------------------------------------------------------------------

func _make_item_pool(hero: Hero, spec_id: String) -> ItemPool:
	if not _item_pool_factory.is_valid():
		return null
	return _item_pool_factory.call(hero, spec_id) as ItemPool


func _make_pool(hero: Hero, spec_id: String, progress: SaveProgress) -> CardPool:
	if not _card_pool_factory.is_valid():
		return null
	return _card_pool_factory.call(hero, spec_id, progress) as CardPool


## Starts the card choice of every player: each ready guest gets an offer drawn from his own pool
## (plus « Nouvelle compétence » when due) and is told ([code]cards_offered[/code]); the host's own
## offer is [param host_offer] (empty: he is not awaited). The wait ends with [signal card_round_done],
## after [member CoopRules.choice_timeout_seconds] at most.
func begin_card_round(host_offer: Array[CardDef]) -> void:
	_host_offer = host_offer.duplicate()
	var peers: Array[int] = []
	var offers: Dictionary = {}
	if not host_offer.is_empty():
		peers.append(1)
		offers[1] = _ids_of(host_offer)
	var wave: int = _state.waves_completed + 1
	for peer_id: int in _ready_peers():
		var guest: Dictionary = _guests[peer_id]
		var pool: CardPool = guest["pool"]
		if pool == null:
			continue
		pool.begin_choice()
		var offer: Array[CardDef] = pool.offer_with(pool.draw(wave), _unlock_card_of(guest))
		guest["offer"] = offer
		if offer.is_empty():
			continue
		peers.append(peer_id)
		offers[peer_id] = _ids_of(offer)
	_start_round(&"card", peers, offers)
	for peer_id: int in peers:
		if peer_id != 1:
			_send_offer(peer_id)
	_after_round_change()


## Starts waiting for [param peers] (each with its [param offers] ids) for a round of [param kind].
func _start_round(kind: StringName, peers: Array[int], offers: Dictionary) -> void:
	_round_kind = kind
	_round.begin(peers, offers)
	_round_active = true
	_round_deadline_ms = 0 if _rules == null else _now_ms() + roundi(_rules.choice_timeout_seconds * 1000.0)


## The host chose [param card_id] from his offer (the caller applied it). Ignored when he is not awaited.
func host_chose(card_id: String) -> void:
	if _round_active and _round_kind == &"card" and _round.resolve(1, card_id):
		_after_round_change()


## The host rerolled (the caller paid and drew): [param offer] is now his offer.
func host_rerolled(offer: Array[CardDef]) -> void:
	_host_offer = offer.duplicate()
	_round.set_offer(1, _ids_of(offer))
	_refresh_other_offers(1)


## The pot changed with a reroll: every other awaited guest gets his offer again (same cards, his
## new [code]can_reroll[/code]).
func _refresh_other_offers(except_peer: int) -> void:
	if not _round_active or _round_kind != &"card":
		return
	for peer_id: int in _round.pending():
		if peer_id != 1 and peer_id != except_peer and _guests.has(peer_id):
			_send_offer(peer_id)


func _unlock_card_of(guest: Dictionary) -> CardDef:
	return _unlock_card.call(guest["hero"]) as CardDef if _unlock_card.is_valid() else null


static func _ids_of(cards: Array[CardDef]) -> Array:
	var ids: Array = []
	for card: CardDef in cards:
		ids.append(card.id)
	return ids


func _send_offer(peer_id: int) -> void:
	var pool: CardPool = _guests[peer_id]["pool"]
	var cost: int = pool.reroll_cost()
	var can_reroll: bool = _state.gold >= cost and pool.can_draw(_state.waves_completed + 1)
	_event.rpc_id(peer_id, &"cards_offered", [_round.offer_of(peer_id), cost, can_reroll])


## A guest's choice. Every one is logged; a wrong phase, an unknown or not awaited peer, an id that
## is not in his own offer or a second choice change nothing.
func _on_guest_choice(peer_id: int, kind: StringName, payload: Array) -> void:
	var ok := _accept_choice(peer_id, kind, payload)
	print("[coop] choice peer=%d kind=%s ok=%s" % [peer_id, kind, str(ok)])


func _accept_choice(peer_id: int, kind: StringName, payload: Array) -> bool:
	if kind == &"ready":
		if payload.size() != 2 or not payload[0] is bool or not payload[1] is int or not _guests.has(peer_id) or not _guests[peer_id]["ready"]:
			return false
		if payload[1] != _ready_seq:
			return false  # Clicked on a previous screen.
		return _set_ready(peer_id, payload[0])
	if kind == &"vote":
		# One option (map, rest) or a whole ballot (shop).
		if payload.size() != 2 or not payload[0] is int or not (payload[1] is String or payload[1] is Dictionary) or not _guests.has(peer_id) or not _guests[peer_id]["ready"]:
			return false
		if payload[0] != _ready_seq:
			return false  # Voted on a previous screen.
		if payload[1] is Dictionary:
			return _cast_ballot(peer_id, payload[1])
		return _cast_vote(peer_id, payload[1])
	if kind == &"plan":
		if payload.size() != 2 or not payload[0] is int or not _guests.has(peer_id) or not _guests[peer_id]["ready"]:
			return false
		return payload[0] == _ready_seq and _cast_plan(peer_id, payload[1])  # Else: a previous screen.
	var phase: GameState.Phase = GameState.Phase.CARD_CHOICE if _round_kind == &"card" else GameState.Phase.PLACE
	if not _round_active or _state.phase != phase or not _guests.has(peer_id):
		return false
	var guest: Dictionary = _guests[peer_id]
	if not guest["ready"] or not _round.pending().has(peer_id):
		return false
	if _round_kind == &"treasure":
		if (kind != &"treasure_item" and kind != &"treasure_plan") or payload.size() != 1 or not payload[0] is String:
			return false
		return _take_treasure(peer_id, kind, str(payload[0]))
	match kind:
		&"card":
			if payload.size() != 1 or not payload[0] is String:
				return false
			return _take_card(peer_id, str(payload[0]))
		&"reroll":
			return payload.is_empty() and _reroll(peer_id)
	return false


## Resolves [param card_id] for [param peer_id] and applies it to his hero.
func _take_card(peer_id: int, card_id: String) -> bool:
	if not _round.resolve(peer_id, card_id):
		return false
	_apply_to_guest(peer_id, card_id)
	_after_round_change()
	return true


func _apply_to_guest(peer_id: int, card_id: String) -> void:
	var guest: Dictionary = _guests[peer_id]
	for card: CardDef in guest["offer"]:
		if card.id == card_id and _apply_card.is_valid():
			_apply_card.call(guest["hero"], card)
	_send_event(&"card_taken", [peer_id, card_id])


func _reroll(peer_id: int) -> bool:
	var pool: CardPool = _guests[peer_id]["pool"]
	var wave: int = _state.waves_completed + 1
	if not pool.can_draw(wave) or not _state.spend_gold(pool.reroll_cost()):
		return false
	var guest: Dictionary = _guests[peer_id]
	var offer: Array[CardDef] = pool.offer_with(pool.reroll(wave), _unlock_card_of(guest))
	guest["offer"] = offer
	_round.set_offer(peer_id, _ids_of(offer))
	_send_offer(peer_id)
	_refresh_other_offers(peer_id)
	pot_spent_in_round.emit()
	return true


## The delay is over: the first card of every awaited offer is taken, the host's included.
func _expire_round() -> void:
	var decided: Dictionary = _round.expire()
	for peer_id: int in decided:
		var card_id: String = decided[peer_id]
		if card_id.is_empty():
			continue
		print("[coop] choice peer=%d kind=timeout ok=true" % peer_id)
		if _round_kind == &"treasure":
			if peer_id == 1:
				host_treasure_expired.emit(card_id)
			elif _guests.has(peer_id):
				_apply_treasure_to_guest(peer_id, card_id)
		elif peer_id == 1:
			host_choice_expired.emit(card_id)
		elif _guests.has(peer_id):
			_apply_to_guest(peer_id, card_id)
	_after_round_change()


## Tells the players who is still awaited, and ends the round when nobody is.
func _after_round_change() -> void:
	if not _round_active:
		return
	var pending: Array[int] = _round.pending()
	card_round_waiting.emit(pending)
	_send_event(&"waiting", [pending])
	if _round.is_done():
		_round_active = false
		if _round_kind == &"treasure":
			treasure_round_done.emit()
		else:
			card_round_done.emit()


# --- The treasure of each player (coop 3) ---------------------------------------------------------------

## Starts the treasure of every player: each ready guest gets an offer drawn from his own item pool
## (plus a « Plans » card sometimes) and is told ([code]treasure_offered[/code]); a guest with nothing
## to take gives [member _treasure_fallback_gold] to the pot and is not awaited ([signal treasure_fallback]).
## [param host_offer] are the ids of what the host's own screen shows (empty: he is not awaited).
## The wait ends with [signal treasure_round_done], after [member CoopRules.choice_timeout_seconds] at most.
func begin_treasure_round(host_offer: Array) -> void:
	var peers: Array[int] = []
	var offers: Dictionary = {}
	if not host_offer.is_empty():
		peers.append(1)
		offers[1] = host_offer.duplicate()
	for peer_id: int in _ready_peers():
		var guest: Dictionary = _guests[peer_id]
		var drawn: Dictionary = _draw_treasure(guest)
		var items: Array[ItemDef] = drawn["items"]
		var plan: CardDef = drawn["plan"]
		guest["t_items"] = items
		guest["t_plan"] = plan
		if items.is_empty() and plan == null:
			_state.add_gold(_treasure_fallback_gold)
			treasure_fallback.emit(peer_id, _treasure_fallback_gold)
			continue
		var ids: Array = []
		for item: ItemDef in items:
			ids.append(item.id)
		if plan != null:
			ids.append(plan.id)
		peers.append(peer_id)
		offers[peer_id] = ids
	_start_round(&"treasure", peers, offers)
	for peer_id: int in peers:
		if peer_id != 1:
			var guest: Dictionary = _guests[peer_id]
			var plan: CardDef = guest["t_plan"]
			var item_ids: Array = []
			for item: ItemDef in guest["t_items"]:
				item_ids.append(item.id)
			_event.rpc_id(peer_id, &"treasure_offered", [item_ids, "" if plan == null else plan.id])
	_after_round_change()


func _draw_treasure(guest: Dictionary) -> Dictionary:
	var empty := {"items": [] as Array[ItemDef], "plan": null}
	var pool: ItemPool = guest["items"]
	if pool == null or not _treasure_offer.is_valid():
		return empty
	var drawn: Variant = _treasure_offer.call(guest["hero"], pool, guest["pool"])
	return drawn if drawn is Dictionary else empty


## The host took [param id] (an item id, or the plan's) from his offer (the caller applied it).
## Ignored when he is not awaited.
func host_chose_treasure(id: String) -> void:
	if _round_active and _round_kind == &"treasure" and _round.resolve(1, id):
		_after_round_change()


## Resolves a guest's treasure pick: the id must be in his own offer and of the kind he says.
func _take_treasure(peer_id: int, kind: StringName, id: String) -> bool:
	var guest: Dictionary = _guests[peer_id]
	var plan: CardDef = guest["t_plan"]
	if kind == &"treasure_plan" and (plan == null or plan.id != id):
		return false
	if kind == &"treasure_item" and _item_of(guest, id) == null:
		return false
	if not _round.resolve(peer_id, id):
		return false
	_apply_treasure_to_guest(peer_id, id)
	_after_round_change()
	return true


static func _item_of(guest: Dictionary, id: String) -> ItemDef:
	for item: ItemDef in guest["t_items"]:
		if item.id == id:
			return item
	return null


## Gives [param id] (an item of his offer, or his plan) to the hero of [param peer_id] and tells everyone.
## A plan is announced as a card taken, like a card of the choice.
func _apply_treasure_to_guest(peer_id: int, id: String) -> void:
	var guest: Dictionary = _guests[peer_id]
	var item: ItemDef = _item_of(guest, id)
	var plan: CardDef = guest["t_plan"]
	if item != null:
		if _apply_item.is_valid():
			_apply_item.call(guest["hero"], item)
		_send_event(&"item_taken", [peer_id, id])
	elif plan != null and plan.id == id:
		if _apply_card.is_valid():
			_apply_card.call(guest["hero"], plan)
		_send_event(&"card_taken", [peer_id, id])


# --- Heroes and the provisional death rule -----------------------------------------------------------

func _watch_hero(hero: Hero, peer_id: int) -> void:
	_hero_peers[hero] = peer_id
	hero.net_peer_id = peer_id
	hero.died.connect(_on_hero_died.bind(hero, peer_id))


func _on_hero_died(hero: Hero, peer_id: int) -> void:
	if peer_id != 1:
		guest_hero_died.emit(peer_id)
	_respawn.call_deferred(hero, peer_id)


func _respawn(hero: Hero, peer_id: int) -> void:
	if not is_instance_valid(hero) or _ended or not _hero_peers.has(hero):
		return  # Gone (a guest who left in the same frame is not paid for), or the run is over.
	var paid: Dictionary = _pay_for_return()
	if _ended:
		return  # The crystal could not pay: defeat, nobody comes back.
	hero.revive(RESPAWN_FRACTION)
	var caster: AbilityCaster = _caster_of(hero)
	if caster != null:
		caster.start_all_cooldowns()
	if not paid.is_empty():
		var gold: int = paid["gold"]
		var crystal_hp: float = paid["crystal_hp"]
		print("[coop] respawn peer=%d gold=%d crystal_hp=%.1f" % [peer_id, gold, crystal_hp])
		respawn_paid.emit(peer_id, gold, crystal_hp)
		_send_event(&"respawn_paid", [peer_id, gold, crystal_hp])
	var at: Vector2 = _respawn_position(hero, 0)
	hero.global_position = at
	if _guests.has(peer_id):
		var guest: Dictionary = _guests[peer_id]
		guest["last_pos"] = at
		guest["last_ms"] = _now_ms()
	_send_event(&"hero_respawned", [peer_id, at.x, at.y])


## Takes the price of the next return: the pot pays what it can, the crystal the rest (its damage
## factor ignored). Returns {gold, crystal_hp}, empty when there are no rules. May end the run.
func _pay_for_return() -> Dictionary:
	if _rules == null:
		return {}
	var pot: int = _state.gold
	var price: int = RespawnCost.price(_deaths, pot, _rules)
	_deaths += 1
	var paid: Dictionary = RespawnCost.split(price, pot, _rules)
	_state.spend_gold(int(paid["gold"]))
	_crystal.pay_hp(float(paid["crystal_hp"]))
	return paid


func _respawn_position(hero: Hero, slot: int) -> Vector2:
	var base: Vector2 = _crystal.global_position + Vector2(0.0, _crystal.radius + hero.body_radius() + RESPAWN_GAP)
	return base + Vector2(float(slot) * (hero.body_radius() * 2.5 + 4.0), 0.0)


func _on_crystal_destroyed() -> void:
	announce_run_end(false)


func _hero_row(hero: Hero, peer_id: int) -> Array:
	var aim: Vector2
	var moving := false
	if _guests.has(peer_id):
		aim = (_guests[peer_id]["input"] as RemoteHeroInput).aim
		moving = _guests[peer_id]["moving"]
	else:
		aim = hero.input().aim_point()
		moving = hero.move_direction() != Vector2.ZERO
	var health: HeroHealth = hero.health()
	var anim := 0
	if health.current <= 0.0:
		anim = 4
	elif hero.is_dashing():
		anim = 3
	elif moving:
		anim = 1
	elif hero.is_shooting():
		anim = 2
	return [peer_id, hero.global_position.x, hero.global_position.y, aim.x, aim.y, health.current, health.max_hp, anim]


# --- Enemies ----------------------------------------------------------------------------------------

func _enemy_row(enemy: Enemy) -> Array:
	var type_id: int = int(_type_index.get(str(enemy.get_meta(&"type_id", "")), 0))
	var flags: int = WorldSnapshot.flags_for(enemy.has_state(&"burning"), enemy.has_state(&"wet"), enemy.has_state(&"frozen"), enemy.has_state(&"marked"), _designator != null and _designator.target() == enemy)
	return [_ids.id_of(enemy), type_id, enemy.global_position.x, enemy.global_position.y, enemy.hp_ratio(), flags]


func _on_enemy_entered(node: Node) -> void:
	var enemy := node as Enemy
	if enemy == null:
		return
	var id: int = _ids.id_of(enemy)
	enemy.damaged.connect(func(amount: float, source: StringName, crit: bool) -> void: queue_hit(id, amount, source, crit))
	enemy.died_heavy.connect(func() -> void: enemy.set_meta(&"net_heavy", true))
	# died_with_state comes after died and died_heavy: the heavy flag is known by then.
	enemy.died_with_state.connect(func(at: Vector2, _burning: bool, _frozen: bool) -> void:
		var type_id: int = int(_type_index.get(str(enemy.get_meta(&"type_id", "")), 0))
		queue_fx(&"enemy_died", [id, at.x, at.y, type_id, bool(enemy.get_meta(&"net_heavy", false)), enemy.facing_angle()]))


func _on_coin_collected(at: Vector2, amount: int) -> void:
	queue_fx(&"coin_picked", [at.x, at.y, amount])


# --- Coins ------------------------------------------------------------------------------------------

func _on_coin_added(id: int, at: Vector2, amount: int) -> void:
	_coins[id] = [at.x, at.y, amount]
	_send_event(&"coin_dropped", [id, at.x, at.y, amount])


func _on_coin_removed(id: int) -> void:
	if _coins.erase(id):
		_send_event(&"coin_gone", [id])


# --- Towers -----------------------------------------------------------------------------------------

func _on_tower_entered(node: Node) -> void:
	if node is Tower:
		_announce_tower.call_deferred(node as Tower)


func _announce_tower(tower: Tower) -> void:
	if not is_instance_valid(tower) or not tower.is_inside_tree() or tower.record() == null:
		return
	var id: int = _ids.id_of(tower)
	_towers[id] = tower
	_tower_sent[id] = _tower_key(tower)
	_send_event(&"tower_placed", _tower_placed_args(id, tower))


func _tower_placed_args(id: int, tower: Tower) -> Array:
	return [id, String(tower.record().kind), tower.global_position.x, tower.global_position.y, tower.record().level]


func _on_tower_exiting(node: Node) -> void:
	var id: int = NetIds.peek(node)
	if id != 0 and _towers.erase(id):
		_tower_sent.erase(id)
		_tower_fx_sent.erase(id)
		_send_event(&"tower_removed", [id])


func _tower_key(tower: Tower) -> Array:
	return [tower.record().level, roundi(tower.life_fraction() / TOWER_HP_STEP), tower.is_wrecked()]


func _refresh_towers() -> void:
	for id: int in _towers:
		var tower: Tower = _towers[id]
		if not is_instance_valid(tower) or tower.record() == null:
			continue
		var key: Array = _tower_key(tower)
		if key != _tower_sent.get(id):
			_tower_sent[id] = key
			_send_event(&"tower_changed", [id, key[0], tower.life_fraction(), key[2]])
	_refresh_links()
	_refresh_tower_fx()


## Announces the links between towers (reliable, [code]links_set(pairs)[/code]) when they changed.
func _refresh_links() -> void:
	if _placer == null:
		return
	var pairs: Array = _link_pairs()
	if pairs != _links_sent:
		_links_sent = pairs
		_send_event(&"links_set", [pairs])


## The links as sorted [net id, net id] pairs (towers of a wreck have none).
func _link_pairs() -> Array:
	var net_of: Dictionary = {}  # Record id -> net id.
	for id: int in _towers:
		var tower: Tower = _towers[id]
		if is_instance_valid(tower) and tower.record() != null:
			net_of[tower.record().id] = id
	var seen: Dictionary = {}
	var pairs: Array = []
	for id: int in _towers:
		var tower: Tower = _towers[id]
		if not is_instance_valid(tower) or tower.record() == null:
			continue
		for entry: Dictionary in _placer.links_of(tower.record()):
			var partner: int = int(net_of.get(int(entry["partner"]), 0))
			if partner == 0:
				continue
			var pair: Array = [mini(id, partner), maxi(id, partner)]
			if not seen.has(pair):
				seen[pair] = true
				pairs.append(pair)
	pairs.sort()
	return pairs


## Queues [code]tower_fx(tower_id, state)[/code] when what a tower draws on its own canvas
## changed; a lasting state (cone, spiral) is repeated every second and its end announced.
func _refresh_tower_fx() -> void:
	var now: int = _now_ms()
	for id: int in _towers:
		var tower: Tower = _towers[id]
		if not is_instance_valid(tower):
			continue
		var behaviour: TowerBehaviour = tower.behaviour()
		if behaviour == null:
			continue
		var state: Array = behaviour.visual_state()
		var last: Array = _tower_fx_sent.get(id, [[], 0])
		var continuous: bool = behaviour.visual_continuous()
		if state.is_empty():
			if continuous and not (last[0] as Array).is_empty():
				queue_fx(&"tower_fx", [id, state])
			_tower_fx_sent[id] = [state, now]
		elif state != last[0] or (continuous and now - int(last[1]) >= TOWER_FX_REPEAT_MS):
			queue_fx(&"tower_fx", [id, state])
			_tower_fx_sent[id] = [state, now]


# --- Announced zones --------------------------------------------------------------------------------

func _on_zone_entered(node: Node) -> void:
	if node is TelegraphZone:
		_announce_zone.call_deferred(node as TelegraphZone)
	else:
		_on_fx_node_entered(node)


func _announce_zone(zone: TelegraphZone) -> void:
	if not is_instance_valid(zone) or not zone.is_inside_tree():
		return
	if zone.color() != TelegraphZone.OUTLINE_COLOR:
		_announce_fx(zone)  # Friendly (cyan) zones travel on the effects channel.
		return
	var id: int = _ids.id_of(zone)
	var follow: Node2D = zone.follow_target()
	var follow_id: int = NetIds.peek(follow) if is_instance_valid(follow) else 0
	_zones[id] = [zone.global_position.x, zone.global_position.y, zone.radius(), zone.duration(), follow_id, _now_ms()]
	_send_event(&"zone_started", [id, zone.global_position.x, zone.global_position.y, zone.radius(), zone.duration(), follow_id])


func _on_zone_exiting(node: Node) -> void:
	var id: int = NetIds.peek(node)
	if id != 0 and _zones.erase(id):
		_send_event(&"zone_ended", [id])


# --- Shots ------------------------------------------------------------------------------------------

func _on_bullet_entered(node: Node) -> void:
	if node is HeroBullet:
		_announce_shot.call_deferred(node as HeroBullet)
	else:
		_on_fx_node_entered(node)


func _announce_shot(bullet: HeroBullet) -> void:
	if not is_instance_valid(bullet) or not bullet.is_inside_tree():
		return
	var velocity: Vector2 = bullet.velocity()
	var speed: float = velocity.length()
	if speed <= 0.0:
		return
	var at: Vector2 = bullet.global_position
	var source: int = bullet.owner_peer  # 0 = a tower (or unknown).
	var dir: Vector2 = velocity / speed
	for peer_id: int in _ready_peers():
		_shot.rpc_id(peer_id, [source, "bullet", at.x, at.y, dir.x, dir.y, speed, bullet.max_range(), bullet.color()])


# --- Effects channel (coop 2b) ----------------------------------------------------------------------

## Queues the effect [param kind] with [param args] for the next snapshot's [code]_fx[/code] batch
## (sent to the ready guests only, then cleared). Kinds the guest does not know are ignored by it.
## Dropped when no guest is ready or the batch is full.
func queue_fx(kind: StringName, args: Array) -> void:
	if _fx_batch.size() >= MAX_FX_ENTRIES or not _has_peers():
		return
	_fx_batch.append([kind, args])


## Queues one hit for the guests' damage numbers; hits of the same enemy and source in one batch
## are summed ([method FxCodec.aggregate_hits]).
func queue_hit(enemy_id: int, amount: float, source: StringName, crit: bool) -> void:
	if _fx_hits.size() < MAX_FX_ENTRIES * 4 and _has_peers():
		_fx_hits.append([enemy_id, amount, source, crit])


## Takes the pending batch (header [code][&"t", [t]][/code] first), or [code][][/code] when empty.
func _take_fx(t: int) -> Array:
	var entries: Array = []
	for hit: Array in FxCodec.aggregate_hits(_fx_hits):
		entries.append([&"hit", hit])
	_hits_sent += entries.size()
	_fx_sent += _fx_batch.size()
	_fx_hits.clear()
	var batch: Array = entries + _fx_batch  # Hits first: a death in the same batch still finds its enemy.
	_fx_batch = []
	if batch.is_empty():
		return []
	batch.push_front([&"t", [t]])
	return batch


func _on_main_child_entered(node: Node) -> void:
	_on_fx_node_entered(node)


func _on_fx_node_entered(node: Node) -> void:
	if FxCodec.key_of(node) != &"" or node is Line2D:
		_announce_fx.call_deferred(node)


## Sends [code]fx_spawn[/code] for a transmitted effect (its parameters are read now, after the
## code that created it placed it) and watches its end when the guest's copy must end with it.
func _announce_fx(node: Node) -> void:
	if not is_instance_valid(node) or not node.is_inside_tree():
		return
	var key: StringName = FxCodec.key_of(node)
	if key == &"":
		return  # Also a Line2D that is not an ice hop.
	var params: Array = FxCodec.params_of(node)
	if params.size() < 2:
		return
	var id: int = _ids.id_of(node)
	queue_fx(&"fx_spawn", [id, key] + params)
	match key:
		&"fireball":
			(node as Fireball).exploded.connect(_on_fireball_exploded.bind(id))
		&"arrow":
			node.tree_exiting.connect(_on_arrow_exiting.bind(node as Node2D, id))


func _on_fireball_exploded(at: Vector2, id: int) -> void:
	queue_fx(&"fx_end", [id, at.x, at.y])


func _on_arrow_exiting(arrow: Node2D, id: int) -> void:
	queue_fx(&"fx_end", [id, arrow.global_position.x, arrow.global_position.y])


# --- Plumbing ---------------------------------------------------------------------------------------

func _watch(parent: Node, entered: Callable, exiting: Callable) -> void:
	if parent == null:
		return
	parent.child_entered_tree.connect(entered)
	if exiting.is_valid():
		parent.child_exiting_tree.connect(exiting)
	for child: Node in parent.get_children():
		entered.call(child)


## Guests that sent `_guest_ready` and are still connected: the only ones that receive snapshots and
## events (their CoopNet node exists).
func _ready_peers() -> Array[int]:
	var result: Array[int] = []
	if not is_inside_tree() or multiplayer.multiplayer_peer == null:
		return result
	var connected: PackedInt32Array = multiplayer.get_peers()
	for peer_id: int in _guests:
		if _guests[peer_id]["ready"] and connected.has(peer_id):
			result.append(peer_id)
	return result


func _has_peers() -> bool:
	return not _ready_peers().is_empty()


## Wave [param wave_number] is won: the ready guests get [code]wave_won(wave, crystal_ratio)[/code]
## (the crystal's life fraction) to earn their crystals. Once per wave: a repeat is ignored.
func announce_wave_won(wave_number: int) -> void:
	if wave_number <= _last_wave_won or _crystal == null or _crystal.max_hp <= 0.0:
		return
	_last_wave_won = wave_number
	_send_event(&"wave_won", [wave_number, _crystal.current_hp / _crystal.max_hp])


func _send_event(event_name: StringName, args: Array) -> void:
	for peer_id: int in _ready_peers():
		_event.rpc_id(peer_id, event_name, args)
