## Arena (stories 001-003): neon floor with visible arena bounds ([NeonFloor]), the hero,
## the crystal and the wave spawner. Loads the tuning data once and hands it
## to each part. When the crystal is destroyed the whole tree is paused, which
## stops spawning, enemies, bullets and the heroes, and the defeat screen opens
## (story 007): its summary shows the crystals won this game; « Rejouer » reloads this scene.
## Arbre A: each won wave gives the played hero crystals ([SkillWeb], saved at once,
## « +N cristaux »); the hero's web nodes apply when the hero is chosen. The skill
## web screen ([SkillWebScreen]) opens from the defeat screen and the hero choice
## screen (« Arbre »); every change it makes is saved at once.
## Start of a game (story 008): specialization choice, then the « Départ en
## trombe » card choice when owned, then the world map, then the build phase of wave 1. Étape 5a: the game's
## [WorldRun] (world 1 map generated at start), « Monde X — Vague Y/8 », per-type wave
## preview and the « VAGUE FINALE ! » banner; after each card choice the world map
## ([WorldMapScreen]): consultation before wave 1 and after a world's final wave (new
## world, « MONDE N »), otherwise the choice of the next place (shop, treasure, rest),
## then the build phase.
## Step 1 flow: build (zoomed-out camera, the wave's crystal path shown, towers
## placed) -> Space -> the crystal travels the path while enemies attack ->
## it arrives: leftovers and towers are cleared, card choice, next build.
extends Node2D

## Co-op host: the ability of [param slot] was unlocked for the hero of a guest (he took the
## « Nouvelle compétence » card). The host tells that guest with it (coop 2b, task 4).
signal guest_ability_unlocked(hero: Hero, slot: StringName)

const STATS_PATH := "res://assets/data/hero_stats.json"
const DEFENCE_PATH := "res://assets/data/defence_stats.json"
const WAVES_PATH := "res://assets/data/waves.json"
const ECONOMY_PATH := "res://assets/data/economy.json"
const TOWERS_PATH := "res://assets/data/towers.json"
const PROCS_PATH := "res://assets/data/procs.json"
const CARDS_PATH := "res://assets/data/cards.json"
const RARITIES_PATH := "res://assets/data/card_rarities.json"
const SKILL_WEB_PATH := "res://assets/data/skill_web.json"
const NET_PATH := "res://assets/data/net.json"
const SPECS_PATH := "res://assets/data/specializations.json"
const ABILITIES_PATH := "res://assets/data/abilities.json"
const VISUALS_PATH := "res://assets/data/visuals.json"
const DECOR_PATH := "res://assets/data/decor.json"
const ENEMY_TYPES_PATH := "res://assets/data/enemy_types.json"
const IMPACT_PATH := "res://assets/data/impact.json"
const WORLD_MAP_PATH := "res://assets/data/world_map.json"
const ITEMS_PATH := "res://assets/data/items.json"
const DEMOCRACY_MODE := "democrachie"  # Lobby mode id (net.json) where the players vote.
const COOP_RULES_PATH := "res://assets/data/coop.json"
const ABILITY_BAR_PATH := "res://assets/data/ability_bar.json"
const DAMAGE_NUMBERS_PATH := "res://assets/data/damage_numbers.json"
const CURSOR_PATH := "res://assets/data/cursor.json"
## Banner shown when a world's final wave is announced (étape 5a, spec §5).
const FINAL_WAVE_BANNER := "VAGUE FINALE !"
## Banner shown when a new world starts, with its number (étape 5a, spec §5).
const WORLD_BANNER := "MONDE %d"
## Banner shown when an empty treasure gives gold instead, with the amount (spec §7.4).
const TREASURE_GOLD_BANNER := "+%d OR"
const SAVE_PATH := "user://progress.json"
## Banner shown when a won wave gives crystals to the played hero (arbre A).
const CRYSTALS_BANNER := "+%d cristaux"
## Line added under [constant CRYSTALS_BANNER] when the won wave raised the hero's
## level, with the last level reached (volet C2). Broken in two so it fits the screen
## at the banner's size.
const LEVEL_BANNER := "NIVEAU %d !\n+1 case dans l'arbre"
## Width of the level bar shown under the end-of-wave banner (volet C2).
const WAVE_LEVEL_BAR_WIDTH := 420.0
## Gap between the screen centre and the level bar, per banner line (half a line
## of the 96 px banner) plus a margin.
const WAVE_LEVEL_BAR_LINE_OFFSET := 58.0
const WAVE_LEVEL_BAR_MARGIN := 24.0
## Seconds the hero's death animation plays before the defeat screen opens.
const HERO_DEATH_SECONDS := 0.8
## Id prefix of the "Nouvelle compétence" cards, followed by the slot (a, e, r).
const UNLOCK_CARD_PREFIX := "unlock_ability_"
## Banner of the co-op host while the other players choose; the names of those awaited fill the %s.
const WAITING_TEXT := "En attente de : %s"

var _field_rect: Rect2
var _applied_max_hp_bonus: Dictionary = {}  # Hero -> card max-HP bonus already given to it.
var _lost := false  # The defeat already happened: _lose() must not run twice.
var _cycle: WaveCycle
var _state: GameState
var _card_pool: CardPool  # Built once the specialization is chosen: its cards depend on it.
var _catalog: CardCatalog
var _rarities: CardRarities
var _specs: SpecializationCatalog
var _spec_screen: SpecializationChoiceScreen
var _start_menu: StartMenuScreen
var _lobby: LobbyScreen
var _rules: ProcRules
var _modifiers: PlayerModifiers
var _reserve: TowerReserve
var _rng: RandomNumberGenerator
var _card_screen: CardChoiceScreen
var _web: SkillWeb
var _progress: SaveProgress
var _save_path := SAVE_PATH  # Where the guest's crystals are saved (injectable for the checks).
var _guest_last_wave := 0  # Last wave whose crystals the guest got (a repeat counts once).
var _spec_id := ""  # Hero chosen for this game ("" before the choice): receives the crystals.
var _crystals_this_game := 0  # Crystals won over this game's won waves (death screen).
var _earned_at_start := 0  # The hero's earned crystals at the hero choice (death screen level bar).
var _wave_level_bar: HeroLevelBar  # Under the « +N cristaux » banner, built on the first won wave.
var _banner_before_cards := false  # A « +N cristaux » banner is shown before the card choice opens.
var _death_screen: DeathScreen
var _web_screen: SkillWebScreen
var _web_return_to: StringName = &""  # Screen the skill web was opened from (&"death" or &"spec").
var _path_view: PathView
var _decor: DecorField
var _camera: GameCamera
var _ability_catalog: AbilityCatalog
var _caster: AbilityCaster
var _impact: ImpactFeedback
var _visuals: VisualStats
var _sheets: Dictionary = {}  # Folder -> SpriteSheet, each loaded once and shared.
var _map_generator: WorldMapGenerator
var _world_run: WorldRun  # The game's world and map (étape 5a).
var _enemy_types: EnemyTypes
var _item_catalog: ItemCatalog
var _item_pool: ItemPool  # Built once the specialization is chosen: its items depend on it.
var _map_screen: WorldMapScreen
var _shop_screen: ShopScreen
var _treasure_screen: TreasureScreen
var _rest_screen: RestScreen
var _cheats: DebugCheats  # Mode test shortcuts, debug builds only (null otherwise).
var _guest_links: Dictionary = {}  # Hero of a guest -> [[Signal, Callable]] connected for it (coop host only).
var _guest_casters: Dictionary = {}  # Hero of a guest -> its AbilityCaster (coop host only).
var _host_offer: Array[CardDef] = []  # The cards on the host's screen (co-op: decided for him on a timeout).
var _waiting_label: Label  # Co-op host: « En attente de : ... » while the others choose.
var _coop_host: CoopHost  # Co-op host (étape 2a); null in solo and for a guest.
var _hero_stats: HeroStats  # Kept to build the guests' heroes (coop only).
var _hazards: Node2D  # The announced attacks layer, handed to the coop host.
var _gold_field: GoldField  # The coins on the ground, handed to the coop host.
var _tower_stats: TowerStats  # Kept to give the guest's view the tower looks (coop only).
var _damage_numbers: DamageNumbers  # Floating damage numbers; null when disabled.
var _gold_fx: GoldPickupFx
var _designator: TargetDesignator  # The enemy designation (host clicks and, in co-op, the guests').
var _team_colors: PackedColorArray = NetConfig.default_team_colors()  # Colour of each player's name tag.
var _coop_guest: CoopGuest  # Co-op guest (étape 2a); null in solo and for a host.
var _plan_controller: PlanController  # Démocrachie BUILD: this player's tower plan (host and guests).
var _plan_view: PlanView  # Its ghosts.
var _plan_seq := -1  # Screen number of that plan.
var _coop_rules: CoopRules  # Loaded when a co-op game starts, host or guest (never in solo).
var _map_choosing := false  # The map on screen waits for a place (not a consultation).
var _map_preview := ""  # The open map's preview line (co-op: sent to the guests).
var _rest_return_used := false  # Co-op with a countdown: « Retour à la carte » already taken since the last combat.
var _coop_failed := false  # A co-op launch failed: the end screen is up, the session must be closed on exit.

@onready var _towers: Node2D = $Towers
@onready var _placer: TowerPlacer = $TowerPlacer
@onready var _hero: Hero = $Hero
var _roster := HeroRoster.new()  # Every hero of the game; camera, HUD, cards and abilities stay on _hero (the local one).
@onready var _bullets: Node2D = $Bullets
@onready var _enemies: Node2D = $Enemies
@onready var _crystal: Crystal = $Crystal
@onready var _spawner: WaveSpawner = $WaveSpawner
@onready var _hud: CrystalHud = $Hud


