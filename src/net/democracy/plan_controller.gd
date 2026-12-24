## Démocrachie, on each player's machine (host and guests): builds his own [TowerPlan] during BUILD,
## on a local copy of the reserve with the team pot as budget. A click on the field buys the selected
## kind or places the selected tower as a « ghost »; the panel of a ghost adds upgrades, an evolution
## or a fusion, or picks it up. Nothing is applied: the host resolves all the plans ([BuildResolver]).
## Every spot stored is a valid one, since [PlanBox] refuses a whole plan for a spot outside the arena.
class_name PlanController
extends Node

## Emitted after each change of the plan (to send it to the host).
signal plan_changed(plan: TowerPlan)
## Emitted when the selection, the plan or the offer changes (to redraw bars and pills).
signal selection_changed
## Emitted when a purchase or upgrade is above what is left of the budget.
signal not_enough_gold
## Emitted when a click lands on a ghost; [param screen_position] is in viewport coordinates.
signal ghost_clicked(label: String, screen_position: Vector2)
## Emitted when a click on the field only dismisses the open panel ([method set_panel_open]).
signal dismiss_requested

const PICK_UP := "pick_up"
const CANCEL := "cancel"
const GHOST_COLOR := Color(1.0, 0.9, 0.35)

## The game state: clicks only count in BUILD. Without one, every click counts (checks).
var state: GameState

var _reserve: TowerReserve
var _stats: TowerStats
var _budget: int = 0
var _data: Dictionary = {}  # cost_factor, upgrade_factor, unlocked, evolvable, fusion_pairs.
var _placement: Callable  # Callable(spot: Vector2, radius: float, occupied: Array) -> bool
var _names: Dictionary = {}
var _plan := TowerPlan.new()
var _kind: StringName = &""
var _record: TowerRecord  # Owned tower placed by the next click; null: buy _kind.
var _panel_open := false


## Starts an empty plan on [param reserve_copy] (never changed) with [param budget] gold.
## [param factors] is the [code]plan_open[/code] data: [code]cost_factor[/code],
## [code]upgrade_factor[/code], [code]unlocked[/code] (kinds), [code]evolvable[/code] (record ids)
## and [code]fusion_pairs[/code]. [param placement] tells whether a body of a radius may stand at
## a spot clear of the other ghosts ([code][spot, radius][/code] pairs).
func setup(reserve_copy: TowerReserve, budget: int, factors: Dictionary, placement: Callable, labels_names: Dictionary) -> void:
	_placement = placement
	_names = labels_names
	_plan = TowerPlan.new()
	_record = null
	_kind = &""
	refresh(reserve_copy, budget, factors)
	_select_next(&"")


## The same screen sent again (resync): new offer, the plan is kept.
func refresh(reserve_copy: TowerReserve, budget: int, factors: Dictionary) -> void:
	_reserve = reserve_copy
	_stats = reserve_copy.stats()
	_budget = budget
	_data = factors
	if _record != null:
		_record = _record_of(_record.id)
	selection_changed.emit()


## The team pot changed during BUILD: [param gold] is the new budget. A plan that no longer fits
## is kept (the host skips what the pot cannot pay), only new spending is refused.
func set_budget(gold: int) -> void:
	_budget = gold
	selection_changed.emit()


## The plan built so far (to send; do not change it).
func plan() -> TowerPlan:
	return _plan


func budget() -> int:
	return _budget


## Gold the plan costs.
func spent() -> int:
	return maxi(_cost(_plan), 0)


## The kinds that can be bought.
func unlocked() -> Array[StringName]:
	var kinds: Array[StringName] = []
	for kind: Variant in _data.get("unlocked", []):
		kinds.append(StringName(kind))
	return kinds


## Price of one more tower of [param kind] in this plan.
func price_of_next(kind: StringName) -> int:
	var trial: TowerPlan = _clone()
	trial.buys[String(kind)] = int(trial.buys.get(String(kind), 0)) + 1
	return _cost(trial) - spent()


## Makes the next click buy a tower of [param kind].
func select_kind(kind: StringName) -> void:
	if not unlocked().has(kind):
		return
	_record = null
	_kind = kind
	selection_changed.emit()


