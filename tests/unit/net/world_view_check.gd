## Contrôle de WorldView avec des instantanés fabriqués, sans réseau ni temps réel. Lancer :
## godot --headless -s res://tests/unit/net/world_view_check.gd
## Affiche "WORLD VIEW OK" ou "WORLD VIEW FAIL: <cas>" puis quitte (code 1 en cas d'échec).
extends SceneTree

const LOCAL_PEER := 2
const OTHER_PEER := 3


func _init() -> void:
	var failed: String = _run()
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
	view.free()
	return ""
