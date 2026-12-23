class_name WorldSnapshot
extends RefCounted
## Instantané du monde envoyé par l'hôte aux invités (20 fois par seconde).
## Format réseau : [t, heroes, enemies, crystal, state] avec
##  - heroes : [[peer_id, x, y, aim_x, aim_y, hp, max_hp, anim], ...]
##  - enemies : [[id, type_id, x, y, hp_ratio, flags], ...]
##  - crystal : [x, y, hp, max_hp]
##  - state : [phase, wave_number, gold, countdown, waves_completed] (countdown : secondes restantes,
##    -1 sans compte à rebours ; une ligne à 3 ou 4 valeurs est acceptée)

const FLAG_BURNING: int = 1
const FLAG_WET: int = 2
const FLAG_FROZEN: int = 4
const FLAG_MARKED: int = 8
const FLAG_DESIGNATED: int = 16

const HERO_FIELDS: int = 8
const ENEMY_FIELDS: int = 6
const CRYSTAL_FIELDS: int = 4
const STATE_FIELDS: int = 5
const STATE_MIN_FIELDS: int = 3  # Sans le compte à rebours.
const TOP_FIELDS: int = 5

## Horodatage de l'hôte, en millisecondes.
var t: int = 0
## Héros : [peer_id, x, y, aim_x, aim_y, hp, max_hp, anim].
var heroes: Array = []
## Ennemis : [id, type_id, x, y, hp_ratio, flags].
var enemies: Array = []
## Cristal : [x, y, hp, max_hp].
var crystal: Array = []
## État : [phase, wave_number, gold, countdown, waves_completed] (la dernière absente d'un ancien hôte).
var state: Array = []


## Calcule le champ `flags` d'un ennemi.
static func flags_for(burning: bool, wet: bool, frozen: bool, marked: bool, designated: bool) -> int:
	var flags: int = 0
	if burning:
		flags |= FLAG_BURNING
	if wet:
		flags |= FLAG_WET
	if frozen:
		flags |= FLAG_FROZEN
	if marked:
		flags |= FLAG_MARKED
	if designated:
		flags |= FLAG_DESIGNATED
	return flags


## Sérialise en tableau envoyable par RPC.
func to_wire() -> Array:
	return [t, heroes.duplicate(true), enemies.duplicate(true), crystal.duplicate(), state.duplicate()]


## Reconstruit un instantané ; retourne null si les données sont mal formées.
static func from_wire(data: Variant) -> WorldSnapshot:
	if typeof(data) != TYPE_ARRAY:
		return null
	var arr: Array = data
	if arr.size() != TOP_FIELDS:
		return null
	if not _is_num(arr[0]):
		return null
	for i: int in range(1, TOP_FIELDS):
		if typeof(arr[i]) != TYPE_ARRAY:
			return null
	var snap := WorldSnapshot.new()
	snap.t = int(arr[0])
	# Indices des champs entiers pour chaque ligne.
	var h: Variant = _clean_rows(arr[1], HERO_FIELDS, [0, 7])
	var e: Variant = _clean_rows(arr[2], ENEMY_FIELDS, [0, 1, 5])
	var c: Variant = _clean_row(arr[3], CRYSTAL_FIELDS, [])
	var s: Variant = _clean_state(arr[4])
	if h == null or e == null or c == null or s == null:
		return null
	snap.heroes = h
	snap.enemies = e
	snap.crystal = c
	snap.state = s
	return snap


# La ligne d'état : 3 à 5 valeurs ; le compte à rebours absent, non entier ou abîmé vaut -1.
static func _clean_state(row: Variant) -> Variant:
	if typeof(row) != TYPE_ARRAY:
		return null
	var src: Array = row
	if src.size() < STATE_MIN_FIELDS or src.size() > STATE_FIELDS:
		return null
	var out: Variant = _clean_row(src.slice(0, STATE_MIN_FIELDS), STATE_MIN_FIELDS, [0, 1, 2])
	if out == null:
		return null
	var countdown := -1
	if src.size() > STATE_MIN_FIELDS and typeof(src[3]) == TYPE_INT:
		countdown = maxi(int(src[3]), -1)
	(out as Array).append(countdown)
	if src.size() == STATE_FIELDS and typeof(src[4]) == TYPE_INT:
		(out as Array).append(maxi(int(src[4]), 0))
	return out


static func _is_num(v: Variant) -> bool:
	return typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT


static func _clean_row(row: Variant, size: int, int_fields: Array) -> Variant:
	if typeof(row) != TYPE_ARRAY:
		return null
	var src: Array = row
	if src.size() != size:
		return null
	var out: Array = []
	for i: int in size:
		if not _is_num(src[i]):
			return null
		if int_fields.has(i):
			out.append(int(src[i]))
		else:
			out.append(float(src[i]))
	return out


static func _clean_rows(rows: Variant, size: int, int_fields: Array) -> Variant:
	if typeof(rows) != TYPE_ARRAY:
		return null
	var out: Array = []
	for row: Variant in rows:
		var clean: Variant = _clean_row(row, size, int_fields)
		if clean == null:
			return null
		out.append(clean)
	return out