## Makes the next click place [param record], an owned tower without a ghost.
func select_record(record: TowerRecord) -> void:
	if _plan.spots.has(label_of(record)):
		return
	_record = record
	_kind = record.kind
	selection_changed.emit()


## The kind the next click places.
func selected_kind() -> StringName:
	return _kind


## The owned tower the next click places, [code]null[/code] when it buys.
func selected_record() -> TowerRecord:
	return _record


## Owned towers without a ghost yet.
func waiting() -> Array[TowerRecord]:
	var found: Array[TowerRecord] = []
	for record: TowerRecord in _reserve.records():
		if not record.placed and not _plan.spots.has(label_of(record)):
			found.append(record)
	return found


## « Canon 1 » for an owned tower.
func label_of(record: TowerRecord) -> String:
	return TowerLabels.labels(_reserve.records(), _names).get(record.id, "")


## The planned towers on the field: [code]{label, kind, spot, radius, record}[/code], [code]record[/code]
## being [code]null[/code] for a purchase.
func ghosts() -> Array[Dictionary]:
	var records: Array[TowerRecord] = _reserve.records()
	var labels: Dictionary = TowerLabels.labels(records, _names)
	var found: Array[Dictionary] = []
	for record: TowerRecord in records:
		if _plan.spots.has(labels[record.id]):
			found.append(_ghost(labels[record.id], record.kind, record))
	for kind: String in _plan.buys:
		for k: int in int(_plan.buys[kind]):
			var label: String = TowerLabels.next_label(StringName(kind), records, k, _names)
			if _plan.spots.has(label):
				found.append(_ghost(label, StringName(kind), null))
	return found


## True when a tower of [param kind] may be ghosted at [param spot].
func is_spot_valid(spot: Vector2, kind: StringName) -> bool:
	var occupied: Array = []
	for ghost: Dictionary in ghosts():
		occupied.append([ghost["spot"], ghost["radius"]])
	return spot.is_finite() and _placement.call(spot, _stats.radius_of(kind), occupied)


## While the panel is open a click on the field only dismisses it.
func set_panel_open(open: bool) -> void:
	_panel_open = open


## A click on the field at [param spot]: opens the panel of a ghost, else ghosts the selection.
func click(spot: Vector2, screen_position: Vector2 = Vector2.ZERO) -> void:
	for ghost: Dictionary in ghosts():
		var reach: float = ghost["radius"]
		if spot.distance_squared_to(ghost["spot"]) <= reach * reach:
			ghost_clicked.emit(ghost["label"], screen_position)
			return
	if _panel_open:
		dismiss_requested.emit()
		return
	if _kind == &"" or not is_spot_valid(spot, _kind):
		return
	if _record != null:
		_plan.spots[label_of(_record)] = spot
		_select_next(_record.kind)
	else:
		var trial: TowerPlan = _clone()
		var count: int = int(trial.buys.get(String(_kind), 0))
		trial.buys[String(_kind)] = count + 1
		if not _affordable(trial):
			return
		trial.spots[TowerLabels.next_label(_kind, _reserve.records(), count, _names)] = spot
		_plan = trial
	_changed()


