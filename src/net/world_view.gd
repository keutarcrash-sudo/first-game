class_name WorldView
extends Node2D
## Monde affiché chez l'invité : crée, déplace et retire des vues (ennemis, héros des
## autres joueurs, pièces, tours, zones annoncées) d'après les instantanés et les
## événements de l'hôte. Affichage seul : ni jeu, ni collision, ni dégâts.
## L'affichage a [constant DELAY_MS] de retard et interpole, sur l'horloge [code]t[/code] de
## l'hôte (décalage = minimum glissant de « reçu − t » sur 2 s, donc une rafale reçue d'un coup ne
## fausse rien), entre les deux instantanés qui encadrent cet instant. Le temps vient toujours des arguments (testable).

## Émis quand l'hôte annonce un nouveau chemin des ennemis.
signal path_changed(points: PackedVector2Array)

## Retard d'affichage en millisecondes.
const DELAY_MS := 100
## Nombre d'instantanés de suite sans un ennemi avant de le retirer.
const MISSES_TO_REMOVE := 3
## Instantanés gardés pour l'interpolation.
const MAX_SNAPSHOTS := 8
## Fenêtre (ms) du minimum glissant de « reçu − t » qui donne le décalage avec l'horloge de l'hôte.
const OFFSET_WINDOW_MS := 2000
## Couleur des liens entre tours chez l'invité (l'hôte n'envoie que les paires d'identifiants).
const LINK_COLOR := Color(0.4, 0.9, 1.0)
## Hauteur d'affichage par défaut (pixels) quand elle n'est pas donnée avec la feuille.
const DEFAULT_HEIGHT := 64.0

var _visuals: VisualStats
var _enemy_sheets: Dictionary = {}
var _hero_sheets: Dictionary = {}
var _tower_sheets: Dictionary = {}
var _local_peer_id: int = 0
var _player_names: Dictionary = {}  # peer_id -> pseudo
var _player_colors: Dictionary = {}  # peer_id -> couleur d'équipe (rang parmi les pairs triés)
var _crystal: Node2D

## Instantanés reçus : [received_ms, WorldSnapshot, enemy_rows (id -> row), hero_rows (peer -> row)].
var _snaps: Array = []
var _last_t: int = -1
var _offsets: Array = []  # [received_ms, received_ms - t] sur les dernières OFFSET_WINDOW_MS ms.
var _clock_offset: int = 0  # Minimum glissant de reçu - t : l'horloge de l'hôte vue d'ici.
var _now_ms: int = 0
var _enemies: Dictionary = {}  # id -> EnemyView
var _enemy_misses: Dictionary = {}  # id -> instantanés de suite sans lui
var _heroes: Dictionary = {}  # peer_id -> HeroView
var _hero_misses: Dictionary = {}
var _coins: Dictionary = {}  # id -> CoinView
var _towers: Dictionary = {}  # id -> TowerView
var _zones: Dictionary = {}  # id -> ZoneView
var _link_pairs: Array = []  # [id, id] pairs of the last links_set.
var _link_lines: LinkLines


## Donne les dépendances d'affichage. Les feuilles sont des dictionnaires :
## [param enemy_sheets] type_id (int) -> SpriteSheet, [param hero_sheets] peer_id (int)
## ou "default" -> SpriteSheet, [param tower_sheets] id de tour -> SpriteSheet. Une valeur
## peut aussi être un Dictionary {"sheet": SpriteSheet, "height": float, "def": TowerDef}
## pour fixer la hauteur (et donner le modèle, dont le comportement dessine les éclairs,
## flammes... de la tour). Une feuille absente donne une forme de remplacement. [param local_peer_id] :
## le héros de ce pair n'a pas de vue (il est simulé localement).
## [param players] ([code]{peer_id, name}[/code]) nomme les héros ; [param team_colors] donne la couleur
## de chaque rang (pairs triés par numéro, l'hôte d'abord).
func setup(visuals: VisualStats, enemy_sheets: Dictionary, hero_sheets: Dictionary, tower_sheets: Dictionary, local_peer_id: int, players: Array[Dictionary] = [], team_colors: PackedColorArray = PackedColorArray()) -> void:
	_visuals = visuals
	_enemy_sheets = enemy_sheets
	_hero_sheets = hero_sheets
	_tower_sheets = tower_sheets
	_local_peer_id = local_peer_id
	var colors: PackedColorArray = team_colors if not team_colors.is_empty() else NetConfig.default_team_colors()
	var peers: Array[int] = []
	for player: Dictionary in players:
		peers.append(int(player["peer_id"]))
	peers.sort()
	for player: Dictionary in players:
		var peer: int = int(player["peer_id"])
		_player_names[peer] = str(player.get("name", ""))
		_player_colors[peer] = colors[clampi(peers.find(peer), 0, colors.size() - 1)]


