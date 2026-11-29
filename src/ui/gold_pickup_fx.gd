## Gold pickup animation: a coin flies from where it lay to the gold text of the
## [CrystalHud], a "+N" pops up at the pickup spot, and the gold text bounces
## (at most once per frame). Everything is drawn in code; each effect frees
## itself, and all are cleared when the game leaves the COMBAT phase.
class_name GoldPickupFx
extends CanvasLayer

const COIN_RADIUS := 8.0
const COIN_COLOR := Color(1.0, 0.85, 0.25)
const COIN_OUTLINE := Color(0.1, 0.05, 0.0)
const POPUP_COLOR := Color(1.0, 0.85, 0.25)
const POPUP_FONT_SIZE := 28
const POPUP_RISE := 48.0

var _hud: CrystalHud
var _fly_time: float = 0.4
var _popup_time: float = 0.6
var _bounce_scale: float = 1.15
var _last_bounce_frame: int = -1
var _effects: Array[Node] = []


## Gives the effect its dependencies; [param settings] is [member EconomyStats.gold_fx]. Call once.
func setup(hud: CrystalHud, settings: Dictionary, state: GameState) -> void:
	_hud = hud
	_fly_time = settings["fly_time"]
	_popup_time = settings["popup_time"]
	_bounce_scale = settings["bounce_scale"]
	layer = 5
	state.phase_changed.connect(_on_phase_changed)


## Plays the effect for [param amount] gold picked up at [param world_position] (global).
func play(world_position: Vector2, amount: int) -> void:
	if not is_instance_valid(_hud):
		return
	var start: Vector2 = get_viewport().get_canvas_transform() * world_position
	var target: Vector2 = _hud.gold_target_screen_position()
	_spawn_coin(start, target)
	_spawn_popup(start, amount)


func _spawn_coin(start: Vector2, target: Vector2) -> void:
	var coin := _CoinDot.new()
	coin.position = start
	add_child(coin)
	_effects.append(coin)
	var tween: Tween = coin.create_tween()
	tween.tween_property(coin, "position", target, _fly_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(_on_coin_arrived.bind(coin))


func _spawn_popup(start: Vector2, amount: int) -> void:
	var label := Label.new()
	label.text = "+%d" % amount
	label.add_theme_font_size_override(&"font_size", POPUP_FONT_SIZE)
	label.add_theme_color_override(&"font_color", POPUP_COLOR)
	NeonFonts.style_label(label, NeonFonts.numbers())
	label.position = start + Vector2(-16.0, -32.0)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	_effects.append(label)
	var tween: Tween = label.create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - POPUP_RISE, _popup_time)
	tween.tween_property(label, "modulate:a", 0.0, _popup_time).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(_free_effect.bind(label))


func _on_coin_arrived(coin: Node) -> void:
	_free_effect(coin)
	var frame: int = Engine.get_process_frames()
	if frame != _last_bounce_frame and is_instance_valid(_hud):
		_last_bounce_frame = frame
		_hud.bounce_gold(_bounce_scale)


func _free_effect(effect: Node) -> void:
	_effects.erase(effect)
	if is_instance_valid(effect):
		effect.queue_free()


func _on_phase_changed(phase: GameState.Phase) -> void:
	if phase == GameState.Phase.COMBAT:
		return
	for effect: Node in _effects:
		if is_instance_valid(effect):
			effect.queue_free()
	_effects.clear()


## A small gold disc with a dark outline.
class _CoinDot extends Node2D:
	func _draw() -> void:
		draw_circle(Vector2.ZERO, GoldPickupFx.COIN_RADIUS, GoldPickupFx.COIN_COLOR)
		draw_arc(Vector2.ZERO, GoldPickupFx.COIN_RADIUS, 0.0, TAU, 24, GoldPickupFx.COIN_OUTLINE, 2.5)
