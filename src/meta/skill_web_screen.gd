## Skill web screen (arbre A, spec §6): one tab per unlocked hero; at the top the
## hero's level bar ([HeroLevelBar], volet C2), crystals and placed nodes / ceiling,
## and a « ? » button showing or hiding [constant HELP_LINES];
## the web is drawn in code (links, start / small / notable / keystone nodes; placed
## = hero colour, placeable = light outline, other = grey). Hold the left button to
## drag the web, the wheel zooms between [constant ZOOM_MIN] and [constant ZOOM_MAX]
## around the mouse; keystones are bigger hexagons; hovering a node shows its name,
## effect, price to pay (keystones, in red) and price; a click (the
## mouse moved less than [constant CLICK_SLOP] px) places it with
## [method SkillWeb.allocate], a refusal is shown. « Refaire l'arbre » asks for a
## confirmation, then [method SkillWeb.respec] and shows the crystals given back.
## « Retour » hides the screen and emits [signal closed].
## Works while the tree is paused (opened from the defeat screen) and sits above it.
## Changes only the [SaveProgress] it is given; saving is up to the listener of
## [signal progress_changed].
class_name SkillWebScreen
extends CanvasLayer

## Emitted after a node was placed or the web was reset: the progress must be saved.
signal progress_changed
## Emitted when « Retour » is clicked (the screen hid itself first).
signal closed

const SCREEN_LAYER := 30  # Above the defeat screen (20).
const DIM_COLOR := Color(0.0, 0.0, 0.05, 0.94)
const ZOOM_MIN := 0.4
const ZOOM_MAX := 1.5
const ZOOM_STEP := 1.1  # Zoom factor of one wheel notch.
const CLICK_SLOP := 6.0  # A press that moved less than this (px) is a click, otherwise a drag.
const FIT_MARGIN := 60.0  # Free space kept around the web when it is fitted on open.
const BAR_MARGIN := 16.0
const BAR_SEPARATION := 14
const TITLE_FONT_SIZE := 34
const TAB_FONT_SIZE := 20
const INFO_FONT_SIZE := 22
const MESSAGE_FONT_SIZE := 20
const BUTTON_FONT_SIZE := 22
const TIP_NAME_FONT_SIZE := 22
const TIP_TEXT_FONT_SIZE := 17
const START_LABEL_FONT_SIZE := 22
const TAB_SIZE := Vector2(170.0, 40.0)
const BUTTON_SIZE := Vector2(220.0, 48.0)
const TIP_WIDTH := 320.0
const TIP_OFFSET := Vector2(18.0, 18.0)
const TEXT_COLOR := Color(0.9, 0.95, 1.0)
const NAME_COLOR := Color(1.0, 0.9, 0.35)
const CRYSTALS_COLOR := Color(0.55, 0.9, 1.0)
const REFUSAL_COLOR := Color(1.0, 0.45, 0.4)
const SUCCESS_COLOR := Color(0.55, 1.0, 0.6)
const NOTE_COLOR := Color(0.6, 0.63, 0.72)
const TIP_BACKGROUND := Color(0.04, 0.05, 0.11, 0.96)
const TIP_BORDER := Color(0.55, 0.9, 1.0)
## Hero colours of the placed nodes (the same as the heroes' ult boost colours in
## assets/data/towers.json); an unknown hero uses [constant DEFAULT_HERO_COLOR].
const HERO_COLORS := {
	"archer": Color(1.0, 0.89, 0.23),
	"maitre_feu": Color(1.0, 0.54, 0.12),
	"maitre_eau": Color(0.1, 0.89, 1.0),
}
const DEFAULT_HERO_COLOR := Color(0.85, 0.5, 1.0)
const LEVEL_BAR_WIDTH := 320.0
const HELP_BUTTON_SIZE := Vector2(48.0, 48.0)
const HELP_WIDTH := 640.0
const HELP_FONT_SIZE := 18
## Lines shown by the « ? » button (volet C2): how crystals, levels and nodes work.
const HELP_LINES: Array[String] = [
	"Chaque vague réussie rapporte des cristaux au héros joué (plus si le cristal arrive en bonne santé).",
	"Les cristaux achètent des cases ; le total gagné fait monter le niveau du héros.",
	"Chaque niveau donne une case de plus à poser. Il n'y a pas de niveau maximum.",
]
const PLACEABLE_COLOR := Color(0.92, 0.96, 1.0)  # Outline of a node that can be placed now.
const IDLE_FILL := Color(0.12, 0.13, 0.18)
const IDLE_LINE := Color(0.36, 0.38, 0.45)
const PLACEABLE_FILL := Color(0.16, 0.2, 0.28)
## Radius in web units of each node size (scaled by the zoom).
const NODE_RADII := {&"start": 24.0, &"small": 12.0, &"notable": 19.0, &"keystone": 34.0}
const KEYSTONE_SIDES := 6  # Keystones are hexagons, starts diamonds, the others circles.
const KEYSTONE_INNER := 0.55  # Inner hexagon outline of a keystone, as a fraction of its radius.
const LINK_WIDTH := 4.0
const OUTLINE_WIDTH := 3.0
const HIT_PADDING := 4.0  # Extra px around a node that still counts as on it.

