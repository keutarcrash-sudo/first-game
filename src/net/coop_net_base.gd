## Base of [CoopHost] and CoopGuest (coop 2a): declares the three RPCs of a co-op game once, so
## the names, signatures and transfer modes cannot differ between the two sides.
## The host node and the guest node MUST both be named "CoopNet" and sit at the same path
## under their multiplayer root, or Godot cannot route the calls.
##
## RPC handlers are final here: they forward to overridable hooks.
## [CoopHost] overrides [method _on_guest_input] and [method _on_guest_ready]; the guest
## overrides [method _on_snapshot] and [method _on_event].
class_name CoopNetBase
extends Node

## Fixed node name on every peer.
const NODE_NAME := &"CoopNet"


## Host to guests, 20 times a second: [method WorldSnapshot.to_wire] of the world.
@rpc("authority", "call_remote", "unreliable_ordered")
func _snapshot(data: Array) -> void:
	_on_snapshot(data)


## Host to guests, reliable: a named event ([code]coin_dropped[/code], [code]shot[/code],
## [code]run_ended[/code]...) with its arguments (see [WorldView.on_event]).
@rpc("authority", "call_remote", "reliable")
func _event(event_name: StringName, args: Array) -> void:
	_on_event(event_name, args)


## Guest to host: the guest's own hero position, the point aimed at (world) and whether it moves.
@rpc("any_peer", "call_remote", "unreliable_ordered")
func _guest_input(pos: Vector2, aim: Vector2, moving: bool) -> void:
	_on_guest_input(multiplayer.get_remote_sender_id(), pos, aim, moving)


## Guest to host, once its game is ready to display: asks for the path, towers and coins.
@rpc("any_peer", "call_remote", "reliable")
func _guest_ready() -> void:
	_on_guest_ready(multiplayer.get_remote_sender_id())


## Guest side: sends the local hero state to the host.
func send_input(pos: Vector2, aim: Vector2, moving: bool) -> void:
	_guest_input.rpc_id(1, pos, aim, moving)


## Guest side: tells the host the game is displayed and a full state is wanted.
func send_ready() -> void:
	_guest_ready.rpc_id(1)


## Hook: a snapshot arrived (guest). Default: ignored.
func _on_snapshot(_data: Array) -> void:
	pass


## Hook: an event arrived (guest). Default: ignored.
func _on_event(_event_name: StringName, _args: Array) -> void:
	pass


## Hook: a guest sent its input (host). Default: ignored.
func _on_guest_input(_peer_id: int, _pos: Vector2, _aim: Vector2, _moving: bool) -> void:
	pass


## Hook: a guest is ready (host). Default: ignored.
func _on_guest_ready(_peer_id: int) -> void:
	pass
