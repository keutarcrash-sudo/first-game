## Mode test (docs/superpowers/specs/2026-11-28-mode-test-design.md): development shortcuts,
## created by main only in a debug build ([method OS.is_debug_build]), never in the
## published web export. Not an autoload. F1 gives gold, F2 unlocks every tower, F3 gives
## every item and every evolution-requirement card fitting the chosen hero, F4 ends the
## current wave through the normal path (the crystal arrives), F5 (towers T2d) takes every
## placed tower to level 3 (its first branch if none) and evolves it, F6 (towers T3) spawns
## [constant SABOTEUR_COUNT] saboteurs during a wave, F7 (arbre A) gives
## [constant CRYSTAL_AMOUNT] crystals to every hero of the catalog, saved at once (coop 4a: on the
## choosing map with a reachable shop, F7 enters that shop instead, for the browser test), F8 (coop 3: the death of a
## guest's hero, for the browser test) kills every hero but the local one, F9 (coop 3: the end of the run, for the
## browser test) destroys the crystal (a defeat). A small « MODE TEST » text
## sits bottom-right; a short banner confirms each shortcut.
class_name DebugCheats
extends Node

## Gold given by F1 (debug only, not a gameplay value).
const GOLD_AMOUNT := 1000
## Canvas layer of the « MODE TEST » text: above the HUD.
const LABEL_LAYER := 50
const LABEL_TEXT := "MODE TEST"
const LABEL_FONT_SIZE := 12
const LABEL_MARGIN := 8.0
const BANNER_GOLD := "+%d OR"
const BANNER_TOWERS := "TOUTES LES TOURS"
const BANNER_ITEMS := "OBJETS ET CARTES D'ÉVOLUTION"
const BANNER_NO_HERO := "CHOISIS D'ABORD UN HÉROS"
const BANNER_WAVE := "FIN DE VAGUE"
const BANNER_NO_WAVE := "PAS DE VAGUE EN COURS"
const BANNER_EVOLVE := "TOURS POSÉES ÉVOLUÉES"
const BANNER_SABOTEURS := "%d SABOTEURS"
## Enemy type and count spawned by F6 (debug only, not a gameplay value).
const SABOTEUR_TYPE := "saboteur"
const SABOTEUR_COUNT := 3
## Crystals given to every hero by F7, available and earned (debug only, not a gameplay value).
const CRYSTAL_AMOUNT := 100
const BANNER_CRYSTALS := "+%d CRISTAUX À CHAQUE HÉROS"
const BANNER_NO_SAVE := "SAUVEGARDE IMPOSSIBLE"
const BANNER_KILL_GUESTS := "HÉROS INVITÉS TUÉS"
const BANNER_CRYSTAL_DESTROYED := "CRISTAL DÉTRUIT"
## Damage of F8: far above any hero's hit points (debug only, not a gameplay value).
const KILL_DAMAGE := 100000.0
## Damage of F9: far above any crystal's hit points, the damage factor included (debug only, not a gameplay value).
const CRYSTAL_KILL_DAMAGE := 1000000000.0

## Emitted after F7 gave the crystals (saved or not): screens showing levels or
## unlocked heroes refresh (main listens).
signal crystals_given

var _state: GameState
var _modifiers: PlayerModifiers
var _towers: TowerStats
var _catalog: CardCatalog
var _item_catalog: ItemCatalog
var _crystal: Crystal
var _hud: CrystalHud
var _reserve: TowerReserve
var _placer: TowerPlacer
var _spawner: WaveSpawner
var _progress: SaveProgress
var _roster: HeroRoster
var _specs: SpecializationCatalog
var _save_path := ""
var _enter_shop: Callable = Callable()  # func() -> bool, F7 on the choosing map.
var _spec_id := ""
var _spec_chosen := false


func _ready() -> void:
	# Always processed so F7 works while the tree is paused; _input ignores the other shortcuts then.
	process_mode = Node.PROCESS_MODE_ALWAYS
	var layer := CanvasLayer.new()
	layer.layer = LABEL_LAYER
	add_child(layer)
	var label := Label.new()
	label.text = LABEL_TEXT
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", LABEL_FONT_SIZE)
	label.modulate = Color(1.0, 1.0, 1.0, 0.6)
	label.anchor_left = 1.0
	label.anchor_top = 1.0
	label.anchor_right = 1.0
	label.anchor_bottom = 1.0
	label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	label.offset_right = -LABEL_MARGIN
	label.offset_bottom = -LABEL_MARGIN
	label.offset_left = -LABEL_MARGIN
	label.offset_top = -LABEL_MARGIN
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	layer.add_child(label)


