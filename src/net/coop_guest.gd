## The co-op guest side (étape 2a): no simulation. It feeds a [WorldView] with the host's
## snapshots and events, copies the shared state ([GameState], the crystal, the local hero's hit
## points) from them, draws the other players' and the towers' shots as visual bullets, and sends
## the local hero's position and aim to the host 30 times a second.
## The local hero moves by itself (immediate response); its hit points only come from the host.
## It also watches the link: no snapshot for [constant STALE_MS] shows « Connexion à l'hôte… »; a gap
## (a sleeping browser tab, a long frame) clears the coins, towers, zones and visual shots and asks
## the host to send the world again; no snapshot for [constant LOST_MS] emits [signal host_silent].
## Named "CoopNet" like the host's node (see [CoopNetBase]).
class_name CoopGuest
extends CoopNetBase

## The run is over (the crystal fell). Relayed from the host's [code]run_ended[/code] event.
signal run_ended(victory: bool, wave_number: int)

## A hero came back at the crystal and the team paid for it: [param text] is the banner to show.
signal respawn_announced(text: String)
## The host's shop gave an item to a player: [param text] is the banner to show.
signal shop_announced(text: String)

## The host confirmed the card of this guest: the caller gives it to the local hero (unlock card or take).
signal card_received(card: CardDef)

## The host confirmed the treasure item of this guest: the caller gives it to the local hero.
signal item_received(item: ItemDef)

## The host has been silent for [constant LOST_MS]: it most likely left (or its tab sleeps).
signal host_silent
## The host won wave [param wave]; [param crystal_ratio] is the crystal's life fraction (0..1).
signal wave_won_received(wave: int, crystal_ratio: float)

## Démocrachie: the host opened (or sent again) the tower plan of the BUILD screen; see
## [method plan_data].
signal plan_opened(data: Dictionary)

## Démocrachie: the host resolved the tower plans; [param summary] is the banner to show.
signal plan_resolved(summary: String)

## Seconds between two inputs sent to the host (30 per second).
const SEND_INTERVAL := 1.0 / 30.0
## Seconds between two `_guest_ready` calls while no snapshot has arrived (the host's node may
## not exist yet when the first one is sent).
const READY_RETRY_INTERVAL := 0.5
## Seconds between two `[coop] tick` log lines (read by the browser test).
const LOG_INTERVAL := 2.0
## Milliseconds without a snapshot before the « Connexion à l'hôte… » banner.
const STALE_MS := 1500
## Milliseconds without a snapshot (and without this guest's own game loop being frozen) before
## the host is given up on. Long on purpose: a host that merely switched tab must not end the game.
const LOST_MS := 15000
## A gap between two snapshots longer than this (ms) triggers a resync.
const SNAPSHOT_GAP_MS := 1500
## A single frame longer than this (ms) means this guest's own tab slept: it triggers a resync.
const FRAME_GAP_MS := 1000
## Minimum milliseconds between two resync requests.
const RESYNC_MIN_MS := 1000
## Minimum milliseconds between two `[coop] got countdown` log lines.
const COUNTDOWN_LOG_MS := 1000
## Radius of the visual bullets when none was given to [method set_shots].
const DEFAULT_BULLET_RADIUS := 5.0
## A batch dated more than this many milliseconds before the latest snapshot (or, by arrival time,
## older than the usual delay by this much) is dropped: a tab back from the background.
const FX_STALE_MS := 500
## Most effect copies alive at once.
const MAX_FX_NODES := 128
## Extra pixels around an enemy's body where a left click designates it (see [method set_click_margin]).
const DEFAULT_CLICK_MARGIN := 12.0
## When the list of visual bullets reaches this size, the freed ones are dropped from it.
const MAX_TRACKED_BULLETS := 64

