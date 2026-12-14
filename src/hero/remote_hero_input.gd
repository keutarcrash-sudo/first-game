## Input of a hero driven from elsewhere (a remote player): the network fills in the fields.
class_name RemoteHeroInput
extends HeroInput

## Movement direction (length up to 1).
var move := Vector2.ZERO
## Whether the hero walks along [member move] by itself. Set to false when the hero is placed at
## the position its player reports (co-op host): [member move] then only tells which way it goes.
var walks := true
## The point aimed at, in world coordinates.
var aim := Vector2.ZERO


func move_vector() -> Vector2:
	return move


func aim_point() -> Vector2:
	return aim


func moves_hero() -> bool:
	return walks
