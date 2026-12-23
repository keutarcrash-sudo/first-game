## The coloured dots of the players who voted for one option (coop 4b, Démocrachie): a small row
## drawn under a choice. The static helpers are shared with the world map.
class_name VoteDots
extends Control

const RADIUS := 7.0
const SPACING := 18.0
const OUTLINE := 2.0
const HEIGHT := 18.0

var _colors: Array[Color] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(0.0, HEIGHT)


## Shows one dot per colour of [param colors].
func set_colors(colors: Array[Color]) -> void:
	_colors = colors.duplicate()
	queue_redraw()


## The colours shown.
func colors() -> Array[Color]:
	return _colors.duplicate()


## Draws the dots of [param colors] on [param canvas], centred on [param center].
static func draw_dots(canvas: CanvasItem, center: Vector2, colors: Array[Color]) -> void:
	var x: float = center.x - SPACING * float(colors.size() - 1) * 0.5
	for color: Color in colors:
		canvas.draw_circle(Vector2(x, center.y), RADIUS + OUTLINE, Color.BLACK)
		canvas.draw_circle(Vector2(x, center.y), RADIUS, color)
		x += SPACING


## Turns a [code]votes[/code] tally ([code]{option: [peer_id, ...]}[/code]) into
## [code]{option: Array[Color]}[/code]: the colour of a player is [param team_colors] at its rank in
## [param ranks] (the lobby's peer ids, sorted). An entry may also be [code]{peer_id: count}[/code]
## (the shop): one dot per copy asked. Damaged entries are skipped.
static func colors_by_option(tally: Dictionary, ranks: Array[int], team_colors: PackedColorArray) -> Dictionary:
	var out: Dictionary = {}
	for option: Variant in tally:
		if not option is String or team_colors.is_empty():
			continue
		var peers: Array = []
		if tally[option] is Array:
			peers = (tally[option] as Array).filter(func(peer: Variant) -> bool: return peer is int)
		elif tally[option] is Dictionary:
			for peer: Variant in tally[option]:
				var count: Variant = tally[option][peer]
				if peer is int and count is int:
					for copy: int in clampi(count, 0, MajorityVote.MAX_COPIES):
						peers.append(peer)
		else:
			continue
		peers.sort()
		var colors: Array[Color] = []
		for peer: int in peers:
			colors.append(team_colors[clampi(ranks.find(peer), 0, team_colors.size() - 1)])
		out[option] = colors
	return out


## Puts the voters' dots of a [code]votes[/code] tally on the screens that are voted: the map (its
## options are place numbers), the rest and, when given, the shop. Shared by the host and the guests.
static func show_tally(tally: Dictionary, ranks: Array[int], team_colors: PackedColorArray, map_screen: WorldMapScreen, rest_screen: RestScreen, shop_screen: ShopScreen) -> void:
	var dots: Dictionary = colors_by_option(tally, ranks, team_colors)
	var places: Dictionary = {}
	for option: String in dots:
		if option.is_valid_int():
			places[option.to_int()] = dots[option]
	map_screen.set_vote_dots(places)
	rest_screen.set_vote_dots(dots)
	if shop_screen != null:
		shop_screen.set_votes(tally, dots)


func _draw() -> void:
	draw_dots(self, size * 0.5, _colors)