var _view: WorldView
var _click_margin: float = DEFAULT_CLICK_MARGIN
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
var _profile: Dictionary = {}
var _since_log := 0.0
var _banner: GuestBanner
var _own_screen_open := false  # His card or treasure screen: the banner hides for it.
var _map_screen: WorldMapScreen  # The host's map, read only (optional).
var _map_waves_per_world := 1
var _map_color := Color.WHITE  # The host's team colour: the place he hovers.
var _rest_screen: RestScreen  # Démocrachie only: with it, the guest votes on the map and at the rest.
var _ranks: Array[int] = []  # The lobby's peer ids, sorted (colours of the voters' dots).
var _team_colors: PackedColorArray = PackedColorArray()
var _vote_seq := -1  # Number of the screen voted on, from the latest `votes` or `shop_shown`.
var _shop_screen: ShopScreen  # Démocrachie only: the voted shop.
var _shop_items: ItemCatalog
var _plan_stats: TowerStats  # Démocrachie: rebuilds the copy of the host's reserve.
var _plan: Dictionary = {}  # See plan_data().
var _countdown_label: CountdownLabel  # Seconds left to decide, from the snapshots (optional).
var _countdown_log_ms: int = -COUNTDOWN_LOG_MS
var _ready_button: ReadyButton  # « Prêt », only when the lobby turned the countdown off (optional).
var _ready_args: Array = [0, 0, -1, -1]  # Latest [code]ready_count[/code]: ready, total, seq, phase.
var _ready_seq := -1  # Number of the screen the button is shown for, sent with each click.
var _clock: Callable = Callable()
var _last_snapshot_ms: int = 0
var _last_frame_ms: int = 0
var _last_resync_ms: int = -RESYNC_MIN_MS
var _resyncs := 0
var _lost_emitted := false
var _visual_bullets: Array[HeroBullet] = []
var _caster: AbilityCaster
var _card_screen: CardChoiceScreen
var _offer_delay := 0.0  # Seconds an offer received after a wave_won waits (the crystal banner).
var _offers_held_until_ms: int = 0
var _held_offer: Array = []  # cards_offered args waiting for the banner to go, [] when none.
var _catalog: CardCatalog
var _treasure_screen: TreasureScreen
var _items: ItemCatalog
var _special_card: Callable = Callable()  # Callable(card_id) -> CardDef for ids the catalog lacks (unlock cards).
var _names: Dictionary = {}  # peer_id -> pseudo (from the lobby's players)
var _fx_nodes: Dictionary = {}  # fx id -> visual copy
var _fx_root: Node2D  # Enemies parent of the copies: always childless, so a copy can hurt nothing.
var _fx_count := 0
var _fx_applied := 0  # Effect entries (hits excluded) applied since the start (`fx=` in the log).
var _hits_applied := 0  # Hit entries applied to a shown enemy (`hits=`).
var _got_log_ms: Dictionary = {}  # kind -> msec of the last `[coop] got <kind>` line.
var _casts_sent := 0  # Casts sent to the host (`casts=`).
var _numbers: DamageNumbers  # Damage numbers fed by the host's `hit` entries (optional).
var _gold_fx: GoldPickupFx  # Gold pickup effect fed by `coin_picked` (optional).
var _impact: ImpactFeedback  # Shakes on heavy deaths (optional).
var _shakes := 0
var _host_t: int = -1  # Host clock of the latest snapshot.
var _offsets: Array = []  # [arrival_ms, arrival - host clock] over the last WorldView.OFFSET_WINDOW_MS ms.
var _min_offset: int = 1 << 60  # Smallest (arrival - host clock) over that window, ms.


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
	_last_snapshot_ms = _now_ms()
	_last_frame_ms = _last_snapshot_ms


## Gives the guest the caster of its hero (prediction mode): it sends the casts to the host, and the
## host's [code]cast_rejected[/code] and [code]ability_unlocked[/code] events correct it.
func set_caster(caster: AbilityCaster) -> void:
	_caster = caster
	caster.set_predict(func(slot: StringName, aim: Vector2) -> void:
		if _connected():
			_casts_sent += 1
			send_cast(slot, aim))


## Gives the guest the card screen (coop 3): the host's [code]cards_offered[/code] fill it, a click sends
## the choice, the reroll button asks the host. [param special_card] is a
## [code]func(card_id: String) -> CardDef[/code] for the ids [param catalog] does not know
## (« Nouvelle compétence »). The card is only given to the hero when the host confirms it.
func set_card_screen(screen: CardChoiceScreen, catalog: CardCatalog, special_card: Callable = Callable()) -> void:
	_card_screen = screen
	_catalog = catalog
	_special_card = special_card
	screen.card_chosen.connect(func(card: CardDef) -> void:
		if _connected():
			send_choice(&"card", [card.id]))
	screen.reroll_requested.connect(func() -> void:
		if _connected():
			send_choice(&"reroll", []))
	if _state != null and not _state.phase_changed.is_connected(_on_phase_changed):
		_state.phase_changed.connect(_on_phase_changed)


## How long (seconds) a card offer received right after [code]wave_won[/code] waits before it opens,
## so « +N cristaux » is seen first, like in solo. 0 (default) shows offers at once.
func set_offer_delay(seconds: float) -> void:
	_offer_delay = seconds


## Gives the guest the treasure screen (coop 3): the host's [code]treasure_offered[/code] fill it and a
## click sends the pick ([code]treasure_item[/code] or [code]treasure_plan[/code]). The item or plan is
## only given to the hero when the host confirms it ([signal item_received], [signal card_received]).
## [param items] and [param cards] resolve the offered ids.
func set_treasure_screen(screen: TreasureScreen, items: ItemCatalog, cards: CardCatalog) -> void:
	_treasure_screen = screen
	_items = items
	_catalog = cards
	screen.item_chosen.connect(func(item: ItemDef) -> void:
		_set_treasure_open(false)
		if _connected():
			send_choice(&"treasure_item", [item.id]))
	screen.plan_chosen.connect(func(plan: CardDef) -> void:
		_set_treasure_open(false)
		if _connected():
			send_choice(&"treasure_plan", [plan.id]))
	if _state != null and not _state.phase_changed.is_connected(_on_phase_changed):
		_state.phase_changed.connect(_on_phase_changed)


## Gives the guest the map screen (coop 4a): the host's [code]map_shown[/code] opens it read only,
## [code]map_hover[/code] circles the place he hovers in [param host_color], [code]map_closed[/code]
## hides it. [param waves_per_world] builds the guest's copy of the [WorldRun].
func set_map_screen(screen: WorldMapScreen, waves_per_world: int = 1, host_color: Color = NetConfig.default_team_colors()[0]) -> void:
	_map_screen = screen
	_map_waves_per_world = waves_per_world
	_map_color = host_color