var _web: SkillWeb
var _specs: SpecializationCatalog
var _progress: SaveProgress
var _unlocked := PackedStringArray()
var _spec_id := ""  # Hero of the selected tab.
var _canvas: WebCanvas
var _tabs: HBoxContainer
var _info_label: Label
var _level_bar: HeroLevelBar
var _help: PanelContainer
var _message_label: Label
var _tip: PanelContainer
var _tip_name: Label
var _tip_text: Label
var _tip_drawback: Label
var _tip_cost: Label
var _confirm: Control
var _confirm_label: Label


## Draws the web and turns the mouse into drags, zooms, hovers and clicks.
## Knows nothing of the rules: the screen gives it the look of each node.
class WebCanvas extends Control:
	## A click (not a drag) on the node [param node_id].
	signal node_clicked(node_id: String)
	## The mouse is over [param node_id] ("" over no node) at [param at] (screen coordinates).
	signal node_hovered(node_id: String, at: Vector2)

	## Nodes to draw (from [method SkillWeb.nodes]).
	var web_nodes: Array[SkillWeb.WebNode] = []
	## Ids placed by the selected hero (its start included).
	var placed := PackedStringArray()
	## Ids the selected hero may place now.
	var placeable := PackedStringArray()
	## Colour of the selected hero.
	var hero_color := Color.WHITE
	## Text drawn under some nodes (the heroes' names under their starts): id -> String.
	var start_labels: Dictionary = {}
	var _pan := Vector2.ZERO  # Screen position of the web's origin.
	var _zoom := 1.0
	var _pressed := false
	var _dragged := 0.0  # Distance moved since the press (px).
	var _hovered := ""
	var _by_id: Dictionary = {}  # id -> WebNode

	## Sets the nodes to draw.
	func set_nodes(all_nodes: Array[SkillWeb.WebNode]) -> void:
		web_nodes = all_nodes
		_by_id.clear()
		for web_node: SkillWeb.WebNode in web_nodes:
			_by_id[web_node.id] = web_node
		queue_redraw()

	## Zoom and pan so that the whole web fits [param area] (clamped to the zoom range).
	func fit(area: Vector2) -> void:
		if web_nodes.is_empty():
			return
		var bounds := Rect2(web_nodes[0].position, Vector2.ZERO)
		for web_node: SkillWeb.WebNode in web_nodes:
			bounds = bounds.expand(web_node.position)
		var room: Vector2 = (area - Vector2.ONE * 2.0 * SkillWebScreen.FIT_MARGIN).max(Vector2.ONE)
		var wanted: float = minf(room.x / maxf(bounds.size.x, 1.0), room.y / maxf(bounds.size.y, 1.0))
		_zoom = clampf(wanted, SkillWebScreen.ZOOM_MIN, SkillWebScreen.ZOOM_MAX)
		_pan = area * 0.5 - bounds.get_center() * _zoom
		queue_redraw()

	## Current zoom factor.
	func zoom_factor() -> float:
		return _zoom

	## Screen point of the web point [param at].
	func to_screen(at: Vector2) -> Vector2:
		return _pan + at * _zoom

	## Id of the node under the local point [param at], "" if none.
	func node_at(at: Vector2) -> String:
		var best := ""
		var best_distance := INF
		for web_node: SkillWeb.WebNode in web_nodes:
			var distance: float = to_screen(web_node.position).distance_to(at)
			var reach: float = SkillWebScreen.radius_of(web_node.size) * _zoom + SkillWebScreen.HIT_PADDING
			if distance <= reach and distance < best_distance:
				best = web_node.id
				best_distance = distance
		return best

	func _gui_input(event: InputEvent) -> void:
		var button_event := event as InputEventMouseButton
		if button_event != null:
			if button_event.button_index == MOUSE_BUTTON_LEFT:
				if button_event.pressed:
					_pressed = true
					_dragged = 0.0
				elif _pressed:
					_pressed = false
					if _dragged < SkillWebScreen.CLICK_SLOP:
						var clicked: String = node_at(button_event.position)
						if not clicked.is_empty():
							node_clicked.emit(clicked)
				accept_event()
			elif button_event.pressed and (button_event.button_index == MOUSE_BUTTON_WHEEL_UP or button_event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
				var factor: float = SkillWebScreen.ZOOM_STEP if button_event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / SkillWebScreen.ZOOM_STEP
				_zoom_around(button_event.position, _zoom * factor)
				accept_event()
			return
		var motion := event as InputEventMouseMotion
		if motion == null:
			return
		if _pressed and (motion.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_pan += motion.relative
			_dragged += motion.relative.length()
			queue_redraw()
		_hovered = node_at(motion.position)
		node_hovered.emit(_hovered, motion.global_position)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_MOUSE_EXIT:
			_pressed = false
			_hovered = ""
			node_hovered.emit("", Vector2.ZERO)

	func _zoom_around(at: Vector2, wanted: float) -> void:
		var new_zoom: float = clampf(wanted, SkillWebScreen.ZOOM_MIN, SkillWebScreen.ZOOM_MAX)
		var web_point: Vector2 = (at - _pan) / _zoom
		_zoom = new_zoom
		_pan = at - web_point * _zoom
		queue_redraw()

	func _draw() -> void:
		var link_width: float = maxf(SkillWebScreen.LINK_WIDTH * _zoom, 1.5)
		for web_node: SkillWeb.WebNode in web_nodes:
			for link: String in web_node.links:
				if link < web_node.id or not _by_id.has(link):
					continue  # Links are symmetric: each one is drawn once.
				var other: SkillWeb.WebNode = _by_id[link] as SkillWeb.WebNode
				var both_placed: bool = placed.has(web_node.id) and placed.has(link)
				var line_color: Color = hero_color if both_placed else SkillWebScreen.IDLE_LINE
				draw_line(to_screen(web_node.position), to_screen(other.position), line_color, link_width, true)
		var outline: float = maxf(SkillWebScreen.OUTLINE_WIDTH * _zoom, 1.5)
		var font: Font = ThemeDB.fallback_font
		for web_node: SkillWeb.WebNode in web_nodes:
			var center: Vector2 = to_screen(web_node.position)
			var radius: float = SkillWebScreen.radius_of(web_node.size) * _zoom
			if web_node.id == _hovered:
				radius *= 1.15
			var fill: Color = SkillWebScreen.IDLE_FILL
			var line_color: Color = SkillWebScreen.IDLE_LINE
			if placed.has(web_node.id):
				fill = hero_color
				line_color = hero_color.lightened(0.4)
			elif placeable.has(web_node.id):
				fill = SkillWebScreen.PLACEABLE_FILL
				line_color = SkillWebScreen.PLACEABLE_COLOR
			if web_node.size == SkillWeb.KEYSTONE_SIZE:
				var hexagon: PackedVector2Array = SkillWebScreen.polygon(center, radius, SkillWebScreen.KEYSTONE_SIDES)
				draw_colored_polygon(hexagon, fill)
				hexagon.append(hexagon[0])
				draw_polyline(hexagon, line_color, outline, true)
				var inner: PackedVector2Array = SkillWebScreen.polygon(center, radius * SkillWebScreen.KEYSTONE_INNER, SkillWebScreen.KEYSTONE_SIDES)
				inner.append(inner[0])
				draw_polyline(inner, line_color, outline, true)
			elif web_node.size == SkillWeb.START_SIZE:
				var corners := PackedVector2Array([center + Vector2(0.0, -radius), center + Vector2(radius, 0.0), center + Vector2(0.0, radius), center + Vector2(-radius, 0.0)])
				draw_colored_polygon(corners, fill)
				corners.append(corners[0])
				draw_polyline(corners, line_color, outline, true)
			else:
				draw_circle(center, radius, fill)
				draw_arc(center, radius, 0.0, TAU, 32, line_color, outline, true)
			if start_labels.has(web_node.id) and font != null:
				var text: String = str(start_labels[web_node.id])
				var font_size: int = maxi(int(SkillWebScreen.START_LABEL_FONT_SIZE * maxf(_zoom, 0.6)), 12)
				var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x
				draw_string(font, center + Vector2(-width * 0.5, radius + font_size * 1.2), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, line_color)


func _init() -> void:
	layer = SCREEN_LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS  # The game is paused under the defeat screen.
	visible = false


## Radius in web units of a node of [param node_size].
static func radius_of(node_size: StringName) -> float:
	return float(NODE_RADII.get(node_size, NODE_RADII[&"small"]))


## Corners of a regular polygon of [param sides] sides around [param center], one corner straight up.
static func polygon(center: Vector2, radius: float, sides: int) -> PackedVector2Array:
	var corners := PackedVector2Array()
	for i: int in sides:
		corners.append(center + Vector2.UP.rotated(TAU * i / sides) * radius)
	return corners


## Builds the screen for [param web] (rules and nodes) and [param specs] (hero
## names). Call once, after the screen is in the scene tree.
func setup(web: SkillWeb, specs: SpecializationCatalog) -> void:
	_web = web
	_specs = specs
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP  # Clicks never reach what is below.
	add_child(root)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = DIM_COLOR
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)
	_canvas = WebCanvas.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.clip_contents = true
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.set_nodes(web.nodes())
	var labels: Dictionary = {}
	for spec: SpecializationDef in specs.specs:
		var start: SkillWeb.WebNode = web.start_of(spec.id)
		if start != null:
			labels[start.id] = spec.display_name
	_canvas.start_labels = labels
	_canvas.node_clicked.connect(_on_node_clicked)
	_canvas.node_hovered.connect(_on_node_hovered)
	root.add_child(_canvas)
	root.add_child(_make_top_bar())
	root.add_child(_make_bottom_bar())
	root.add_child(_make_tooltip())
	root.add_child(_make_confirmation())


## Shows the web of [param progress] with one tab per id of [param unlocked]
## (spec ids, in that order), the tab of [param focus_spec] selected (the first
## one when [param focus_spec] is not unlocked). The web is fitted to the screen
## when the screen was hidden.
func open(progress: SaveProgress, unlocked: PackedStringArray, focus_spec: String) -> void:
	_progress = progress
	_unlocked = unlocked
	if unlocked.has(focus_spec):
		_spec_id = focus_spec
	else:
		_spec_id = "" if unlocked.is_empty() else unlocked[0]
	var was_hidden: bool = not visible
	_confirm.visible = false
	_tip.visible = false
	if was_hidden:
		_set_message("", TEXT_COLOR)
		_help.visible = false
	visible = true
	_refresh()
	if was_hidden:
		_canvas.fit(_canvas.get_viewport_rect().size)


## Spec id of the selected tab ("" when no hero is unlocked).
func selected_spec() -> String:
	return _spec_id


func _make_top_bar() -> Control:
	var bar := VBoxContainer.new()
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = BAR_MARGIN
	bar.offset_top = BAR_MARGIN
	bar.offset_right = -BAR_MARGIN
	bar.add_theme_constant_override(&"separation", BAR_SEPARATION)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", BAR_SEPARATION)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(row)
	var title: Label = _make_label("Toile de compétences", TITLE_FONT_SIZE, NAME_COLOR)
	NeonFonts.style_label(title, NeonFonts.title())
	row.add_child(title)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override(&"separation", BAR_SEPARATION)
	_tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_tabs)
	var info_row := HBoxContainer.new()
	info_row.add_theme_constant_override(&"separation", BAR_SEPARATION * 2)
	info_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(info_row)
	_level_bar = HeroLevelBar.new()
	_level_bar.custom_minimum_size.x = LEVEL_BAR_WIDTH
	info_row.add_child(_level_bar)
	_info_label = _make_label("", INFO_FONT_SIZE, CRYSTALS_COLOR)
	NeonFonts.style_label(_info_label, NeonFonts.title())
	_info_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info_row.add_child(_info_label)
	var help_button: Button = _make_button("?", _on_help_pressed)
	help_button.custom_minimum_size = HELP_BUTTON_SIZE
	help_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info_row.add_child(help_button)
	bar.add_child(_make_help())
	return bar