func _ready() -> void:
	add_child(FullscreenToggle.new())  # F11, and full screen on the first gesture on the web.
	var stats: HeroStats = HeroStats.load_from_file(STATS_PATH)
	var defence: DefenceStats = DefenceStats.load_from_file(DEFENCE_PATH)
	var curve: WaveCurve = WaveCurve.load_from_file(WAVES_PATH)
	var economy: EconomyStats = EconomyStats.load_from_file(ECONOMY_PATH)
	var towers: TowerStats = TowerStats.load_from_file(TOWERS_PATH)
	var rules: ProcRules = ProcRules.load_from_file(PROCS_PATH)
	_specs = null if rules == null else SpecializationCatalog.load_from_file(SPECS_PATH, rules)
	_ability_catalog = null if _specs == null else AbilityCatalog.load_from_file(ABILITIES_PATH, _specs)
	_rarities = CardRarities.load_from_file(RARITIES_PATH)
	_catalog = null if _ability_catalog == null or _rarities == null or towers == null else CardCatalog.load_from_file(CARDS_PATH, rules, _specs, _rarities, _ability_catalog, towers)
	_web = null if _catalog == null else SkillWeb.load_from_file(SKILL_WEB_PATH, _catalog, _specs, rules, _ability_catalog)
	_visuals = VisualStats.load_from_file(VISUALS_PATH)
	var impact_stats: ImpactStats = ImpactStats.load_from_file(IMPACT_PATH)
	var bar_style: AbilityBarStyle = AbilityBarStyle.load_from_file(ABILITY_BAR_PATH)
	_map_generator = WorldMapGenerator.load_from_file(WORLD_MAP_PATH)
	_item_catalog = null if _catalog == null else ItemCatalog.load_from_file(ITEMS_PATH, _rarities, _specs, rules, _ability_catalog)
	if _item_catalog != null and towers != null and not _resolve_evolutions(towers):
		towers = null  # An evolution names an unknown item or card: stop like any data error.
	var default_sheet: SpriteSheet = null if _visuals == null else _sheet_for(_visuals.hero_sheet("default"))
	var enemy_types: EnemyTypes = EnemyTypes.load_from_file(ENEMY_TYPES_PATH)
	var enemy_sheets: Dictionary = {}  # Type id -> SpriteSheet.
	if enemy_types != null:
		for type: Dictionary in enemy_types.all():
			var type_sheet: SpriteSheet = _sheet_for(type["sheet"])
			if type_sheet == null:
				enemy_types = null
				break
			enemy_sheets[type["id"]] = type_sheet
	var crystal_sheet: SpriteSheet = null if _visuals == null else _sheet_for(_visuals.crystal_sheet)
	if _item_catalog == null or default_sheet == null or enemy_types == null or crystal_sheet == null or impact_stats == null or bar_style == null or _map_generator == null or _web == null or _ability_catalog == null or stats == null or defence == null or curve == null or economy == null or towers == null:
		_hero.queue_free()
		_crystal.queue_free()
		_placer.queue_free()
		return
	_field_rect = Rect2(Vector2.ZERO, stats.arena_size)
	_hero_stats = stats
	_tower_stats = towers
	_enemy_types = enemy_types
	_progress = SaveProgress.load_web(SAVE_PATH, _web)
	if _progress.converted:
		_progress.save_web(SAVE_PATH)  # A converted (format 1) or pruned save is written again at once.
	_rules = rules
	var modifiers := PlayerModifiers.new(rules)
	modifiers.set_starting_towers(towers.starting_unlocked)
	_modifiers = modifiers
	_rng = RandomNumberGenerator.new()
	_rng.randomize()
	_world_run = WorldRun.new(curve.waves_per_world)
	_world_run.start_world(_map_generator.generate(_rng))
	_roster.add(_hero)
	_hero.setup(stats, _field_rect, _bullets, rules)
	_hero.set_visual(default_sheet, _visuals.height("hero"))
	_crystal.global_position = _field_rect.get_center()
	_crystal.setup(defence, 0.0)  # The hero's web bonus is added at the hero's choice.
	_crystal.set_visual(crystal_sheet, _visuals.height("crystal"))
	# The hero starts below the crystal, not on top of it.
	_hero.global_position = _crystal.global_position + Vector2(0.0, defence.crystal_radius + stats.hero_radius + defence.hero_start_gap)
	_hud.bind(_crystal)
	_hud.bind_hero(_hero.health())
	_hero.died.connect(_on_hero_died)
	_crystal.destroyed.connect(_lose)
	modifiers.heal_requested.connect(_crystal.heal)
	modifiers.hero_heal_requested.connect(_hero.health().heal)
	modifiers.free_tower_requested.connect(_on_free_tower_requested)
	modifiers.field_kit_requested.connect(_give_field_kit)
	# Batterie (towers T2c): a tower kill takes time off the ultimate's (R) cooldown.
	_spawner.enemy_killed_by_tower.connect(func(_position: Vector2) -> void: _caster.reduce_cooldown(&"r", modifiers.ult_refund_on_tower_kill()))
	_hero.health().set_regen_active(false)
	_spawner.wave_started.connect(func(_wave_number: int) -> void: _hero.health().set_regen_active(true))
	_spawner.wave_finished.connect(func(_wave_number: int) -> void: _hero.health().set_regen_active(false))
	modifiers.changed.connect(_apply_hero_survival.bind(_hero, modifiers))
	# Items (étape 5a spec §8): Pansement doré heals at each wave start, Bouclier du cristal
	# lowers the crystal's damage, Seconde chance arms the hero's one-time rescue.
	_spawner.wave_started.connect(func(_wave_number: int) -> void: _hero.health().heal(modifiers.hero_heal_per_wave()))
	modifiers.changed.connect(func() -> void: _crystal.set_damage_factor(modifiers.crystal_damage_factor()))
	modifiers.items_changed.connect(_arm_second_chance.bind(_hero, modifiers))
	_spawner.enemy_killed.connect(func(_position: Vector2) -> void: _hero.health().heal(modifiers.hero_heal_on_kill()))
	_state = GameState.new(economy.starting_gold)  # The hero's web bonus is added at the hero's choice.
	_state.gold_changed.connect(_on_pot_changed)
	_cycle = WaveCycle.new()
	_spawner.setup(curve, defence, _field_rect, _crystal, _enemies)
	# Announced attacks: first child for now, so under every character; the floor, the path view and
	# the decor are moved to the indexes below it afterwards, so they stay under the announcements.
	var hazards := Node2D.new()
	hazards.name = "Hazards"
	add_child(hazards)
	move_child(hazards, 0)
	_hazards = hazards
	_spawner.set_modifiers(modifiers)
	_spawner.set_frozen_vulnerability(towers.frozen_vulnerability)
	var card_effects := CardEffects.new()
	add_child(card_effects)
	card_effects.setup(_enemies, modifiers)
	# The gold field sits just before Enemies, so coins are drawn under the enemies.
	var gold_field := GoldField.new()
	add_child(gold_field)
	move_child(gold_field, _enemies.get_index())
	gold_field.setup(_state, _roster, economy, modifiers)
	_gold_field = gold_field
	_spawner.wave_finished.connect(func(_wave_number: int) -> void: gold_field.clear())
	var gold_fx := GoldPickupFx.new()
	add_child(gold_fx)
	gold_fx.setup(_hud, economy.gold_fx, _state)
	gold_field.coin_collected.connect(gold_fx.play)
	_gold_fx = gold_fx
	_cycle.setup(_state, _spawner, economy, modifiers, curve, _crystal, _field_rect, _rng, gold_field)
	# The path view is moved to index 0 so it is drawn under every child (crystal, Towers, ...).
	_path_view = PathView.new()
	add_child(_path_view)
	move_child(_path_view, 0)
	_path_view.setup(_state)
	# The floor goes under everything, the path view included.
	var floor_view := NeonFloor.new()
	add_child(floor_view)
	move_child(floor_view, 0)
	floor_view.setup(_field_rect)
	# The decor sits right above the floor and under the path view. It is optional:
	# a missing or invalid decor.json (error already logged) leaves the field bare.
	var decor_stats: DecorStats = DecorStats.load_from_file(DECOR_PATH)
	if decor_stats != null:
		_decor = DecorField.new()
		add_child(_decor)
		move_child(_decor, 1)
		_decor.setup(decor_stats, _field_rect, _crystal.global_position, _rng)
	_camera = GameCamera.new()
	add_child(_camera)
	_camera.setup(_hero, _crystal, _field_rect, _state, AbilityBar.bottom_band_height(bar_style), CrystalHud.build_bottom_band_height(), CrystalHud.top_band_height(), CrystalHud.side_column_width())
	_impact = ImpactFeedback.new()
	add_child(_impact)
	_impact.setup(impact_stats, _camera, _state)
	_spawner.set_enemy_types(enemy_types, enemy_sheets, _roster, _impact, hazards, _state, _rng)
	_spawner.set_tower_targets(_towers)  # Saboteurs attack the placed towers (towers T3).
	# Floating damage numbers are optional: a missing or invalid damage_numbers.json
	# (error already logged) only leaves the hits without numbers.
	var damage_number_model: DamageNumberModel = DamageNumberModel.load_from_file(DAMAGE_NUMBERS_PATH)
	var damage_numbers: DamageNumbers = null
	if damage_number_model != null:
		damage_numbers = DamageNumbers.new()
		damage_numbers.name = "DamageNumbers"
		add_child(damage_numbers)
		damage_numbers.setup(damage_number_model, _state)
		_spawner.set_damage_numbers(damage_numbers)
		_damage_numbers = damage_numbers
	# The styled cursor is optional too: a missing or invalid cursor.json (error already
	# logged) leaves the system mouse cursor.
	var cursor_art: CursorArt = CursorArt.load_from_file(CURSOR_PATH)
	if cursor_art != null:
		var cursor := CursorController.new()
		cursor.name = "CursorController"
		add_child(cursor)
		cursor.setup(cursor_art, _state, _enemies)
	_impact.watch_enemies(_enemies)
	_impact.watch_crystal(_crystal)
	_hero.set_impact(_impact)
	_cycle.wave_prepared.connect(_on_wave_prepared)
	_cycle.wave_prepared.connect(func(_wave: int, _composition: Dictionary, path: CrystalPath) -> void:
		if _coop_host != null:
			_coop_host.announce_path(path))
	_cycle.wave_won.connect(_on_wave_won)
	_spawner.wave_finished.connect(_on_wave_finished)
	_hud.bind_enemy_types(enemy_types)
	_hud.bind_world_run(_world_run)
	_hud.bind_game_state(_state)
	_hud.bind_modifiers(modifiers)
	_hud.bind_items(modifiers, _hero.health())
	_hud.bind_stats(_hero, modifiers, economy, stats, towers)
	var alert_pointer := TowerAlertPointer.new()  # Arrow to off-screen towers under attack (towers T3).
	_hud.add_child(alert_pointer)
	alert_pointer.setup(_towers, _state, towers.alert_window)
	_card_screen = CardChoiceScreen.new()
	add_child(_card_screen)
	_card_screen.setup(_rarities, _ability_catalog, _rules)
	_card_screen.card_chosen.connect(_on_card_chosen.bind(modifiers))
	_card_screen.reroll_requested.connect(_on_reroll_requested)
	_state.phase_changed.connect(_on_phase_changed)
	_build_world_screens()
	# Added after Enemies, so the mark is drawn over the enemies.
	var designator := TargetDesignator.new()
	_designator = designator
	add_child(designator)
	move_child(designator, _enemies.get_index() + 1)
	designator.setup(_state, _enemies, towers)
	_spawner.wave_finished.connect(func(_wave_number: int) -> void: designator.clear())
	_reserve = TowerReserve.new(towers)  # Empty at the start of a run.
	_placer.setup(towers, _state, _field_rect, _crystal, _towers, _enemies, _bullets, rules, modifiers, designator, _reserve)
	_placer.set_heroes(_roster)  # The hero revives the wrecked towers (towers T3).
	var tower_sheets: Dictionary = {}  # Tower id -> SpriteSheet; a tower whose sheet fails is shown without an image.
	for def: TowerDef in towers.defs() + towers.legendary_defs():  # Legendaries reuse a sheet (towers T2d).
		var tower_sheet: SpriteSheet = _sheet_for(def.sheet_path)
		if tower_sheet != null:
			tower_sheets[def.id] = tower_sheet
	_placer.set_visuals(tower_sheets)
	var tower_effects := TowerEffects.new()
	add_child(tower_effects)
	tower_effects.setup(_enemies, towers, modifiers, _placer.records_by_id)
	_placer.set_chain_limiter(tower_effects.limiter())
	_placer.set_damage_numbers(damage_numbers)
	_placer.set_ground(hazards)
	_placer.set_boost_rng(_rng)  # Crits of the towers boosted by the ultimate (towers T2d).
	tower_effects.set_amp_source(_placer.amp_of_tower)
	tower_effects.set_ground(hazards, _state)  # Volcan lava pools (towers T2b).
	tower_effects.set_tower_source(_placer.tower_of)  # Fournaise range (towers T2b).
	tower_effects.set_damage_factor_source(_placer.path_factor_of)  # Fondations renforcées (towers T2c).
	_hud.bind_tower_build(towers, modifiers, _reserve, _placer, _state)
	_hud.tower_kind_chosen.connect(_placer.select_purchase)
	_hud.reserve_record_chosen.connect(_placer.select_record)
	_placer.not_enough_gold.connect(_hud.show_not_enough_gold)
	var upgrade_panel: TowerUpgradePanel = _hud.upgrade_panel()
	_placer.tower_clicked.connect(upgrade_panel.open)
	_placer.tower_clicked.connect(func(_record: TowerRecord, _at: Vector2) -> void: _placer.set_panel_open(true))
	upgrade_panel.closed.connect(_placer.set_panel_open.bind(false))
	_placer.panel_dismiss_requested.connect(upgrade_panel.close)
	upgrade_panel.upgrade_requested.connect(_on_tower_upgrade_requested)
	upgrade_panel.pick_up_requested.connect(_placer.pick_up)
	upgrade_panel.evolve_requested.connect(_on_tower_evolve_requested)
	upgrade_panel.set_fusion_source(_placer.fusion_options)  # Fusions (towers T2d).
	upgrade_panel.fuse_requested.connect(_on_tower_fuse_requested)
	_caster = AbilityCaster.new()
	add_child(_caster)
	_caster.set_impact(_impact)
	_caster.setup(_state, _hero, _enemies, _bullets, _field_rect, modifiers, rules)
	_hud.bind_abilities(_caster, bar_style)
	if OS.is_debug_build():  # Mode test (F1-F8), never in the published export.
		_cheats = DebugCheats.new()
		add_child(_cheats)
		_cheats.setup(_state, modifiers, towers, _catalog, _item_catalog, _crystal, _hud)
		_cheats.set_tower_build(_reserve, _placer)  # F5 (towers T2d).
		_cheats.set_spawner(_spawner)  # F6 (towers T3).
		_cheats.set_progress(_progress, _specs, SAVE_PATH)  # F7 (arbre A).
		_cheats.set_roster(_roster)  # F8 (coop 3).
		_cheats.set_shop_shortcut(_debug_enter_shop)  # F7 (coop 4a).
	_death_screen = DeathScreen.new()
	add_child(_death_screen)
	_death_screen.setup()
	_death_screen.tree_pressed.connect(_open_web.bind(&"death"))
	_death_screen.replay_pressed.connect(_on_replay_pressed)
	_death_screen.menu_pressed.connect(_on_replay_pressed)
	_web_screen = SkillWebScreen.new()
	add_child(_web_screen)
	_web_screen.setup(_web, _specs)
	_web_screen.progress_changed.connect(_on_web_progress_changed)
	_web_screen.closed.connect(_on_web_closed)
	_spec_screen = SpecializationChoiceScreen.new()
	add_child(_spec_screen)
	_spec_screen.specialization_chosen.connect(_on_spec_chosen)
	_spec_screen.tree_pressed.connect(_open_web.bind(&"spec"))
	if _cheats != null:
		_cheats.crystals_given.connect(_on_crystals_given)
	_state.begin_spec_choice()
	_setup_start_menu()