## Démocrachie: the guest votes. Call after [method set_map_screen]: a choosing map becomes
## clickable, the host's [code]rest_shown[/code] opens [param rest_screen] in vote mode, and
## [code]votes[/code] puts the voters' dots ([param team_colors] by rank of [param players]) on both.
func set_vote_mode(rest_screen: RestScreen, players: Array[Dictionary], team_colors: PackedColorArray) -> void:
	_rest_screen = rest_screen
	_team_colors = team_colors
	_ranks.clear()
	for player: Dictionary in players:
		_ranks.append(int(player["peer_id"]))
	_ranks.sort()
	_map_screen.place_voted.connect(func(index: int) -> void: _send_vote(str(index)))
	rest_screen.rest_voted.connect(_send_vote)


## Démocrachie: the guest votes at the shop. The host's [code]shop_shown[/code] opens [param screen]
## in vote mode, his ballot goes to the host at each change and « Partir » says « Prêt ». Call after
## [method set_vote_mode] and [method set_ready_button].
func set_shop_screen(screen: ShopScreen, items: ItemCatalog) -> void:
	_shop_screen = screen
	_shop_items = items
	screen.ballot_changed.connect(func(ballot: Dictionary) -> void:
		if _connected():
			send_choice(&"vote", [_vote_seq, ballot]))
	screen.ready_requested.connect(func() -> void:
		if is_instance_valid(_ready_button):
			_ready_button.toggle())
	if is_instance_valid(_ready_button):
		_ready_button.toggled.connect(func(ready: bool) -> void: screen.set_leave_state(true, ready))
		_ready_button.screen_opened.connect(func() -> void: screen.set_leave_state(true, false))
	_state.gold_changed.connect(func(gold: int) -> void:
		if screen.visible:
			screen.refresh(gold, screen.crystal_full()))


## Démocrachie: with the tower values [param stats], the guest keeps what [code]plan_open[/code]
## gives ([method plan_data]).
func set_plan_stats(stats: TowerStats) -> void:
	_plan_stats = stats


## The latest plan opened by the host, empty before the first: [code]seq[/code], [code]reserve[/code]
## (a [TowerReserve] copy), [code]gold[/code], [code]cost_factor[/code], [code]upgrade_factor[/code],
## [code]unlocked[/code] (PackedStringArray of kinds), [code]evolvable[/code] (record ids) and
## [code]fusion_pairs[/code] ([code][a, b, legendary_id][/code]). The same [code]seq[/code] again is
## the same screen, sent again after a resync.
func plan_data() -> Dictionary:
	return _plan.duplicate()


## Sends the guest's whole [param plan] for the screen of [method plan_data] (the last one counts).
func send_plan(plan: TowerPlan) -> void:
	if not _plan.is_empty() and _connected():
		send_choice(&"plan", [_plan["seq"], plan.to_wire()])


## [code]plan_open(seq, reserve_wire, gold, cost_factor, upgrade_factor, unlocked_kinds,
## evolvable_ids, fusion_pairs)[/code]; damaged data is ignored.
func _on_plan_open(args: Array) -> void:
	if _plan_stats == null or args.size() < 8 or not args[0] is int or not args[1] is Array or not args[2] is int or not args[3] is float \
			or not args[4] is float or not args[5] is PackedStringArray or not args[6] is Array or not args[7] is Array:
		return
	var reserve: TowerReserve = TowerReserve.from_wire(args[1], _plan_stats)
	if reserve == null or not args[6].all(func(id: Variant) -> bool: return id is int) \
			or not args[7].all(func(pair: Variant) -> bool: return pair is Array and pair.size() == 3 and pair[0] is int and pair[1] is int and pair[2] is String):
		return
	_plan = {"seq": args[0], "reserve": reserve, "gold": args[2], "cost_factor": args[3], "upgrade_factor": args[4],
			"unlocked": args[5], "evolvable": args[6], "fusion_pairs": args[7]}
	plan_opened.emit(plan_data())
	print("[coop] got plan_open seq=%d towers=%d gold=%d" % [args[0], reserve.records().size(), args[2]])


## [code]shop_shown(seq, item_ids, repair_cost, repair_hp, crystal_full, prices, peers, receivers)[/code];
## damaged data is ignored.
func _on_shop_shown(args: Array) -> void:
	if _shop_screen == null or args.size() < 8 or not args[0] is int or not args[1] is Array or not args[2] is int or not args[3] is float \
			or not args[4] is bool or not args[5] is Array or not args[6] is Array or not args[7] is Dictionary or args[1].size() != args[5].size():
		return
	var items: Array[ItemDef] = []
	var prices: Dictionary = {}
	for i: int in args[1].size():
		var item: ItemDef = _shop_items.get_item(args[1][i]) if args[1][i] is String else null
		if item == null or not args[5][i] is int:
			return
		items.append(item)
		prices[item.id] = args[5][i]
	var players: Array[Dictionary] = []
	for peer_id: Variant in args[6]:
		if not peer_id is int:
			return
		var color: Color = _team_colors[clampi(_ranks.find(peer_id), 0, _team_colors.size() - 1)]
		players.append({"peer_id": peer_id, "name": str(_names.get(peer_id, "")), "color": color, "spec_id": ""})
	players.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["peer_id"] < b["peer_id"])
	var receivers: Dictionary = args[7]
	_vote_seq = args[0]
	_shop_screen.set_can_receive(func(peer_id: int, item: ItemDef) -> bool:
		var allowed: Variant = receivers.get(item.id)
		return allowed is Array and (allowed as Array).has(peer_id))
	_shop_screen.set_recipients(players)
	_shop_screen.open_vote(items, _shop_items, _state.gold, args[4], _peer_id(), prices, args[2], args[3], args[0])
	var can_say_ready: bool = is_instance_valid(_ready_button)
	# The button may still hold the previous screen's « Prêt » (its snapshot has not arrived yet).
	_shop_screen.set_leave_state(can_say_ready, can_say_ready and _ready_seq == _vote_seq and _ready_button.is_ready_pressed())
	_refresh_banner_screen()
	print("[coop] shop_shown")