## Donne le nœud du cristal : sa position est interpolée comme celle des ennemis (ses PV ne
## sont pas gérés ici). Sans lui, le cristal n'est pas déplacé.
func set_crystal(crystal: Node2D) -> void:
	_crystal = crystal


## Oublie les pièces, les tours et les zones affichées (l'invité va les redemander à l'hôte après
## une coupure).
func clear_world() -> void:
	for views: Dictionary in [_coins, _towers, _zones]:
		for id: int in views.keys():
			_remove_from(views, id)
	_link_pairs = []
	_refresh_links()


## Oublie les instantanés reçus : l'interpolation repart du prochain (après une longue coupure,
## les anciens ne représentent plus rien).
func reset_timeline() -> void:
	_snaps.clear()
	_offsets.clear()


## Reçoit un instantané de l'hôte, arrivé à [param received_ms]. Un instantané plus
## ancien (ou égal) au dernier reçu est ignoré.
func push_snapshot(snapshot: WorldSnapshot, received_ms: int) -> void:
	if snapshot == null or snapshot.t <= _last_t:
		return
	_last_t = snapshot.t
	_track_offset(received_ms, received_ms - snapshot.t)
	var enemy_rows: Dictionary = {}
	for row: Array in snapshot.enemies:
		enemy_rows[int(row[0])] = row
	var hero_rows: Dictionary = {}
	for row: Array in snapshot.heroes:
		hero_rows[int(row[0])] = row
	_snaps.append([received_ms, snapshot, enemy_rows, hero_rows])
	while _snaps.size() > MAX_SNAPSHOTS:
		_snaps.pop_front()
	_sync_enemies(enemy_rows)
	_sync_heroes(hero_rows)
	render_at(maxi(_now_ms, received_ms))


## Dessine le monde tel qu'il était à [param now_ms] moins le retard d'affichage.
func render_at(now_ms: int) -> void:
	_now_ms = now_ms
	if _snaps.is_empty():
		return
	var target: int = now_ms - _clock_offset - DELAY_MS  # Instant de l'hôte à afficher.
	var older: Array = _snaps[0]
	var newer: Array = _snaps[_snaps.size() - 1]
	for i: int in range(_snaps.size() - 1):
		var a: Array = _snaps[i]
		var b: Array = _snaps[i + 1]
		if target >= _host_t(a) and target <= _host_t(b):
			older = a
			newer = b
			break
	var span: int = _host_t(newer) - _host_t(older)
	var w: float = 0.0
	if older != newer and span > 0:
		w = clampf(float(target - _host_t(older)) / float(span), 0.0, 1.0)
	elif target >= _host_t(newer):
		older = newer
	for id: int in _enemies:
		var view: EnemyView = _enemies[id]
		var row_a: Array = _row_for(older, newer, 2, id, true)
		var row_b: Array = _row_for(older, newer, 2, id, false)
		if row_a.is_empty() or row_b.is_empty():
			continue
		var pa := Vector2(float(row_a[2]), float(row_a[3]))
		var pb := Vector2(float(row_b[2]), float(row_b[3]))
		var latest: Array = row_b if w >= 0.5 else row_a
		view.show_state(pa.lerp(pb, w), float(latest[4]), int(latest[5]))
	for peer: int in _heroes:
		var hview: HeroView = _heroes[peer]
		var ha: Array = _row_for(older, newer, 3, peer, true)
		var hb: Array = _row_for(older, newer, 3, peer, false)
		if ha.is_empty() or hb.is_empty():
			continue
		var hpa := Vector2(float(ha[1]), float(ha[2]))
		var hpb := Vector2(float(hb[1]), float(hb[2]))
		var pos: Vector2 = hpa.lerp(hpb, w)
		var aim := Vector2(float(hb[3]), float(hb[4]))
		hview.show_state(pos, aim - pos, int(hb[7]), float(hb[5]), float(hb[6]))
	if is_instance_valid(_crystal):
		var ca: Array = (older[1] as WorldSnapshot).crystal
		var cb: Array = (newer[1] as WorldSnapshot).crystal
		if ca.size() >= 2 and cb.size() >= 2:
			_crystal.global_position = Vector2(float(ca[0]), float(ca[1])).lerp(Vector2(float(cb[0]), float(cb[1])), w)
	for id: int in _zones.keys():
		var zone: ZoneView = _zones[id]
		if zone.follow_id != 0 and _enemies.has(zone.follow_id):
			zone.position = (_enemies[zone.follow_id] as EnemyView).position
		zone.tick(now_ms)


