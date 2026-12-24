## Tower placement (story 004, design/game-brief.md MVP feature 4; towers T1):
## during the BUILD phase a left click on a placed tower emits [signal tower_clicked]
## (upgrade panel); otherwise a left click in the arena places the selection at the
## cursor when the spot is valid: a tower of the [TowerReserve] for free
## ([method select_record]), or a new tower bought on the spot
## ([method select_purchase], price [method TowerReserve.price_of_next]). Also draws a small
## preview of the tower (and its range) under the cursor, only while the cursor is
## over the arena (BUILD fits the arena clear of the HUD, so the cursor over the HUD
## or past the arena shows no stray red ring). Placed towers are
## children of the towers node; at the end of a wave they go back to the reserve
## ([method return_all_towers]). Towers T2c: keeps the links between the placed towers
## ([LinkRules]), recomputed at every placement, pick-up and end of wave, served by
## [method links_of] and drawn by a [LinkLines] under the towers; the preview also shows
## the links the tower would form at the cursor. Fondations renforcées (towers T2c): the
## wave path comes through [method set_path]; a tower placed within
## [method PlayerModifiers.path_distance] of it does all its damage x (1 +
## [method PlayerModifiers.path_tower_damage_bonus]), fixed at the placement (not an amplifier),
## served by [method path_factor_of]. Towers T2d: [method fusion_options] lists the fusions of a
## placed tower with its neighbours ([FusionRules]); [method fuse] applies one, the legendary
## standing where the tower of the panel stood. A legendary counts as its two source kinds for
## the links ([method FusionRules.link_kinds]). Ultimate boost (towers T2d, spec §3):
## [method boost_near] boosts the placed towers near the hero for [member TowerStats.ult_boost_duration]
## seconds (an outline in the hero's colour); their direct hits read it through
## [member TowerBehaviour.TowerContext.ult_effect_of]; all boosts end when the phase leaves COMBAT.
## Towers T3: each placed tower gets the heroes of [method set_heroes] to revive it once wrecked; a
## wreck has no links, gives no amplifier bonus and gets no ultimate boost (a running one ends).
class_name TowerPlacer
extends Node2D

## Emitted when a valid placement is refused because the gold is insufficient.
signal not_enough_gold
## Emitted when a left click in BUILD lands on a placed tower; [param screen_position]
## is the click in viewport (HUD) coordinates.
signal tower_clicked(record: TowerRecord, screen_position: Vector2)
## Emitted when the selection changes ([method select_record], [method select_purchase],
## a placement, a pick-up or the end of a wave).
signal selection_changed
## Emitted when a click on the field only dismisses the open upgrade panel
## ([method set_panel_open]); nothing is placed or bought.
signal panel_dismiss_requested

const VALID_COLOR := Color(0.5, 1.0, 0.6, 0.55)
const INVALID_COLOR := Color(1.0, 0.4, 0.4, 0.55)
const RING_WIDTH := 2.0
const RING_POINTS := 48
## Record id of the preview ghost in the link rules (real ids start at 1).
const PREVIEW_ID := -1
const PREVIEW_LINK_ALPHA := 0.6
const PREVIEW_LINK_WIDTH := 3.0

var _stats: TowerStats
var _state: GameState
var _field_rect: Rect2
var _crystal: Crystal
var _towers: Node2D
var _modifiers: PlayerModifiers
var _ctx: TowerBehaviour.TowerContext
var _kind: StringName = &""
var _sheets: Dictionary = {}  # Tower id (StringName) -> SpriteSheet; a missing id has no image.
var _preview: DirectionalSprite
var _preview_behaviour: TowerBehaviour  # Gives the preview ring its range (no tower node).
var _sheet_errors_reported: Dictionary = {}  # Tower ids whose missing sheet was reported.
var _reserve: TowerReserve
var _records: Dictionary = {}  # id -> TowerRecord of the placed towers (read by TowerEffects).
var _tower_nodes: Dictionary = {}  # id -> Tower node of the placed towers.
var _amplifier_count: int = 0  # Placed towers whose behaviour is an amplifier (none: _amp_at returns neutral at once).
var _selected_record: TowerRecord  # Reserve tower placed by the next click; null = buy _kind.
var _planning: bool = false  # Démocrachie BUILD: the players plan, this placer is mute.
var _panel_open: bool = false  # A field click then only dismisses the upgrade panel.
var _links: Dictionary = {}  # Record id -> Array[Dictionary] of its links ([LinkRules.compute]).
var _link_lines: LinkLines  # Draws the links; a sibling just under the towers node.
var _path: CrystalPath  # Path of the prepared wave (Fondations renforcées); null before the first.
var _path_factors: Dictionary = {}  # Record id -> damage factor fixed at its placement (Fondations).
var _boosts: Dictionary = {}  # Record id -> seconds of ultimate boost left (towers T2d).
var _boost_spec: StringName = &""  # Specialization id of the hero whose ultimate boosted them.
var _boost_rng: RandomNumberGenerator  # Rolls the boosted towers' crits; null = the global randf().
var _roster: HeroRoster  # Revives the wrecks (towers T3); handed to each tower at its placement.