func _make_help() -> Control:
	_help = PanelContainer.new()
	_help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_help.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_help.custom_minimum_size = Vector2(HELP_WIDTH, 0.0)
	var style := StyleBoxFlat.new()
	style.bg_color = TIP_BACKGROUND
	style.border_color = TIP_BORDER
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(10.0)
	_help.add_theme_stylebox_override(&"panel", style)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_help.add_child(box)
	for line: String in HELP_LINES:
		var label: Label = _make_label(line, HELP_FONT_SIZE, TEXT_COLOR)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(label)
	_help.visible = false
	return _help


func _make_bottom_bar() -> Control:
	var bar := HBoxContainer.new()
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_left = BAR_MARGIN
	bar.offset_right = -BAR_MARGIN
	bar.offset_bottom = -BAR_MARGIN
	bar.offset_top = -BAR_MARGIN - BUTTON_SIZE.y
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar.add_theme_constant_override(&"separation", BAR_SEPARATION)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_message_label = _make_label("", MESSAGE_FONT_SIZE, TEXT_COLOR)
	_message_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(_message_label)
	bar.add_child(_make_button("Refaire l'arbre", _on_respec_pressed))
	bar.add_child(_make_button("Retour", _on_back_pressed))
	return bar


func _make_tooltip() -> Control:
	_tip = PanelContainer.new()
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.custom_minimum_size = Vector2(TIP_WIDTH, 0.0)
	var style := StyleBoxFlat.new()
	style.bg_color = TIP_BACKGROUND
	style.border_color = TIP_BORDER
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(10.0)
	_tip.add_theme_stylebox_override(&"panel", style)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.add_child(box)
	_tip_name = _make_label("", TIP_NAME_FONT_SIZE, NAME_COLOR)
	box.add_child(_tip_name)
	_tip_text = _make_label("", TIP_TEXT_FONT_SIZE, TEXT_COLOR)
	_tip_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_tip_text)
	_tip_drawback = _make_label("", TIP_TEXT_FONT_SIZE, REFUSAL_COLOR)
	_tip_drawback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_tip_drawback)
	_tip_cost = _make_label("", TIP_TEXT_FONT_SIZE, CRYSTALS_COLOR)
	_tip_cost.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_tip_cost)
	_tip.visible = false
	return _tip