func _set_shop_open(open: bool) -> void:
	if not open and _shop_screen != null:
		_shop_screen.close()
	_refresh_banner_screen()


func _send_vote(option: String) -> void:
	if _connected():
		send_choice(&"vote", [_vote_seq, option])


## [code]votes(seq, tally)[/code]: damaged data is ignored.
func _on_votes(args: Array) -> void:
	if _rest_screen == null or args.size() < 2 or not args[0] is int or not args[1] is Dictionary:
		return
	_vote_seq = args[0]
	VoteDots.show_tally(args[1], _ranks, _team_colors, _map_screen, _rest_screen, _shop_screen)


## [code]rest_shown(hero_heal, crystal_heal, hero_full, crystal_full)[/code]; damaged data is ignored.
func _on_rest_shown(args: Array) -> void:
	if _rest_screen == null or args.size() < 4 or not args[0] is float or not args[1] is float or not args[2] is bool or not args[3] is bool:
		return
	_rest_screen.open(args[0], args[1], args[2], args[3], false, true)
	_refresh_banner_screen()
	print("[coop] rest_shown")


func _set_rest_open(open: bool) -> void:
	if not open and _rest_screen != null:
		_rest_screen.close()
	_refresh_banner_screen()


## [code]map_shown(map_wire, run, preview, choosing)[/code]; damaged data is ignored.
func _on_map_shown(args: Array) -> void:
	if _map_screen == null or args.size() < 4 or not args[0] is Array or not args[1] is Array or not args[2] is String or not args[3] is bool:
		return
	var map: WorldMap = WorldMap.from_wire(args[0])
	if map == null:
		return
	var run := WorldRun.new(_map_waves_per_world)
	run.start_world(map)
	if not run.apply_wire(args[1]):
		return
	if _rest_screen != null and args[3]:
		_map_screen.open(run, args[2], true, "", true)  # Démocrachie: he votes.
	else:
		_map_screen.open_read_only(run, args[2], "")
	_refresh_banner_screen()
	print("[coop] map_shown choosing=%s" % str(args[3]))


func _set_map_open(open: bool) -> void:
	if not open and _map_screen != null:
		_map_screen.close()
	_refresh_banner_screen()


## The card and treasure screens close and the wait text goes when their phase is over.
func _on_phase_changed(phase: GameState.Phase) -> void:
	if phase != GameState.Phase.CARD_CHOICE:
		_held_offer = []
	if phase != GameState.Phase.CARD_CHOICE and _card_screen != null:
		_card_screen.visible = false
		if phase != GameState.Phase.PLACE:
			_set_treasure_open(false)
	if phase != GameState.Phase.PLACE and _treasure_screen != null:
		_treasure_screen.visible = false
		_set_treasure_open(false)
	if phase != GameState.Phase.CARD_CHOICE and phase != GameState.Phase.PLACE and is_instance_valid(_banner):
		_banner.set_waiting(false)


func _set_treasure_open(open: bool) -> void:
	_own_screen_open = open
	_refresh_banner_screen()


## The banner stays hidden under a screen of the guest's own and under the host's map (which is not
## closed by a phase change here: the map may arrive before the snapshot of its phase).
func _refresh_banner_screen() -> void:
	if is_instance_valid(_banner):
		_banner.set_screen_open(_own_screen_open or (_map_screen != null and _map_screen.visible) or (_rest_screen != null and _rest_screen.visible) or (_shop_screen != null and _shop_screen.visible))


## [code]treasure_offered(item_ids, plan_id)[/code]: shows the guest's own treasure ([code]""[/code]: no plan).
func _on_treasure_offered(args: Array) -> void:
	if args.size() < 2 or not (args[0] is Array) or _treasure_screen == null or _items == null:
		return
	var items: Array[ItemDef] = []
	for id: Variant in args[0]:
		var item: ItemDef = _items.get_item(str(id))
		if item != null:
			items.append(item)
	var plan: CardDef = null
	if str(args[1]) != "" and _catalog != null:
		plan = _catalog.get_card(str(args[1]))
	if items.is_empty() and plan == null:
		return
	_treasure_screen.open(items, plan)
	_set_treasure_open(true)


## [code]item_taken(peer_id, item_id)[/code]: the guest's own item goes to its hero and its screen closes.
func _on_item_taken(args: Array) -> void:
	if args.size() < 2 or int(args[0]) != _peer_id():
		return
	if _treasure_screen != null:
		_treasure_screen.visible = false
	_set_treasure_open(false)
	var item: ItemDef = _items.get_item(str(args[1])) if _items != null else null
	if item != null:
		item_received.emit(item)


## [code]shop_given(peer_id, item_id)[/code]: « Pseudo reçoit Objet ».
func _on_shop_given(args: Array) -> void:
	if args.size() < 2 or not args[0] is int or not args[1] is String or _items == null:
		return
	var item: ItemDef = _items.get_item(args[1])
	if item != null:
		shop_announced.emit(shop_text(str(_names.get(args[0], "")), item.display_name))