## Gives the placer its tuning values, the game state (gold and phase), the arena,
## the crystal to keep clear, and the nodes holding the towers, the enemies and the
## bullets, the combo rules handed to the shots, the card modifiers handed to every tower (shared, never copied), the target designator handed to every tower, and the player's [param reserve] (purchases and the records of the placed towers). These make the [TowerBehaviour.TowerContext] shared by all towers. The first unlocked tower is selected for purchase. Call once, before the first frame.
func setup(stats: TowerStats, state: GameState, field_rect: Rect2, crystal: Crystal, towers: Node2D, enemies: Node2D, bullets: Node2D, rules: ProcRules, modifiers: PlayerModifiers, designator: TargetDesignator, reserve: TowerReserve) -> void:
	_reserve = reserve
	_modifiers = modifiers
	_stats = stats
	_state = state
	_field_rect = field_rect
	_crystal = crystal
	_towers = towers
	_ctx = TowerBehaviour.TowerContext.new()
	_ctx.stats = stats
	_ctx.enemies = enemies
	_ctx.bullets = bullets
	_ctx.arena_rect = field_rect
	_ctx.rules = rules
	_ctx.modifiers = modifiers
	_ctx.designator = designator
	_ctx.state = state
	_ctx.crystal = crystal
	_ctx.amp_at = _amp_at
	_ctx.links_at = links_of
	_ctx.tower_of = tower_of
	_ctx.damage_factor_of = path_factor_of
	_ctx.ult_effect_of = ult_effect_of
	var unlocked: Array[StringName] = modifiers.unlocked_towers()
	_kind = unlocked[0] if not unlocked.is_empty() else stats.defs()[0].id
	_refresh_preview_behaviour()
	_link_lines = LinkLines.new()
	var parent: Node = towers.get_parent()
	if parent != null:
		parent.add_child(_link_lines)
		parent.move_child(_link_lines, towers.get_index())  # Drawn before (under) the towers.
		_link_lines.transform = towers.transform
	else:
		add_child(_link_lines)
	state.phase_changed.connect(_on_phase_changed)
	_on_phase_changed(state.phase)
	set_physics_process(false)  # Only while a tower is boosted.


## Gives the placer the [param roster] whose heroes revive the wrecked towers (towers T3): handed to each
## tower placed from now on ([method Tower.set_revive]). Call once, before the first placement.
func set_heroes(roster: HeroRoster) -> void:
	_roster = roster


## Gives the generator the boosted towers roll their critical hits with (towers T2d).
func set_boost_rng(rng: RandomNumberGenerator) -> void:
	_boost_rng = rng


## The ultimate of the hero of specialization [param spec_id] was cast at [param hero_position]
## (towers T2d): the towers placed then within [member TowerStats.ult_boost_radius] of it are
## boosted for [member TowerStats.ult_boost_duration] seconds (a new cast restarts the time).
## Nothing outside COMBAT or for a hero without a boost. Wrecks are never boosted (towers T3).
func boost_near(hero_position: Vector2, spec_id: StringName) -> void:
	if _state == null or _state.phase != GameState.Phase.COMBAT:
		return
	if _stats.ult_boost_values(spec_id).is_empty():
		return
	var positions: Dictionary = {}
	for id: int in _tower_nodes:
		var tower: Tower = _tower_nodes[id]
		if not tower.is_wrecked():
			positions[id] = tower.global_position
	var reached: Array[int] = UltBoostRules.boosted(positions, hero_position, _stats.ult_boost_radius)
	if reached.is_empty():
		return
	_boost_spec = spec_id
	var color: Color = _stats.ult_boost_color(spec_id)
	for id: int in reached:
		_boosts[id] = _stats.ult_boost_duration
		(_tower_nodes[id] as Tower).set_boost_outline(color)
	set_physics_process(true)


