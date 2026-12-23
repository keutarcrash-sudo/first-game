## Contrôle de WorldView avec des instantanés fabriqués, sans réseau ni temps réel. Lancer :
## godot --headless -s res://tests/unit/net/world_view_check.gd
## Affiche "WORLD VIEW OK" ou "WORLD VIEW FAIL: <cas>" puis quitte (code 1 en cas d'échec).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const LOCAL_PEER := 2
const OTHER_PEER := 3


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("WORLD VIEW OK")
	else:
		print("WORLD VIEW FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _snap(t: int, enemies: Array, heroes: Array = []) -> WorldSnapshot:
	var s := WorldSnapshot.new()
	s.t = t
	s.heroes = heroes
	s.enemies = enemies
	s.crystal = [0.0, 0.0, 100.0, 100.0]
	s.state = [1, 1, 0]
	return s


func _snap_crystal(t: int, x: float, y: float) -> WorldSnapshot:
	var s: WorldSnapshot = _snap(t, [])
	s.crystal = [x, y, 100.0, 100.0]
	return s


func _make() -> WorldView:
	var view := WorldView.new()
	root.add_child(view)
	view.setup(null, {}, {}, {}, LOCAL_PEER)
	return view


func _run() -> String:
	var view: WorldView = _make()
	# Un ennemi apparaît au 1er instantané.
	view.push_snapshot(_snap(1000, [[7, 0, 0.0, 0.0, 1.0, 0]]), 5000)
	view.render_at(5100)
	if view.counts()["enemies"] != 1:
		return "enemy appears"
	view.push_snapshot(_snap(1050, [[7, 0, 100.0, 40.0, 1.0, 0]]), 5050)
	view.render_at(5075 + 50)  # cible = 5025 : à mi-chemin
	var pos: Vector2 = view.enemy_position(7)
	if not pos.is_equal_approx(Vector2(50.0, 20.0)):
		return "interpolated position %s" % pos
	view.render_at(5050 + 100)
	if not view.enemy_position(7).is_equal_approx(Vector2(100.0, 40.0)):
		return "reaches last snapshot"
	view.render_at(9000)
	if not view.enemy_position(7).is_equal_approx(Vector2(100.0, 40.0)):
		return "no extrapolation"
	# Un instantané plus ancien que le dernier est ignoré.
	view.push_snapshot(_snap(900, [[7, 0, 999.0, 999.0, 1.0, 0]]), 5060)
	view.render_at(9000)
	if not view.enemy_position(7).is_equal_approx(Vector2(100.0, 40.0)):
		return "old snapshot ignored"
	# Mouvement non linéaire avec une grande différence d'horloge : on interpole entre les
	# instantanés voisins de l'instant de l'hôte, pas sur tout le tampon.
	var curve: WorldView = _make()
	curve.push_snapshot(_snap(0, [[7, 0, 0.0, 0.0, 1.0, 0]]), 10000)
	curve.push_snapshot(_snap(50, [[7, 0, 100.0, 0.0, 1.0, 0]]), 10050)
	curve.push_snapshot(_snap(100, [[7, 0, 100.0, 0.0, 1.0, 0]]), 10100)
	curve.push_snapshot(_snap(150, [[7, 0, 100.0, 0.0, 1.0, 0]]), 10150)
	curve.render_at(10200)  # Instant de l'hôte : 10200 - 10000 - 100 = 100.
	if not curve.enemy_position(7).is_equal_approx(Vector2(100.0, 0.0)):
		return "non-linear motion on the host clock: %s" % curve.enemy_position(7)
	curve.render_at(10125)  # Instant de l'hôte 25 : à mi-chemin du premier segment.
	if not curve.enemy_position(7).is_equal_approx(Vector2(50.0, 0.0)):
		return "first segment on the host clock: %s" % curve.enemy_position(7)
	curve.queue_free()
	# Absent de 3 instantanés de suite : retiré.
	view.push_snapshot(_snap(1100, []), 5100)
	view.push_snapshot(_snap(1150, []), 5150)
	if view.counts()["enemies"] != 1:
		return "enemy kept after 2 misses"
	view.push_snapshot(_snap(1200, []), 5200)
	if view.counts()["enemies"] != 0:
		return "enemy removed after 3 misses"
	# Un retardataire qui revient avant 3 absences reste.
	view.push_snapshot(_snap(1250, [[8, 1, 0.0, 0.0, 0.5, 1]]), 5250)
	view.push_snapshot(_snap(1300, []), 5300)
	view.push_snapshot(_snap(1350, [[8, 1, 0.0, 0.0, 0.5, 1]]), 5350)
	view.push_snapshot(_snap(1400, []), 5400)
	view.push_snapshot(_snap(1450, []), 5450)
	if view.counts()["enemies"] != 1:
		return "misses reset when seen again"
	# Héros : le local n'a pas de vue.
	var heroes: Array = [
		[LOCAL_PEER, 10.0, 10.0, 1.0, 0.0, 50.0, 100.0, 0],
		[OTHER_PEER, 20.0, 20.0, 1.0, 0.0, 50.0, 100.0, 1],
	]
	view.push_snapshot(_snap(1500, [], heroes), 5500)
	if view.counts()["heroes"] != 1:
		return "local hero has no view"
	# Pièces.
	view.on_event(&"coin_dropped", [1, 5.0, 5.0, 3])
	view.on_event(&"coin_dropped", [2, 6.0, 6.0, 1])
	if view.counts()["coins"] != 2:
		return "coin_dropped"
	view.on_event(&"coin_gone", [1])
	view.on_event(&"coin_gone", [99])
	if view.counts()["coins"] != 1:
		return "coin_gone"
	# Tours.
	view.on_event(&"tower_placed", [4, "arrow", 100.0, 100.0, 1])
	if view.counts()["towers"] != 1:
		return "tower_placed"
	view.on_event(&"tower_changed", [4, 2, 0.5, true])
	view.on_event(&"tower_removed", [4])
	if view.counts()["towers"] != 0:
		return "tower_removed"
	# Effets de tour et liens.
	view.on_tower_fx(777, [1.0, 2.0])  # Tour inconnue : ignorée sans erreur.
	view.on_event(&"tower_placed", [5, "arrow", 100.0, 100.0, 1])
	view.on_event(&"tower_placed", [6, "arrow", 200.0, 100.0, 1])
	view.on_tower_fx(5, [1.0, 2.0])  # Tour connue sans comportement visuel : sans effet.
	view.on_event(&"links_set", [[[5, 6]]])
	if view.link_count() != 1:
		return "links_set draws a link"
	view.on_event(&"links_set", [[]])
	if view.link_count() != 0:
		return "links_set [] clears links"
	view.on_event(&"links_set", [[[5, 6], [5, 99]]])
	if view.link_count() != 1:
		return "link to an unknown tower is skipped"
	view.on_event(&"tower_removed", [6])
	if view.link_count() != 0:
		return "removing a tower drops its link"
	view.on_event(&"tower_removed", [5])
	# Zones.
	view.on_event(&"zone_started", [9, 0.0, 0.0, 80.0, 2.0, 0])
	if view.counts()["zones"] != 1:
		return "zone_started"
	view.on_event(&"zone_ended", [9])
	if view.counts()["zones"] != 0:
		return "zone_ended"
	# Chemin.
	var got: Array = []
	view.path_changed.connect(func(p: PackedVector2Array) -> void: got.append(p.size()))
	view.on_event(&"path_set", [PackedVector2Array([Vector2.ZERO, Vector2.ONE])])
	if got != [2]:
		return "path_set"
	# Un événement inconnu ou mal formé ne plante pas.
	view.on_event(&"coin_dropped", [1])
	view.on_event(&"nope", [])

	# Une zone se libère toute seule après sa durée + 0,5 s, même sans zone_ended.
	view.render_at(20000)
	view.on_event(&"zone_started", [11, 0.0, 0.0, 80.0, 2.0, 0])
	view.render_at(20000)  # Le premier tick fixe le départ.
	view.render_at(23400)
	if view.counts()["zones"] != 1:
		return "zone kept before duration + margin"
	view.render_at(23600)
	if view.counts()["zones"] != 0:
		return "zone expires by itself"
	# Une zone renvoyée après une coupure part avec le temps déjà écoulé.
	view.on_event(&"zone_started", [12, 0.0, 0.0, 80.0, 2.0, 0, 1.8])
	view.render_at(30000)
	view.render_at(31400)
	if view.counts()["zones"] != 1:
		return "resent zone still alive before its margin"
	view.render_at(31800)
	if view.counts()["zones"] != 0:
		return "resent zone expires with its elapsed time"

	# world_reset et clear_world effacent pièces, tours et zones.
	view.clear_world()  # (la pièce 2 de plus haut traîne encore)
	view.on_event(&"coin_dropped", [21, 1.0, 1.0, 1])
	view.on_event(&"tower_placed", [22, "arrow", 5.0, 5.0, 1])
	view.on_event(&"zone_started", [23, 0.0, 0.0, 80.0, 2.0, 0])
	if view.counts()["coins"] != 1 or view.counts()["towers"] != 1 or view.counts()["zones"] != 1:
		return "views before the reset"
	view.on_event(&"world_reset", [])
	if view.counts()["coins"] != 0 or view.counts()["towers"] != 0 or view.counts()["zones"] != 0:
		return "world_reset clears coins, towers and zones"
	view.on_event(&"coin_dropped", [24, 1.0, 1.0, 1])
	view.clear_world()
	if view.counts()["coins"] != 0:
		return "clear_world clears coins"
	view.reset_timeline()
	if view.latest() != null:
		return "reset_timeline forgets the snapshots"
	view.free()

	# Le cristal est interpolé comme les ennemis.
	var view2: WorldView = _make()
	var crystal := Node2D.new()
	root.add_child(crystal)
	view2.set_crystal(crystal)
	view2.push_snapshot(_snap_crystal(1000, 0.0, 0.0), 5000)
	if not crystal.global_position.is_equal_approx(Vector2.ZERO):
		return "crystal at the first snapshot (%s)" % crystal.global_position
	view2.push_snapshot(_snap_crystal(1050, 100.0, 40.0), 5050)
	view2.render_at(5125)  # cible = 5025 : à mi-chemin
	if not crystal.global_position.is_equal_approx(Vector2(50.0, 20.0)):
		return "crystal interpolated (%s)" % crystal.global_position
	view2.render_at(5300)
	if not crystal.global_position.is_equal_approx(Vector2(100.0, 40.0)):
		return "crystal reaches the last snapshot (%s)" % crystal.global_position
	view2.free()
	crystal.free()
	# L'interpolation suit l'horloge `t` de l'hôte : une rafale reçue d'un coup ne fausse rien.
	var view3: WorldView = _make()
	view3.push_snapshot(_snap(0, [[7, 0, 0.0, 0.0, 1.0, 0]]), 1000)
	view3.push_snapshot(_snap(50, [[7, 0, 100.0, 0.0, 1.0, 0]]), 1090)
	view3.push_snapshot(_snap(100, [[7, 0, 200.0, 0.0, 1.0, 0]]), 1100)
	view3.render_at(1175)  # décalage 1000 -> instant hôte 75 : à mi-chemin entre t=50 et t=100
	if absf(view3.enemy_position(7).x - 150.0) > 0.5:
		return "host clock interpolation (x=%s)" % view3.enemy_position(7).x
	view3.free()
	# Un ennemi avec le bit 16 affiche l'anneau « désigné ».
	var view4: WorldView = _make()
	view4.push_snapshot(_snap(0, [[7, 0, 0.0, 0.0, 1.0, WorldSnapshot.FLAG_DESIGNATED], [8, 0, 50.0, 0.0, 1.0, 0]]), 1000)
	if not view4.enemy_designated(7) or view4.enemy_designated(8):
		return "designated ring only on the flagged enemy"
	if view4.enemy_id_at(Vector2(3.0, 0.0), 5.0) != 7 or view4.enemy_id_at(Vector2(52.0, 0.0), 5.0) != 8 or view4.enemy_id_at(Vector2(500.0, 0.0), 5.0) != 0:
		return "enemy_id_at picks the enemy under the click"
	view4.free()
	# Le héros d'un pair nommé porte un NameTag à son nom et à la couleur de son rang ; pas le local.
	var view5 := WorldView.new()
	root.add_child(view5)
	var players: Array[Dictionary] = [{"peer_id": 1, "name": "Hôte"}, {"peer_id": LOCAL_PEER, "name": "Moi"}, {"peer_id": OTHER_PEER, "name": "Zoé"}]
	var colors: PackedColorArray = NetConfig.default_team_colors()
	view5.setup(null, {}, {}, {}, LOCAL_PEER, players, colors)
	view5.push_snapshot(_snap(0, [], [[1, 10.0, 10.0, 0.0, 0.0, 50.0, 100.0, 0], [OTHER_PEER, 20.0, 20.0, 0.0, 0.0, 25.0, 100.0, 0]]), 1000)
	var tag3: NameTag = view5.hero_tag(OTHER_PEER)
	if tag3 == null or tag3.player_name() != "Zoé" or tag3.color() != colors[2]:
		return "hero view of Zoé has a NameTag in the rank-2 colour"
	var tag1: NameTag = view5.hero_tag(1)
	if tag1 == null or tag1.player_name() != "Hôte" or tag1.color() != colors[0]:
		return "host hero tag rank 0"
	if absf(tag3.health_ratio() - 0.25) > 0.001:
		return "tag health from the snapshot: %f" % tag3.health_ratio()
	view5.free()
	return ""