## The card of [param card_id]: from the catalog, else from the special resolver (null when unknown).
func _resolve_card(card_id: String) -> CardDef:
	var card: CardDef = _catalog.get_card(card_id) if _catalog != null else null
	if card == null and _special_card.is_valid():
		card = _special_card.call(card_id) as CardDef
	return card


## [code]cards_offered(card_ids, reroll_cost, can_reroll)[/code]: shows the guest's own offer.
func _on_cards_offered(args: Array) -> void:
	if args.size() < 3 or not (args[0] is Array) or _card_screen == null:
		return
	var cards: Array[CardDef] = []
	for id: Variant in args[0]:
		var card: CardDef = _resolve_card(str(id))
		if card != null:
			cards.append(card)
	if cards.is_empty():
		return
	var wait_ms: int = _offers_held_until_ms - _now_ms()
	if wait_ms > 0 and is_inside_tree():
		var was_waiting: bool = not _held_offer.is_empty()
		_held_offer = args  # A refreshed offer replaces the held one.
		if not was_waiting:
			get_tree().create_timer(wait_ms / 1000.0, false).timeout.connect(_show_held_offer)
		return
	_held_offer = []
	_card_screen.show_cards(cards, int(args[1]), bool(args[2]))
	_set_treasure_open(true)  # His own screen is open: « L'hôte prépare la suite… » stays hidden.


func _show_held_offer() -> void:
	if _held_offer.is_empty():
		return
	var args: Array = _held_offer
	_held_offer = []
	_offers_held_until_ms = 0
	_on_cards_offered(args)


## [code]card_taken(peer_id, card_id)[/code]: the guest's own card goes to its hero and its screen closes.
func _on_card_taken(args: Array) -> void:
	if args.size() < 2 or int(args[0]) != _peer_id():
		return
	if _card_screen != null:
		_card_screen.visible = false
		_set_treasure_open(false)
	if _treasure_screen != null:  # A plan taken at the treasure comes back as a card.
		_treasure_screen.visible = false
		_set_treasure_open(false)
	var card: CardDef = _resolve_card(str(args[1]))
	if card != null:
		card_received.emit(card)


## [code]waiting(pending_peer_ids)[/code]: « En attente des autres joueurs… » once this guest chose.
func _on_waiting(args: Array) -> void:
	if args.is_empty() or not (args[0] is Array) or not is_instance_valid(_banner):
		return
	var pending: Array = args[0]
	_banner.set_waiting(not pending.is_empty() and not pending.has(_peer_id()))


## Gives the guest the nodes the host's hits, deaths and pickups feed: the damage numbers, the gold
## pickup effect and the impact feedback (each optional, null = not shown).
func set_feedback(numbers: DamageNumbers, gold_fx: GoldPickupFx, impact: ImpactFeedback) -> void:
	_numbers = numbers
	_gold_fx = gold_fx
	_impact = impact


## How many shakes the heavy deaths asked for since the start.
func shake_count() -> int:
	return _shakes


## Sets the margin around an enemy's body inside which a click designates it (the solo value of the
## designation click margin).
func set_click_margin(margin: float) -> void:
	_click_margin = margin


## Left click in combat on an enemy view: designates that enemy on the host (the last designation wins).
## Not while the local hero is dead, nor outside combat; clicks the HUD consumed never arrive here.
func _unhandled_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	if not input_allowed() or not _connected() or not is_instance_valid(_view) or _state == null or _state.phase != GameState.Phase.COMBAT:
		return
	if designate_at(_view.to_local(_view.get_global_mouse_position())):
		get_viewport().set_input_as_handled()


## Designates the enemy shown at [param point] (the [WorldView]'s coordinates), if any. Returns whether
## one was found (and the host told).
func designate_at(point: Vector2) -> bool:
	var id: int = _view.enemy_id_at(point, _click_margin)
	if id == 0:
		return false
	send_designate(id)
	return true


## Gives the guest the pseudos of the players ([method LobbyState.players] entries), for the banners.
func set_players(players: Array[Dictionary]) -> void:
	for player: Dictionary in players:
		_names[int(player["peer_id"])] = str(player.get("name", ""))


## The banner that shows « Connexion à l'hôte… » while snapshots do not arrive.
func set_banner(banner: GuestBanner) -> void:
	_banner = banner


## The number of seconds left to decide, fed by the host's snapshots.
func set_countdown_label(label: CountdownLabel) -> void:
	_countdown_label = label


## The guest's « Prêt » button (countdown off): its clicks are sent to the host, whose
## [code]ready_count(ready, total, seq, phase)[/code] events show and feed it.
func set_ready_button(button: ReadyButton) -> void:
	_ready_button = button
	button.toggled.connect(_send_ready_choice)
	_state.phase_changed.connect(_refresh_ready_button.unbind(1))
	_refresh_ready_button()


## Shows the button only when the screen of the latest [code]ready_count[/code] is the one seen here:
## the event and the snapshot that changes the phase arrive in either order. A new screen number
## opens « not ready ».
func _refresh_ready_button() -> void:
	if not is_instance_valid(_ready_button):
		return
	var total: int = _ready_args[1]
	if total <= 0 or _ready_args[3] != int(_state.phase):
		_ready_button.hide_button()
		return
	if _ready_args[2] != _ready_seq:
		_ready_seq = _ready_args[2]
		_ready_button.show_for_screen()
	_ready_button.set_count(_ready_args[0], total)