## What the panel of the ghost [param label] shows: [code]{title, rows}[/code], a row being
## [code]{text, action, disabled, short}[/code] (a text line when [code]action[/code] is empty).
## Empty when no ghost has that label.
func panel_model(label: String) -> Dictionary:
	var ghost: Dictionary = _ghost_named(label)
	if ghost.is_empty():
		return {}
	var rows: Array[Dictionary] = []
	var record: TowerRecord = ghost["record"]
	if record == null:
		rows.append(_row("Achat prévu — %d or" % (spent() - _cost(_without_buy(label)))))
		rows.append(_row("Ramasser", PICK_UP))
		return {"title": label, "rows": rows}
	var title: String = label
	if not record.legendary:
		var level: int = _projected_level(record)
		title += " — niveau %d" % record.level
		if level > record.level:
			title += " → %d" % level
		var branch: StringName = _projected_branch(record)
		if branch != &"":
			title += " · %s" % TowerUpgradePanel.branch_label(_stats, record.kind, branch)
		if level == 1:
			for choice: StringName in _stats.branch_ids(record.kind):
				rows.append(_up_row(TowerUpgradePanel.branch_label(_stats, record.kind, choice), record.id, choice))
		elif level < TowerRecord.MAX_LEVEL:
			rows.append(_up_row("Niveau 3", record.id, &""))
		elif not record.evolved:
			if _plan.evolves.has(record.id):
				rows.append(_row("Évolution prévue : %s" % _stats.def_of(record.kind).evolution_name(branch)))
			elif _data.get("evolvable", []).has(record.id):
				rows.append(_row("ÉVOLUER !", TowerPlan.EVOLVE_PREFIX + str(record.id)))
	_fusion_rows(record, rows)
	if _has_changes(record.id):
		rows.append(_row("Annuler les améliorations", CANCEL))
	rows.append(_row("Ramasser", PICK_UP))
	return {"title": title, "rows": rows}


## Does the [param action] of a row of [method panel_model] on the ghost [param label]. False when
## refused (not offered, or above the budget).
func act(label: String, action: String) -> bool:
	var offered := false
	for row: Dictionary in panel_model(label).get("rows", []):
		offered = offered or (row["action"] == action and action != "")
	if not offered:
		return false
	var record: TowerRecord = _ghost_named(label)["record"]
	if action == PICK_UP:
		if record == null:
			_plan = _without_buy(label)
		else:
			_plan.spots.erase(label)
			select_record(record)
	elif action == CANCEL:
		_cancel(record.id)
	elif action.begins_with(TowerPlan.UP_PREFIX):
		var trial: TowerPlan = _clone()
		trial.ups[action] = 1
		if not _affordable(trial):
			return false
		_plan = trial
	elif action.begins_with(TowerPlan.EVOLVE_PREFIX):
		_plan.evolves.append(record.id)
	else:
		_plan.fuses.append(action)
	_changed()
	return true


func _unhandled_input(event: InputEvent) -> void:
	if state != null and state.phase != GameState.Phase.BUILD:
		return
	var button := event as InputEventMouseButton
	if button == null or not button.pressed or button.button_index != MOUSE_BUTTON_LEFT:
		return
	get_viewport().set_input_as_handled()
	click(get_viewport().get_canvas_transform().affine_inverse() * button.position, button.position)


func _changed() -> void:
	plan_changed.emit(_plan)
	selection_changed.emit()


## The next owned tower of [param kind] waiting (any when empty), else buying that kind.
func _select_next(kind: StringName) -> void:
	_record = null
	for record: TowerRecord in waiting():
		if kind == &"" or record.kind == kind:
			_record = record
			_kind = record.kind
			return
	_kind = kind
	if not unlocked().has(_kind):
		_kind = unlocked()[0] if not unlocked().is_empty() else &""


func _cost(trial: TowerPlan) -> int:
	return trial.cost(_reserve, _data.get("cost_factor", 1.0), _data.get("upgrade_factor", 1.0))


## True when [param trial] is possible and within the budget; says so otherwise.
func _affordable(trial: TowerPlan) -> bool:
	var total: int = _cost(trial)
	if total > _budget:
		not_enough_gold.emit()
	return total >= 0 and total <= _budget


func _clone() -> TowerPlan:
	return TowerPlan.from_wire(_plan.to_wire())


## The plan without the purchase ghosted as [param label]: the later ones of its kind move down
## one number, as the k-th ghost is the k-th copy voted.
func _without_buy(label: String) -> TowerPlan:
	var trial: TowerPlan = _clone()
	var records: Array[TowerRecord] = _reserve.records()
	for kind: String in _plan.buys:
		var count: int = _plan.buys[kind]
		for k: int in count:
			if TowerLabels.next_label(StringName(kind), records, k, _names) != label:
				continue
			for later: int in range(k, count - 1):
				trial.spots[TowerLabels.next_label(StringName(kind), records, later, _names)] = \
						_plan.spots[TowerLabels.next_label(StringName(kind), records, later + 1, _names)]
			trial.spots.erase(TowerLabels.next_label(StringName(kind), records, count - 1, _names))
			if count == 1:
				trial.buys.erase(kind)
			else:
				trial.buys[kind] = count - 1
			return trial
	return trial