## What the ultimate boost adds to one direct hit of the tower of [param record] right now
## ([method UltBoostRules.hit_effect], crit rolled now), or an empty Dictionary when not boosted.
func ult_effect_of(record: TowerRecord) -> Dictionary:
	if record == null or not _boosts.has(record.id):
		var none: Dictionary = {}
		return none
	var roll: float = _boost_rng.randf() if _boost_rng != null else randf()
	return UltBoostRules.hit_effect(_boost_spec, _stats.ult_boost_values(_boost_spec), roll)


## True while the tower of record id [param id] is boosted by the ultimate.
func is_boosted(id: int) -> bool:
	return _boosts.has(id)


func _physics_process(delta: float) -> void:
	var ended: Array[int] = []
	for id: int in _boosts:
		var left: float = float(_boosts[id]) - delta
		_boosts[id] = left
		if left <= 0.0:
			ended.append(id)
	for id: int in ended:
		_boosts.erase(id)
		var tower: Tower = _tower_nodes.get(id) as Tower
		if tower != null:
			tower.set_boost_outline(Color(0.0, 0.0, 0.0, 0.0))
	if _boosts.is_empty():
		set_physics_process(false)


## Ends every ultimate boost at once (outlines removed).
func _clear_boosts() -> void:
	for id: int in _boosts:
		var tower: Tower = _tower_nodes.get(id) as Tower
		if tower != null:
			tower.set_boost_outline(Color(0.0, 0.0, 0.0, 0.0))
	_boosts.clear()
	set_physics_process(false)


## Gives every tower the chain-effect cap of the [TowerEffects] ([member TowerBehaviour.TowerContext.chain_limiter]).
func set_chain_limiter(limiter: ChainLimiter) -> void:
	_ctx.chain_limiter = limiter


## Gives the placer the path of the prepared wave (each [code]wave_prepared[/code]), measured
## at every later placement for Fondations renforcées.
func set_path(path: CrystalPath) -> void:
	_path = path


## The damage factor fixed at the placement of the tower of [param record] (Fondations
## renforcées): 1 + the bonus when it was placed near the wave path, else 1 (also when it is not
## placed). Read by the behaviours ([member TowerBehaviour.TowerContext.damage_factor_of]).
func path_factor_of(record: TowerRecord) -> float:
	if record == null:
		return 1.0
	return float(_path_factors.get(record.id, 1.0))


## Gives every tower the ground layer (the hazards node, under the characters) for the mortar
## announcements and craters ([member TowerBehaviour.TowerContext.ground]).
func set_ground(ground: Node2D) -> void:
	_ctx.ground = ground


## Gives every tower the floating damage numbers node ([member TowerBehaviour.TowerContext.damage_numbers]); may be null.
func set_damage_numbers(numbers: Node) -> void:
	_ctx.damage_numbers = numbers


## Gives the placer the tower images, tower id (StringName) -> [SpriteSheet], used for the
## preview and for every placed tower, drawn [member TowerDef.height_px] tall. A tower
## without a sheet is reported once and shown without an image. Call once, before the first frame.
func set_visuals(sheets: Dictionary) -> void:
	_sheets = sheets
	if _preview == null:
		_preview = DirectionalSprite.new()
		add_child(_preview)
	_apply_preview_sheet()


## Removes every placed tower from the map and puts it back in the reserve with its
## level and branch (end of wave). The selection moves to a waiting tower of the
## selected kind, or buying that kind when none waits.
func return_all_towers() -> void:
	for child: Node in _towers.get_children():
		_towers.remove_child(child)
		child.queue_free()
	_records.clear()
	_tower_nodes.clear()
	_path_factors.clear()
	_boosts.clear()
	_amplifier_count = 0
	_refresh_links()
	_reserve.return_all()
	_select_next_waiting(_kind)  # The next build starts with a free reserve tower when one waits.


## Removes the placed tower of [param record] from the map and puts it back in the
## reserve; it keeps its level and branch. Ignored if the tower is not placed.
func pick_up(record: TowerRecord) -> void:
	if not _records.has(record.id):
		return
	_remove_node(record.id)
	_refresh_links()
	_reserve.mark_returned(record)


## Takes the placed tower node of record id [param id] off the map at once (no link refresh,
## no reserve change).
func _remove_node(id: int) -> void:
	var tower: Node = _tower_nodes.get(id)
	if tower == null:
		return
	if tower is Tower and (tower as Tower).behaviour() is AmplifierBehaviour:
		_amplifier_count -= 1
	_towers.remove_child(tower)  # Out of the spot checks at once, not at the end of the frame.
	tower.queue_free()
	_records.erase(id)
	_tower_nodes.erase(id)
	_path_factors.erase(id)
	_boosts.erase(id)