## Gives the shortcuts what they act on. Call once, right after adding the node.
func setup(state: GameState, modifiers: PlayerModifiers, towers: TowerStats, catalog: CardCatalog, item_catalog: ItemCatalog, crystal: Crystal, hud: CrystalHud) -> void:
	_state = state
	_modifiers = modifiers
	_towers = towers
	_catalog = catalog
	_item_catalog = item_catalog
	_crystal = crystal
	_hud = hud


## Gives F5 the player's towers (towers T2d). Call once, after [method setup].
func set_tower_build(reserve: TowerReserve, placer: TowerPlacer) -> void:
	_reserve = reserve
	_placer = placer


## Gives F6 the wave spawner (towers T3). Call once, after [method setup].
func set_spawner(spawner: WaveSpawner) -> void:
	_spawner = spawner


## Gives F7 the saved progression, the hero catalog and the save file path (arbre A).
## Call once, after [method setup].
func set_progress(progress: SaveProgress, specs: SpecializationCatalog, save_path: String) -> void:
	_progress = progress
	_specs = specs
	_save_path = save_path


## Gives F8 the heroes of the game. Call once, after [method setup].
func set_roster(roster: HeroRoster) -> void:
	_roster = roster


## Gives F7 its map shortcut: [param enter], a [code]func() -> bool[/code] entering a reachable shop
## from the choosing map (false when it cannot). Call once, after [method setup].
func set_shop_shortcut(enter: Callable) -> void:
	_enter_shop = enter


## Records the chosen hero ([member SpecializationDef.id]): F3 gives only what fits it.
func set_spec(spec_id: String) -> void:
	_spec_id = spec_id
	_spec_chosen = true


## F1: adds [constant GOLD_AMOUNT] gold.
func give_gold() -> void:
	_state.add_gold(GOLD_AMOUNT)
	_hud.show_banner(BANNER_GOLD % GOLD_AMOUNT)


## F2: unlocks every tower type.
func unlock_all_towers() -> void:
	for def: TowerDef in _towers.defs():
		_modifiers.unlock_tower(def.id)
	_hud.show_banner(BANNER_TOWERS)


## F3: takes every item and every card an evolution requires, when it fits the chosen
## hero ([code]requires_spec[/code] empty or the hero's), skipping what is already owned.
func give_evolution_kit() -> void:
	if not _spec_chosen:
		_hud.show_banner(BANNER_NO_HERO)
		return
	for item: ItemDef in _item_catalog.all():
		if _fits_hero(item.requires_spec) and not _modifiers.owns_item(item.id):
			_modifiers.take_item(item)
	for card: CardDef in _evolution_cards():
		if _fits_hero(card.requires_spec) and _modifiers.stacks_of(card.id) == 0:
			_modifiers.take(card)
	_hud.show_banner(BANNER_ITEMS)


## F4: ends the wave being fought as if the crystal had arrived (normal end-of-wave
## path: card choice, world map). Only in COMBAT.
func end_wave() -> void:
	if _state.phase != GameState.Phase.COMBAT or not _crystal.is_travelling():
		_hud.show_banner(BANNER_NO_WAVE)
		return
	_hud.show_banner(BANNER_WAVE)
	_crystal.arrive_now()


## F5 (towers T2d): every placed tower that is not legendary goes to level 3, on its first
## branch when it has none, then evolves ([method TowerReserve.evolve]), for free. Legendaries
## and towers in the reserve are untouched.
func evolve_placed_towers() -> void:
	if _reserve == null or _placer == null:
		return
	var placed: Dictionary = _placer.records_by_id()
	for id: int in placed:
		var record: TowerRecord = placed[id] as TowerRecord
		if record == null or record.legendary:
			continue
		if record.branch == &"":
			var branches: Array[StringName] = _towers.branch_ids(record.kind)
			if branches.is_empty():
				continue
			record.branch = branches[0]
		record.level = TowerRecord.MAX_LEVEL
		_reserve.evolve(record)
	_reserve.changed.emit()  # Panels and bar refresh, even when an evolution was refused.
	_hud.show_banner(BANNER_EVOLVE)