## Applique un événement fiable de l'hôte. Arguments attendus par nom :
## coin_dropped(id, x, y, amount), coin_gone(id), tower_placed(id, def_id, x, y, level),
## tower_changed(id, level, hp_ratio, wrecked), tower_removed(id),
## zone_started(id, x, y, radius, duration, follow_enemy_id[, elapsed_seconds]), zone_ended(id),
## world_reset() (efface pièces, tours et zones avant que l'hôte les renvoie),
## path_set(points: PackedVector2Array). Les autres noms (shot, run_ended...) sont ignorés ici.
func on_event(event_name: StringName, args: Array) -> void:
	match event_name:
		&"coin_dropped":
			if args.size() >= 4:
				_add_coin(int(args[0]), Vector2(float(args[1]), float(args[2])), int(args[3]))
		&"coin_gone":
			if args.size() >= 1:
				_remove_from(_coins, int(args[0]))
		&"tower_placed":
			if args.size() >= 5:
				_add_tower(int(args[0]), str(args[1]), Vector2(float(args[2]), float(args[3])), int(args[4]))
		&"tower_changed":
			if args.size() >= 4 and _towers.has(int(args[0])):
				(_towers[int(args[0])] as TowerView).show_state(int(args[1]), float(args[2]), bool(args[3]))
		&"tower_removed":
			if args.size() >= 1:
				_remove_from(_towers, int(args[0]))
				_refresh_links()
		&"links_set":
			if args.size() >= 1 and args[0] is Array:
				_link_pairs = args[0]
				_refresh_links()
		&"zone_started":
			if args.size() >= 6:
				_add_zone(int(args[0]), Vector2(float(args[1]), float(args[2])), float(args[3]), float(args[4]), int(args[5]), float(args[6]) if args.size() >= 7 else 0.0)
		&"world_reset":
			clear_world()
		&"zone_ended":
			if args.size() >= 1:
				_remove_from(_zones, int(args[0]))
		&"path_set":
			if args.size() >= 1 and args[0] is PackedVector2Array:
				path_changed.emit(args[0])


## Ce que la tour [param id] dessine sur sa toile (éclair, flammes...), reçu sur le canal des
## effets. Une tour inconnue est ignorée.
func on_tower_fx(id: int, state: Array) -> void:
	if _towers.has(id):
		(_towers[id] as TowerView).apply_fx(state)


## Le [NameTag] du héros du pair [param peer_id], ou null (pas de vue, pas de pseudo).
func hero_tag(peer_id: int) -> NameTag:
	if not _heroes.has(peer_id):
		return null
	return (_heroes[peer_id] as HeroView).name_tag()


## Vrai quand l'ennemi [param id] est affiché avec l'anneau de désignation.
func enemy_designated(id: int) -> bool:
	return _enemies.has(id) and (_enemies[id] as EnemyView).is_designated()


## L'id de l'ennemi affiché dont le corps (plus [param margin]) contient [param point] (monde) et dont
## le centre est le plus proche ; 0 s'il n'y en a pas.
func enemy_id_at(point: Vector2, margin: float) -> int:
	var best_id: int = 0
	var best_sq: float = INF
	for id: int in _enemies:
		var view: EnemyView = _enemies[id]
		var distance_sq: float = point.distance_squared_to(view.position)
		var reach: float = view.body_radius() + margin
		if distance_sq <= reach * reach and distance_sq < best_sq:
			best_sq = distance_sq
			best_id = id
	return best_id


