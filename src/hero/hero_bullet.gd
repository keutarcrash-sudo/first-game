## Hero projectile (story 001): travels in a straight line, deals [member damage]
## to the first enemy it touches, and is freed on impact or after
## [member HeroStats.bullet_max_range] pixels. Story 008: an Archer arrow
## ([method set_pierce], [method set_archer]) passes through several enemies,
## never the same one twice, and each hit may be critical and mark the enemy.
## Contract for story 002: enemies sit on physics layer 2 ("enemies") and
## implement [code]take_damage(amount: float)[/code].
class_name HeroBullet
extends Area2D

const COLOR := Color(1.0, 0.9, 0.35)
const ENEMY_LAYER := 2  # Bit value of physics layer 2, "enemies".

## Damage dealt to the target hit.
var damage: float
## Pair (coop) du héros qui a tiré cette balle ; 0 = une tour ou inconnu (solo : toujours 0).
var owner_peer: int = 0
var _velocity: Vector2
var _max_range: float
var _radius: float
var _arena_rect: Rect2
var _travelled := 0.0
var _source: StringName
var _rules: ProcRules
var _burn_duration := 0.0
var _burn_damage_per_second := 0.0
var _burner_id := -1  # Id of the cannon that fired this shell (see Enemy.last_burner_id); -1 = other.
var _hits_left := 1  # Enemies this projectile can still hit.
var _hit_ids: Dictionary = {}  # Instance ids of the targets already hit.
var _archer: ArcherWeapon
var _guaranteed_crit := false
var _wet_duration := 0.0
var _shared_states: Array = []  # Nexus states set at each hit (towers T2b, NexusRules.shared_states).
var _color := COLOR
var _on_crit: Callable  # Called (deferred) on each critical hit; invalid = none (Tir en rafale).
var _on_enemy_hit: Callable  # Called after each enemy hit with (position, instance id); invalid = none (Obus chargés).
var _ult_effect: Callable  # Called at each enemy hit, returns the tower's ultimate boost effect ({} = none); invalid = none.
var _modifiers: PlayerModifiers  # Archer arrows only (Point faible, critique sur pleine vie); null = none.
var _ricochet_left := 0  # Ricochets this arrow still has (arbre B2, Ricochet).
var _ricochet_range := 0.0
var _on_ricochet: Callable  # Called deferred with (from, direction, hit ids, ricochets left); invalid = none.
var _visual_only := false  # Coop guest: drawn and moved only, never tests a hit.


## Makes the projectile visual only (coop guest): it flies and stops at its range but touches
## nothing, so it never hurts. Off by default (solo unchanged). Call before adding it to the tree.
func set_visual_only(enabled: bool) -> void:
	_visual_only = enabled


## Velocity in pixels per second (coop host: sent to the guests as a visual shot).
func velocity() -> Vector2:
	return _velocity


## Maximum range in pixels (coop host).
func max_range() -> float:
	return _max_range


## Colour of the projectile (coop host).
func color() -> Color:
	return _color


## Sets the damage source tag (for example [code]&"cannon"[/code]) and the combo
## rules applied at impact. Call before adding the bullet to the tree.
func set_proc_source(source: StringName, rules: ProcRules) -> void:
	_source = source
	_rules = rules


## Makes the bullet set its target burning at impact (story 006). Burning is not
## a bullet hit: it triggers no combo. [param burner_id] is the id of the cannon tower
## that fired it (towers T1, Incendiaire level 3), -1 for any other shooter. Call before
## adding the bullet to the tree.
func set_burn(duration: float, damage_per_second: float, burner_id: int = -1) -> void:
	_burn_duration = duration
	_burn_damage_per_second = damage_per_second
	_burner_id = burner_id


## Makes each enemy hit read the ultimate boost of the tower that fired it (towers T2d):
## [param effect_source] is called with no argument at the hit and returns
## [method UltBoostRules.hit_effect] or an empty Dictionary. Call before adding the bullet to the tree.
func set_ult_boost(effect_source: Callable) -> void:
	_ult_effect = effect_source


## Makes the bullet soak its target (state « trempé ») for [param duration] seconds
## at impact (story 009). Call before adding the bullet to the tree.
func set_wet(duration: float) -> void:
	_wet_duration = duration


## Makes each hit also set the Nexus shared states [param states] (towers T2b, built by
## [method NexusRules.shared_states]). Call before adding the bullet to the tree.
func set_shared_states(states: Array) -> void:
	_shared_states = states


