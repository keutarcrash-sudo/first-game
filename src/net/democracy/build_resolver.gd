## Démocrachie, on the host: turns the players' [TowerPlan]s into real purchases, upgrades,
## evolutions, placements and fusions, with the solo code ([TowerReserve], [TowerPlacer]). Each
## copy is checked again against the real reserve and the real pot at the moment it is applied.
class_name BuildResolver
extends RefCounted

## Line of the summary when a fusion voted could not be done.
const FUSION_REFUSED_TEXT := "Fusion impossible : tours trop loin"
const NOTHING_TEXT := "Rien d'acheté"


## Applies [param plans] (peer id -> [TowerPlan], one per connected player, empty for one who sent
## nothing) in this order: purchases, upgrades (level 2 then level 3), evolutions (when
## [param evolution_status], [code]func(record) -> StringName[/code], says
## [constant EvolutionRules.READY]), placement of every tower in reserve at the mean of the
## players' spots (the nearest valid one, from the crystal when nobody placed it), then fusions.
## [param rng] draws the ties of the votes. Returns
## [code]{bought, upgraded, evolved, fused: Array[String] (labels), placed, left_in_reserve,
## evolutions_refused, fusions_refused: int, summary: String}[/code].
static func resolve(plans: Dictionary, reserve: TowerReserve, placer: TowerPlacer, state: GameState,
		modifiers: PlayerModifiers, crystal: Crystal, rules: CoopRules, rng: RandomNumberGenerator,
		evolution_status: Callable = Callable()) -> Dictionary:
	var stats: TowerStats = placer.tower_stats()
	var names: Dictionary = TowerLabels.names_of(stats)
	# The labels every player saw: from the reserve before any purchase.
	var owned: Array[TowerRecord] = reserve.records()
	var labels: Dictionary = TowerLabels.labels(owned, names)  # record id -> label
	var ballots: Array[Dictionary] = []
	for plan: TowerPlan in plans.values():
		ballots.append(plan.ballot())
	var order: Array[Dictionary] = MajorityVote.buy_order(MajorityVote.passing_copies(ballots), rng)

	var bought: Array[String] = _buy(order, owned, labels, names, reserve, state, modifiers)
	var upgraded: Array[String] = _upgrade(order, labels, stats, reserve, state, modifiers)

	var evolved: Array[String] = []
	var evolutions_refused := 0
	for entry: Dictionary in order:
		var article: String = entry["article"]
		if not article.begins_with(TowerPlan.EVOLVE_PREFIX):
			continue
		var record: TowerRecord = _record(reserve, article.trim_prefix(TowerPlan.EVOLVE_PREFIX).to_int())
		if record != null and evolution_status.is_valid() and evolution_status.call(record) == EvolutionRules.READY \
				and reserve.evolve(record):
			evolved.append("%s → %s" % [labels[record.id], stats.def_of(record.kind).evolution_name(record.branch)])
		else:
			evolutions_refused += 1

	var placed: int = _place(plans, labels, stats, reserve, placer, crystal, rules)

	var fused: Array[String] = []
	var fusions_refused := 0
	for entry: Dictionary in order:
		var fuse: Dictionary = TowerPlan.parse_fuse(entry["article"])
		if fuse.is_empty():
			continue
		var a: TowerRecord = _record(reserve, fuse["a"])
		var b: TowerRecord = _record(reserve, fuse["b"])
		var def: TowerDef = stats.def_of(fuse["legendary"])
		# A tower already fused, or a pair the rules refuse (evolution not done): silent.
		var partners: Array[TowerRecord] = [b]
		var legendaries: Array[TowerDef] = [def]
		if a == null or b == null or def == null or FusionRules.options(a, partners, legendaries).is_empty():
			continue
		var text: String = "%s + %s → %s" % [labels[a.id], labels[b.id], def.label]
		var legendary: TowerRecord = placer.fuse(a, b, fuse["legendary"])
		if legendary == null:
			fusions_refused += 1
			continue
		labels[legendary.id] = def.label
		fused.append(text)

	var parts: PackedStringArray = []
	if not bought.is_empty():
		parts.append("Achetés : %s" % ", ".join(bought))
	if not upgraded.is_empty():
		parts.append("Améliorés : %s" % ", ".join(upgraded))
	if not evolved.is_empty():
		parts.append("Évolués : %s" % ", ".join(evolved))
	if not fused.is_empty():
		parts.append("Fusionnés : %s" % ", ".join(fused))
	var summary: String = NOTHING_TEXT if parts.is_empty() else " · ".join(parts)
	if fusions_refused > 0:
		summary += "\n" + FUSION_REFUSED_TEXT
	print("[coop] plan_resolved bought=%d placed=%d" % [bought.size(), placed])
	return {"bought": bought, "upgraded": upgraded, "evolved": evolved, "fused": fused, "placed": placed,
			"left_in_reserve": reserve.available().size(), "evolutions_refused": evolutions_refused,
			"fusions_refused": fusions_refused, "summary": summary}