## The fusions possible for the placed tower of [param record] (towers T2d): each
## [code]{ "legendary": StringName, "partner": TowerRecord, "distance": float }[/code] with a placed
## neighbour whose centre is at most the link distance away ([method FusionRules.options]; the
## distance in pixels between the two centres). None when not placed.
func fusion_options(record: TowerRecord) -> Array[Dictionary]:
	var none: Array[Dictionary] = []
	if record == null or not _tower_nodes.has(record.id):
		return none
	var at: Vector2 = (_tower_nodes[record.id] as Tower).position
	var options: Array[Dictionary] = FusionRules.options(record, _neighbours_of(record), _stats.legendary_defs())
	for option: Dictionary in options:  # Tells apart two partners giving the same legendary.
		var partner: TowerRecord = option["partner"]
		option["distance"] = at.distance_to((_tower_nodes[partner.id] as Tower).position)
	return options


## The placed records whose centre is at most the link distance from the placed tower of
## [param record] (itself left out); none when it is not placed.
func _neighbours_of(record: TowerRecord) -> Array[TowerRecord]:
	var neighbours: Array[TowerRecord] = []
	if record == null or not _tower_nodes.has(record.id):
		return neighbours
	var at: Vector2 = (_tower_nodes[record.id] as Tower).position
	var reach: float = _stats.link_distance * _stats.link_distance
	for id: int in _tower_nodes:
		if id == record.id:
			continue
		var other: TowerRecord = _records.get(id) as TowerRecord
		if other != null and (_tower_nodes[id] as Tower).position.distance_squared_to(at) <= reach:
			neighbours.append(other)
	return neighbours


## Fuses the placed tower of [param record] with its placed neighbour [param partner] into the
## legendary [param legendary_id] (towers T2d, free): both towers leave the map and the reserve
## for good ([method TowerReserve.fuse]) and the legendary is placed where [param record] stood.
## Returns the legendary record, or [code]null[/code] when the fusion is not among
## [method fusion_options] (nothing changes then).
func fuse(record: TowerRecord, partner: TowerRecord, legendary_id: StringName) -> TowerRecord:
	var allowed: bool = false
	for option: Dictionary in FusionRules.options(record, _neighbours_of(record), _stats.legendary_defs()):
		if option["partner"] == partner and StringName(option["legendary"]) == legendary_id:
			allowed = true
			break
	if not allowed:
		return null
	var spot: Vector2 = (_tower_nodes[record.id] as Tower).position
	var legendary: TowerRecord = _reserve.fuse(record, partner, legendary_id)
	if legendary == null:
		return null
	_remove_node(record.id)
	_remove_node(partner.id)
	_place(legendary, spot)
	_reserve.mark_placed(legendary)
	if _selected_record == record or _selected_record == partner:
		_select_next_waiting(_kind)
	return legendary


## The records of the placed towers, id -> [TowerRecord] (read by [TowerEffects]).
## They are the reserve's records: levels and branches carry over.
func records_by_id() -> Dictionary:
	return _records


## The placed [Tower] node of record id [param id], or null when it is not placed (read by
## [TowerEffects] for the Fournaise range, towers T2b).
func tower_of(id: int) -> Tower:
	return _tower_nodes.get(id) as Tower


## Makes the next valid click place [param record], a tower waiting in the reserve,
## for free. Ignored if the record is already placed.
func select_record(record: TowerRecord) -> void:
	if record.placed:
		return
	_selected_record = record
	_kind = record.kind
	_refresh_preview_behaviour()
	_apply_preview_sheet()
	selection_changed.emit()


## Makes the next valid click buy a new tower of [param kind] and place it there.
## The first unlocked tower is selected by default. Ignored for an unknown kind.
func select_purchase(kind: StringName) -> void:
	if _stats.def_of(kind) == null:
		return
	_selected_record = null
	_kind = kind
	_refresh_preview_behaviour()
	_apply_preview_sheet()
	selection_changed.emit()


## Tells the placer whether the upgrade panel is open: while it is, a click on the
## field emits [signal panel_dismiss_requested] instead of placing or buying (a click
## on a placed tower still emits [signal tower_clicked]).
func set_panel_open(open: bool) -> void:
	_panel_open = open


## The reserve tower the next click places, or [code]null[/code] when it buys.
func selected_record() -> TowerRecord:
	return _selected_record


## The kind the next click places (bought or taken from the reserve).
func selected_kind() -> StringName:
	return _kind


## The image of the towers of [param kind], or [code]null[/code] when it has none.
func sheet_of(kind: StringName) -> SpriteSheet:
	return _sheets.get(kind) as SpriteSheet