## Sets the colour the projectile is drawn with (default [constant COLOR]).
func set_color(color: Color) -> void:
	_color = color


## Calls [param callback] (deferred, no argument) at each critical hit of this arrow. Call before adding the bullet to the tree.
func set_on_crit(callback: Callable) -> void:
	_on_crit = callback


## Calls [param callback] after each enemy hit with the enemy's global position (Vector2)
## and instance id (int), even when the hit killed it (towers T2c, Obus chargés). Call
## before adding the bullet to the tree.
func set_on_enemy_hit(callback: Callable) -> void:
	_on_enemy_hit = callback


## Lets the projectile hit [param count] different enemies (at least 1) before
## it is freed. Call before adding the bullet to the tree.
func set_pierce(count: int) -> void:
	_hits_left = maxi(count, 1)


## Makes each hit roll a critical with [param archer]: a critical hit is
## multiplied by its critical multiplier and marks the enemy. Call before adding the bullet to the tree.
## Makes every hit of this arrow critical (Roulade); needs [method set_archer].
func set_guaranteed_crit(active: bool) -> void:
	_guaranteed_crit = active


func set_archer(archer: ArcherWeapon) -> void:
	_archer = archer


## Gives an Archer arrow the card modifiers read at each hit (arbre B2: [code]full_hp_crit[/code],
## [code]marked_crit_mult[/code]); they only act with [method set_archer]. Call before adding the bullet to the tree.
func set_modifiers(modifiers: PlayerModifiers) -> void:
	_modifiers = modifiers


## Ricochet (arbre B2): when this arrow spends its last hit on an enemy, it calls [param fire]
## (deferred) with the hit position, the direction toward the nearest enemy not yet hit within
## [param max_range] pixels of it, a copy of the ids already hit and [code]count - 1[/code]; nothing
## when no enemy is in range. [param count] <= 0 = no ricochet. Call before adding the bullet to the tree.
func set_ricochet(count: int, max_range: float, fire: Callable) -> void:
	_ricochet_left = maxi(count, 0)
	_ricochet_range = max_range
	_on_ricochet = fire


## Makes the bullet ignore the targets whose instance ids are the keys of [param hit_ids]
## (a ricocheted arrow never hits the same enemy again). Call before adding the bullet to the tree.
func ignore_targets(hit_ids: Dictionary) -> void:
	for id: Variant in hit_ids:
		_hit_ids[id] = true


## Sets the values (used by the hero's weapon and the cannon tower, story 004): [param hit_damage],
## [param speed] in pixels per second, [param max_range] and [param radius] in pixels,
## a normalised [param direction], freed on leaving [param arena_rect]. Call before adding the bullet to the tree.
func configure(hit_damage: float, speed: float, max_range: float, radius: float, direction: Vector2, arena_rect: Rect2) -> void:
	_arena_rect = arena_rect
	damage = hit_damage
	_velocity = direction * speed
	_max_range = max_range
	_radius = radius


func _ready() -> void:
	collision_layer = 0
	if _visual_only:
		collision_mask = 0
		monitoring = false
		return
	collision_mask = ENEMY_LAYER
	var shape := CircleShape2D.new()
	shape.radius = _radius
	var collision := CollisionShape2D.new()
	collision.shape = shape
	add_child(collision)
	body_entered.connect(_on_hit)
	area_entered.connect(_on_hit)


func _physics_process(delta: float) -> void:
	var step: Vector2 = _velocity * delta
	position += step
	_travelled += step.length()
	if _travelled >= _max_range or not _arena_rect.has_point(global_position):
		queue_free()


func _draw() -> void:
	draw_circle(Vector2.ZERO, _radius, _color)