func _send_ready_choice(ready: bool) -> void:
	if _connected():
		send_choice(&"ready", [ready, _ready_seq])


## Replaces the millisecond clock (default [method Time.get_ticks_msec]) used to measure the gaps.
## For tests; set it before [method setup].
func set_clock(clock: Callable) -> void:
	_clock = clock


## How many resyncs this guest asked for.
func resync_count() -> int:
	return _resyncs


## Where the visual bullets of the other players and of the towers are added, the arena they stop
## at and their radius. Without it, [code]shot[/code] events are ignored.
func set_shots(bullets_parent: Node, arena_rect: Rect2, bullet_radius: float) -> void:
	_bullets_parent = bullets_parent
	_arena_rect = arena_rect
	_bullet_radius = bullet_radius


## Sets the saved progression of the local hero ([method SaveProgress.to_profile]); sent to the host
## with every ready call (the host applies it once per peer, so repeating it is harmless).
func set_profile(profile: Dictionary) -> void:
	_profile = profile


## Tells the host the view is ready: it then resends the path, the towers and the coins and starts
## sending snapshots. The call is repeated every [constant READY_RETRY_INTERVAL] seconds until the
## first snapshot arrives, so the host's node may be created after the guest's.
## Does nothing without a connection to the host.
func announce_ready() -> void:
	_since_ready = 0.0
	if _connected():
		if not _profile.is_empty():
			send_profile(_profile)  # Same reliable channel as ready: the host gets it first.
		send_ready()


func _process(delta: float) -> void:
	var now: int = _now_ms()
	if now - _last_frame_ms > FRAME_GAP_MS:
		# This guest's own loop was frozen (hidden tab): what it shows is stale, and the time that
		# passed says nothing about the host.
		_resync(now)
		_last_snapshot_ms = maxi(_last_snapshot_ms, now)
	_last_frame_ms = now
	check_link(now)
	if not _got_snapshot:
		_since_ready += delta
		if _since_ready >= READY_RETRY_INTERVAL:
			announce_ready()
	_since_log += delta
	if _since_log >= LOG_INTERVAL:
		_since_log = 0.0
		_log_tick()
	if not input_allowed() or not _connected():
		return
	_since_send += delta
	if _since_send < SEND_INTERVAL:
		return
	_since_send = 0.0
	send_input(_hero.global_position, _hero.input().aim_point(), _hero.move_direction() != Vector2.ZERO)


## False while the local hero is dead (or gone): nothing is sent to the host until it respawns.
func input_allowed() -> bool:
	return is_instance_valid(_hero) and not _hero.is_dead()


func _now_ms() -> int:
	return int(_clock.call()) if _clock.is_valid() else Time.get_ticks_msec()


## Looks at the time since the last snapshot at [param now_ms]: shows or hides the « Connexion à
## l'hôte… » banner, and emits [signal host_silent] once after [constant LOST_MS].
func check_link(now_ms: int) -> void:
	var silent: int = now_ms - _last_snapshot_ms
	if is_instance_valid(_banner):
		_banner.set_connecting(silent > STALE_MS)
	if silent > LOST_MS and not _lost_emitted:
		_lost_emitted = true
		print("[coop] host silent for %d ms" % silent)
		host_silent.emit()


## Forgets what the guest displays that events could have left wrong, and asks the host for the
## world again (path, towers, coins, zones). At most once per [constant RESYNC_MIN_MS].
func _resync(now_ms: int) -> void:
	if now_ms - _last_resync_ms < RESYNC_MIN_MS:
		return
	_last_resync_ms = now_ms
	_resyncs += 1
	print("[coop] resync requested (gap)")
	if is_instance_valid(_view):
		_view.clear_world()
		_view.reset_timeline()
	for bullet: HeroBullet in _visual_bullets:
		if is_instance_valid(bullet):
			bullet.queue_free()
	_visual_bullets.clear()
	for fx: Node in _fx_nodes.values():
		if is_instance_valid(fx):
			fx.queue_free()
	_fx_nodes.clear()
	if _connected():
		send_resync()


func _log_tick() -> void:
	if not is_instance_valid(_view) or _state == null:
		return
	var counts: Dictionary = _view.counts()
	print("[coop] tick heroes=%d enemies=%d coins=%d towers=%d phase=%d wave=%d fx=%d hits=%d casts=%d gold=%d" % [
		int(counts["heroes"]) + 1, int(counts["enemies"]), int(counts["coins"]),
		int(counts["towers"]), int(_state.phase), _state.wave_number, _fx_applied, _hits_applied, _casts_sent, _state.gold])


## Logs `[coop] got fx` / `[coop] got hit` when such an entry was just applied, at most twice a second
## per kind: the browser test takes its capture of the effect on that line (the `tick` line comes only
## every 2 s, too late to catch an effect that lasts less than a second).
func _log_got(kind: StringName) -> void:
	var now: int = _now_ms()
	if now - int(_got_log_ms.get(kind, -1000000)) >= 500:
		_got_log_ms[kind] = now
		print("[coop] got %s" % kind)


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
	var now: int = _now_ms()
	if _got_snapshot and now - _last_snapshot_ms > SNAPSHOT_GAP_MS:
		_resync(now)
	_got_snapshot = true
	_last_snapshot_ms = now
	_host_t = maxi(_host_t, snap.t)
	_track_offset(now, now - snap.t)
	_lost_emitted = false
	if is_instance_valid(_banner):
		_banner.set_connecting(false)
	if is_instance_valid(_view):
		_view.push_snapshot(snap, Time.get_ticks_msec())
	_apply_state(snap.state)
	_apply_crystal(snap.crystal)
	_apply_hero(snap.heroes)