func _process(_delta: float) -> void:
	queue_redraw()
	if _preview != null:
		var mouse: Vector2 = get_local_mouse_position()
		_preview.position = mouse
		_preview.visible = _has_sheet() and _field_rect.has_point(mouse)


func _draw() -> void:
	var mouse: Vector2 = get_local_mouse_position()
	if not _field_rect.has_point(mouse):
		return  # Over the HUD or past the arena: no ring.
	var radius: float = _stats.radius_of(_kind)
	var valid: bool = _is_spot_valid(mouse, radius)
	var color: Color = VALID_COLOR if valid else INVALID_COLOR
	if _preview != null:
		_preview.tint = color
	var preview_range: float = 0.0 if _preview_behaviour == null else _preview_behaviour.range_now()
	draw_arc(mouse, preview_range, 0.0, TAU, RING_POINTS, color, RING_WIDTH)
	if valid:
		_draw_link_preview(mouse, radius)  # Only where the tower could stand.


## Draws the links the selected tower would form at [param spot] (towers T2c): a faint
## line to each partner in the link colour and the link names under the ghost.
func _draw_link_preview(spot: Vector2, radius: float) -> void:
	if _tower_nodes.is_empty():
		return
	var ghost: Dictionary = {"id": PREVIEW_ID, "kind": _kind, "position": spot}
	if _selected_record != null:  # A legendary from the reserve counts as its two source kinds.
		ghost["kinds"] = FusionRules.link_kinds(_selected_record, _stats.def_of(_kind))
	var previewed: Array[Dictionary] = LinkRules.links_for(ghost, _link_entries(), _stats.links, _stats.link_distance)
	if previewed.is_empty():
		return
	var names := PackedStringArray()
	var colors: Array[Color] = []
	for entry: Dictionary in previewed:
		var link: Dictionary = entry["link"]
		var link_color: Color = link["color"]
		var partner: Tower = _tower_nodes.get(int(entry["partner"])) as Tower
		if partner != null:
			draw_line(spot, partner.position, Color(link_color, PREVIEW_LINK_ALPHA), PREVIEW_LINK_WIDTH, true)
		names.append(String(link["label"]))
		colors.append(link_color)
	LinkLines.draw_link_names(self, spot, radius, names, colors)


## Clicks consumed by the HUD buttons never reach this function.
func _unhandled_input(event: InputEvent) -> void:
	if _state.phase != GameState.Phase.BUILD:
		return
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	var position_clicked: Vector2 = get_global_mouse_position()
	# A placed tower first: clicking it opens its panel, never buys or places.
	var clicked: TowerRecord = _record_at(position_clicked)
	if clicked != null:
		get_viewport().set_input_as_handled()
		tower_clicked.emit(clicked, click.position)
		return
	if _panel_open:
		get_viewport().set_input_as_handled()
		panel_dismiss_requested.emit()
		return
	# Validity next: an invalid spot must never cost gold.
	if not _is_spot_valid(position_clicked, _stats.radius_of(_kind)):
		return
	var record: TowerRecord = _selected_record
	if record == null or record.placed:
		var cost_factor: float = _modifiers.tower_cost_factor()
		var price: int = _reserve.price_of_next(_kind, cost_factor)
		record = _reserve.buy(_kind, _state.gold, cost_factor)
		if record == null:
			not_enough_gold.emit()
			return
		_state.spend_gold(price)
	_place(record, position_clicked)
	_reserve.mark_placed(record)
	if record == _selected_record:
		_select_next_waiting(record.kind)


## Mutes the placer while [param on] (Démocrachie BUILD: the players plan instead): no click, no
## preview under the cursor. Off restores it as the current phase wants it.
func set_planning(on: bool) -> void:
	_planning = on
	set_process_unhandled_input(not on)
	_on_phase_changed(_state.phase)


## Range a placed tower of [param kind] would have, [param record] being the reserve tower (or
## [code]null[/code] for a new one).
func range_of(kind: StringName, record: TowerRecord = null) -> float:
	var def: TowerDef = _stats.def_of(kind)
	var behaviour: TowerBehaviour = null if def == null else TowerBehaviour.create(def.behaviour)
	if behaviour == null:
		return 0.0
	if record == null:
		record = TowerRecord.new()
		record.kind = kind
	behaviour.setup(null, def, record, _ctx)
	return behaviour.range_now()


## The tower tuning values given to [method setup].
func tower_stats() -> TowerStats:
	return _stats


## The arena given to [method setup].
func field_rect() -> Rect2:
	return _field_rect