## Builds the start menu (Solo / Coop) and the co-op lobby screen, then shows the menu.
## « Solo » goes on with the hero choice exactly as before; « Coop » opens the lobby.
## The lobby has a fixed name: its RPC path must be the same on every peer.
func _setup_start_menu() -> void:
	var net_config: NetConfig = NetConfig.load_from_file(NET_PATH)
	if net_config != null:
		_team_colors = net_config.team_colors
	_start_menu = StartMenuScreen.new()
	add_child(_start_menu)
	_start_menu.set_coop_enabled(net_config != null)
	_lobby = LobbyScreen.new()
	_lobby.name = &"LobbyScreen"
	add_child(_lobby)
	_start_menu.solo_pressed.connect(_show_spec_choice)
	_start_menu.coop_pressed.connect(func() -> void:
		_lobby.open(net_config, _specs.specs, _web.unlocked_spec_ids(_progress, _specs), CoopPrefs.load_prefs()))
	_lobby.closed.connect(_start_menu.open)
	_lobby.coop_started.connect(_on_coop_started)
	_lobby.session_lost.connect(_on_coop_session_lost)
	_start_menu.open()


## The sheet of [param dir], loaded the first time and shared afterwards
## ([code]null[/code] after an error, which is reported once per try).
func _sheet_for(dir: String) -> SpriteSheet:
	if not _sheets.has(dir):
		var sheet: SpriteSheet = SpriteSheet.load_from_dir(dir)
		if sheet == null:
			return null
		_sheets[dir] = sheet
	return _sheets[dir]


## Space launches the next wave during the build phase (Démocrachie: « Forcer »). This node stops
## receiving input once the tree is paused (defeat), so Space then does nothing.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"start_wave") and _cycle != null and _coop_guest == null:
		# Démocrachie with plans open: Space is « Forcer », never a wave that skips the plans.
		if _coop_host != null and _coop_host.mode_is_democracy() and not _coop_host.plans().is_empty():
			# Through the button, so its lock holds. No button: countdown on, Space does nothing.
			if _coop_host.ready_button() != null:
				_coop_host.ready_button().press_force()
		else:
			_cycle.request_next_wave()


## The host launched the lobby's game. The host plays the normal game with its own hero (chosen in
## the lobby, so no hero screen) and one hero per guest; a guest starts the guest mode.
func _on_coop_started(state: LobbyState, is_host: bool, my_peer_id: int) -> void:
	var players: Array[Dictionary] = state.players()
	var my_spec_id := ""
	for entry: Dictionary in players:
		if int(entry["peer_id"]) == my_peer_id:
			my_spec_id = str(entry["spec_id"])
	if is_host:
		for spec: SpecializationDef in _specs.specs:
			if spec.id == my_spec_id:
				_start_menu.visible = false
				_on_spec_chosen(spec)
				if start_coop_host(players, state.countdown_enabled, state.mode_id == DEMOCRACY_MODE) == null:
					_abort_coop("Règles de la coop illisibles : la partie ne peut pas démarrer", "Main: the co-op rules could not be loaded (%s)." % COOP_RULES_PATH)
				return
		_abort_coop("Héros inconnu : la partie coop ne peut pas démarrer", "Main: unknown hero '%s' for the co-op host." % my_spec_id)
	elif start_coop_guest(my_peer_id, my_spec_id, players, state.countdown_enabled, state.mode_id == DEMOCRACY_MODE) == null:
		_abort_coop("Héros inconnu : la partie coop ne peut pas démarrer", "Main: the co-op guest could not start (hero '%s')." % my_spec_id)


## The co-op game cannot start (unknown hero...): an error screen with « Retour au menu » instead
## of a blank game. [param log_message] goes to the error log.
func _abort_coop(message: String, log_message: String) -> void:
	push_error(log_message)
	print("[coop] launch failed: %s" % message)
	_coop_failed = true
	_lost = true
	_start_menu.visible = false
	_lobby.visible = false
	get_tree().paused = true
	_death_screen.open_guest(message, -1)


## A hero came back at the crystal and the team paid: the banner of the host's screen.
func _on_respawn_paid(peer_id: int, gold: int, crystal_hp: float) -> void:
	_hud.show_banner(CoopNetBase.respawn_text(_coop_host.name_of(peer_id), gold, crystal_hp))


## The co-op link ended during the game (the host left, or the connection dropped): a guest sees the
## end screen with the reason. The host keeps playing with whoever is still connected.
func _on_coop_session_lost(message: String) -> void:
	if _coop_guest == null or _lost:
		return
	print("[coop] session lost: %s" % message)
	_lost = true
	get_tree().paused = true
	_death_screen.open_guest(message, _state.wave_number)


## Equips the hero, switches on the specialization's combos, applies the hero's
## skill web nodes (card effects, crystal max HP, starting gold, card pool), then goes
## on with the start sequence: the opening card choice when placed, then the world
## map in consultation, then the build phase of wave 1.
func _on_spec_chosen(spec: SpecializationDef) -> void:
	_spec_id = spec.id
	_earned_at_start = _hero_earned(spec.id)
	for combo_id: String in spec.combo_ids:
		_rules.activate(combo_id)
	if spec.freeze_duration > 0.0:
		_modifiers.enable_freeze(spec.freeze_duration, spec.freeze_cooldown)
	var spec_sheet: SpriteSheet = _sheet_for(_visuals.hero_sheet(spec.id))
	if spec_sheet != null:  # On a load error the default look stays.
		_hero.set_visual(spec_sheet, _visuals.height("hero"))
	_hero.equip(spec, _modifiers, _rng)
	_caster.equip(_ability_catalog.for_spec(spec.id))
	_caster.ultimate_cast.connect(_placer.boost_near.bind(StringName(spec.id)))  # Towers T2d, spec §3.
	_hud.show_specialization(spec)
	_hud.upgrade_panel().set_hero_spec(StringName(spec.id))  # Evolutions reserved to a hero (towers T2b).
	if _cheats != null:
		_cheats.set_spec(spec.id)
	# Arbre A: only this hero's nodes, before the first wave and before the stats are shown.
	_modifiers.apply_tree_effects(_web.effects_for(spec.id, _progress))
	_crystal.add_max_hp(_web.crystal_max_hp_bonus(spec.id, _progress))
	# Bastion (arbre B1): the factor after the fixed bonuses; add_max_hp also raises the current HP.
	_crystal.add_max_hp(_crystal.max_hp * (_modifiers.crystal_max_hp_factor() - 1.0))
	_state.add_gold(_web.starting_gold_bonus(spec.id, _progress))
	_hud.refresh_stats()
	_item_pool = ItemPool.new(_item_catalog, _modifiers, _rng, spec.id, _rarities)
	_item_pool.set_taken_check(_team_has_item)
	_card_pool = CardPool.new(_catalog, _modifiers, _rng, _web.unlocked_card_ids(spec.id, _progress), _web.cards_offered_bonus(spec.id, _progress), spec.id, _rarities, _ability_unlocked_check(spec.id, _caster))
	if _web.has_start_card_choice(spec.id, _progress):
		_state.begin_card_choice()
		return
	_end_card_choice()


## A [code]func(ability_id: String) -> bool[/code] telling whether [param caster] opened that ability of [param spec_id].
func _ability_unlocked_check(spec_id: String, caster: AbilityCaster) -> Callable:
	var abilities: Dictionary = _ability_catalog.for_spec(spec_id)
	return func(ability_id: String) -> bool:
		if caster == null:
			return false
		for slot: StringName in abilities:
			if (abilities[slot] as AbilityDef).id == ability_id:
				return caster.is_unlocked(slot)
		return false


func _on_phase_changed(phase: GameState.Phase) -> void:
	if phase != GameState.Phase.BUILD:
		_end_plan()
	if phase == GameState.Phase.MAP:
		_map_choosing = false  # Until [method _open_map] says so.
	elif phase == GameState.Phase.COMBAT:
		_rest_return_used = false
	if phase != GameState.Phase.MAP and _coop_host != null:
		_coop_host.announce_map_closed()  # Every way out of the map changes the phase.
	if phase != GameState.Phase.PLACE and _coop_host != null:
		_coop_host.announce_rest_closed()
	if phase != GameState.Phase.PLACE and _coop_host != null:
		_coop_host.announce_shop_closed()
	_sync_countdown()
	if phase == GameState.Phase.CARD_CHOICE:
		if _banner_before_cards:
			# A won wave's « +N cristaux » banner is on the HUD, which the card screen covers:
			# the cards open once it has been seen (paused with the game).
			_banner_before_cards = false
			get_tree().create_timer(CrystalHud.BANNER_SECONDS, false).timeout.connect(_open_card_choice)
			return
		# Deferred: begin_build() may be called right away (no card left) and must not
		# run inside the emission of this phase change, or other listeners would see the phases out of order.
		_open_card_choice.call_deferred()


## Offers the drawn cards (3, or more with the skill web bonus), or ends the choice at
## once when none is left. Nothing is shown once the crystal is destroyed.
func _open_card_choice() -> void:
	if _lost or _state.phase != GameState.Phase.CARD_CHOICE or _crystal.current_hp <= 0.0:
		return
	_card_pool.begin_choice()
	var shown: bool = _present_offer(_card_pool.draw(_choice_wave()))
	if _coop_host != null:
		_coop_host.begin_card_round(_host_offer)  # Ends the choice (card_round_done) once everyone chose.
	elif not shown:
		_end_card_choice()


## The wave about to be played, used for the rarity weights.
func _choice_wave() -> int:
	return _state.waves_completed + 1


## Adds the "Nouvelle compétence" card to [param drawn] when due (it takes a slot
## of a full offer) and shows the result. Returns false when there is nothing to offer.
func _present_offer(drawn: Array[CardDef]) -> bool:
	var offer: Array[CardDef] = _card_pool.offer_with(drawn, _unlock_card_if_due(_caster))
	_host_offer = offer
	if offer.is_empty():
		return false
	var cost: int = _card_pool.reroll_cost()
	_card_screen.show_cards(offer, cost, _state.gold >= cost, _card_pool.can_draw(_choice_wave()))
	return true


## Pays for a reroll and replaces the offer; refused when the gold is short.
func _on_reroll_requested() -> void:
	if _state.phase != GameState.Phase.CARD_CHOICE or not _card_pool.can_draw(_choice_wave()):
		return
	if not _state.spend_gold(_card_pool.reroll_cost()):
		return
	_present_offer(_card_pool.reroll(_choice_wave()))
	if _coop_host != null:
		_coop_host.host_rerolled(_host_offer)


## Co-op host: a reroll of a guest changed the pot, so his own offer is shown again with the new
## state of the reroll button.
func _refresh_host_offer() -> void:
	if _state.phase != GameState.Phase.CARD_CHOICE or not _card_screen.visible or _host_offer.is_empty():
		return
	var cost: int = _card_pool.reroll_cost()
	_card_screen.show_cards(_host_offer, cost, _state.gold >= cost, _card_pool.can_draw(_choice_wave()))


## The "Nouvelle compétence" card when the next locked ability (A, E, R) is due
## (étape 3b: [member AbilityCatalog.unlock_after_waves]); [code]null[/code] otherwise.
func _unlock_card_if_due(caster: AbilityCaster) -> CardDef:
	if caster == null:
		return null
	var slot: StringName = caster.next_locked_slot()
	if slot == &"":
		return null
	var index: int = AbilityCatalog.UNLOCK_SLOTS.find(slot)
	if _state.waves_completed < _ability_catalog.unlock_after_waves[index]:
		return null
	return _unlock_card_of(caster, slot)


## The "Nouvelle compétence" card of [param slot] of [param caster] (no check that it is due).
func _unlock_card_of(caster: AbilityCaster, slot: StringName) -> CardDef:
	var def: AbilityDef = caster.ability(slot)
	if def == null:
		return null
	var card := CardDef.new()
	card.id = UNLOCK_CARD_PREFIX + String(slot)
	card.rarity = &""  # No rarity: the screen draws no rarity frame for it.
	card.display_name = "Nouvelle compétence : %s (%s)" % [def.display_name, String(slot).to_upper()]
	card.description = def.description
	return card


