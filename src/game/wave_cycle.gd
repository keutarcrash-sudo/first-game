## Combat/build cycle (story 003, étape 1). Wires the wave spawner's signals to
## the [GameState]: kill gold (dropped on the ground in the [GoldField], not given
## directly; no end-of-wave bonus), phase changes, and the wave and
## kill counts used for the end-of-game points (story 007). At every BUILD phase
## it prepares the next wave's crystal path; the build phase ends only when the
## player asks for the next wave ([method request_next_wave]). Holds no UI.
class_name WaveCycle
extends RefCounted

## Emitted when the next wave's path is ready (at the start of each BUILD phase).
## [param composition] is the wave's enemy count by type ([method WaveSpawner.composition_for]).
signal wave_prepared(wave_number: int, composition: Dictionary, path: CrystalPath)
## Emitted when a wave is won (the crystal arrived), with its global number
## (= [member GameState.waves_completed], already counted), before the card choice
## starts. Arbre A: main gives the played hero its crystals here.
signal wave_won(wave_number: int)

var _state: GameState
var _spawner: WaveSpawner
var _economy: EconomyStats
var _gold_field: GoldField
var _modifiers: PlayerModifiers
var _curve: WaveCurve
var _crystal: Crystal
var _field_rect: Rect2
var _rng: RandomNumberGenerator
var _prepared_path: CrystalPath
var _prepared_wave := 0


## Connects to [param spawner]'s signals and to the phase changes of [param state].
## Kill gold grows with the wave ([method EconomyStats.gold_per_kill_at], volet C3);
## [param modifiers] adds its gold-per-kill bonus (story 006), then applies the item
## multiplier (Bourse percée, étape 5a). A finished wave
## leads to CARD_CHOICE; whoever shows the cards then calls
## [method GameState.begin_build]. If the game is already in BUILD, the first
## wave is prepared now. Call once.
func setup(state: GameState, spawner: WaveSpawner, economy: EconomyStats, modifiers: PlayerModifiers, curve: WaveCurve, crystal: Crystal, field_rect: Rect2, rng: RandomNumberGenerator, gold_field: GoldField) -> void:
	_gold_field = gold_field
	_modifiers = modifiers
	_state = state
	_spawner = spawner
	_economy = economy
	_curve = curve
	_crystal = crystal
	_field_rect = field_rect
	_rng = rng
	spawner.wave_started.connect(_on_wave_started)
	spawner.wave_finished.connect(_on_wave_finished)
	spawner.enemy_killed.connect(_on_enemy_killed)
	spawner.enemy_killed_by_tower.connect(_on_enemy_killed_by_tower)
	spawner.enemy_killed_by_hero.connect(_on_enemy_killed_by_hero)
	state.phase_changed.connect(_on_phase_changed)
	if state.phase == GameState.Phase.BUILD:
		_prepare_wave()


## Starts the prepared wave if the game is in BUILD; does nothing otherwise.
func request_next_wave() -> void:
	if _state.phase == GameState.Phase.BUILD and _prepared_path != null:
		_spawner.start_wave(_prepared_wave, _prepared_path)


## The path prepared for the next wave, or [code]null[/code] before the first preparation.
func prepared_path() -> CrystalPath:
	return _prepared_path


## Seconds on the monotonic clock shared by [method PlayerModifiers.note_hero_kill] and
## [method PlayerModifiers.tick] (the hero ticks it with the same clock).
static func combat_clock() -> float:
	return Time.get_ticks_msec() / 1000.0


func _on_phase_changed(phase: GameState.Phase) -> void:
	if phase != GameState.Phase.COMBAT:
		_modifiers.clear_combat_state()  # Adrénaline never outlives the combat.
	if phase == GameState.Phase.BUILD:
		_prepare_wave()


func _prepare_wave() -> void:
	_prepared_wave = _state.waves_completed + 1
	var wave: Dictionary = _curve.get_wave(_prepared_wave)
	_prepared_path = CrystalPath.generate(_crystal.global_position, wave["path_length"], _field_rect, _curve.path_settings, _rng)
	wave_prepared.emit(_prepared_wave, _spawner.composition_for(_prepared_wave), _prepared_path)


func _on_wave_started(wave_number: int) -> void:
	_state.begin_combat(wave_number)


func _on_wave_finished(_wave_number: int) -> void:
	_state.waves_completed += 1
	wave_won.emit(_state.waves_completed)
	_state.begin_card_choice()


func _on_enemy_killed(position: Vector2) -> void:
	_state.kills += 1
	_gold_field.drop(position, _modifiers.gold_per_kill(_economy.gold_per_kill_at(_state.wave_number) + _modifiers.gold_per_kill_bonus()))


## Recyclage (towers T2c): its gold is added after the gold multipliers, dropped on the ground
## where the enemy fell like the rest of the gold.
func _on_enemy_killed_by_tower(position: Vector2) -> void:
	var bonus: int = _modifiers.gold_on_tower_kill()
	if bonus > 0:
		_gold_field.drop(position, bonus)


## Adrénaline (arbre B2): a kill that is not a tower's gives the hero a fire-rate stack.
func _on_enemy_killed_by_hero(_position: Vector2) -> void:
	_modifiers.note_hero_kill(combat_clock())
