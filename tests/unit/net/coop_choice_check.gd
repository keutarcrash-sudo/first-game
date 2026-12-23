## Integration check for the card choice of every player (coop 3, task 4): host + guest in one
## SceneTree over ENet on 127.0.0.1. The host offers the guest his own cards, validates his choice,
## his reroll and the wait, and decides for a player who takes too long.
## Run with: godot --headless -s res://tests/unit/net/coop_choice_check.gd
## Prints "COOP CHOICE OK" or "COOP CHOICE FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const STATS_PATH := "res://assets/data/hero_stats.json"
const DEFENCE_PATH := "res://assets/data/defence_stats.json"
const PROCS_PATH := "res://assets/data/procs.json"
const SPECS_PATH := "res://assets/data/specializations.json"
const ABILITIES_PATH := "res://assets/data/abilities.json"
const CARDS_PATH := "res://assets/data/cards.json"
const RARITIES_PATH := "res://assets/data/card_rarities.json"
const TOWERS_PATH := "res://assets/data/towers.json"
const WEB_PATH := "res://assets/data/skill_web.json"
const COOP_PATH := "res://assets/data/coop.json"
const ITEMS_PATH := "res://assets/data/items.json"
const CRYSTAL_AT := Vector2(100.0, 100.0)
const UNLOCK_PREFIX := "unlock_ability_"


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
var _fake_ms := 1000


func _init() -> void:
	_main()