## Survival cards (étape 4 §7): gives the hero the extra maximum (healing as much, once per
## new bonus) and sets the regeneration from the modifiers.
func _apply_hero_survival(hero: Hero, modifiers: PlayerModifiers) -> void:
	if not is_instance_valid(hero):
		return
	var health: HeroHealth = hero.health()
	var extra: float = modifiers.hero_max_hp_bonus() - float(_applied_max_hp_bonus.get(hero, 0.0))
	if extra > 0.0:
		health.add_max(extra)
		_applied_max_hp_bonus[hero] = float(_applied_max_hp_bonus.get(hero, 0.0)) + extra
	health.set_regen(modifiers.hero_regen())


## Seconde chance (étape 5a spec §8): once the item is owned, arms the hero's rescue.
## [method HeroHealth.arm_rescue] ignores later calls once the rescue has been used.
func _arm_second_chance(hero: Hero, modifiers: PlayerModifiers) -> void:
	if is_instance_valid(hero) and modifiers.has_flag(&"second_chance"):
		hero.health().arm_rescue(modifiers.flag_value(&"second_chance", "hp_fraction"))


func _on_card_chosen(card: CardDef, modifiers: PlayerModifiers) -> void:
	_take_card(card, modifiers)
	if _coop_host != null:
		_coop_host.host_chose(card.id)  # The choice ends when every player chose (_on_card_round_done).
	else:
		_end_card_choice()


## Gives [param card] to the played hero: opens the ability for « Nouvelle compétence », else the card.
func _take_card(card: CardDef, modifiers: PlayerModifiers) -> void:
	if _team_card_is_full(card):
		return  # A guest took the last stack of this team card since the offer was drawn.
	if card.id.begins_with(UNLOCK_CARD_PREFIX):
		_caster.unlock(StringName(card.id.trim_prefix(UNLOCK_CARD_PREFIX)))
	else:
		modifiers.take(card)


## Co-op host: the card chosen by a guest goes to his hero (counters and hero effects live on his
## modifiers); its team effects (towers, crystal, economy) also go to the host's modifiers, which
## the towers and the crystal read. « Nouvelle compétence » opens the slot on his caster.
func apply_guest_card(hero: Hero, card: CardDef) -> void:
	if card.id.begins_with(UNLOCK_CARD_PREFIX):
		var caster: AbilityCaster = caster_for(hero)
		if caster != null:
			caster.unlock(StringName(card.id.trim_prefix(UNLOCK_CARD_PREFIX)))
	elif hero.modifiers() != null and not _team_card_is_full(card):
		hero.modifiers().take(card)
		_apply_team_share(card.effects, card.id, "")


## Co-op: true when [param card] has only team effects and the team already holds its maximum of stacks.
func _team_card_is_full(card: CardDef) -> bool:
	if _coop_rules == null or card.max_stacks < 0 or not _coop_rules.all_team_effects(card.effects):
		return false
	return _modifiers.team_stacks_of(card.id) >= card.max_stacks


## Co-op host: the item a guest got from a treasure goes to his hero like [method apply_guest_card].
func apply_guest_item(hero: Hero, item: ItemDef) -> void:
	if hero.modifiers() == null:
		return
	hero.modifiers().take_item(item)
	_apply_team_share(item.effects, "", item.id)


## The team effects of [param effects] go to the host's modifiers; the card / item is also noted
## as team-owned for the tower evolutions.
func _apply_team_share(effects: Array[Dictionary], card_id: String, item_id: String) -> void:
	if _coop_rules == null:
		return
	var team: Array[Dictionary] = []
	for effect: Dictionary in effects:
		if _coop_rules.is_team_effect(String(effect["type"])):
			team.append(effect)
	if not card_id.is_empty():
		_modifiers.note_team_card(card_id)
	if not item_id.is_empty():
		_modifiers.note_team_item(item_id)
	if not team.is_empty():
		_modifiers.apply_effects(team)


## Co-op host: the host's choice was not made in time, his first card is taken.
func _on_host_choice_expired(card_id: String) -> void:
	for card: CardDef in _host_offer:
		if card.id == card_id:
			_take_card(card, _modifiers)
	_card_screen.visible = false


## Co-op host: the others are awaited. « En attente de : ... » stays until the round ends.
func _on_card_round_waiting(pending: Array[int]) -> void:
	var names: PackedStringArray = []
	for peer_id: int in pending:
		names.append(_coop_host.name_of(peer_id))
	_waiting_label.text = WAITING_TEXT % ", ".join(names)
	_waiting_label.visible = not pending.is_empty() and not pending.has(1)


## Co-op host: everyone has chosen.
func _on_card_round_done() -> void:
	_waiting_label.visible = false
	_card_screen.visible = false
	_end_card_choice()


## After a card choice (or the specialization, without opening choice), étape 5a §5:
## before wave 1, the map in consultation; after a world's final wave, the next world
## (new map, « MONDE N ») in consultation; otherwise the choice of the next place.
## Every way ends in [method GameState.begin_build], once: [signal WorldMapScreen.closed]
## or the end of the place ([method _end_place]).
func _end_card_choice() -> void:
	_state.begin_map()
	if _state.waves_completed == 0:
		_open_map(false)
		return
	if _world_run.is_final_wave(_state.waves_completed):
		_world_run.world += 1
		_world_run.start_world(_map_generator.generate(_rng))
		if _modifiers.has_field_kit():
			_give_field_kit()
		_hud.show_banner(WORLD_BANNER % _world_run.world)
		# The map covers the HUD layer: it opens once the banner has been seen.
		get_tree().create_timer(CrystalHud.BANNER_SECONDS).timeout.connect(_open_new_world_map)
		return
	_open_map(not _world_run.reachable().is_empty())


## The new world's map in consultation, after the « MONDE N » banner.
func _open_new_world_map() -> void:
	if _lost or _state.phase != GameState.Phase.MAP:
		return
	_open_map(false)


## Shows the world map with the next wave's preview; [param choosing] false = consultation.
func _open_map(choosing: bool) -> void:
	var wave: int = _choice_wave()
	var preview: String = "Vague %d : %s" % [wave, _enemy_types.preview_text(_spawner.composition_for(wave))]
	if _world_run.is_final_wave(wave):
		preview += " — " + FINAL_WAVE_BANNER
	_map_choosing = choosing
	_map_preview = preview
	var voting: bool = choosing and _coop_host != null and _coop_host.mode_is_democracy()
	_map_screen.open(_world_run, preview, choosing, _rest_tooltip(), voting)
	if _coop_host != null:
		_coop_host.announce_map(_world_run, preview, choosing)
	if voting:
		var options: Array[String] = []
		for index: int in _world_run.reachable():
			options.append(str(index))
		_coop_host.begin_vote(&"map", options)


## The rest places' tooltip on the map, with the current hit points (rounded down,
## so « 99/100 » is shown whenever the rest still has something to heal).
func _rest_tooltip() -> String:
	var health: HeroHealth = _hero.health()
	return "Repos — Héros %d/%d · Cristal %d/%d" % [
		floori(health.current), floori(health.max_hp), floori(_crystal.current_hp), floori(_crystal.max_hp)]


## Creates the map and place screens and connects them (once, in [method _ready]).
func _build_world_screens() -> void:
	_map_screen = WorldMapScreen.new()
	add_child(_map_screen)
	_map_screen.closed.connect(_on_map_closed)
	_map_screen.place_chosen.connect(_on_place_chosen)
	_shop_screen = ShopScreen.new()
	add_child(_shop_screen)
	_shop_screen.setup(_rarities)
	_shop_screen.item_bought.connect(_on_item_bought)
	_shop_screen.repair_requested.connect(_on_repair_requested)
	_shop_screen.left.connect(_end_place)
	_treasure_screen = TreasureScreen.new()
	add_child(_treasure_screen)
	_treasure_screen.setup(_rarities)
	_treasure_screen.item_chosen.connect(_on_treasure_item_chosen)
	_treasure_screen.plan_chosen.connect(_on_treasure_plan_chosen)
	_rest_screen = RestScreen.new()
	add_child(_rest_screen)
	_rest_screen.hero_chosen.connect(_on_rest_hero_chosen)
	_rest_screen.crystal_chosen.connect(_on_rest_crystal_chosen)
	_rest_screen.back_requested.connect(_on_rest_back_requested)


## « C'est parti ! » on the map in consultation: the build phase.
func _on_map_closed() -> void:
	if _state.phase == GameState.Phase.MAP:
		_state.begin_build()


## Moves to the chosen place and opens it (spec §7). An unreachable index (never sent
## by the screen) shows the choice again.
func _on_place_chosen(index: int) -> void:
	if _state.phase != GameState.Phase.MAP:
		return
	if not _world_run.move_to(index):
		_open_map(true)
		return
	_state.begin_place()
	var type: StringName = _world_run.map.type_of(_world_run.column, index)
	if type == WorldMap.SHOP:
		_open_shop(_item_pool.draw(_item_catalog.shop_slots, _choice_wave()))
	elif type == WorldMap.TREASURE:
		_open_treasure()
	else:
		_open_rest()


## The shop with [param items] on sale; in co-op Démocrachie it is voted, by the host and the guests.
func _open_shop(items: Array[ItemDef]) -> void:
	if _coop_host != null:
		_refresh_shop_recipients()
	if _coop_host == null or not _coop_host.mode_is_democracy():
		_shop_screen.open(items, _item_catalog, _state.gold, _crystal_full(), _modifiers.shop_price)
		return
	var ids: Array = []
	var prices: Array = []
	var price_of: Dictionary = {}
	for item: ItemDef in items:
		ids.append(item.id)
		prices.append(_shop_item_price(item))
		price_of[item.id] = _shop_item_price(item)
	var repair_cost: int = _modifiers.shop_price(_item_catalog.crystal_repair_cost)
	_shop_screen.open_vote(items, _item_catalog, _state.gold, _crystal_full(), 1, price_of, repair_cost, _item_catalog.crystal_repair_hp)
	var button: ReadyButton = _coop_host.ready_button()
	_shop_screen.set_leave_state(button != null, button != null and button.is_ready_pressed())
	_coop_host.announce_shop(ids, prices, repair_cost, _item_catalog.crystal_repair_hp, _crystal_full())
	_coop_host.begin_shop_vote()


## The rest screen; in co-op Démocrachie it is voted, by the host and the guests.
func _open_rest() -> void:
	var hero_heal: float = _hero.health().max_hp * _item_catalog.rest_hero_heal_fraction
	var crystal_heal: float = _item_catalog.rest_crystal_heal
	var hero_full: bool = _heroes_full()
	var crystal_full: bool = _crystal_full()
	if _coop_host == null or not _coop_host.mode_is_democracy():
		_rest_screen.open(hero_heal, crystal_heal, hero_full, crystal_full, _can_leave_rest_for_map())
		return
	_rest_screen.open(hero_heal, crystal_heal, hero_full, crystal_full, false, true)
	_coop_host.announce_rest(hero_heal, crystal_heal, hero_full, crystal_full)
	var options: Array[String] = []
	if not hero_full:
		options.append(RestScreen.HEAL)
	if not crystal_full:
		options.append(RestScreen.REPAIR)
	if options.is_empty():
		options.append(RestScreen.CONTINUE)
	_coop_host.begin_vote(&"rest", options)


## Free items to pick one from; none left: the fallback gold and its banner instead.
## While a « Plans » card is still to be obtained, one may take the place of an
## item (towers T2a §8bis: at most one plan per treasure). In co-op every player has his own
## offer ([method CoopHost.begin_treasure_round]); the place ends once everyone chose.
func _open_treasure() -> void:
	var drawn: Dictionary = _draw_treasure(_modifiers, _item_pool, _card_pool)
	var items: Array[ItemDef] = drawn["items"]
	var plan: CardDef = drawn["plan"]
	var nothing: bool = items.is_empty() and plan == null
	if nothing:
		_state.add_gold(_item_catalog.treasure_fallback_gold)
		_hud.show_banner(TREASURE_GOLD_BANNER % _item_catalog.treasure_fallback_gold)
	else:
		_treasure_screen.open(items, plan)
	if _coop_host == null:
		if nothing:
			_end_place()
		return
	var ids: Array = []
	for item: ItemDef in items:
		ids.append(item.id)
	if plan != null:
		ids.append(plan.id)
	_coop_host.begin_treasure_round(ids)  # Ends the place (treasure_round_done) once everyone chose.


