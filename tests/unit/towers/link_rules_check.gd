## Logic check for LinkRules (towers T2c, Task 2): links between neighbouring towers of
## different kinds, once per link type and per tower, the closest partner. Data built in
## memory (no file). Run with:
## godot --headless -s res://tests/unit/towers/link_rules_check.gd
## Prints "LINK_RULES OK" or "LINK_RULES FAIL: <reason>" then quits.
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const DISTANCE := 120.0
const NEAR := 100.0  # Within DISTANCE.
const FAR := 130.0  # Past DISTANCE.


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("LINK_RULES OK")
	else:
		print("LINK_RULES FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _run() -> String:
	var links: Array[Dictionary] = _links()
	# Cannon + mortar at 100 px: Barrage on both.
	var duo: Dictionary = LinkRules.compute(_placed([[1, &"cannon", 0.0, 0.0], [2, &"mortar", NEAR, 0.0]]), links, DISTANCE)
	if _ids(duo, 1) != "barrage" or _ids(duo, 2) != "barrage":
		return "cannon + mortar at 100 px give Barrage to both (got %s)" % duo
	if _partner(duo, 1, "barrage") != 2 or _partner(duo, 2, "barrage") != 1:
		return "the Barrage partners are each other"
	var duo_pairs: Array[Vector2i] = LinkRules.pairs(duo)
	if duo_pairs.size() != 1 or duo_pairs[0] != Vector2i(1, 2):
		return "one pair to draw (got %s)" % [LinkRules.pairs(duo)]
	# At 130 px: nothing.
	var apart: Dictionary = LinkRules.compute(_placed([[1, &"cannon", 0.0, 0.0], [2, &"mortar", FAR, 0.0]]), links, DISTANCE)
	if not _ids(apart, 1).is_empty() or not _ids(apart, 2).is_empty():
		return "cannon + mortar at 130 px give nothing (got %s)" % apart
	if not LinkRules.pairs(apart).is_empty():
		return "no pair to draw at 130 px"
	# Two cannons: nothing.
	var same: Dictionary = LinkRules.compute(_placed([[1, &"cannon", 0.0, 0.0], [2, &"cannon", NEAR, 0.0]]), links, DISTANCE)
	if not _ids(same, 1).is_empty() or not _ids(same, 2).is_empty():
		return "two cannons give nothing (got %s)" % same
	# A cannon between two mortars: one Barrage on the cannon, the closest mortar.
	var between: Dictionary = LinkRules.compute(_placed([[1, &"mortar", -NEAR, 0.0], [2, &"cannon", 0.0, 0.0], [3, &"mortar", 90.0, 0.0]]), links, DISTANCE)
	if _ids(between, 2) != "barrage" or _partner(between, 2, "barrage") != 3:
		return "the cannon between two mortars has one Barrage, with the closest (got %s)" % [between.get(2)]
	if _ids(between, 1) != "barrage" or _ids(between, 3) != "barrage":
		return "each mortar has one Barrage (got %s)" % between
	if _partner(between, 1, "barrage") != 2 or _partner(between, 3, "barrage") != 2:
		return "each mortar's partner is the cannon"
	# The two mortars are 190 px apart and the same kind anyway: no link between them.
	if LinkRules.pairs(between).size() != 2:
		return "two pairs to draw around the cannon (got %s)" % [LinkRules.pairs(between)]
	# Amplifier + Tesla: Résonance on both sides.
	var amp: Dictionary = LinkRules.compute(_placed([[1, &"amplifier", 0.0, 0.0], [2, &"tesla", 0.0, NEAR]]), links, DISTANCE)
	if _ids(amp, 1) != "resonance" or _ids(amp, 2) != "resonance":
		return "amplifier + Tesla give Résonance to both (got %s)" % amp
	# Two amplifiers: no Résonance (same kind).
	var two_amps: Dictionary = LinkRules.compute(_placed([[1, &"amplifier", 0.0, 0.0], [2, &"amplifier", NEAR, 0.0]]), links, DISTANCE)
	if not _ids(two_amps, 1).is_empty():
		return "two amplifiers give nothing (got %s)" % two_amps
	# Triangle cannon / Tesla / mortar, all within 100 px.
	var triangle: Dictionary = LinkRules.compute(_placed([[1, &"cannon", 0.0, 0.0], [2, &"tesla", NEAR, 0.0], [3, &"mortar", 50.0, 80.0]]), links, DISTANCE)
	if _ids(triangle, 1) != "obus_charges,barrage":
		return "triangle: the cannon has Obus chargés and Barrage (got %s)" % [_ids(triangle, 1)]
	if _ids(triangle, 2) != "obus_charges":
		return "triangle: the Tesla has Obus chargés (got %s)" % [_ids(triangle, 2)]
	if _ids(triangle, 3) != "barrage":
		return "triangle: the mortar has Barrage (got %s)" % [_ids(triangle, 3)]
	# The placement preview: a ghost (id -1) next to a mortar would form Barrage.
	var ghost: Array[Dictionary] = LinkRules.links_for({"id": -1, "kind": &"cannon", "position": Vector2(NEAR, 0.0)}, _placed([[1, &"mortar", 0.0, 0.0]]), links, DISTANCE)
	if ghost.size() != 1 or String((ghost[0]["link"] as Dictionary)["id"]) != "barrage" or int(ghost[0]["partner"]) != 1:
		return "a ghost cannon next to a mortar previews Barrage (got %s)" % [ghost]
	return ""


## The link ids of tower [param id] in [param by_tower], in order, joined by commas
## ("" for none).
func _ids(by_tower: Dictionary, id: int) -> String:
	var ids: PackedStringArray = []
	if not by_tower.has(id):
		return ""
	var entries: Array[Dictionary] = by_tower[id]
	for entry: Dictionary in entries:
		ids.append(String((entry["link"] as Dictionary)["id"]))
	return ",".join(ids)


## The partner id of tower [param id] for link [param link_id], or 0.
func _partner(by_tower: Dictionary, id: int, link_id: String) -> int:
	if not by_tower.has(id):
		return 0
	var entries: Array[Dictionary] = by_tower[id]
	for entry: Dictionary in entries:
		if String((entry["link"] as Dictionary)["id"]) == link_id:
			return int(entry["partner"])
	return 0


## Placed towers from rows [code][id, kind, x, y][/code].
func _placed(rows: Array) -> Array[Dictionary]:
	var placed: Array[Dictionary] = []
	for row: Array in rows:
		placed.append({"id": int(row[0]), "kind": row[1], "position": Vector2(float(row[2]), float(row[3]))})
	return placed


## The eight link pairs of the plan (values not needed by the rule).
func _links() -> Array[Dictionary]:
	var links: Array[Dictionary] = []
	var pairs: Array = [
		["vapeur", "flamethrower", "frost"],
		["supraconducteur", "tesla", "frost"],
		["bombe_incendiaire", "mortar", "flamethrower"],
		["obus_charges", "cannon", "tesla"],
		["grele", "mortar", "frost"],
		["barrage", "cannon", "mortar"],
		["plasma", "tesla", "flamethrower"],
		["resonance", "amplifier", "*"],
	]
	for pair: Array in pairs:
		links.append({"id": pair[0], "towers": [pair[1], pair[2]]})
	return links