func _on_hit(target: Node2D) -> void:
	# Once its last hit is used the bullet ignores every other target, even one
	# touched in the same frame; a piercing arrow never hits the same enemy twice.
	if is_queued_for_deletion() or _hit_ids.has(target.get_instance_id()):
		return
	_hit_ids[target.get_instance_id()] = true
	if target.has_method(&"take_damage"):
		var dealt: float = damage
		var enemy := target as Enemy
		# Read before the hit: the mark this hit may set does not count, nor does the damage it deals.
		var was_marked: bool = enemy != null and enemy.has_state(&"marked")
		var full_hp_crit: bool = enemy != null and _modifiers != null and _modifiers.has_flag(&"full_hp_crit") and enemy.is_full_health()
		var crit: bool = _archer != null and (_guaranteed_crit or full_hp_crit or _archer.roll_crit())
		var heavy: bool = crit  # Only the archer's own crit is a heavy hit (hit-stop); a tower's ult crit is not.
		if crit:
			if _on_crit.is_valid():
				_on_crit.call_deferred()  # Deferred: it adds an arrow, inside a physics signal.
			dealt *= _archer.crit_multiplier()  # The yellow « N! » damage number replaces the old « CRIT ! » label.
			if was_marked and _modifiers != null and _modifiers.has_flag(&"marked_crit_mult"):
				dealt *= _modifiers.flag_value(&"marked_crit_mult", "value")  # Point faible: the whole hit.
		var boost: Dictionary = {}
		if enemy != null and _ult_effect.is_valid():
			boost = _ult_effect.call()
			if not boost.is_empty() and bool(boost["crit"]) and not crit:
				crit = true  # Ultimate boost of the tower (towers T2d): its own crit, shown in yellow.
				dealt *= float(boost["crit_mult"])
		if _rules != null and enemy != null:
			# Resolved now, at impact: the state is the one the enemy has this instant.
			var proc: ProcRules.Result = _rules.resolve(_source, enemy.has_state)
			if not proc.combo_ids.is_empty():
				dealt *= proc.multiplier
				_show_effect(target, Vector2.ZERO, "×%s" % String.num(proc.multiplier), ProcEffect.COLOR)
		if enemy != null:
			# The archer's critical kill is a heavy one; the source only picks the damage number's colour.
			enemy.take_damage(dealt, heavy, &"cannon" if _source == &"cannon" else &"hero", crit, _source == &"cannon")
		else:
			target.call(&"take_damage", dealt)
		# After the hit, so this bullet's own combo ignores its burn or mark; both ignore an enemy the hit killed.
		if enemy != null and _burn_duration > 0.0:
			enemy.apply_burn(_burn_duration, _burn_damage_per_second, _burner_id, 1.0, _source == &"cannon")
		if enemy != null and _wet_duration > 0.0:
			enemy.apply_wet(_wet_duration)
		if enemy != null and not boost.is_empty():
			UltBoostRules.apply_after_hit(enemy, boost)
		if enemy != null and not _shared_states.is_empty():
			NexusRules.apply_states(enemy, _shared_states)
		if enemy != null and crit and _archer != null:
			enemy.apply_mark(_archer.mark_duration())
		if enemy != null and _on_enemy_hit.is_valid():
			_on_enemy_hit.call(enemy.global_position, enemy.get_instance_id())
	_hits_left -= 1
	if _hits_left <= 0:
		queue_free()
		var hit_enemy := target as Enemy
		if hit_enemy != null and _ricochet_left > 0 and _on_ricochet.is_valid():
			_ricochet_from(hit_enemy)


## Ricochet: sends the arrow's last hit on toward the nearest living enemy not yet hit within
## [member _ricochet_range] of [param hit_enemy]; nothing when there is none.
func _ricochet_from(hit_enemy: Enemy) -> void:
	var from: Vector2 = hit_enemy.global_position
	var parent: Node = hit_enemy.get_parent()
	if parent == null:
		return
	var best: Enemy = null
	var best_distance: float = _ricochet_range
	for child: Node in parent.get_children():
		var other := child as Enemy
		if other == null or other.is_queued_for_deletion() or _hit_ids.has(other.get_instance_id()):
			continue
		var distance: float = from.distance_to(other.global_position)
		if distance <= best_distance:
			best = other
			best_distance = distance
	if best == null or best_distance <= 0.0:
		return
	var direction: Vector2 = (best.global_position - from).normalized()
	# Deferred: it adds an arrow, inside a physics signal.
	_on_ricochet.call_deferred(from, direction, _hit_ids.duplicate(), _ricochet_left - 1)


func _show_effect(target: Node2D, offset: Vector2, text: String, color: Color) -> void:
	var parent := get_parent() as Node2D
	if parent == null:
		return
	var effect := ProcEffect.new()
	effect.setup(parent.to_local(target.global_position) + offset, text, color)
	# Deferred: this runs inside a physics signal, where the tree must not change.
	parent.add_child.call_deferred(effect)