func _ghost(label: String, kind: StringName, record: TowerRecord) -> Dictionary:
	return {"label": label, "kind": kind, "spot": _plan.spots[label], "radius": _stats.radius_of(kind), "record": record}


func _ghost_named(label: String) -> Dictionary:
	for ghost: Dictionary in ghosts():
		if ghost["label"] == label:
			return ghost
	return {}


func _record_of(id: int) -> TowerRecord:
	for record: TowerRecord in _reserve.records():
		if record.id == id:
			return record
	return null


func _projected_level(record: TowerRecord) -> int:
	var level: int = record.level
	for article: String in _plan.ups:
		if TowerPlan.parse_up(article)["id"] == record.id:
			level += int(_plan.ups[article])
	return level


func _projected_branch(record: TowerRecord) -> StringName:
	for article: String in _plan.ups:
		var up: Dictionary = TowerPlan.parse_up(article)
		if up["id"] == record.id and up["branch"] != &"":
			return up["branch"]
	return record.branch


func _is_evolved(id: int) -> bool:
	var record: TowerRecord = _record_of(id)
	return record != null and (record.evolved or _plan.evolves.has(id))


func _fusion_rows(record: TowerRecord, rows: Array[Dictionary]) -> void:
	var labels: Dictionary = TowerLabels.labels(_reserve.records(), _names)
	var planned := false
	for article: String in _plan.fuses:
		var fuse: Dictionary = TowerPlan.parse_fuse(article)
		if fuse["a"] == record.id or fuse["b"] == record.id:
			var partner: int = fuse["b"] if fuse["a"] == record.id else fuse["a"]
			rows.append(_row("Fusion prévue avec %s → %s" % [labels[partner], _names.get(fuse["legendary"], fuse["legendary"])]))
			planned = true
	if planned or not _is_evolved(record.id):
		return
	var taken: Dictionary = {}  # Ids already in a planned fusion.
	for article: String in _plan.fuses:
		var fuse: Dictionary = TowerPlan.parse_fuse(article)
		taken[fuse["a"]] = true
		taken[fuse["b"]] = true
	for pair: Array in _data.get("fusion_pairs", []):
		if not pair.slice(0, 2).has(record.id):
			continue
		var partner: int = pair[1] if pair[0] == record.id else pair[0]
		if taken.has(partner) or not _is_evolved(partner):
			continue
		var legendary := StringName(pair[2])
		rows.append(_row("FUSIONNER avec %s → %s" % [labels[partner], _names.get(legendary, legendary)],
				TowerPlan.fuse_article(record.id, partner, legendary)))


func _has_changes(id: int) -> bool:
	var trial: TowerPlan = _clone()
	_strip(trial, id)
	return trial.to_wire() != _plan.to_wire()


func _cancel(id: int) -> void:
	_strip(_plan, id)


## Removes from [param target] the upgrades, evolution and fusions of the tower [param id].
static func _strip(target: TowerPlan, id: int) -> void:
	for article: String in target.ups.keys():
		if TowerPlan.parse_up(article)["id"] == id:
			target.ups.erase(article)
	target.evolves.erase(id)
	for article: String in target.fuses.duplicate():
		var fuse: Dictionary = TowerPlan.parse_fuse(article)
		if fuse["a"] == id or fuse["b"] == id:
			target.fuses.erase(article)


func _up_row(text: String, id: int, branch: StringName) -> Dictionary:
	var article: String = TowerPlan.up_article(id, branch)
	var trial: TowerPlan = _clone()
	trial.ups[article] = 1
	var total: int = _cost(trial)
	var short: bool = total > _budget
	return {"text": "%s — %d or" % [text, total - spent()], "action": article, "disabled": short or total < 0}


static func _row(text: String, action: String = "") -> Dictionary:
	return {"text": text, "action": action, "disabled": false}
