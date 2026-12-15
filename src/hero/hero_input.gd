## Where a [Hero] reads its movement and aim from. This base class is idle (no move,
## aims at nothing); [LocalHeroInput] reads the keyboard and mouse, [RemoteHeroInput]
## is filled in by the network.
class_name HeroInput
extends RefCounted


## Movement direction (length up to 1, [code]Vector2.ZERO[/code] when still).
func move_vector() -> Vector2:
	return Vector2.ZERO


## The point aimed at, in world coordinates.
func aim_point() -> Vector2:
	return Vector2.ZERO


## Whether the hero walks by itself along [method move_vector]. A hero whose position is imposed
## from elsewhere (a remote player) returns false: [method move_vector] then only tells which way
## it goes (for the animation, the charge of Tir chargé, [method Hero.move_direction]).
func moves_hero() -> bool:
	return true