func _main() -> void:
	var failed: String = await _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("COOP CHOICE OK")
	else:
		print("COOP CHOICE FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _make_hero(_spec_id: String = "") -> Hero:
	var hero := Hero.new()
	_bullets.get_parent().add_child(hero)
	hero.setup(_stats, _field, _bullets, _rules)
	var modifiers := PlayerModifiers.new(_rules)
	for spec: SpecializationDef in _specs.specs:
		if spec.id == "archer":
			hero.equip(spec, modifiers, RandomNumberGenerator.new())
			hero.set_physics_process(false)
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


func _ids(cards: Array[CardDef]) -> Array:
	var ids: Array = []
	for card: CardDef in cards:
		ids.append(card.id)
	return ids


func _run() -> String:
	await process_frame
	_stats = HeroStats.load_from_file(STATS_PATH)
	var defence: DefenceStats = DefenceStats.load_from_file(DEFENCE_PATH)
	_rules = ProcRules.load_from_file(PROCS_PATH)
	if _stats == null or defence == null or _rules == null:
		return "load data"
	_field = Rect2(Vector2.ZERO, _stats.arena_size)
	var rarities: CardRarities = CardRarities.load_from_file(RARITIES_PATH)
	var tower_stats: TowerStats = TowerStats.load_from_file(TOWERS_PATH)
	_specs = SpecializationCatalog.load_from_file(SPECS_PATH, _rules)
	_abilities = AbilityCatalog.load_from_file(ABILITIES_PATH, _specs)
	var catalog: CardCatalog = CardCatalog.load_from_file(CARDS_PATH, _rules, _specs, rarities, _abilities, tower_stats)
	var web: SkillWeb = SkillWeb.load_from_file(WEB_PATH, catalog, _specs, _rules, _abilities)
	var coop_rules: CoopRules = CoopRules.load_from(COOP_PATH)
	var items: ItemCatalog = ItemCatalog.load_from_file(ITEMS_PATH, rarities, _specs, _rules, _abilities)
	if web == null or coop_rules == null or items == null:
		return "load catalogs"
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345

	var port := 0
	var server := ENetMultiplayerPeer.new()
	for candidate in range(24800, 24900):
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

	var team_modifiers := PlayerModifiers.new(_rules)  # Stands for the host's: the team's towers.
	var pool_factory: Callable = func(hero: Hero, spec_id: String, progress: SaveProgress) -> CardPool:
		var caster: AbilityCaster = _casters[hero]
		var is_unlocked := func(ability_id: String) -> bool:
			var abilities: Dictionary = _abilities.for_spec(spec_id)
			for slot: StringName in abilities:
				if (abilities[slot] as AbilityDef).id == ability_id:
					return caster.is_unlocked(slot)
			return false
		var pool := CardPool.new(catalog, hero.modifiers(), rng, web.unlocked_card_ids(spec_id, progress), web.cards_offered_bonus(spec_id, progress), spec_id, rarities, is_unlocked)
		pool.set_tower_check(func(id: StringName) -> bool: return team_modifiers.is_tower_unlocked(id))
		return pool
	var unlock_card: Callable = func(hero: Hero) -> CardDef:
		var caster: AbilityCaster = _casters[hero]
		var slot: StringName = caster.next_locked_slot()
		if slot == &"" or _state.waves_completed < int(_abilities.unlock_after_waves[AbilityCatalog.UNLOCK_SLOTS.find(slot)]):
			return null
		var card := CardDef.new()
		card.id = UNLOCK_PREFIX + String(slot)
		card.display_name = "Nouvelle compétence"
		return card
	var applied: Array = []  # [hero, card id]
	var apply_card: Callable = func(hero: Hero, card: CardDef) -> void:
		applied.append([hero, card.id])
		if card.id.begins_with(UNLOCK_PREFIX):
			(_casters[hero] as AbilityCaster).unlock(StringName(card.id.trim_prefix(UNLOCK_PREFIX)))
		else:
			hero.modifiers().take(card)

	var item_pool_factory: Callable = func(hero: Hero, spec_id: String) -> ItemPool:
		return ItemPool.new(items, hero.modifiers(), rng, spec_id, rarities)
	var treasure_knobs := {"empty": false, "plan": null}  # What the next draw gives (a test knob).
	var treasure_offer: Callable = func(hero: Hero, pool: ItemPool, card_pool: CardPool) -> Dictionary:
		if treasure_knobs["empty"] and hero != host_hero:
			return {"items": [] as Array[ItemDef], "plan": null}
		var slots: int = items.treasure_slots + hero.modifiers().treasure_choices_bonus()
		return {"items": pool.draw(slots, _state.waves_completed + 1), "plan": treasure_knobs["plan"] if hero != host_hero else null}
	var applied_items: Array = []  # [hero, item id]
	var apply_item: Callable = func(hero: Hero, item: ItemDef) -> void:
		applied_items.append([hero, item.id])
		hero.modifiers().take_item(item)

	var host := CoopHost.new()
	host.name = CoopNetBase.NODE_NAME
	host_branch.add_child(host)
	var players: Array[Dictionary] = [{"peer_id": 1, "name": "Hôte", "spec_id": "archer"}, {"peer_id": guest_id, "name": "Zoé", "spec_id": "archer"}]
	host.setup({
		"roster": roster, "crystal": crystal, "state": _state, "gold_field": gold_field,
		"hero_factory": _make_hero, "enemies_parent": _enemies, "towers_parent": towers,
		"hazards": hazards, "bullets_parent": _bullets, "web": web, "rules": coop_rules,
		"caster_for": func(hero: Hero) -> AbilityCaster: return _casters.get(hero) as AbilityCaster,
		"card_pool_factory": pool_factory, "unlock_card": unlock_card, "apply_card": apply_card,
		"item_pool_factory": item_pool_factory, "treasure_offer": treasure_offer, "apply_item": apply_item,
		"treasure_fallback_gold": items.treasure_fallback_gold,
	}, players)
	var guest_hero: Hero = host.hero_of(guest_id)
	var caster: AbilityCaster = _casters[guest_hero]
	var done_count: Array[int] = [0]
	host.card_round_done.connect(func() -> void:
		done_count[0] += 1
		_state.begin_map())
	var expired: Array[String] = []
	host.host_choice_expired.connect(func(id: String) -> void: expired.append(id))
	var treasure_done: Array[int] = [0]
	host.treasure_round_done.connect(func() -> void:
		treasure_done[0] += 1
		_state.begin_build())
	var treasure_expired: Array[String] = []
	host.host_treasure_expired.connect(func(id: String) -> void: treasure_expired.append(id))
	var fallbacks: Array = []
	host.treasure_fallback.connect(func(peer_id: int, gold: int) -> void: fallbacks.append([peer_id, gold]))
	var host_pool: CardPool = pool_factory.call(host_hero, "archer", SaveProgress.new())
	guest.send_ready()
	await _wait(0.4)

	# --- Round 1: the guest gets his own offer, one valid choice only, the phase waits for the host.
	_state.waves_completed = 1
	_state.begin_card_choice()
	host_pool.begin_choice()
	var host_offer: Array[CardDef] = host_pool.draw(2)
	host.begin_card_round(host_offer)
	await _wait(0.3)
	if guest.count(&"cards_offered") != 1:
		return "one cards_offered: %d" % guest.count(&"cards_offered")
	var offered: Array = guest.last(&"cards_offered")
	var offer_ids: Array = offered[0]
	if offer_ids.size() != 3 or int(offered[1]) != rarities.reroll_cost(0) or not (offered[2] is bool):
		return "offer of 3, reroll cost, can_reroll: %s" % str(offered)
	for id: Variant in offer_ids:
		var card: CardDef = catalog.get_card(str(id))
		if card == null or (not card.requires_spec.is_empty() and card.requires_spec != "archer"):
			return "offered ids are cards of the guest's spec: %s" % str(id)
	if guest.last(&"waiting") != [[1, guest_id]]:
		return "waiting both: %s" % str(guest.last(&"waiting"))
	guest.send_choice(&"card", ["not_a_card"])
	guest.send_choice(&"zzz", [])
	guest.send_choice(&"card", [])
	await _wait(0.3)
	if guest.count(&"card_taken") != 0 or not applied.is_empty():
		return "a card outside the offer or a bad kind is ignored"
	var chosen: String = offer_ids[1]
	guest.send_choice(&"card", [chosen])
	await _wait(0.3)
	var taken: Array = guest.last(&"card_taken")
	if taken.size() != 2 or int(taken[0]) != guest_id or taken[1] != chosen:
		return "card_taken(guest, id): %s" % str(taken)
	if guest_hero.modifiers().stacks_of(chosen) != 1 or host_hero.modifiers().stacks_of(chosen) != 0:
		return "the card goes to the guest's hero only"
	var other: String = offer_ids[2]
	guest.send_choice(&"card", [other])
	await _wait(0.3)
	if guest.count(&"card_taken") != 1 or guest_hero.modifiers().stacks_of(other) != 0:
		return "a second choice is ignored"
	if _state.phase != GameState.Phase.CARD_CHOICE or done_count[0] != 0:
		return "the phase waits for the host"
	if guest.last(&"waiting") != [[1]]:
		return "waiting only the host: %s" % str(guest.last(&"waiting"))
	host.host_chose(host_offer[0].id)
	await _wait(0.2)
	if done_count[0] != 1 or _state.phase != GameState.Phase.MAP:
		return "round done once the host chose: %d" % done_count[0]
	host.host_chose(host_offer[0].id)
	if done_count[0] != 1:
		return "a second host choice does nothing"

	# --- Round 2: reroll, paid by the pot; refused when the pot is short; the last offer is the valid one.
	_state.gold = 30
	_state.begin_card_choice()
	host_pool.begin_choice()
	host.begin_card_round(host_offer)
	await _wait(0.3)
	var first_offer: Array = (guest.last(&"cards_offered")[0] as Array).duplicate()
	var events_before: int = guest.count(&"cards_offered")
	guest.send_choice(&"reroll", [])
	await _wait(0.3)
	if _state.gold != 10 or guest.count(&"cards_offered") != events_before + 1:
		return "reroll costs 20 and sends a new offer: gold %d" % _state.gold
	var second: Array = guest.last(&"cards_offered")
	if int(second[1]) != rarities.reroll_cost(1):
		return "the next reroll costs more: %s" % str(second)
	guest.send_choice(&"reroll", [])
	await _wait(0.3)
	if _state.gold != 10 or guest.count(&"cards_offered") != events_before + 1:
		return "a reroll the pot cannot pay is refused: gold %d" % _state.gold
	for id: Variant in first_offer:
		if not (second[0] as Array).has(id):
			guest.send_choice(&"card", [id])
			await _wait(0.3)
			if guest.count(&"card_taken") != 1:
				return "a card of the previous offer is refused"
			break
	var last_choice: String = (second[0] as Array)[0]
	guest.send_choice(&"card", [last_choice])
	await _wait(0.3)
	if guest.count(&"card_taken") != 2:
		return "a card of the last offer is accepted"
	host.host_chose(host_offer[0].id)
	await _wait(0.1)
	if done_count[0] != 2:
		return "round 2 done"

	# --- A choice outside the choice phase is ignored.
	_state.begin_build()
	guest.send_choice(&"card", [last_choice])
	guest.send_choice(&"reroll", [])
	await _wait(0.3)
	if guest.count(&"card_taken") != 2:
		return "a choice in BUILD is ignored"

	# --- Round 3: after wave 2 the offer carries « Nouvelle compétence »; taking it opens A on both sides.
	_state.waves_completed = 2
	_state.begin_card_choice()
	host_pool.begin_choice()
	host.begin_card_round(host_offer)
	await _wait(0.3)
	var offer3: Array = guest.last(&"cards_offered")[0]
	if not offer3.has(UNLOCK_PREFIX + "a"):
		return "the unlock card is in the offer: %s" % str(offer3)
	if caster.is_unlocked(&"a"):
		return "a is not opened before the pick"
	var unlocked_before: int = guest.count(&"ability_unlocked")
	guest.send_choice(&"card", [UNLOCK_PREFIX + "a"])
	await _wait(0.3)
	if not caster.is_unlocked(&"a") or guest.count(&"ability_unlocked") != unlocked_before + 1:
		return "taking the unlock card opens a for the guest"
	host.host_chose(host_offer[0].id)
	await _wait(0.1)
	if done_count[0] != 3:
		return "round 3 done"

	# --- Round 4: nobody chose, the delay passes: the first card of each offer is applied, the round ends.
	host.set_clock(func() -> int: return _fake_ms)
	_state.begin_card_choice()
	host_pool.begin_choice()
	host.begin_card_round(host_offer)
	await _wait(0.3)
	var offer4: Array = guest.last(&"cards_offered")[0]
	var applied_before: int = applied.size()
	_fake_ms += int(coop_rules.choice_timeout_seconds * 1000.0) - 1000
	await _wait(0.2)
	if done_count[0] != 3 or not expired.is_empty():
		return "the round waits until the delay"
	_fake_ms += 2000
	await _wait(0.4)
	if done_count[0] != 4 or _state.phase != GameState.Phase.MAP:
		return "the delay ends the round: %d" % done_count[0]
	if expired != [host_offer[0].id]:
		return "the host's own first card is decided: %s" % str(expired)
	var taken4: Array = guest.last(&"card_taken")
	if applied.size() != applied_before + 1 or int(taken4[0]) != guest_id or taken4[1] != offer4[0]:
		return "the guest's first card is applied: %s" % str(taken4)

	# --- Round 5: a reroll refreshes the other pending players (the pot changed for everyone).
	_state.gold = 100
	_state.begin_card_choice()
	host_pool.begin_choice()
	host.begin_card_round(host_offer)
	await _wait(0.3)
	var before_reroll: Array = guest.last(&"cards_offered")
	if not bool(before_reroll[2]):
		return "the guest can reroll with 100 in the pot"
	var offers_before: int = guest.count(&"cards_offered")
	_state.spend_gold(95)
	host.host_rerolled(host_offer)
	await _wait(0.3)
	var after_reroll: Array = guest.last(&"cards_offered")
	if guest.count(&"cards_offered") != offers_before + 1 or after_reroll[0] != before_reroll[0] or bool(after_reroll[2]):
		return "the host's reroll refreshes the guest's can_reroll: %s" % str(after_reroll)
	var refresh_count: Array[int] = [0]
	host.pot_spent_in_round.connect(func() -> void: refresh_count[0] += 1)
	_state.gold = 100
	guest.send_choice(&"reroll", [])
	await _wait(0.3)
	if refresh_count[0] != 1:
		return "a guest's reroll tells the host to refresh his own button: %d" % refresh_count[0]
	host.host_chose(host_offer[0].id)
	guest.send_choice(&"card", [(guest.last(&"cards_offered")[0] as Array)[0]])
	await _wait(0.3)
	if done_count[0] != 5:
		return "round 5 done: %d" % done_count[0]

	# --- Treasure 1: each player has his own offer; only a valid pick counts; BUILD when all chose.
	var host_items: ItemPool = item_pool_factory.call(host_hero, "archer")
	_state.waves_completed = 3
	_state.begin_map()
	_state.begin_place()
	var host_ids: Array = []
	for item: ItemDef in host_items.draw(items.treasure_slots, 4):
		host_ids.append(item.id)
	host.begin_treasure_round(host_ids)
	await _wait(0.3)
	if guest.count(&"treasure_offered") != 1:
		return "one treasure_offered: %d" % guest.count(&"treasure_offered")
	var toffer: Array = guest.last(&"treasure_offered")
	var titem_ids: Array = toffer[0]
	if titem_ids.size() != items.treasure_slots or toffer[1] != "":
		return "treasure offer of the slots, no plan: %s" % str(toffer)
	for id: Variant in titem_ids:
		var item: ItemDef = items.get_item(str(id))
		if item == null or (not item.requires_spec.is_empty() and item.requires_spec != "archer"):
			return "treasure ids are items of the guest's spec: %s" % str(id)
	if guest.last(&"waiting") != [[1, guest_id]]:
		return "treasure waiting both: %s" % str(guest.last(&"waiting"))
	var outside: String = ""
	for item: ItemDef in items.all():
		if not titem_ids.has(item.id):
			outside = item.id
			break
	guest.send_choice(&"treasure_item", [outside])
	guest.send_choice(&"treasure_plan", [titem_ids[0]])
	guest.send_choice(&"card", [titem_ids[0]])
	guest.send_choice(&"treasure_item", [])
	await _wait(0.3)
	if guest.count(&"item_taken") != 0 or not applied_items.is_empty():
		return "an id outside the offer, a wrong kind or an empty payload is ignored"
	var tpick: String = titem_ids[1]
	guest.send_choice(&"treasure_item", [tpick])
	await _wait(0.3)
	var item_taken: Array = guest.last(&"item_taken")
	if item_taken.size() != 2 or int(item_taken[0]) != guest_id or item_taken[1] != tpick:
		return "item_taken(guest, id): %s" % str(item_taken)
	if not guest_hero.modifiers().owns_item(tpick) or host_hero.modifiers().owns_item(tpick):
		return "the item goes to the guest's hero only"
	guest.send_choice(&"treasure_item", [titem_ids[2]])
	await _wait(0.3)
	if guest.count(&"item_taken") != 1 or guest_hero.modifiers().owns_item(titem_ids[2]):
		return "a second treasure choice is ignored"
	if _state.phase != GameState.Phase.PLACE or treasure_done[0] != 0 or guest.last(&"waiting") != [[1]]:
		return "the phase waits for the host"
	host.host_chose_treasure(host_ids[0])
	await _wait(0.2)
	if treasure_done[0] != 1 or _state.phase != GameState.Phase.BUILD:
		return "treasure round done once the host chose: %d" % treasure_done[0]
	host.host_chose_treasure(host_ids[0])
	if treasure_done[0] != 1:
		return "a second host treasure choice does nothing"
	guest.send_choice(&"treasure_item", [titem_ids[2]])
	await _wait(0.2)
	if guest.count(&"item_taken") != 1:
		return "a treasure choice outside PLACE is ignored"

	# --- Treasure 2: a plan; the guest takes it (sent as his card), the plan is his, not the host's.
	var guest_cards: CardPool = pool_factory.call(guest_hero, "archer", SaveProgress.new())
	var plans: Array[CardDef] = guest_cards.plans_left()
	if plans.is_empty():
		return "a plan exists in the catalog"
	treasure_knobs["plan"] = plans[0]
	_state.begin_map()
	_state.begin_place()
	host.begin_treasure_round([])
	await _wait(0.3)
	toffer = guest.last(&"treasure_offered")
	if toffer[1] != plans[0].id or (toffer[0] as Array).size() > items.treasure_slots:
		return "the plan is offered: %s" % str(toffer)
	if treasure_done[0] != 1:
		return "the guest is awaited for the plan"
	var cards_taken_before: int = guest.count(&"card_taken")
	guest.send_choice(&"treasure_item", [plans[0].id])
	await _wait(0.2)
	if guest.count(&"card_taken") != cards_taken_before:
		return "a plan sent as an item is ignored"
	guest.send_choice(&"treasure_plan", [plans[0].id])
	await _wait(0.3)
	var plan_taken: Array = guest.last(&"card_taken")
	if guest.count(&"card_taken") != cards_taken_before + 1 or plan_taken != [guest_id, plans[0].id]:
		return "the plan comes back as card_taken: %s" % str(plan_taken)
	if guest_hero.modifiers().stacks_of(plans[0].id) != 1 or host_hero.modifiers().stacks_of(plans[0].id) != 0:
		return "the plan goes to the guest's hero (the team unlock is main's apply)"
	if treasure_done[0] != 2 or _state.phase != GameState.Phase.BUILD:
		return "nobody else is awaited: the host's offer was empty: %d" % treasure_done[0]
	treasure_knobs["plan"] = null

	# --- Treasure 3: an empty offer gives gold once and is not awaited.
	treasure_knobs["empty"] = true
	_state.gold = 10
	_state.begin_map()
	_state.begin_place()
	var offered_before: int = guest.count(&"treasure_offered")
	host.begin_treasure_round(host_ids)
	await _wait(0.3)
	if fallbacks != [[guest_id, items.treasure_fallback_gold]] or _state.gold != 10 + items.treasure_fallback_gold:
		return "the empty guest gets the fallback gold once: %s gold %d" % [str(fallbacks), _state.gold]
	if guest.count(&"treasure_offered") != offered_before or guest.last(&"waiting") != [[1]]:
		return "the empty guest is not awaited and gets no screen: %s" % str(guest.last(&"waiting"))
	host.host_chose_treasure(host_ids[0])
	await _wait(0.2)
	if treasure_done[0] != 3:
		return "treasure 3 done: %d" % treasure_done[0]
	treasure_knobs["empty"] = false

	# --- Treasure 4: nobody chose and the delay passes: the first of each offer, the host's included.
	_state.begin_map()
	_state.begin_place()
	host.begin_treasure_round(host_ids)
	await _wait(0.3)
	var first_guest_item: String = (guest.last(&"treasure_offered")[0] as Array)[0]
	_fake_ms += int(coop_rules.choice_timeout_seconds * 1000.0) + 2000
	await _wait(0.4)
	if treasure_done[0] != 4 or treasure_expired != [host_ids[0]]:
		return "the delay ends the treasure: %d %s" % [treasure_done[0], str(treasure_expired)]
	var expired_taken: Array = guest.last(&"item_taken")
	if int(expired_taken[0]) != guest_id or expired_taken[1] != first_guest_item or not guest_hero.modifiers().owns_item(first_guest_item):
		return "the guest's first item is applied: %s" % str(expired_taken)

	# --- Round 6: the host chose, the guest leaves: the wait ends.
	_state.begin_card_choice()
	host_pool.begin_choice()
	host.begin_card_round(host_offer)
	await _wait(0.3)
	host.host_chose(host_offer[0].id)
	if done_count[0] != 5:
		return "the guest is still awaited"
	server.disconnect_peer(guest_id)
	await _wait(0.5)
	if done_count[0] != 6 or _state.phase != GameState.Phase.MAP:
		return "a guest who leaves ends the wait: %d" % done_count[0]
	return ""