## True if a tower of body radius [param radius] can stand at [param spot] now (inside the arena,
## clear of the crystal and of the placed towers).
func is_spot_free(spot: Vector2, radius: float) -> bool:
	return spot.is_finite() and _is_spot_valid(spot, radius)


## The placed towers as [code][position: Vector2, radius: float][/code] pairs, wrecks included
## (the obstacles of [method PlacementRules.is_spot_valid]).
func occupied_spots() -> Array:
	var spots: Array = []
	for child: Node in _towers.get_children():
		var tower := child as Tower
		spots.append([tower.position, tower.radius])
	return spots


## Places [param record], a tower waiting in the reserve, at [param spot] without paying.
## Returns false, changing nothing, for a record that is not in the reserve or already placed,
## or an invalid spot.
func place_record_at(record: TowerRecord, spot: Vector2) -> bool:
	if record == null or record.placed or not _reserve.records().has(record):
		return false
	if _stats.def_of(record.kind) == null or not _is_spot_valid(spot, _stats.radius_of(record.kind)):
		return false
	_place(record, spot)
	_reserve.mark_placed(record)
	if record == _selected_record:
		_select_next_waiting(record.kind)
	return true


## Rebuilds the behaviour giving the preview ring its range: the selected reserve tower,
## or a new level 1 tower of the selected kind. The record is shared, so an upgrade of the
## selected tower shows at once; cards and items are read live.
func _refresh_preview_behaviour() -> void:
	var def: TowerDef = _stats.def_of(_kind)
	_preview_behaviour = null if def == null else TowerBehaviour.create(def.behaviour)
	if _preview_behaviour == null:
		return
	var record: TowerRecord = _selected_record
	if record == null:
		record = TowerRecord.new()
		record.kind = _kind
	_preview_behaviour.setup(null, def, record, _ctx)


func _has_sheet() -> bool:
	return sheet_of(_kind) != null


func _apply_preview_sheet() -> void:
	if _preview == null:
		return
	var sheet: SpriteSheet = sheet_of(_kind)
	if sheet == null:
		_report_missing_sheet(_kind)
		_preview.visible = false
		return
	_preview.visible = true
	_preview.setup(sheet, _stats.def_of(_kind).height_px, true)
	_preview.play(&"idle")


func _on_phase_changed(phase: GameState.Phase) -> void:
	var building: bool = phase == GameState.Phase.BUILD and not _planning
	visible = building
	set_process(building)
	if phase != GameState.Phase.COMBAT:
		_clear_boosts()  # The ultimate boost ends with the combat (towers T2d).


## A spot is valid when the tower body is fully inside the arena and overlaps neither the crystal nor a placed tower.
func _is_spot_valid(spot: Vector2, radius: float) -> bool:
	return PlacementRules.is_spot_valid(spot, radius, _field_rect, _crystal.global_position, _crystal.radius, occupied_spots())


## Reports once per kind that a tower image was not given; the tower is then placed without its visual.
func _report_missing_sheet(kind: StringName) -> void:
	if _sheet_errors_reported.has(kind):
		return
	_sheet_errors_reported[kind] = true
	push_error("TowerPlacer: no sheet for tower '%s' (set_visuals); it is shown without an image." % kind)


## The record of the placed tower whose body contains [param spot], or null.
func _record_at(spot: Vector2) -> TowerRecord:
	for id: int in _tower_nodes:
		var tower: Tower = _tower_nodes[id]
		if spot.distance_squared_to(tower.position) <= tower.radius * tower.radius:
			return _records[id]
	return null


## After a reserve tower is placed, selects the next one of [param kind] still
## waiting, or falls back to buying that kind. A legendary is never bought (towers T2d): with
## none of it waiting, the selection falls back to buying the first unlocked kind.
func _select_next_waiting(kind: StringName) -> void:
	_selected_record = null
	for waiting: TowerRecord in _reserve.available():
		if waiting.kind == kind:
			_selected_record = waiting
			break
	if _selected_record == null and _stats.is_legendary(kind):
		var unlocked: Array[StringName] = _modifiers.unlocked_towers()
		_kind = unlocked[0] if not unlocked.is_empty() else _stats.defs()[0].id
		_apply_preview_sheet()
	_refresh_preview_behaviour()
	selection_changed.emit()