## What a treasure offers to a hero with these [param modifiers]: [code]{items, plan}[/code], the
## items drawn from [param item_pool] (slots + the Fouineur bonus) and a plan of [param card_pool] that
## takes the place of the last item.
func _draw_treasure(modifiers: PlayerModifiers, item_pool: ItemPool, card_pool: CardPool) -> Dictionary:
	var slots: int = _item_catalog.treasure_slots + modifiers.treasure_choices_bonus()  # Fouineur (arbre B1).
	var items: Array[ItemDef] = item_pool.draw(slots, _choice_wave())
	var plan: CardDef = _treasure_plan(card_pool)
	if plan != null and items.size() >= slots:
		items.pop_back()
	return {"items": items, "plan": plan}


## A « Plans » card still to be obtained, picked at random, with the chance
## [member CardCatalog.treasure_plan_chance]; [code]null[/code] otherwise.
func _treasure_plan(card_pool: CardPool) -> CardDef:
	var plans: Array[CardDef] = card_pool.plans_left()
	if plans.is_empty() or _rng.randf() >= _catalog.treasure_plan_chance:
		return null
	return plans[_rng.randi_range(0, plans.size() - 1)]


func _crystal_full() -> bool:
	return _crystal.current_hp >= _crystal.max_hp


## Shop purchase: the gold first, then the item. Solo: the screen already took it off the stall.
## Co-op: it goes to [param peer_id] ([method CoopHost.give_shop_item]) and leaves the stall only then.
func _on_item_bought(item: ItemDef, peer_id: int) -> void:
	if _coop_host == null:
		if _state.spend_gold(_shop_item_price(item)):
			_modifiers.take_item(item)
	else:
		_give_in_shop(item, peer_id)
	_shop_screen.refresh(_state.gold, _crystal_full())


## Co-op host: [param peer_id] buys [param item] with the pot; off the stall and told to everyone.
## False, with nothing spent, when he may not receive it or the pot is too small.
func _give_in_shop(item: ItemDef, peer_id: int) -> bool:
	if not _coop_host.give_shop_item(peer_id, item.id):
		return false
	_shop_screen.remove_item(item)
	var text: String = CoopNetBase.shop_text(_coop_host.name_of(peer_id), item.display_name)
	_hud.show_banner(text)
	_shop_screen.show_notice(text)
	return true


## What the shop charges for [param item] (Bon client, arbre B1).
func _shop_item_price(item: ItemDef) -> int:
	return _modifiers.shop_price(_item_catalog.price_of(item))


## Co-op host: who « Pour qui ? » lists (again when a guest leaves, which closes an open choice).
func _refresh_shop_recipients() -> void:
	_shop_screen.set_recipients(_coop_host.shop_recipients())


## F7 (mode test) on the choosing map: enters the first reachable shop. False when there is none.
func _debug_enter_shop() -> bool:
	if _state.phase != GameState.Phase.MAP or not _map_choosing or not _map_screen.visible:
		return false
	for index: int in _world_run.reachable():
		if _world_run.map.type_of(_world_run.column + 1, index) == WorldMap.SHOP:
			_map_screen.close()
			_on_place_chosen(index)
			return true
	return false


## Shop crystal repair: no limit, never above the maximum (refused when full).
func _on_repair_requested() -> void:
	_try_repair()
	_shop_screen.refresh(_state.gold, _crystal_full())


## Repairs the crystal once, paid by the pot. False, with nothing spent, when full or too dear.
func _try_repair() -> bool:
	if _crystal_full() or not _state.spend_gold(_modifiers.shop_price(_item_catalog.crystal_repair_cost)):  # Bon client.
		return false
	_crystal.heal(_item_catalog.crystal_repair_hp)
	return true


func _on_treasure_item_chosen(item: ItemDef) -> void:
	_modifiers.take_item(item)
	if _coop_host != null:
		_coop_host.host_chose_treasure(item.id)  # The place ends when every player chose.
	else:
		_end_place()


## A plan taken at the treasure is taken as its card: the tower is unlocked and the
## card is never drawn again ([method CardPool.plans_left], max_stacks 1).
func _on_treasure_plan_chosen(plan: CardDef) -> void:
	_modifiers.take(plan)
	if _coop_host != null:
		_coop_host.host_chose_treasure(plan.id)
	else:
		_end_place()


## Co-op host: his treasure pick was not made in time, the first of his offer is taken.
func _on_host_treasure_expired(id: String) -> void:
	_treasure_screen.visible = false
	var item: ItemDef = _item_catalog.get_item(id)
	if item != null:
		_modifiers.take_item(item)
		return
	var plan: CardDef = _catalog.get_card(id)
	if plan != null:
		_modifiers.take(plan)


## Co-op host: everyone took his treasure.
func _on_treasure_round_done() -> void:
	_waiting_label.visible = false
	_treasure_screen.visible = false
	_end_place()


## Co-op host: a guest's treasure had nothing to give, the pot got the fallback gold.
func _on_treasure_fallback(peer_id: int, gold: int) -> void:
	_hud.show_banner("%s : %s" % [_coop_host.name_of(peer_id), TREASURE_GOLD_BANNER % gold])


## « Soigner » : the hero is healed; in co-op every hero of the team is, by the same fraction of
## its own maximum.
func _on_rest_hero_chosen() -> void:
	if _state.phase != GameState.Phase.PLACE:
		return  # A late signal must not heal twice.
	for hero: Hero in _healed_heroes():
		var health: HeroHealth = hero.health()
		health.heal(health.max_hp * _item_catalog.rest_hero_heal_fraction)
	_end_place()


## The heroes a rest heals: the played hero in solo, the whole roster in co-op.
func _healed_heroes() -> Array[Hero]:
	if _coop_host == null or _roster == null:
		return [_hero]
	return _roster.all()


## True when no hero the rest would heal is hurt.
func _heroes_full() -> bool:
	for hero: Hero in _healed_heroes():
		if hero.health().current < hero.health().max_hp:
			return false
	return true


func _on_rest_crystal_chosen() -> void:
	if _state.phase != GameState.Phase.PLACE:
		return
	_crystal.heal(_item_catalog.rest_crystal_heal)
	_end_place()


## « Retour à la carte » from a rest where hero and crystal are both full (the
## only place offering it: no free peeking at a shop or a treasure). The move is
## undone and the same choice is shown again. In co-op with a countdown running, once only between
## two waves: each return would give the screens a whole new countdown.
func _on_rest_back_requested() -> void:
	if _state.phase != GameState.Phase.PLACE:
		return
	if not _can_leave_rest_for_map():
		_end_place()  # No other place to pick, or return already taken: « Continuer » goes on to the build phase.
		return
	var counted: bool = _coop_host != null and _coop_host.countdown_left() >= 0
	if not _world_run.undo_move():
		_end_place()  # Never expected: leave the place rather than stay stuck on a hidden screen.
		return
	if counted:
		_rest_return_used = true
	_state.begin_map()
	_open_map(true)


## True when a full rest may give the map back: another place to pick, and the co-op return of
## this inter-wave not taken yet.
func _can_leave_rest_for_map() -> bool:
	return not _rest_return_used and _world_run.choices_before_last_move() > 1


## Co-op host: starts the countdown of the decision screen of the current phase (map, shop or
## rest, build; the treasure has its own wait), or stops it. Does nothing in solo.
func _sync_countdown() -> void:
	if _coop_host == null:
		return
	var kind: StringName = &""
	match _state.phase:
		GameState.Phase.MAP:
			kind = &"map"
		GameState.Phase.PLACE:
			if _open_place_type() != WorldMap.TREASURE:
				kind = &"place"
		GameState.Phase.BUILD:
			kind = &"build"
	if kind == &"" or _lost:
		_coop_host.stop_countdown()
	else:
		_coop_host.begin_countdown(kind)


## The type of the place the player is in (empty at the start of a map).
func _open_place_type() -> StringName:
	if _world_run.map == null or _world_run.column < 0:
		return &""
	return _world_run.map.type_of(_world_run.column, _world_run.node)


## Co-op host: the countdown of the screen [param kind] reached zero, or everybody said « Prêt »
## (or, in Démocrachie, he clicked « Forcer »). An open vote is decided by its result. Otherwise the
## screen's default choice is made through the very functions of its buttons, which check the phase: a click and the zero in the
## same frame move on only once.
func _on_countdown_expired(kind: StringName) -> void:
	if _lost:
		return
	if _coop_host != null and _coop_host.vote_kind() != &"":
		_apply_vote()
		return
	match kind:
		&"map":
			if _state.phase != GameState.Phase.MAP:
				return
			_map_screen.close()
			var reachable: PackedInt32Array = _world_run.reachable()
			if _map_choosing and not reachable.is_empty():
				_on_place_chosen(reachable[_rng.randi_range(0, reachable.size() - 1)])
				if _state.phase == GameState.Phase.MAP:  # The move failed: never wait with no countdown.
					_map_screen.close()
					_on_map_closed()
			else:
				_on_map_closed()
		&"place":
			if _state.phase != GameState.Phase.PLACE:
				return
			var type: StringName = _open_place_type()
			if type == WorldMap.SHOP:
				_shop_screen.close()
				_end_place()
			elif type == WorldMap.REST:
				_rest_screen.close()
				if not _heroes_full():
					_on_rest_hero_chosen()
				elif not _crystal_full():
					_on_rest_crystal_chosen()
				else:
					_end_place()
		&"build":
			if _coop_host != null and _coop_host.mode_is_democracy():
				_resolve_plans()
			else:
				_cycle.request_next_wave()


## Co-op host, Démocrachie: does what the tower plans ask ([BuildResolver]), tells everyone, then
## starts the wave. Once per BUILD screen: the plans are taken.
func _resolve_plans() -> void:
	if _state.phase != GameState.Phase.BUILD:
		return
	var plans: Dictionary = _coop_host.take_plans()
	if plans.is_empty():
		_cycle.request_next_wave()  # Nothing to resolve: never a stuck screen.
		return
	_end_plan()  # The real placer comes back before the towers are placed.
	_hud.upgrade_panel().close()  # Its tower may be fused away.
	var result: Dictionary = BuildResolver.resolve(plans, _reserve, _placer, _state, _modifiers, _crystal,
			_coop_rules, _rng, _coop_host.team_evolution_status)
	_hud.show_banner(result["summary"])
	_coop_host.announce_plan_resolved(result["summary"])
	_cycle.request_next_wave()


## Co-op host, Démocrachie: closes the open vote and does what the majority (or the draw) chose,
## through the very functions of the buttons.
## Démocrachie: the BUILD screen of [param data] ([method CoopGuest.plan_data]) opens on this
## machine: the player's [PlanController] and [PlanView], the HUD on them, the real placer muted.
## The same screen again keeps the plan.
func _begin_plan(data: Dictionary) -> void:
	# The budget is the live pot; a guest whose snapshot of BUILD is not there yet takes the offer's.
	var pot: int = _state.gold if _state.phase == GameState.Phase.BUILD else int(data["gold"])
	if _plan_controller != null and _plan_seq == data["seq"]:
		_plan_controller.refresh(data["reserve"], pot, data)
		return
	_end_plan()
	_plan_seq = data["seq"]
	_placer.set_planning(true)
	_plan_controller = PlanController.new()
	_plan_controller.state = _state
	add_child(_plan_controller)
	_plan_controller.setup(data["reserve"], pot, data, _is_plan_spot_valid, TowerLabels.names_of(_tower_stats))
	_plan_view = PlanView.new()
	add_child(_plan_view)
	move_child(_plan_view, _towers.get_index() + 1)
	_plan_view.setup(_plan_controller, _placer, _field_rect)
	_hud.begin_plan(_plan_controller)
	_plan_controller.plan_changed.connect(_on_plan_changed)


## The plan screen's budget follows the pot (host: the game state; guest: the snapshots).
func _on_pot_changed(gold: int) -> void:
	if _plan_controller != null:
		_plan_controller.set_budget(gold)


func _end_plan() -> void:
	if _plan_controller == null:
		return
	_hud.end_plan()
	_plan_controller.queue_free()
	_plan_controller.set_process_unhandled_input(false)
	_plan_view.queue_free()
	_plan_controller = null
	_plan_view = null
	_placer.set_planning(false)
	if _coop_guest != null:  # A guest's placer stays off.
		_placer.visible = false
		_placer.set_process(false)
		_placer.set_process_unhandled_input(false)