## Keeps the smallest (arrival - host clock) of the last [constant WorldView.OFFSET_WINDOW_MS] ms (the same
## sliding minimum as the interpolation's), so a drift in a long session cannot hide every effect.
func _track_offset(now_ms: int, offset: int) -> void:
	_offsets.append([now_ms, offset])
	while _offsets.size() > 1 and now_ms - int(_offsets[0][0]) > WorldView.OFFSET_WINDOW_MS:
		_offsets.pop_front()
	var low: int = offset
	for entry: Array in _offsets:
		low = mini(low, int(entry[1]))
	_min_offset = low


## How many effects this guest has spawned since the start.
func fx_count() -> int:
	return _fx_count


## An effects batch arrived: ignored when stale, else each entry goes to its kind
## (unknown kinds and malformed entries are ignored).
func _on_fx(batch: Array) -> void:
	if batch.is_empty() or not (batch[0] is Array):
		return
	var header: Array = batch[0]
	if header.size() < 2 or header[0] != &"t" or not (header[1] is Array) or (header[1] as Array).is_empty():
		return
	var t: int = int(header[1][0])
	if _host_t >= 0 and _host_t - t > FX_STALE_MS:
		return
	if _min_offset < (1 << 60) and (_now_ms() - t) - _min_offset > FX_STALE_MS:
		return
	for i: int in range(1, batch.size()):
		var entry: Variant = batch[i]
		if entry is Array and (entry as Array).size() >= 2 and (entry as Array)[1] is Array:
			if StringName(entry[0]) != &"hit":
				_fx_applied += 1
				_log_got(&"fx")
			_apply_fx(StringName(entry[0]), entry[1])


func _apply_fx(kind: StringName, args: Array) -> void:
	match kind:
		&"fx_spawn":
			_fx_spawn(args)
		&"fx_end":
			if args.size() >= 3 and FxCodec.numbers(args, 3):
				var node: Node = _fx_nodes.get(int(args[0]))
				if is_instance_valid(node):
					FxCodec.end(node, Vector2(float(args[1]), float(args[2])))
				_fx_nodes.erase(int(args[0]))
		&"tower_fx":
			if args.size() >= 2 and args[0] is int and args[1] is Array and is_instance_valid(_view):
				_view.on_tower_fx(int(args[0]), args[1])
		&"hit":
			_apply_hit(args)
		&"enemy_died":
			_apply_enemy_died(args)
		&"coin_picked":
			if args.size() >= 3 and FxCodec.numbers(args, 3) and is_instance_valid(_gold_fx):
				_gold_fx.play(Vector2(float(args[0]), float(args[1])), int(args[2]))
		_:
			pass  # Unknown kinds are ignored.


## [code]hit(enemy_id, amount, source, crit)[/code]: a damage number above the enemy and its hit
## pose. A hit on an enemy this guest does not show is ignored.
func _apply_hit(args: Array) -> void:
	if args.size() < 4 or not (args[0] is int) or not FxCodec.numbers([args[1]], 1) or not is_instance_valid(_view):
		return
	var id: int = int(args[0])
	if not _view.has_enemy(id):
		return
	_hits_applied += 1
	_log_got(&"hit")
	_view.play_enemy_hit(id)
	if is_instance_valid(_numbers):
		_numbers.report_at(id, _numbers.to_local(_view.to_global(_view.enemy_head(id))), float(args[1]), StringName(args[2]), bool(args[3]))


## [code]enemy_died(enemy_id, x, y, type_id, heavy, facing)[/code]: the death animation of its type,
## a shake when heavy, the pending damage sums shown, and the view removed at once.
func _apply_enemy_died(args: Array) -> void:
	if args.size() < 6 or not (args[0] is int) or not FxCodec.numbers(args.slice(1, 4), 3) or not is_instance_valid(_view):
		return
	var id: int = int(args[0])
	var at := Vector2(float(args[1]), float(args[2]))
	if is_instance_valid(_numbers):
		var head: Vector2 = _view.enemy_head(id) if _view.has_enemy(id) else at
		_numbers.flush_key(id, _numbers.to_local(_view.to_global(head)))
	_view.spawn_death(int(args[3]), at, float(args[5]))
	_view.remove_enemy(id)
	if bool(args[4]):
		_shakes += 1
		if is_instance_valid(_impact):
			_impact.shake(&"small")


## [code]fx_spawn(fx_id, key, x, y, params...)[/code]: a visual copy under the bullets node.
func _fx_spawn(args: Array) -> void:
	if args.size() < 4 or not (args[0] is int) or not (args[1] is StringName or args[1] is String):
		return
	if _bullets_parent == null or not is_instance_valid(_bullets_parent):
		return
	if _fx_nodes.size() >= MAX_FX_NODES:
		var alive: Dictionary = {}
		for id: Variant in _fx_nodes:
			if is_instance_valid(_fx_nodes[id]):
				alive[id] = _fx_nodes[id]
		_fx_nodes = alive
		if _fx_nodes.size() >= MAX_FX_NODES:
			return
	if _fx_root == null:
		_fx_root = Node2D.new()
		_fx_root.name = "FxNoEnemies"
		add_child(_fx_root)
	var node: Node2D = FxCodec.spawn(StringName(args[1]), _bullets_parent, args.slice(2), _fx_root)
	if node != null:
		_fx_nodes[int(args[0])] = node
		_fx_count += 1