func _make_confirmation() -> Control:
	_confirm = Control.new()
	_confirm.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm.mouse_filter = Control.MOUSE_FILTER_STOP  # The web cannot be used while it is open.
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = DIM_COLOR
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_confirm.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_confirm.add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", BAR_SEPARATION * 2)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(column)
	_confirm_label = _make_label("", INFO_FONT_SIZE, TEXT_COLOR)
	_confirm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_confirm_label)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override(&"separation", BAR_SEPARATION * 2)
	column.add_child(buttons)
	buttons.add_child(_make_button("Oui, refaire", _on_respec_confirmed))
	buttons.add_child(_make_button("Annuler", _on_respec_cancelled))
	_confirm.visible = false
	return _confirm


## Rebuilds the tabs, the top line and the look of the nodes from the progress.
func _refresh() -> void:
	for child: Node in _tabs.get_children():
		_tabs.remove_child(child)
		child.queue_free()
	for spec_id: String in _unlocked:
		var tab: Button = _make_button("%s niv %d" % [_spec_name(spec_id), _web.level_for(_hero_view(spec_id).earned)], _on_tab_pressed.bind(spec_id))
		tab.custom_minimum_size = TAB_SIZE
		tab.add_theme_font_size_override(&"font_size", TAB_FONT_SIZE)
		tab.toggle_mode = true
		tab.button_pressed = spec_id == _spec_id
		_tabs.add_child(tab)
	if _spec_id.is_empty():
		_info_label.text = "Aucun héros débloqué."
		_level_bar.visible = false
		_canvas.placed = PackedStringArray()
		_canvas.placeable = PackedStringArray()
		_canvas.queue_redraw()
		return
	var hero: SaveProgress.HeroProgress = _hero_view(_spec_id)
	var placed: PackedStringArray = _web.placed_ids(_spec_id, _progress)
	var placed_count: int = placed.size() - (1 if _web.start_of(_spec_id) != null else 0)
	_level_bar.visible = true
	_level_bar.show_progress(_web.level_progress(hero.earned))
	_info_label.text = "Cristaux : %d     Cases : %d / %d" % [hero.crystals, placed_count, _web.slots_for(hero.earned)]
	var placeable := PackedStringArray()
	for web_node: SkillWeb.WebNode in _web.nodes():
		if _web.refusal(_spec_id, web_node.id, _progress).is_empty():
			placeable.append(web_node.id)
	_canvas.placed = placed
	_canvas.placeable = placeable
	_canvas.hero_color = HERO_COLORS.get(_spec_id, DEFAULT_HERO_COLOR)
	_canvas.queue_redraw()