## The co-op host plans like the others (his plan is voter 1); a guest sends his.
func _on_plan_changed(plan: TowerPlan) -> void:
	if _coop_guest != null:
		_coop_guest.send_plan(plan)
	elif _coop_host != null and not _coop_host.host_plan(plan):
		push_warning("Main: the host's own tower plan was refused.")


## The host's plan screen: the offer he sends the guests, on a copy of his reserve.
func _on_host_plan_opened(offer: Array) -> void:
	_begin_plan({"seq": offer[0], "reserve": _reserve.copy(), "gold": offer[2], "cost_factor": offer[3],
			"upgrade_factor": offer[4], "unlocked": offer[5], "evolvable": offer[6], "fusion_pairs": offer[7]})


## A ghost of body [param radius] may stand at [param spot]: inside the arena, clear of the crystal,
## of the towers on the map and of the other ghosts ([param occupied]).
func _is_plan_spot_valid(spot: Vector2, radius: float, occupied: Array) -> bool:
	return PlacementRules.is_spot_valid(spot, radius, _field_rect, _crystal.global_position, _crystal.radius,
			_placer.occupied_spots() + occupied)


func _apply_vote() -> void:
	var kind: StringName = _coop_host.vote_kind()
	if kind == &"shop":
		_apply_shop_vote()
		return
	var option: String = _coop_host.resolve_vote(_rng)["option"]
	if kind == &"map":
		if _state.phase != GameState.Phase.MAP:
			return
		_map_screen.close()
		_on_place_chosen(option.to_int())
		if _state.phase == GameState.Phase.MAP:  # The move failed: never wait with no screen.
			_map_screen.close()
			_on_map_closed()
		return
	if _state.phase != GameState.Phase.PLACE:
		return
	_rest_screen.close()
	if option == RestScreen.HEAL:
		_on_rest_hero_chosen()
	elif option == RestScreen.REPAIR:
		_on_rest_crystal_chosen()
	else:
		_end_place()


## Co-op host, Démocrachie: buys what the majority asked, copy by copy in voting order, through the
## very checks of a purchase (a copy that cannot be bought is skipped, the next one is tried), then
## leaves the shop.
func _apply_shop_vote() -> void:
	if _state.phase != GameState.Phase.PLACE:
		return
	var on_sale: Dictionary = {}
	for item: ItemDef in _shop_screen.items():
		on_sale[item.id] = item
	var order: Array[Dictionary] = _coop_host.take_shop_order(_rng)
	_shop_screen.close()
	var bought: PackedStringArray = []
	var bought_votes: Array[int] = []
	var missed_votes: Array[int] = []  # Lost to the pot or to another recipient: a draw if as voted.
	for copy: Dictionary in order:
		var article: String = copy["article"]
		var ok := false
		var lost := false
		if article == BallotBox.REPAIR:
			ok = _try_repair()
			lost = not ok and not _crystal_full()
		else:
			var parsed: Dictionary = BallotBox.parse_item(article)
			var item: ItemDef = on_sale.get(parsed.get("item_id", ""))
			if item == null:
				continue
			if _shop_screen.has_item(item.id):
				lost = _coop_host.can_receive(parsed["peer_id"], item)
				ok = _give_in_shop(item, parsed["peer_id"])
			else:
				lost = true  # Already sold to someone else.
		if ok:
			bought.append(article)
			bought_votes.append(copy["votes"])
		elif lost:
			missed_votes.append(copy["votes"])
	var tie: bool = missed_votes.any(func(votes: int) -> bool: return bought_votes.has(votes))
	_coop_host.announce_shop_result(bought, tie)
	_end_place()


## Co-op host: the voters' dots on the host's own screens.
func _on_votes_changed(_kind: StringName, tally: Dictionary) -> void:
	VoteDots.show_tally(tally, _coop_host.ranks(), _team_colors, _map_screen, _rest_screen, _shop_screen)


## The place is left (shop « Partir », treasure item, rest choice): the build phase.
func _end_place() -> void:
	if _state.phase == GameState.Phase.PLACE:
		_state.begin_build()


## Shows the prepared wave's path and its preview text (and hands the path to the placer), and the « VAGUE FINALE ! »
## banner when it is the last wave of its world.
func _on_wave_prepared(wave_number: int, composition: Dictionary, path: CrystalPath) -> void:
	_path_view.show_path(path)
	_placer.set_path(path)  # Fondations renforcées (towers T2c).
	if _decor != null:
		_decor.show_path(path)
	_hud.show_wave_preview(wave_number, composition)
	if _world_run.is_final_wave(wave_number):
		_hud.show_banner(FINAL_WAVE_BANNER)


## The crystal arrived: the placed towers go back to the reserve (they do not stay on
## the old path) and the upgrade panel closes.
func _on_wave_finished(_wave_number: int) -> void:
	_hud.upgrade_panel().close()
	_placer.return_all_towers()


## Arbre A: wave [param wave_number] is won (the crystal arrived, never counted twice:
## [signal WaveCycle.wave_won] fires once per [member GameState.waves_completed] step).
## The played hero gets its crystals, saved at once, and « +N cristaux » is shown
## before the card choice. A lost wave never gets here, so nothing is given for it.
func _on_wave_won(wave_number: int) -> void:
	if _coop_host != null and not _lost:
		_coop_host.announce_wave_won(wave_number)  # The guests earn their own crystals.
	if _lost or _spec_id.is_empty() or _crystal.max_hp <= 0.0:
		return
	var crystals: int = _web.crystals_for_wave(wave_number, _crystal.current_hp / _crystal.max_hp)
	var earned_before: int = _hero_earned(_spec_id)
	_progress.add_crystals(_spec_id, crystals)
	_progress.save_web(SAVE_PATH)
	_crystals_this_game += crystals
	_show_wave_crystals(crystals, earned_before, _hero_earned(_spec_id))
	_banner_before_cards = true
	# Arbre B1, after the crystals (they reward the life the wave left): Réparation, then
	# Intérêts on the gold kept, added as is (never multiplied by Avarice).
	var heal_fraction: float = _modifiers.crystal_heal_per_wave()
	if heal_fraction > 0.0:
		_crystal.heal(_crystal.max_hp * heal_fraction)
	var interest: int = _modifiers.gold_interest(_state.gold)
	if interest > 0:
		_state.add_gold(interest)


## Upgrades [param record] when the gold covers the price: [method TowerReserve.try_upgrade]
## checks and applies it, then its returned price is spent. A refusal spends nothing.
func _on_tower_upgrade_requested(record: TowerRecord, branch: StringName) -> void:
	var price: int = _reserve.try_upgrade(record, branch, _state.gold, _modifiers.upgrade_cost_factor())
	if price < 0:
		_hud.show_not_enough_gold()
		return
	_state.spend_gold(price)


## Evolves [param record] when its evolution's item or card is owned (towers T2b):
## free, checked again here ([method TowerUpgradePanel.evolution_status]) before
## [method TowerReserve.evolve] applies it.
func _on_tower_evolve_requested(record: TowerRecord) -> void:
	if _hud.upgrade_panel().evolution_status(record) != EvolutionRules.READY:
		return
	_reserve.evolve(record)


## Fuses [param record] and [param partner] into the legendary [param legendary_id] (towers
## T2d): free, only in BUILD, checked again by [method TowerPlacer.fuse].
func _on_tower_fuse_requested(record: TowerRecord, partner: TowerRecord, legendary_id: StringName) -> void:
	if _state.phase != GameState.Phase.BUILD:
		return
	_placer.fuse(record, partner, legendary_id)


## Checks that every evolution of [param towers] names an existing item or card and
## records their display names and reserved hero (towers T2b). False after an error.
func _resolve_evolutions(towers: TowerStats) -> bool:
	var spec_names: Dictionary = {}  # Spec id -> display name.
	for spec: SpecializationDef in _specs.specs:
		spec_names[spec.id] = spec.display_name
	var items: Dictionary = {}
	for item: ItemDef in _item_catalog.all():
		items[item.id] = {"name": item.display_name, "spec": item.requires_spec, "spec_name": spec_names.get(item.requires_spec, "")}
	var cards: Dictionary = {}
	for card: CardDef in _catalog.cards:
		cards[card.id] = {"name": card.display_name, "spec": card.requires_spec, "spec_name": spec_names.get(card.requires_spec, "")}
	return towers.resolve_evolutions(items, cards, TOWERS_PATH)


## The hero died: the whole world freezes at once (the tree is paused: spawns, enemies,
## towers, bullets, abilities), except the hero, which keeps playing its death clip
## ([constant Node.PROCESS_MODE_ALWAYS], set by the hero itself). Then the usual defeat.
func _on_hero_died() -> void:
	if _lost or _coop_host != null:
		return  # Co-op: a hero's death is not a defeat (the host respawns it); only the crystal ends the game.
	get_tree().paused = true
	# Always processed, real time: a running hit-stop must not stretch the delay.
	await get_tree().create_timer(HERO_DEATH_SECONDS, true, false, true).timeout
	_lose()


## Stops the game and opens the defeat screen with this game's crystal total (each
## won wave already banked and saved them; the lost wave gives none). Shared by
## the crystal's destruction and the hero's death; runs only once.
func _lose() -> void:
	if _lost:
		return
	_lost = true
	if _coop_host != null:
		_coop_host.stop_countdown()
	get_tree().paused = true
	var after: Dictionary = {} if _spec_id.is_empty() else _web.level_progress(_hero_earned(_spec_id))
	var before: Dictionary = {} if _spec_id.is_empty() else _web.level_progress(_earned_at_start)
	_death_screen.open(_state.wave_number, _crystals_this_game, before, after)


## Opens the skill web screen in place of the current one; [param return_to] names where it was
## opened from ([code]&"death"[/code] or [code]&"spec"[/code]), shown again on « Retour ».
## Its tabs are the unlocked heroes, the played hero's (else the first) selected.
func _open_web(return_to: StringName) -> void:
	_web_return_to = return_to
	_death_screen.visible = false
	_spec_screen.visible = false
	_web_screen.open(_progress, _web.unlocked_spec_ids(_progress, _specs), _spec_id)


## A node was placed or the web was reset in the skill web screen: saved at once.
func _on_web_progress_changed() -> void:
	if not _progress.save_web(SAVE_PATH):
		push_warning("Main: the skill web progress could not be saved to '%s'." % SAVE_PATH)


## « Retour » on the skill web screen: back to the defeat screen, or to the hero
## choice, rebuilt so that heroes unlocked meanwhile appear and levels are current.
func _on_web_closed() -> void:
	if _web_return_to == &"death":
		_death_screen.visible = true
	else:
		_show_spec_choice()
	_web_return_to = &""


## F7 (mode test) gave crystals: the hero choice (or the skill web) shows the new
## levels and the heroes they unlock without replaying.
func _on_crystals_given() -> void:
	if _web_screen.visible:
		_web_screen.open(_progress, _web.unlocked_spec_ids(_progress, _specs), _web_screen.selected_spec())
	elif _spec_screen.visible:
		_show_spec_choice()


