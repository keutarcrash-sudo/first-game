## The local player's input: the move_* actions and the mouse position.
class_name LocalHeroInput
extends HeroInput

var _reference: Node2D


## [param reference] is the node whose world mouse position is read (usually the hero).
func _init(reference: Node2D) -> void:
	_reference = reference


## Current movement from the move_* actions (get_vector caps the length at 1).
func move_vector() -> Vector2:
	return Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")


## The mouse position in the world.
func aim_point() -> Vector2:
	return _reference.get_global_mouse_position()