## The hero's progression without creating an entry ([method SaveProgress.hero] would).
func _hero_view(spec_id: String) -> SaveProgress.HeroProgress:
	if _progress != null and _progress.heroes.has(spec_id):
		return _progress.heroes[spec_id] as SaveProgress.HeroProgress
	return SaveProgress.HeroProgress.new()


func _spec_name(spec_id: String) -> String:
	for spec: SpecializationDef in _specs.specs:
		if spec.id == spec_id:
			return spec.display_name
	return spec_id


func _set_message(text: String, color: Color) -> void:
	_message_label.text = text
	_message_label.add_theme_color_override(&"font_color", color)


func _make_button(text: String, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE  # Space starts waves: a focused button must not react to it.
	button.custom_minimum_size = BUTTON_SIZE
	button.add_theme_font_size_override(&"font_size", BUTTON_FONT_SIZE)
	button.pressed.connect(on_pressed)
	return button


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	return label


## « ? »: shows or hides the help lines.
func _on_help_pressed() -> void:
	_help.visible = not _help.visible


func _on_tab_pressed(spec_id: String) -> void:
	_spec_id = spec_id
	_set_message("", TEXT_COLOR)
	# Deferred: _refresh frees the tab button whose pressed signal is still being emitted.
	_refresh.call_deferred()


func _on_node_clicked(node_id: String) -> void:
	if _spec_id.is_empty():
		return
	var refused: String = _web.allocate(_spec_id, node_id, _progress)
	if not refused.is_empty():
		_set_message(refused, REFUSAL_COLOR)
		return
	var placed_node: SkillWeb.WebNode = _web.node(node_id)
	_set_message("« %s » posée (−%d cristaux)." % [placed_node.display_name, placed_node.cost], SUCCESS_COLOR)
	_refresh()
	_tip.visible = false
	progress_changed.emit()


func _on_node_hovered(node_id: String, at: Vector2) -> void:
	var web_node: SkillWeb.WebNode = null if node_id.is_empty() else _web.node(node_id)
	if web_node == null or _confirm.visible:
		_tip.visible = false
		return
	_tip_name.text = web_node.display_name
	_tip_text.text = web_node.description
	_tip_drawback.text = "" if web_node.drawback.is_empty() else "Prix à payer : %s" % web_node.drawback
	_tip_drawback.visible = not web_node.drawback.is_empty()
	var state := ""
	if web_node.size == SkillWeb.START_SIZE:
		state = "Départ (gratuit)"
	elif _web.placed_ids(_spec_id, _progress).has(node_id):
		state = "Posée — %d cristaux" % web_node.cost
	else:
		state = "Prix : %d cristaux" % web_node.cost
		var refused: String = _web.refusal(_spec_id, node_id, _progress)
		if not refused.is_empty():
			state += "\n" + refused
	_tip_cost.text = state
	_tip.reset_size()
	var screen: Vector2 = _tip.get_viewport_rect().size
	var corner: Vector2 = at + TIP_OFFSET
	corner.x = minf(corner.x, screen.x - _tip.size.x)
	corner.y = minf(corner.y, screen.y - _tip.size.y)
	_tip.position = corner.max(Vector2.ZERO)
	_tip.visible = true


func _on_respec_pressed() -> void:
	if _spec_id.is_empty():
		return
	_confirm_label.text = "Refaire l'arbre de %s ?\nToutes ses cases sont retirées (le départ reste) ;\n%d %% des cristaux dépensés sont rendus. Le niveau ne change pas." % [
		_spec_name(_spec_id), roundi(_web.respec_refund * 100.0)]
	_tip.visible = false
	_confirm.visible = true


func _on_respec_confirmed() -> void:
	_confirm.visible = false
	var given_back: int = _web.respec(_spec_id, _progress)
	_set_message("Arbre refait : +%d cristaux rendus." % given_back, SUCCESS_COLOR)
	_refresh()
	progress_changed.emit()


func _on_respec_cancelled() -> void:
	_confirm.visible = false


func _on_back_pressed() -> void:
	_confirm.visible = false
	_tip.visible = false
	visible = false
	closed.emit()