## An event arrived: shots and the guest's own respawn are handled here, the end of the run is
## relayed, everything else goes to the view.
func _on_event(event_name: StringName, args: Array) -> void:
	match event_name:
		&"shot":
			_spawn_shot(args)
		&"hero_respawned":
			if args.size() >= 3 and int(args[0]) == _peer_id() and is_instance_valid(_hero):
				_hero.set_dead_state(false)
				_hero.cancel_dash()
				_hero.set_remote_position(Vector2(float(args[1]), float(args[2])))
		&"respawn_paid":
			_on_respawn_paid(args)
		&"cards_offered":
			_on_cards_offered(args)
		&"card_taken":
			_on_card_taken(args)
		&"treasure_offered":
			_on_treasure_offered(args)
		&"item_taken":
			_on_item_taken(args)
		&"shop_given":
			_on_shop_given(args)
		&"waiting":
			_on_waiting(args)
		&"map_shown":
			_on_map_shown(args)
		&"map_hover":
			if _map_screen != null and args.size() >= 1 and args[0] is int:
				_map_screen.set_highlight(args[0], _map_color)
		&"map_closed":
			_set_map_open(false)
		&"votes":
			_on_votes(args)
		&"vote_resolved":
			if args.size() >= 3:
				print("[coop] got vote_resolved kind=%s result=%s tie=%s" % [args[0], args[1], str(args[2])])
		&"rest_shown":
			_on_rest_shown(args)
		&"rest_closed":
			_set_rest_open(false)
		&"shop_shown":
			_on_shop_shown(args)
		&"shop_closed":
			_set_shop_open(false)
		&"plan_open":
			_on_plan_open(args)
		&"plan_resolved":
			if args.size() >= 1 and args[0] is String:
				_plan = {}
				print("[coop] got plan_resolved")
				plan_resolved.emit(args[0])
		&"ready_count":
			if args.size() >= 4:
				_ready_args = [int(args[0]), int(args[1]), int(args[2]), int(args[3])]
				_refresh_ready_button()
		&"wave_won":
			if args.size() >= 2:
				_offers_held_until_ms = _now_ms() + int(_offer_delay * 1000.0)
				wave_won_received.emit(int(args[0]), float(args[1]))
		&"cast_rejected":
			if args.size() >= 2 and is_instance_valid(_caster):
				_caster.correct_cooldown(StringName(args[0]), float(args[1]))
		&"ability_unlocked":
			if args.size() >= 2 and int(args[0]) == _peer_id() and is_instance_valid(_caster):
				_caster.unlock(StringName(args[1]))
		&"world_reset":
			_set_map_open(false)  # Sent again by the host if still open.
			_set_rest_open(false)
			if is_instance_valid(_view):
				_view.clear_world()
		&"run_ended":
			if args.size() >= 2:
				_show_countdown(-1)  # No snapshot follows the end of the run.
				_set_map_open(false)
				_set_rest_open(false)
				if is_instance_valid(_ready_button):
					_ready_button.hide_button()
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
	_show_countdown(int(row[3]) if row.size() > 3 else -1)
	if phase < 0 or phase > GameState.Phase.PLACE:
		return
	# The wave counter reads « completed + 1 » outside COMBAT: the host's count is copied (before wave 1
	# it is 0 while the wave number is already 1). A row without it: deduced from the wave number.
	if row.size() > 4:
		_state.waves_completed = int(row[4])
	else:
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


func _show_countdown(seconds: int) -> void:
	if is_instance_valid(_countdown_label):
		_countdown_label.show_seconds(seconds)
	var now: int = _now_ms()
	if seconds >= 0 and now - _countdown_log_ms >= COUNTDOWN_LOG_MS:
		_countdown_log_ms = now
		print("[coop] got countdown=%d" % seconds)


func _apply_crystal(row: Array) -> void:
	if not is_instance_valid(_crystal):
		return
	# The position is not set here: [WorldView] interpolates it (see [method WorldView.set_crystal]).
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
		if hp <= 0.0:
			_hero.set_dead_state(true)  # Alive again only on hero_respawned.
		return


## [code]respawn_paid(peer_id, gold, crystal_hp)[/code]: the banner, and this guest's own abilities
## restart their cooldowns when it is its hero that came back.
func _on_respawn_paid(args: Array) -> void:
	if args.size() < 3:
		return
	var peer_id: int = int(args[0])
	if peer_id == _peer_id() and is_instance_valid(_caster):
		_caster.start_all_cooldowns()
	respawn_announced.emit(respawn_text(str(_names.get(peer_id, "")), int(args[1]), float(args[2])))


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
	_visual_bullets.append(bullet)
	if _visual_bullets.size() > MAX_TRACKED_BULLETS:
		var alive: Array[HeroBullet] = []
		for tracked: HeroBullet in _visual_bullets:
			if is_instance_valid(tracked):
				alive.append(tracked)
		_visual_bullets = alive