## Vrai quand l'ennemi [param id] est affiché.
func has_enemy(id: int) -> bool:
	return _enemies.has(id)


## Position (monde) du dessus de la tête de l'ennemi [param id] ; zéro s'il est inconnu.
func enemy_head(id: int) -> Vector2:
	if not _enemies.has(id):
		return Vector2.ZERO
	var view: EnemyView = _enemies[id]
	return view.position - Vector2(0.0, view.body_radius())


## Joue la pose « touché » de l'ennemi [param id] ; faux s'il est inconnu.
func play_enemy_hit(id: int) -> bool:
	if not _enemies.has(id):
		return false
	(_enemies[id] as EnemyView).play_hit()
	return true


## Retire tout de suite la vue de l'ennemi [param id] (sans attendre les instantanés manquants).
func remove_enemy(id: int) -> void:
	_remove_from(_enemies, id)
	_enemy_misses.erase(id)


## Joue l'animation de mort du type [param type_id] en [param at], tournée vers [param facing]
## (radians) : un [DeathEffect] qui se libère seul. Retourne null sans feuille ni animation de mort.
func spawn_death(type_id: int, at: Vector2, facing: float) -> DeathEffect:
	var entry: Array = _sheet_and_height(_enemy_sheets.get(type_id))
	var sheet: SpriteSheet = entry[0]
	if sheet == null or not sheet.has_animation(&"death"):
		return null
	var effect := DeathEffect.new()
	effect.setup(sheet, entry[1], facing)
	add_child(effect)
	effect.position = at
	return effect


## Nombre de liens dessinés entre tours.
func link_count() -> int:
	return _link_lines.segment_count() if _link_lines != null else 0


## Nombre de vues : heroes (autres joueurs), enemies, coins, towers, zones.
func counts() -> Dictionary:
	return {
		"heroes": _heroes.size(),
		"enemies": _enemies.size(),
		"coins": _coins.size(),
		"towers": _towers.size(),
		"zones": _zones.size(),
	}


## Position affichée de l'ennemi [param id] (Vector2.ZERO s'il n'a pas de vue).
func enemy_position(id: int) -> Vector2:
	if not _enemies.has(id):
		return Vector2.ZERO
	return (_enemies[id] as EnemyView).position


## Dernier instantané reçu, ou null (cristal et état de la partie pour le HUD).
func latest() -> WorldSnapshot:
	if _snaps.is_empty():
		return null
	return _snaps[_snaps.size() - 1][1]


## Horloge de l'hôte (t) d'une entrée de [member _snaps].
func _host_t(entry: Array) -> int:
	return (entry[1] as WorldSnapshot).t


## Retient « reçu − t » et recalcule le minimum sur la fenêtre.
func _track_offset(received_ms: int, offset: int) -> void:
	_offsets.append([received_ms, offset])
	while _offsets.size() > 1 and received_ms - int(_offsets[0][0]) > OFFSET_WINDOW_MS:
		_offsets.pop_front()
	var low: int = offset
	for entry: Array in _offsets:
		low = mini(low, int(entry[1]))
	_clock_offset = low


func _process(_delta: float) -> void:
	render_at(Time.get_ticks_msec())


## Ligne de [param id] (colonne [param slot] des instantanés : 2 ennemis, 3 héros) dans
## l'instantané voulu ; retombe sur l'autre borne, puis sur la dernière ligne connue.
func _row_for(older: Array, newer: Array, slot: int, id: int, want_old: bool) -> Array:
	var first: Dictionary = (older if want_old else newer)[slot]
	var second: Dictionary = (newer if want_old else older)[slot]
	if first.has(id):
		return first[id]
	if second.has(id):
		return second[id]
	for i: int in range(_snaps.size() - 1, -1, -1):
		var rows: Dictionary = _snaps[i][slot]
		if rows.has(id):
			return rows[id]
	return []