## The purchases, in voting order; adds the label of each new tower to [param labels].
static func _buy(order: Array[Dictionary], owned: Array[TowerRecord], labels: Dictionary, names: Dictionary,
		reserve: TowerReserve, state: GameState, modifiers: PlayerModifiers) -> Array[String]:
	var bought: Array[String] = []
	var count: Dictionary = {}  # kind -> towers bought so far.
	for entry: Dictionary in order:
		var article: String = entry["article"]
		if not article.begins_with(TowerPlan.BUY_PREFIX):
			continue
		var kind := StringName(article.trim_prefix(TowerPlan.BUY_PREFIX))
		if not modifiers.unlocked_towers().has(kind):
			continue
		var factor: float = modifiers.tower_cost_factor()
		var price: int = reserve.price_of_next(kind, factor)
		var record: TowerRecord = reserve.buy(kind, state.gold, factor)
		if record == null:
			continue
		state.spend_gold(price)
		labels[record.id] = TowerLabels.next_label(kind, owned, count.get(kind, 0), names)
		count[kind] = int(count.get(kind, 0)) + 1
		bought.append(labels[record.id])
	return bought


## The upgrades: those choosing a branch (level 2) first, then level 3, in voting order.
static func _upgrade(order: Array[Dictionary], labels: Dictionary, stats: TowerStats, reserve: TowerReserve,
		state: GameState, modifiers: PlayerModifiers) -> Array[String]:
	var upgraded: Array[String] = []
	for branches: bool in [true, false]:
		for entry: Dictionary in order:
			var up: Dictionary = TowerPlan.parse_up(entry["article"])
			if up.is_empty() or (up["branch"] != &"") != branches:
				continue
			var record: TowerRecord = _record(reserve, up["id"])
			if record == null or (branches and record.level != 1):
				continue
			var price: int = reserve.try_upgrade(record, up["branch"], state.gold, modifiers.upgrade_cost_factor())
			if price < 0:
				continue
			state.spend_gold(price)
			var what: String = TowerUpgradePanel.branch_label(stats, record.kind, up["branch"]) if branches \
					else "niv. %d" % record.level
			upgraded.append("%s → %s" % [labels[record.id], what])
	return upgraded


## Places every tower waiting in the reserve, in the order of the labels; returns how many. A mean
## outside the arena is brought back into it; with no free spot around it, the crystal's is tried.
static func _place(plans: Dictionary, labels: Dictionary, stats: TowerStats, reserve: TowerReserve,
		placer: TowerPlacer, crystal: Crystal, rules: CoopRules) -> int:
	var waiting: Array[TowerRecord] = reserve.available()
	waiting.sort_custom(func(a: TowerRecord, b: TowerRecord) -> bool:
		return String(labels[a.id]).naturalnocasecmp_to(labels[b.id]) < 0)
	var placed := 0
	for record: TowerRecord in waiting:
		var points: Array[Vector2] = []
		for plan: TowerPlan in plans.values():
			if plan.spots.has(labels[record.id]):
				points.append(plan.spots[labels[record.id]])
		var field: Rect2 = placer.field_rect()
		var target: Vector2 = PlacementAverage.mean(points)
		target = target.clamp(field.position, field.end) if target.is_finite() else crystal.global_position
		var radius: float = stats.radius_of(record.kind)
		var free: Callable = func(at: Vector2) -> bool: return placer.is_spot_free(at, radius)
		var spot: Vector2 = PlacementAverage.nearest_valid(target, radius, free,
				rules.placement_search_step, rules.placement_search_max)
		if not spot.is_finite():
			spot = PlacementAverage.nearest_valid(crystal.global_position, radius, free,
					rules.placement_search_step, rules.placement_search_max)
		if placer.place_record_at(record, spot):
			placed += 1
			print("[coop] tower_placed label=%s at=%.0f,%.0f" % [labels[record.id], spot.x, spot.y])
		else:
			push_warning("BuildResolver: no valid spot for '%s'; it stays in the reserve." % labels[record.id])
	return placed


static func _record(reserve: TowerReserve, id: int) -> TowerRecord:
	for record: TowerRecord in reserve.records():
		if record.id == id:
			return record
	return null
