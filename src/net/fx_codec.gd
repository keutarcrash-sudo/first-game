## Registry of the visual effects the co-op host forwards to the guests (coop 2b, task 5).
## Each transmitted class has a key, a [code]fx_params() -> Array[/code] (global x, y first, then
## the class parameters) and a [code]static spawn_visual(parent, params, empty_enemies)[/code] that
## builds a visual-only copy. The guest passes an EMPTY enemies parent, so a copy can never hurt
## anything, and connects no gameplay signal.
## Batch format of the [code]_fx[/code] channel: a list of [code][kind: StringName, args: Array][/code];
## the first entry is [code][&"t", [host_ms]][/code]. Kinds: [code]fx_spawn[/code]
## ([code][fx_id, key, x, y, params...][/code]), [code]fx_end[/code] ([code][fx_id, x, y][/code]),
## [code]hit[/code] ([code][enemy_id, amount, source, crit][/code]).
class_name FxCodec
extends RefCounted

## Most [code]hit[/code] entries of one batch.
const MAX_HIT_ENTRIES := 64
## Metadata set on the ice-hop Line2D so the host recognises it among the children of Main.
const HOP_META: StringName = &"fx_hop"


## The key of a transmitted effect, or [code]&""[/code] (not transmitted: also the red enemy
## [TelegraphZone], which travels as [code]zone_started[/code]).
static func key_of(node: Node) -> StringName:
	if node is Fireball:
		return &"fireball"
	if node is PiercingArrow:
		return &"arrow"
	if node is WaterWave:
		return &"wave"
	if node is Meteor:
		return &"meteor"
	if node is GroundZone:
		return &"ground_zone"
	if node is PopBurst:
		return &"pop"
	if node is MortarShell:
		return &"mortar_shell"
	if node is SteamCloud:
		return &"steam"
	if node is LavaPool:
		return &"lava"
	if node is Crater:
		return &"crater"
	if node is TelegraphZone:
		return &"zone" if (node as TelegraphZone).color() != TelegraphZone.OUTLINE_COLOR else &""
	if node is Line2D and node.has_meta(HOP_META):
		return &"hop"
	return &""


## The parameters of [param node] (global x, y first), or [code][][/code] when it is not transmitted.
static func params_of(node: Node) -> Array:
	var key: StringName = key_of(node)
	if key == &"":
		return []
	if key == &"hop":
		var line := node as Line2D
		if line.points.size() < 2:
			return []
		var a: Vector2 = line.to_global(line.points[0])
		var b: Vector2 = line.to_global(line.points[1])
		return [line.global_position.x, line.global_position.y, a.x, a.y, b.x, b.y]
	return node.call(&"fx_params")


## A visual-only copy of the effect [param key] under [param parent], or null when the key is
## unknown or [param params] are malformed. [param empty_enemies] must stay without children.
static func spawn(key: StringName, parent: Node, params: Array, empty_enemies: Node2D) -> Node2D:
	if parent == null or params.size() < 2 or not (params[0] is float or params[0] is int) or not (params[1] is float or params[1] is int):
		return null
	match key:
		&"fireball":
			return Fireball.spawn_visual(parent, params, empty_enemies)
		&"arrow":
			return PiercingArrow.spawn_visual(parent, params, empty_enemies)
		&"wave":
			return WaterWave.spawn_visual(parent, params, empty_enemies)
		&"meteor":
			return Meteor.spawn_visual(parent, params, empty_enemies)
		&"ground_zone":
			return GroundZone.spawn_visual(parent, params, empty_enemies)
		&"pop":
			return PopBurst.spawn_visual(parent, params, empty_enemies)
		&"mortar_shell":
			return MortarShell.spawn_visual(parent, params, empty_enemies)
		&"steam":
			return SteamCloud.spawn_visual(parent, params, empty_enemies)
		&"lava":
			return LavaPool.spawn_visual(parent, params, empty_enemies)
		&"crater":
			return Crater.spawn_visual(parent, params, empty_enemies)
		&"zone":
			return TelegraphZone.spawn_visual(parent, params, empty_enemies)
		&"hop":
			return _spawn_hop(parent, params)
	return null


## Ends a visual copy early ([code]fx_end[/code]): a fireball explodes at [param at], an arrow vanishes.
static func end(node: Node, at: Vector2) -> void:
	if is_instance_valid(node) and node.has_method(&"fx_end"):
		node.call(&"fx_end", at)


## True when every one of the first [param count] [param params] is a number.
static func numbers(params: Array, count: int) -> bool:
	if params.size() < count:
		return false
	for i: int in count:
		if not (params[i] is float or params[i] is int):
			return false
	return true


## Adds [param node] to [param parent] and places it at [param at] (world).
static func place(parent: Node, node: Node2D, at: Vector2) -> Node2D:
	parent.add_child(node)
	if node.is_inside_tree():
		node.global_position = at
	else:
		node.position = at
	return node


## Folds [param hits] ([code][enemy_id, amount, source, crit][/code]) into one entry per enemy and
## source (amounts added, crit if any), keeping the [constant MAX_HIT_ENTRIES] biggest.
static func aggregate_hits(hits: Array) -> Array:
	var folded: Dictionary = {}  # "id|source" -> entry
	for hit: Variant in hits:
		if not (hit is Array) or (hit as Array).size() < 4:
			continue
		var h: Array = hit
		var key := "%s|%s" % [h[0], h[2]]
		if folded.has(key):
			var entry: Array = folded[key]
			entry[1] = float(entry[1]) + float(h[1])
			entry[3] = bool(entry[3]) or bool(h[3])
		else:
			folded[key] = [int(h[0]), float(h[1]), h[2], bool(h[3])]
	var result: Array = folded.values()
	if result.size() > MAX_HIT_ENTRIES:
		result.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) > float(b[1]))
		result.resize(MAX_HIT_ENTRIES)
	return result


static func _spawn_hop(parent: Node, params: Array) -> Node2D:
	if not numbers(params, 6):
		return null
	var line := Line2D.new()
	line.width = TowerEffects.HOP_WIDTH
	line.default_color = TowerEffects.HOP_COLOR
	place(parent, line, Vector2(float(params[0]), float(params[1])))
	line.points = PackedVector2Array([
		line.to_local(Vector2(float(params[2]), float(params[3]))),
		line.to_local(Vector2(float(params[4]), float(params[5])))])
	var tween: Tween = line.create_tween()
	tween.tween_property(line, "modulate:a", 0.0, TowerEffects.HOP_FADE_SECONDS)
	tween.tween_callback(line.queue_free)
	return line