## Starts the co-op host (étape 2a): adds a hero per guest of [param players]
## ([method LobbyState.players] entries, with their [code]spec_id[/code]) and begins sending the
## world to them. Never called in solo. The host's own hero must already be chosen (the game running).
## The [CoopHost] node is added under this node, named "CoopNet" like the guest's.
## [param countdown_enabled] is the lobby's choice ([member LobbyState.countdown_enabled]).
## [param democracy]: the lobby chose Démocrachie, the map, the rest and the shop are voted.
func start_coop_host(players: Array[Dictionary], countdown_enabled: bool = false, democracy: bool = false) -> CoopHost:
	if _coop_host != null or _hero_stats == null:
		return _coop_host
	if _coop_rules == null:
		_coop_rules = CoopRules.load_from(COOP_RULES_PATH)
	if _coop_rules == null:
		return null
	_coop_host = CoopHost.new()
	add_child(_coop_host)
	_coop_host.set_democracy(democracy)
	_impact.set_hitstop_enabled(false)  # A slowed host would slow every guest's game.
	_add_battle_grid()
	if _card_pool != null:
		_set_team_stacks(_card_pool)  # The host's own offers see what guests took for the team.
	_coop_host.setup({
		"roster": _roster,
		"spawner": _spawner,
		"crystal": _crystal,
		"state": _state,
		"gold_field": _gold_field,
		"placer": _placer,
		"reserve": _reserve,
		"modifiers": _modifiers,
		"tower_stats": _tower_stats,
		"evolution_status": _hud.upgrade_panel().evolution_status,
		"hazards": _hazards,
		"enemies_parent": _enemies,
		"towers_parent": _towers,
		"bullets_parent": _bullets,
		"enemy_types": _enemy_types,
		"hero_factory": _make_guest_hero,
		"web": _web,
		"caster_for": caster_for,
		"designator": _designator,
		"team_colors": _team_colors,
		"rules": _coop_rules,
		"card_pool_factory": _make_guest_card_pool,
		"unlock_card": func(hero: Hero) -> CardDef:
			var caster: AbilityCaster = caster_for(hero)
			return _unlock_card_if_due(caster) if caster != null else null,
		"apply_card": apply_guest_card,
		"item_pool_factory": _make_guest_item_pool,
		"treasure_offer": func(hero: Hero, items: ItemPool, cards: CardPool) -> Dictionary:
			return _draw_treasure(hero.modifiers(), items, cards),
		"apply_item": apply_guest_item,
		"treasure_fallback_gold": _item_catalog.treasure_fallback_gold,
		"item_catalog": _item_catalog,
		"shop_price": _shop_item_price,
	}, players)
	_waiting_label = Label.new()
	_waiting_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_waiting_label.offset_top = 120.0
	_waiting_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_waiting_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_waiting_label.add_theme_font_size_override(&"font_size", 36)
	_waiting_label.add_theme_color_override(&"font_color", GuestBanner.TEXT_COLOR)
	NeonFonts.style_label(_waiting_label, NeonFonts.title())
	_waiting_label.visible = false
	_hud.add_child(_waiting_label)
	_coop_host.plan_opened.connect(_on_host_plan_opened)
	_coop_host.card_round_done.connect(_on_card_round_done)
	_coop_host.card_round_waiting.connect(_on_card_round_waiting)
	_coop_host.host_choice_expired.connect(_on_host_choice_expired)
	_coop_host.treasure_round_done.connect(_on_treasure_round_done)
	_coop_host.host_treasure_expired.connect(_on_host_treasure_expired)
	_coop_host.treasure_fallback.connect(_on_treasure_fallback)
	_coop_host.pot_spent_in_round.connect(_refresh_host_offer)
	_coop_host.guest_left.connect(_on_guest_left)
	_coop_host.guest_left.connect(func(_left: Hero) -> void: _refresh_shop_recipients())
	_shop_screen.set_can_receive(_coop_host.can_receive)
	_coop_host.respawn_paid.connect(_on_respawn_paid)
	_coop_host.countdown_expired.connect(_on_countdown_expired)
	_coop_host.votes_changed.connect(_on_votes_changed)
	_map_screen.place_voted.connect(func(index: int) -> void: _coop_host.host_vote(str(index)))
	_rest_screen.rest_voted.connect(_coop_host.host_vote)
	var countdown_label := CountdownLabel.new()
	add_child(countdown_label)
	_coop_host.set_countdown_label(countdown_label)
	_coop_host.all_ready.connect(_on_countdown_expired)  # Everybody « Prêt »: like a countdown at zero.
	if not countdown_enabled:
		var ready_button := ReadyButton.new()
		add_child(ready_button)
		_coop_host.set_ready_button(ready_button)
		if democracy:  # « Partir » is « Prêt » only in a voted shop.
			ready_button.toggled.connect(func(ready: bool) -> void: _shop_screen.set_leave_state(true, ready))
			ready_button.screen_opened.connect(func() -> void: _shop_screen.set_leave_state(true, false))
	_shop_screen.ballot_changed.connect(_coop_host.host_ballot)
	_shop_screen.ready_requested.connect(func() -> void:
		if _coop_host.ready_button() != null:
			_coop_host.ready_button().toggle())
	_coop_host.set_countdown(_coop_rules, countdown_enabled)
	_sync_countdown()  # The opening map may already be on screen.
	_map_screen.place_hovered.connect(_coop_host.announce_map_hover)
	if _state.phase == GameState.Phase.MAP and _map_screen.visible:
		_coop_host.announce_map(_world_run, _map_preview, _map_choosing)
	_hud.set_pot_label(true)
	return _coop_host


## Co-op, host and guest: the build grid, above the floor and the decor and under everything else
## (the path view, the announced attacks, the towers and the heroes).
func _add_battle_grid() -> void:
	var grid := BattleGrid.new()
	grid.name = "BattleGrid"
	add_child(grid)
	move_child(grid, _path_view.get_index())
	grid.setup(_field_rect, _coop_rules.grid_cell_size, _state)


## Starts the co-op guest mode (étape 2a) for the local peer [param local_peer_id], playing the hero
## [param spec_id]; [param players] ([method LobbyState.players] entries) gives the other heroes' looks.
## The game here does not simulate: no wave, no card, map or shop screen; the state, the crystal and
## the heroes' hit points are copied from the host's snapshots and a [WorldView] shows the enemies,
## the other heroes, the coins, the towers and the announced attacks. Needs the multiplayer
## connection to the host to be up and the host's [CoopHost] node to exist. Never called in solo.
## [param countdown_enabled] is the lobby's choice: without a countdown the guest has a « Prêt » button.
## Returns the [CoopGuest] node (named "CoopNet"), or [code]null[/code] when it cannot start.
## [param democracy]: the lobby chose Démocrachie, the guest votes on the map, at the rest and at the shop.
func start_coop_guest(local_peer_id: int, spec_id: String, players: Array[Dictionary] = [], countdown_enabled: bool = false, democracy: bool = false) -> CoopGuest:
	if _coop_guest != null or _coop_host != null or _hero_stats == null:
		return _coop_guest
	var spec: SpecializationDef = null
	for candidate: SpecializationDef in _specs.specs:
		if candidate.id == spec_id:
			spec = candidate
	if spec == null:
		push_error("Main: unknown hero '%s' for the guest." % spec_id)
		return null
	_spec_id = spec.id  # The crystals of the won waves go to this hero.
	_earned_at_start = _hero_earned(spec.id)
	_crystals_this_game = 0
	_start_menu.visible = false
	_lobby.visible = false
	# No local simulation: the wave cycle, the card and map screens and the tower placement must
	# never react to the copied state, and the debug shortcuts are off.
	for connection: Dictionary in _state.phase_changed.get_connections():
		var target: Object = (connection["callable"] as Callable).get_object()
		if target == self or target == _cycle or target == _placer:
			_state.phase_changed.disconnect(connection["callable"])
	for map_signal: Signal in [_map_screen.closed, _map_screen.place_chosen]:  # His map is read only.
		for connection: Dictionary in map_signal.get_connections():
			map_signal.disconnect(connection["callable"])
	for rest_signal: Signal in [_rest_screen.hero_chosen, _rest_screen.crystal_chosen, _rest_screen.back_requested]:  # His rest only votes.
		for connection: Dictionary in rest_signal.get_connections():
			rest_signal.disconnect(connection["callable"])
	for shop_signal: Signal in [_shop_screen.item_bought, _shop_screen.repair_requested, _shop_screen.left]:  # His shop only votes.
		for connection: Dictionary in shop_signal.get_connections():
			shop_signal.disconnect(connection["callable"])
	for card_signal: Signal in [_card_screen.card_chosen, _card_screen.reroll_requested]:  # The guest's screen talks to the host.
		for connection: Dictionary in card_signal.get_connections():
			card_signal.disconnect(connection["callable"])
	for treasure_signal: Signal in [_treasure_screen.item_chosen, _treasure_screen.plan_chosen]:  # Same for the treasure.
		for connection: Dictionary in treasure_signal.get_connections():
			treasure_signal.disconnect(connection["callable"])
	_placer.visible = false
	_placer.set_process(false)
	_placer.set_process_unhandled_input(false)
	if _cheats != null:
		_cheats.queue_free()
		_cheats = null
	_hud.set_guest_mode(true)
	_hud.set_pot_label(true)
	# The local hero: its weapon, shots visual only (set by the guest node), abilities not equipped.
	var spec_sheet: SpriteSheet = _sheet_for(_visuals.hero_sheet(spec.id))
	if spec_sheet != null:
		_hero.set_visual(spec_sheet, _visuals.height("hero"))
	_hero.equip(spec, _modifiers, _rng)
	# Same web effects as the host will give this hero (its speed must match the host's speed check).
	_modifiers.apply_tree_effects(_web.effects_for(spec.id, _progress))
	_hud.show_specialization(spec)
	var view := WorldView.new()
	view.name = "WorldView"
	add_child(view)
	move_child(view, _enemies.get_index())  # Under the bullets, the hero, the HUD.
	view.setup(_visuals, _guest_enemy_sheets(), _guest_hero_sheets(players), _guest_tower_sheets(), local_peer_id, players, _team_colors)
	view.set_crystal(_crystal)
	view.path_changed.connect(_on_guest_path_changed)
	if _coop_rules == null:
		_coop_rules = CoopRules.load_from(COOP_RULES_PATH)
	if _coop_rules != null:
		_add_battle_grid()
	else:
		push_error("Main: the co-op rules could not be loaded (%s): no build grid for this guest." % COOP_RULES_PATH)
	var banner := GuestBanner.new()
	add_child(banner)
	banner.setup(_state)
	var guest := CoopGuest.new()
	add_child(guest)
	guest.setup(view, _hero, _state, _crystal, local_peer_id)
	guest.set_banner(banner)
	var countdown_label := CountdownLabel.new()
	add_child(countdown_label)
	guest.set_countdown_label(countdown_label)
	if not countdown_enabled:
		var ready_button := ReadyButton.new()
		add_child(ready_button)
		guest.set_ready_button(ready_button)
	guest.set_players(players)
	guest.set_map_screen(_map_screen, _world_run.waves_per_world(), _team_colors[0])  # Rank 0: the host.
	if democracy:
		guest.set_vote_mode(_rest_screen, players, _team_colors)
		guest.set_shop_screen(_shop_screen, _item_catalog)
		guest.set_plan_stats(_tower_stats)
	guest.respawn_announced.connect(_hud.show_banner)
	guest.shop_announced.connect(_hud.show_banner)
	guest.plan_resolved.connect(_hud.show_banner)
	guest.plan_resolved.connect(func(_summary: String) -> void: _end_plan())
	guest.plan_opened.connect(_begin_plan)
	# Main's own phase handler is disconnected for a guest: the plan screen ends with BUILD. Its
	# event may arrive before the snapshot of the phase, so only leaving BUILD ends it.
	var was_building: Array[bool] = [false]
	_state.phase_changed.connect(func(phase: GameState.Phase) -> void:
		if was_building[0] and phase != GameState.Phase.BUILD:
			_end_plan()
		was_building[0] = phase == GameState.Phase.BUILD)
	guest.set_click_margin(_tower_stats.designation_click_margin)
	guest.set_feedback(_damage_numbers, _gold_fx, _impact)
	_caster.equip(_ability_catalog.for_spec(spec.id))  # The ability bar shows; casts are predicted.
	guest.set_caster(_caster)
	guest.set_offer_delay(CrystalHud.BANNER_SECONDS)  # « +N cristaux » is seen before the cards, like in solo.
	guest.wave_won_received.connect(_on_guest_wave_won)
	guest.set_card_screen(_card_screen, _catalog, func(card_id: String) -> CardDef:
		return _unlock_card_of(_caster, StringName(card_id.trim_prefix(UNLOCK_CARD_PREFIX))) if card_id.begins_with(UNLOCK_CARD_PREFIX) else null)
	guest.card_received.connect(func(card: CardDef) -> void: _take_card(card, _modifiers))
	guest.set_treasure_screen(_treasure_screen, _item_catalog, _catalog)
	guest.item_received.connect(func(item: ItemDef) -> void: _modifiers.take_item(item))
	guest.host_silent.connect(func() -> void: _on_coop_session_lost(CoopSession.MSG_HOST_LEFT))
	guest.set_shots(_bullets, _field_rect, _hero_stats.bullet_radius)
	guest.run_ended.connect(_on_guest_run_ended)
	_coop_guest = guest
	guest.set_profile(_progress.to_profile(spec.id))
	guest.announce_ready()
	return guest


## Enemy sheets of the guest's view: the index in [method EnemyTypes.all] -> sheet and height.
func _guest_enemy_sheets() -> Dictionary:
	var sheets: Dictionary = {}
	var index := 0
	for type: Dictionary in _enemy_types.all():
		sheets[index] = {"sheet": _sheet_for(type["sheet"]), "height": float(type["height_px"])}
		index += 1
	return sheets


## Hero sheets of the guest's view: "default", then each player's hero by peer id.
func _guest_hero_sheets(players: Array[Dictionary]) -> Dictionary:
	var height: float = _visuals.height("hero")
	var sheets: Dictionary = {"default": {"sheet": _sheet_for(_visuals.hero_sheet("default")), "height": height}}
	for player: Dictionary in players:
		sheets[int(player["peer_id"])] = {"sheet": _sheet_for(_visuals.hero_sheet(str(player["spec_id"]))), "height": height}
	return sheets