func _place(record: TowerRecord, spot: Vector2) -> void:
	var def: TowerDef = _stats.def_of(record.kind)
	if def == null:
		push_error("TowerPlacer: unknown tower '%s'; not placed." % record.kind)
		return
	_records[record.id] = record
	var tower := Tower.new()
	tower.setup(def, record, _ctx)
	var sheet: SpriteSheet = sheet_of(record.kind)
	if sheet != null:
		tower.set_visual(sheet, def.height_px)
	else:
		_report_missing_sheet(record.kind)
	tower.position = spot
	var revive_time: float = _stats.revive_time * _modifiers.revive_time_factor()  # Relève rapide (arbre B1).
	tower.set_revive(_roster, _stats.revive_radius, revive_time, _stats.revive_fraction)  # Towers T3.
	tower.wrecked.connect(_on_tower_wrecked.bind(record.id))
	tower.revived.connect(_on_tower_revived.bind(record.id))
	_towers.add_child(tower)
	_tower_nodes[record.id] = tower
	if tower.behaviour() is AmplifierBehaviour:
		_amplifier_count += 1
	else:
		_fix_path_factor(record.id, tower.global_position)
	_refresh_links()


## Fondations renforcées: fixes the damage factor of the tower of record id [param id] placed
## at [param at] (world): 1 + the bonus when [param at] is within the relic's distance of a
## segment of the wave path; nothing without the relic or a path.
func _fix_path_factor(id: int, at: Vector2) -> void:
	var bonus: float = _modifiers.path_tower_damage_bonus()
	if bonus <= 0.0 or _path == null:
		return
	var max_distance: float = _modifiers.path_distance()
	var points: PackedVector2Array = _path.points
	for i: int in range(1, points.size()):
		var nearest: Vector2 = Geometry2D.get_closest_point_to_segment(at, points[i - 1], points[i])
		if at.distance_squared_to(nearest) <= max_distance * max_distance:
			_path_factors[id] = 1.0 + bonus
			return


## The links of the placed tower of [param record] (towers T2c): each
## [code]{ "link": <link data of [member TowerStats.links]>, "partner": int }[/code] (the
## partner's record id), one per link type; empty when the tower is not placed.
func links_of(record: TowerRecord) -> Array[Dictionary]:
	var none: Array[Dictionary] = []
	if record == null or not _links.has(record.id):
		return none
	var found: Array[Dictionary] = _links[record.id]
	return found


## The placed towers as [LinkRules] entries; wrecks are left out: they have no links (towers T3).
func _link_entries() -> Array[Dictionary]:
	var placed: Array[Dictionary] = []
	for id: int in _tower_nodes:
		var record: TowerRecord = _records.get(id) as TowerRecord
		if record == null:
			continue
		var tower: Tower = _tower_nodes[id]
		if tower.is_wrecked():
			continue
		placed.append({"id": id, "kind": record.kind, "kinds": FusionRules.link_kinds(record, _stats.def_of(record.kind)), "position": tower.position})
	return placed


## Recomputes the links of the placed towers and hands the lines and names to draw to
## the [LinkLines].
func _refresh_links() -> void:
	_links = LinkRules.compute(_link_entries(), _stats.links, _stats.link_distance)
	if _link_lines == null:
		return
	var segments: Array[Dictionary] = []
	var labels: Array[Dictionary] = []
	var drawn: Dictionary = {}  # Vector2i(smaller id, larger id) -> true.
	for id: int in _links:
		var entries: Array[Dictionary] = _links[id]
		if entries.is_empty():
			continue
		var tower: Tower = _tower_nodes[id]
		var names := PackedStringArray()
		var colors: Array[Color] = []
		for entry: Dictionary in entries:
			var link: Dictionary = entry["link"]
			names.append(String(link["label"]))
			colors.append(link["color"] as Color)
			var partner: int = int(entry["partner"])
			var pair := Vector2i(mini(id, partner), maxi(id, partner))
			if drawn.has(pair) or not _tower_nodes.has(partner):
				continue
			drawn[pair] = true
			segments.append({"from": tower.position, "to": (_tower_nodes[partner] as Tower).position, "color": link["color"]})
		labels.append({"at": tower.position, "radius": tower.radius, "names": names, "colors": colors})
	_link_lines.show_links(segments, labels)


## The amplifier bonuses at the placed tower of record id [param id] (itself left out), or
## none when it is not placed (read by [TowerEffects]).
func amp_of_tower(id: int) -> Dictionary:
	var tower: Tower = _tower_nodes.get(id) as Tower
	if tower == null:
		return AmplifierRules.neutral()
	return _amp_at(tower.global_position, id)