func _sync_enemies(rows: Dictionary) -> void:
	for id: int in rows:
		_enemy_misses[id] = 0
		if not _enemies.has(id):
			var row: Array = rows[id]
			var view := EnemyView.new()
			var entry: Array = _sheet_and_height(_enemy_sheets.get(int(row[1])))
			view.setup(entry[0], entry[1])
			view.show_state(Vector2(float(row[2]), float(row[3])), float(row[4]), int(row[5]))
			add_child(view)
			_enemies[id] = view
	for id: int in _enemies.keys():
		if rows.has(id):
			continue
		_enemy_misses[id] = int(_enemy_misses.get(id, 0)) + 1
		if _enemy_misses[id] >= MISSES_TO_REMOVE:
			_remove_from(_enemies, id)
			_enemy_misses.erase(id)


func _sync_heroes(rows: Dictionary) -> void:
	for peer: int in rows:
		if peer == _local_peer_id:
			continue
		_hero_misses[peer] = 0
		if not _heroes.has(peer):
			var view := HeroView.new()
			var raw: Variant = _hero_sheets.get(peer, _hero_sheets.get("default"))
			var entry: Array = _sheet_and_height(raw, _visuals.height("hero") if _visuals != null else DEFAULT_HEIGHT)
			view.setup(entry[0], entry[1])
			if _player_names.has(peer):
				view.set_identity(str(_player_names[peer]), _player_colors[peer])
			add_child(view)
			_heroes[peer] = view
	for peer: int in _heroes.keys():
		if rows.has(peer):
			continue
		_hero_misses[peer] = int(_hero_misses.get(peer, 0)) + 1
		if _hero_misses[peer] >= MISSES_TO_REMOVE:
			_remove_from(_heroes, peer)
			_hero_misses.erase(peer)


func _add_coin(id: int, at: Vector2, amount: int) -> void:
	_remove_from(_coins, id)
	var view := CoinView.new()
	view.amount = amount
	view.position = at
	add_child(view)
	_coins[id] = view


func _add_tower(id: int, def_id: String, at: Vector2, level: int) -> void:
	_remove_from(_towers, id)
	var view := TowerView.new()
	view.def_id = def_id
	var raw: Variant = _tower_sheets.get(def_id, _tower_sheets.get(StringName(def_id)))
	var entry: Array = _sheet_and_height(raw)
	view.setup(entry[0], entry[1])
	view.position = at
	if raw is Dictionary and (raw as Dictionary).get("def") is TowerDef:
		view.set_behaviour((raw as Dictionary)["def"] as TowerDef, level)
	view.show_state(level, 1.0, false)
	add_child(view)
	_towers[id] = view
	_refresh_links()


func _add_zone(id: int, at: Vector2, radius: float, duration: float, follow_id: int, elapsed: float = 0.0) -> void:
	_remove_from(_zones, id)
	var view := ZoneView.new()
	view.setup(radius, duration, elapsed)
	view.expired.connect(func() -> void: _zones.erase(id))
	view.follow_id = follow_id
	view.position = at
	add_child(view)
	_zones[id] = view


func _remove_from(views: Dictionary, id: int) -> void:
	if views.has(id):
		(views[id] as Node).queue_free()
		views.erase(id)


## [feuille ou null, hauteur] d'une valeur de dictionnaire de feuilles.
func _sheet_and_height(raw: Variant, default_height: float = DEFAULT_HEIGHT) -> Array:
	if raw is SpriteSheet:
		return [raw, default_height]
	if raw is Dictionary:
		var dict: Dictionary = raw
		var sheet: Variant = dict.get("sheet")
		return [sheet if sheet is SpriteSheet else null, float(dict.get("height", default_height))]
	return [null, default_height]


## Redessine les liens entre tours d'après [member _link_pairs] et les tours affichées.
func _refresh_links() -> void:
	if _link_lines == null:
		_link_lines = LinkLines.new()
		add_child(_link_lines)
		move_child(_link_lines, 0)  # Sous les tours.
	var segments: Array[Dictionary] = []
	for pair: Variant in _link_pairs:
		if not (pair is Array) or (pair as Array).size() < 2:
			continue
		var a: int = int(pair[0])
		var b: int = int(pair[1])
		if _towers.has(a) and _towers.has(b):
			segments.append({"from": (_towers[a] as TowerView).position, "to": (_towers[b] as TowerView).position, "color": LINK_COLOR})
	var no_labels: Array[Dictionary] = []
	_link_lines.show_links(segments, no_labels)