## Tower sheets of the guest's view: tower id -> sheet and height.
func _guest_tower_sheets() -> Dictionary:
	var sheets: Dictionary = {}
	for def: TowerDef in _tower_stats.defs() + _tower_stats.legendary_defs():
		sheets[String(def.id)] = {"sheet": _sheet_for(def.sheet_path), "height": def.height_px, "def": def}
	return sheets


## The host announced the crystal's path: shown like in solo.
func _on_guest_path_changed(points: PackedVector2Array) -> void:
	if points.size() < 2:
		return
	var path := CrystalPath.new()
	path.points = points
	_path_view.show_path(path)


## The host won a wave: the guest earns its crystals in its own save, like in solo.
func _on_guest_wave_won(wave_number: int, crystal_ratio: float) -> void:
	var earned_before: int = _hero_earned(_spec_id)
	var crystals: int = guest_earn_crystals(wave_number, crystal_ratio)
	if crystals < 0:
		return
	_show_wave_crystals(crystals, earned_before, _hero_earned(_spec_id))


## Adds the crystals of the won wave [param wave_number] (the crystal at [param crystal_ratio] of its
## life) to this guest's hero and saves them. A wave already counted gives nothing. Returns the crystals
## added, or -1 when ignored. Logs « [coop] crystals +N ».
func guest_earn_crystals(wave_number: int, crystal_ratio: float) -> int:
	if _spec_id.is_empty() or _web == null or _progress == null or wave_number <= _guest_last_wave:
		return -1
	_guest_last_wave = wave_number
	var crystals: int = _web.crystals_for_wave(wave_number, clampf(crystal_ratio, 0.0, 1.0))
	_progress.add_crystals(_spec_id, crystals)
	_progress.save_web(_save_path)
	_crystals_this_game += crystals
	print("[coop] crystals +%d" % crystals)
	return crystals


## Crystals the guest earned over this game's won waves (end screen).
func guest_crystals_this_game() -> int:
	return _crystals_this_game


## The crystal fell (or the run ended) on the host: the solo end screen with the wave reached, the
## crystals of the game and the hero's level bar.
func _on_guest_run_ended(victory: bool, wave_number: int) -> void:
	if _lost:
		return
	_lost = true
	get_tree().paused = true
	var after: Dictionary = {} if _spec_id.is_empty() else _web.level_progress(_hero_earned(_spec_id))
	var before: Dictionary = {} if _spec_id.is_empty() else _web.level_progress(_earned_at_start)
	_death_screen.open(wave_number, _crystals_this_game, before, after, "Victoire" if victory else "Défaite")


## Builds the hero of a guest with the weapon of [param spec_id] (coop only). It has its own
## card modifiers, so the host's cards do not apply to it.
func _make_guest_hero(spec_id: String) -> Hero:
	var spec: SpecializationDef = null
	for candidate: SpecializationDef in _specs.specs:
		if candidate.id == spec_id:
			spec = candidate
	if spec == null:
		return null
	var hero: Hero = (load("res://src/hero/hero.tscn") as PackedScene).instantiate()
	add_child(hero)
	hero.setup(_hero_stats, _field_rect, _bullets, _rules)
	var sheet: SpriteSheet = _sheet_for(_visuals.hero_sheet(spec.id))
	hero.set_visual(sheet if sheet != null else _sheet_for(_visuals.hero_sheet("default")), _visuals.height("hero"))
	var modifiers := PlayerModifiers.new(_rules)
	hero.equip(spec, modifiers, _rng)
	_add_guest_caster(hero, spec, modifiers)
	_wire_guest_hero(hero, modifiers)
	return hero


## The hooks of the host's own hero, for the hero of a guest and its own modifiers: heals, max HP and
## regeneration (on during a wave), second chance, heal per wave and on kill, Batterie (refund on
## its own caster). The connections are kept in [member _guest_links] and cut when the guest leaves.
func _wire_guest_hero(hero: Hero, modifiers: PlayerModifiers) -> void:
	var links: Array = []  # [Signal, Callable]
	var survival: Callable = _apply_hero_survival.bind(hero, modifiers)
	var second_chance: Callable = _arm_second_chance.bind(hero, modifiers)
	var wave_started: Callable = func(_wave_number: int) -> void:
		if is_instance_valid(hero):
			hero.health().set_regen_active(true)
			hero.health().heal(modifiers.hero_heal_per_wave())
	var wave_finished: Callable = func(_wave_number: int) -> void:
		if is_instance_valid(hero):
			hero.health().set_regen_active(false)
	var tower_kill: Callable = func(_position: Vector2) -> void:
		if not is_instance_valid(hero):
			return
		var caster: AbilityCaster = caster_for(hero)
		if is_instance_valid(caster):
			caster.reduce_cooldown(&"r", modifiers.ult_refund_on_tower_kill())
	var kill: Callable = func(_position: Vector2) -> void:
		if is_instance_valid(hero):
			hero.health().heal(modifiers.hero_heal_on_kill())
	links.append([modifiers.hero_heal_requested, hero.health().heal])
	links.append([modifiers.changed, survival])
	links.append([modifiers.items_changed, second_chance])
	links.append([_spawner.wave_started, wave_started])
	links.append([_spawner.wave_finished, wave_finished])
	links.append([_spawner.enemy_killed_by_tower, tower_kill])
	links.append([_spawner.enemy_killed, kill])
	for link: Array in links:
		(link[0] as Signal).connect(link[1] as Callable)
	_guest_links[hero] = links


## The card pool of the guest [param hero] (coop host): the cards and the offer bonus its [param progress]
## unlock with the host's web, its own caster for the abilities, the team's towers for the « Plans ».
func _make_guest_card_pool(hero: Hero, spec_id: String, progress: SaveProgress) -> CardPool:
	var pool := CardPool.new(_catalog, hero.modifiers(), _rng, _web.unlocked_card_ids(spec_id, progress), _web.cards_offered_bonus(spec_id, progress), spec_id, _rarities, _ability_unlocked_check(spec_id, caster_for(hero)))
	pool.set_tower_check(func(tower: StringName) -> bool: return _modifiers.is_tower_unlocked(tower))
	_set_team_stacks(pool)
	return pool


## Team cards (every effect a team effect) count their stacks against the team in [param pool] (co-op).
func _set_team_stacks(pool: CardPool) -> void:
	pool.set_team_stacks(
		func(card: CardDef) -> bool: return _coop_rules.all_team_effects(card.effects),
		func(card_id: String) -> int: return _modifiers.team_stacks_of(card_id))


## The item pool of the guest [param hero] (coop host): its own modifiers decide what it already owns.
func _make_guest_item_pool(hero: Hero, spec_id: String) -> ItemPool:
	var pool := ItemPool.new(_item_catalog, hero.modifiers(), _rng, spec_id, _rarities)
	pool.set_taken_check(_team_has_item)
	return pool


## Co-op: true when [param item] has only team effects and the team already has it, so no treasure
## or stall offers it again. Always false in solo.
func _team_has_item(item: ItemDef) -> bool:
	return _coop_rules != null and _coop_rules.all_team_effects(item.effects) and _modifiers.team_owns_item(item.id)


## Gives the hero of a guest its own [AbilityCaster] (coop host): remote (no keyboard), "on screen"
## abilities centred on that hero with the host's screen size, no shake or hit-stop on this
## screen, its ultimate boosting the towers like the host's. Its A, E, R slots start locked: the
## « Nouvelle compétence » card of its card choice opens them ([method apply_guest_card]).
func _add_guest_caster(hero: Hero, spec: SpecializationDef, modifiers: PlayerModifiers) -> void:
	if _ability_catalog == null:
		return
	var caster := AbilityCaster.new()
	add_child(caster)
	caster.set_remote(true)
	caster.set_local_feedback(false)
	caster.set_view_rect_provider(func() -> Rect2:
		var size: Vector2 = get_viewport().get_visible_rect().size
		return Rect2(hero.global_position - size * 0.5, size))
	caster.setup(_state, hero, _enemies, _bullets, _field_rect, modifiers, _rules)
	caster.equip(_ability_catalog.for_spec(spec.id))
	caster.ultimate_cast.connect(_placer.boost_near.bind(StringName(spec.id)))
	caster.slot_unlocked.connect(func(slot: StringName) -> void: guest_ability_unlocked.emit(hero, slot))
	_guest_casters[hero] = caster


## The caster of [param hero]: the host's own for its hero, the guest's for a guest's hero
## ([code]null[/code] for any other node, or in solo for a hero that is not the played one).
func caster_for(hero: Hero) -> AbilityCaster:
	if hero == _hero:
		return _caster
	return _guest_casters.get(hero) as AbilityCaster


## A guest left: its signal connections and its caster go with its hero.
func _on_guest_left(hero: Hero) -> void:
	for link: Array in _guest_links.get(hero, []):
		if (link[0] as Signal).is_connected(link[1] as Callable):
			(link[0] as Signal).disconnect(link[1] as Callable)
	_guest_links.erase(hero)
	_applied_max_hp_bonus.erase(hero)
	var caster: AbilityCaster = _guest_casters.get(hero) as AbilityCaster
	_guest_casters.erase(hero)
	if is_instance_valid(caster):
		caster.queue_free()


## Shows the hero choice with the unlocked heroes and each one's level progress
## (arbre A, volet C2).
func _show_spec_choice() -> void:
	var progresses: Dictionary = {}
	for spec: SpecializationDef in _specs.specs:
		progresses[spec.id] = _web.level_progress(_hero_earned(spec.id))
	_spec_screen.show_specs(_specs.unlocked(_web.unlocked_spec_ids(_progress, _specs)), progresses)


## Total crystals [param spec_id]'s hero ever earned (0 for a hero never played).
func _hero_earned(spec_id: String) -> int:
	if not _progress.heroes.has(spec_id):
		return 0
	return (_progress.heroes[spec_id] as SaveProgress.HeroProgress).earned


## End of a won wave (volet C2): one banner « +N cristaux », with the level line
## of the last level reached when the hero went up (one banner, even over several
## levels), and the hero's level bar under it filling from [param earned_before]
## to [param earned_after], hidden with the banner.
func _show_wave_crystals(crystals: int, earned_before: int, earned_after: int) -> void:
	var before: Dictionary = _web.level_progress(earned_before)
	var after: Dictionary = _web.level_progress(earned_after)
	var text: String = CRYSTALS_BANNER % crystals
	var lines: int = 1
	if int(after["level"]) > int(before["level"]):
		text += "\n" + LEVEL_BANNER % int(after["level"])
		lines = 3
	_hud.show_banner(text)
	if _wave_level_bar == null:
		_wave_level_bar = HeroLevelBar.new()
		_wave_level_bar.custom_minimum_size.x = WAVE_LEVEL_BAR_WIDTH
		_hud.add_child(_wave_level_bar)
	var view: Vector2 = _hud.get_viewport().get_visible_rect().size
	_wave_level_bar.size = _wave_level_bar.custom_minimum_size
	_wave_level_bar.position = Vector2((view.x - WAVE_LEVEL_BAR_WIDTH) * 0.5,
			view.y * 0.5 + lines * WAVE_LEVEL_BAR_LINE_OFFSET + WAVE_LEVEL_BAR_MARGIN)
	_wave_level_bar.visible = true
	_wave_level_bar.animate_to(before, after)
	get_tree().create_timer(CrystalHud.BANNER_SECONDS, false).timeout.connect(_wave_level_bar.hide)


## A fresh game: reloading the scene rebuilds the crystal (full, with the new
## max), the gold, the wave and the card pool from the data and the saved progression.
func _on_replay_pressed() -> void:
	if _coop_host != null or _coop_guest != null or _coop_failed:
		_lobby.close_session()  # Leaves the room and drops the multiplayer peer so a new game starts cleanly.
	get_tree().paused = false
	get_tree().reload_current_scene()


## Kit de terrain (towers T2c): a free base tower of each unlocked kind (amplifier included)
## joins the reserve; when the item is taken, then at each new world.
func _give_field_kit() -> void:
	if _reserve == null or _modifiers == null:
		return
	for kind: StringName in _modifiers.unlocked_towers():
		_reserve.add_free(kind)


## « Tour de renfort »: a free base tower of the least owned unlocked kind joins the reserve.
func _on_free_tower_requested() -> void:
	if _reserve == null or _modifiers == null:
		return
	var kind: StringName = _reserve.least_owned_kind(_modifiers.unlocked_towers())
	if kind != &"":
		_reserve.add_free(kind)