## F6 (towers T3): spawns [constant SABOTEUR_COUNT] saboteurs at the usual spawn point
## ([method WaveSpawner.spawn_extra]). Only in COMBAT, during a wave.
func spawn_saboteurs() -> void:
	if _spawner == null or _state.phase != GameState.Phase.COMBAT or not _crystal.is_travelling():
		_hud.show_banner(BANNER_NO_WAVE)
		return
	_spawner.spawn_extra(SABOTEUR_TYPE, SABOTEUR_COUNT)
	_hud.show_banner(BANNER_SABOTEURS % SABOTEUR_COUNT)


## F7 (arbre A): [constant CRYSTAL_AMOUNT] crystals, available and earned, to every hero
## of the catalog ([method SaveProgress.add_crystals]), saved at once. Any phase.
func give_crystals() -> void:
	if _progress == null or _specs == null:
		return
	for spec: SpecializationDef in _specs.specs:
		_progress.add_crystals(spec.id, CRYSTAL_AMOUNT)
	if _progress.save_web(_save_path):
		_hud.show_banner(BANNER_CRYSTALS % CRYSTAL_AMOUNT)
	else:
		_hud.show_banner(BANNER_NO_SAVE)
	crystals_given.emit()


## F8 (coop 3): every hero but the local one takes a hit that kills it (the host then makes it pay its way
## back, like any death). Only in COMBAT, where heroes can die.
func kill_guest_heroes() -> void:
	if _roster == null or _state.phase != GameState.Phase.COMBAT:
		_hud.show_banner(BANNER_NO_WAVE)
		return
	for hero: Hero in _roster.all():
		if hero != _roster.local():
			hero.hurt(KILL_DAMAGE)
	_hud.show_banner(BANNER_KILL_GUESTS)


## F9 (coop 3): the crystal takes a hit that destroys it, whatever its damage factor: the run is lost
## through the normal path. Only in COMBAT.
func destroy_crystal() -> void:
	if _crystal == null or _state.phase != GameState.Phase.COMBAT:
		_hud.show_banner(BANNER_NO_WAVE)
		return
	_crystal.take_damage(CRYSTAL_KILL_DAMAGE)
	_hud.show_banner(BANNER_CRYSTAL_DESTROYED)


func _input(event: InputEvent) -> void:
	if _state == null or event.is_echo():
		return
	if get_tree().paused:
		if event.is_action_pressed(&"debug_crystals"):
			give_crystals()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"debug_gold"):
		give_gold()
	elif event.is_action_pressed(&"debug_towers"):
		unlock_all_towers()
	elif event.is_action_pressed(&"debug_items"):
		give_evolution_kit()
	elif event.is_action_pressed(&"debug_end_wave"):
		end_wave()
	elif event.is_action_pressed(&"debug_evolve_all"):
		evolve_placed_towers()
	elif event.is_action_pressed(&"debug_saboteurs"):
		spawn_saboteurs()
	elif event.is_action_pressed(&"debug_crystals"):
		if not (_enter_shop.is_valid() and _enter_shop.call()):
			give_crystals()
	elif event.is_action_pressed(&"debug_kill_guests"):
		kill_guest_heroes()
	elif event.is_action_pressed(&"debug_destroy_crystal"):
		destroy_crystal()
	else:
		return
	get_viewport().set_input_as_handled()


func _fits_hero(requires_spec: String) -> bool:
	return requires_spec.is_empty() or requires_spec == _spec_id


# The cards named by a [code]requires_card[/code] evolution, each once, in tower order.
func _evolution_cards() -> Array[CardDef]:
	var ids: Dictionary = {}
	for def: TowerDef in _towers.defs():
		for branch: StringName in def.evolutions:
			var evolution: Dictionary = def.evolutions[branch]
			if evolution.has("requires_card"):
				ids[String(evolution["requires_card"])] = true
	var found: Array[CardDef] = []
	for card: CardDef in _catalog.cards:
		if ids.has(card.id):
			found.append(card)
	return found
