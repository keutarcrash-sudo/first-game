## Démocrachie in BUILD, on the host: what is offered to the plans ([method args], the
## [code]plan_open[/code] event) and the latest [TowerPlan] of each voter. A plan is untrusted
## data: one entry that was not offered refuses it all. Its price is not checked against the pot,
## which may change: the resolution never buys beyond it.
class_name PlanBox
extends RefCounted

var _reserve: TowerReserve
var _modifiers: PlayerModifiers
var _stats: TowerStats
var _evolution_status: Callable  # Callable(TowerRecord) -> StringName (EvolutionRules), optional.
var _field: Rect2  # The arena; without size, spots are not checked.
var _plans: Dictionary = {}  # peer_id -> TowerPlan
var _levels: Dictionary = {}  # Record id -> level, of the reserve as last offered.
var _ids: Dictionary = {}  # Record id -> kind, of the reserve as last offered.
var _unlocked: PackedStringArray = []
var _evolvable: Array = []
var _fusions: Array = []  # [a, b, legendary_id], a < b.


## Gives the box the host's [param reserve], [param modifiers], [param stats] and how to tell
## whether a tower may evolve ([param evolution_status]). A plan with a spot outside
## [param field] (the arena) is refused.
func setup(reserve: TowerReserve, modifiers: PlayerModifiers, stats: TowerStats, evolution_status: Callable,
		field: Rect2 = Rect2()) -> void:
	_field = field
	_reserve = reserve
	_modifiers = modifiers
	_stats = stats
	_evolution_status = evolution_status


## Starts over: each of [param voters] has an empty plan.
func begin(voters: Array[int]) -> void:
	_plans.clear()
	for peer_id: int in voters:
		_plans[peer_id] = TowerPlan.new()


## Nothing is planned any more.
func clear() -> void:
	_plans.clear()


## True between [method begin] and [method clear].
func is_open() -> bool:
	return not _plans.is_empty()


## The arguments of [code]plan_open[/code] as things are now: [code][seq, reserve_wire, gold,
## cost_factor, upgrade_factor, unlocked_kinds, evolvable_ids, fusion_pairs][/code]. Also what the
## next [method cast] is checked against.
func args(seq: int, gold: int) -> Array:
	_refresh_offer()
	return [seq, _reserve.to_wire(), gold, _modifiers.tower_cost_factor(), _modifiers.upgrade_cost_factor(),
			_unlocked, _evolvable, _fusions]


## Replaces the plan of [param peer_id] with [param data] ([method TowerPlan.to_wire]). False,
## and nothing changes, for an unknown voter or a plan that is damaged, asks for something not
## offered or cannot be done.
func cast(peer_id: int, data: Variant) -> bool:
	if not _plans.has(peer_id) or not data is Array:
		return false
	var plan: TowerPlan = TowerPlan.from_wire(data)
	if plan == null or not _is_offered(plan):
		return false
	_plans[peer_id] = plan
	return true


## [param peer_id] left: his plan no longer counts.
func drop(peer_id: int) -> void:
	_plans.erase(peer_id)


## Peer id -> [TowerPlan] of every voter still there (empty when he sent nothing).
func plans() -> Dictionary:
	return _plans.duplicate()


func _is_offered(plan: TowerPlan) -> bool:
	for kind: String in plan.buys:
		if not _unlocked.has(kind):
			return false
	for article: String in plan.ups:
		var up: Dictionary = TowerPlan.parse_up(article)
		if not _ids.has(up["id"]):
			return false
		# A branch is chosen at level 1 only: level 3 is written « up:<id>: ».
		if up["branch"] != &"" and (_levels[up["id"]] != 1 or not _stats.branch_ids(_ids[up["id"]]).has(up["branch"])):
			return false
	if _field.has_area():
		for spot: Vector2 in plan.spots.values():
			if not _field.has_point(spot):
				return false
	for id: int in plan.evolves:
		if not _evolvable.has(id):
			return false
	for article: String in plan.fuses:
		var fuse: Dictionary = TowerPlan.parse_fuse(article)
		var pair: Array = [mini(fuse["a"], fuse["b"]), maxi(fuse["a"], fuse["b"]), String(fuse["legendary"])]
		if not _fusions.has(pair):
			return false
	return plan.cost(_reserve, _modifiers.tower_cost_factor(), _modifiers.upgrade_cost_factor()) >= 0


## The ids, the unlocked kinds, the towers that may evolve and the pairs that may fuse. A tower
## may evolve when a branch it has (or, at level 1, can still choose) has its item or card owned,
## even below level 3 (the upgrades can be in the same plan); pairs count those towers as
## evolved, and ignore the distance.
func _refresh_offer() -> void:
	_ids.clear()
	_levels.clear()
	_unlocked = []
	for kind: StringName in _modifiers.unlocked_towers():
		_unlocked.append(String(kind))
	_evolvable = []
	_fusions = []
	var probes: Array[TowerRecord] = []  # One per tower and possible branch.
	for record: TowerRecord in _reserve.records():
		_ids[record.id] = record.kind
		_levels[record.id] = record.level
		var branches: Array[StringName] = [record.branch]
		if record.level == 1 and not record.legendary:
			branches = _stats.branch_ids(record.kind)
		for branch: StringName in branches:
			var probe := TowerRecord.new()
			probe.id = record.id
			probe.kind = record.kind
			probe.branch = branch
			probe.level = TowerRecord.MAX_LEVEL
			probe.evolved = record.evolved
			probe.legendary = record.legendary
			if not record.legendary and not record.evolved and _evolution_status.is_valid() \
					and _evolution_status.call(probe) == EvolutionRules.READY:
				if not _evolvable.has(record.id):
					_evolvable.append(record.id)
				probe.evolved = true
			probes.append(probe)
	var legendaries: Array[TowerDef] = _stats.legendary_defs()
	for i: int in probes.size():
		var others: Array[TowerRecord] = []
		for probe: TowerRecord in probes.slice(i + 1):
			if probe.id != probes[i].id:
				others.append(probe)
		for option: Dictionary in FusionRules.options(probes[i], others, legendaries):
			var other: int = (option["partner"] as TowerRecord).id
			var pair: Array = [mini(probes[i].id, other), maxi(probes[i].id, other), String(option["legendary"])]
			if not _fusions.has(pair):
				_fusions.append(pair)