## The amplifier bonuses at [param at] ([member TowerBehaviour.TowerContext.amp_at]): the
## strongest per type ([AmplifierRules]) of the placed amplifiers whose range covers it,
## the amplifier of record id [param self_id] left out. Towers T2b: when a Nexus covers it,
## also [code]"shared"[/code], the light states of the other towers boosted by the Nexus
## amplifiers covering it ([method NexusRules.shared_states]; the tower of [param self_id]
## gives none of its own). Towers T2d: a Cœur du réseau ([NetworkCoreBehaviour]) is one of
## these amplifiers and covers the whole field ([method _covers]). Towers T3: a wrecked amplifier
## (Nexus and Cœur du réseau included) gives nothing until it is revived.
func _amp_at(at: Vector2, self_id: int) -> Dictionary:
	if _amplifier_count <= 0:
		return AmplifierRules.neutral()
	var boosts: Array[Dictionary] = []
	var nexuses: Array[Tower] = []
	for id: int in _tower_nodes:
		if id == self_id:
			continue
		var tower: Tower = _tower_nodes[id]
		var amplifier := tower.behaviour() as AmplifierBehaviour
		if amplifier == null or tower.is_wrecked():
			continue
		if _covers(tower, at):
			var boost: Dictionary = amplifier.boost()
			var resonance: float = _resonance_bonus(self_id, id)
			if resonance > 0.0:  # Résonance (towers T2c): this amplifier's damage bonus for this tower.
				boost["damage"] = maxf(float(boost.get("damage", 0.0)), resonance)
			boosts.append(boost)
			if amplifier.is_nexus():
				nexuses.append(tower)
	var result: Dictionary = AmplifierRules.combine(boosts)
	if not nexuses.is_empty():
		var shared: Array[Dictionary] = _nexus_shared(nexuses, self_id)
		if not shared.is_empty():
			result["shared"] = shared
	return result


## True when the amplifier [param amplifier] covers [param at]: within its range, or anywhere
## for a Cœur du réseau (towers T2d, a global amplifier).
func _covers(amplifier: Tower, at: Vector2) -> bool:
	if amplifier.behaviour() is NetworkCoreBehaviour:
		return true
	return amplifier.global_position.distance_squared_to(at) <= amplifier.attack_range * amplifier.attack_range


## Résonance (towers T2c), read from the boosted tower's side: the [code]damage_bonus[/code]
## of its resonance link when its partner is the amplifier of record id [param amplifier_id],
## else 0. The tower of [param self_id] (not placed: no link) has one resonance at most.
func _resonance_bonus(self_id: int, amplifier_id: int) -> float:
	if not _links.has(self_id):
		return 0.0
	var entries: Array[Dictionary] = _links[self_id]
	for entry: Dictionary in entries:
		var link: Dictionary = entry["link"]
		if String(link["id"]) == "resonance" and int(entry["partner"]) == amplifier_id:
			return float(link["damage_bonus"])
	return 0.0


## The states shared with the tower of record id [param self_id] by the Nexus towers
## [param nexuses]: every non-amplifier tower within one of their ranges counts (every one for
## a Cœur du réseau shared by a Nexus); a wreck does nothing, so shares nothing (towers T3).
func _nexus_shared(nexuses: Array[Tower], self_id: int) -> Array[Dictionary]:
	var boosted: Array[Dictionary] = []
	for id: int in _tower_nodes:
		if id == self_id:
			continue
		var tower: Tower = _tower_nodes[id]
		if tower.behaviour() is AmplifierBehaviour or tower.is_wrecked():
			continue
		var record: TowerRecord = _records.get(id) as TowerRecord
		if record == null:
			continue
		for nexus: Tower in nexuses:
			if _covers(nexus, tower.global_position):
				boosted.append({"id": record.kind, "branch": record.branch, "level": record.level, "evolved": record.evolved, "record": id})
				break
	var values: Dictionary = (nexuses[0].behaviour() as AmplifierBehaviour).nexus_values()
	return NexusRules.shared_states(boosted, values, self_id)


## The tower of record id [param id] became a wreck (towers T3): it loses its links (its
## partners theirs with it) and any running ultimate boost (outline off). Its amplifier
## bonuses stop at once ([method _amp_at] skips wrecks).
func _on_tower_wrecked(id: int) -> void:
	if _boosts.has(id):
		_boosts.erase(id)
		var tower: Tower = _tower_nodes.get(id) as Tower
		if tower != null:
			tower.set_boost_outline(Color(0.0, 0.0, 0.0, 0.0))
		if _boosts.is_empty():
			set_physics_process(false)
	_refresh_links()


## A wreck was revived (towers T3): its links form again.
func _on_tower_revived(_id: int) -> void:
	_refresh_links()
