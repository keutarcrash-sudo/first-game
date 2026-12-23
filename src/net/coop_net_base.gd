## Base of [CoopHost] and CoopGuest (coop 2a): declares the RPCs of a co-op game once, so
## the names, signatures and transfer modes cannot differ between the two sides.
## The host node and the guest node MUST both be named "CoopNet" and sit at the same path
## under their multiplayer root, or Godot cannot route the calls.
##
## RPC handlers are final here: they forward to overridable hooks.
## [CoopHost] overrides [method _on_guest_input], [method _on_guest_ready],
## [method _on_guest_resync], [method _on_guest_profile], [method _on_guest_cast], [method _on_guest_designate] and [method _on_guest_choice]; the guest overrides [method _on_snapshot], [method _on_event] and [method _on_fx].
class_name CoopNetBase
extends Node

## Fixed node name on every peer.
const NODE_NAME := &"CoopNet"


## The banner shown on every screen when a hero comes back: « Pseudo revient : −N or », plus
## « · −M PV cristal » when the crystal paid ([param crystal_hp] is rounded for display).
static func respawn_text(player_name: String, gold: int, crystal_hp: float) -> String:
	var text: String = "%s revient : −%d or" % [player_name, gold]
	if crystal_hp > 0.0:
		text += " · −%d PV cristal" % roundi(crystal_hp)
	return text


## The banner shown on every screen when a shop item is given: « Pseudo reçoit Objet ».
static func shop_text(player_name: String, item_name: String) -> String:
	return "%s reçoit %s" % [player_name, item_name]


## Host to guests, 20 times a second: [method WorldSnapshot.to_wire] of the world.
@rpc("authority", "call_remote", "unreliable_ordered")
func _snapshot(data: Array) -> void:
	_on_snapshot(data)


## Host to guests, reliable: a named event ([code]coin_dropped[/code], [code]shot[/code],
## [code]run_ended[/code]...) with its arguments (see [WorldView.on_event]).
@rpc("authority", "call_remote", "reliable")
func _event(event_name: StringName, args: Array) -> void:
	_on_event(event_name, args)


## Host to guests, unreliable: a hero or tower shot (arguments of the [code]shot[/code] event, see
## [method WorldView.on_event]). Shots are cosmetic and numerous: they must never fill the reliable
## buffer, so a lost one is simply not drawn. Handled like a [code]shot[/code] [method _event].
@rpc("authority", "call_remote", "unreliable_ordered")
func _shot(args: Array) -> void:
	_on_event(&"shot", args)


## Host to guests, 20 times a second with each snapshot: the visual effects of the moment (coop 2b).
## [param batch] is a list of [code][kind: StringName, args: Array][/code] entries whose first one is
## [code][&"t", [host_ms]][/code] (see [FxCodec]). Cosmetic and lossy: a lost batch is simply not drawn.
@rpc("authority", "call_remote", "unreliable_ordered")
func _fx(batch: Array) -> void:
	_on_fx(batch)


## Guest to host: the guest's own hero position, the point aimed at (world) and whether it moves.
@rpc("any_peer", "call_remote", "unreliable_ordered")
func _guest_input(pos: Vector2, aim: Vector2, moving: bool) -> void:
	_on_guest_input(multiplayer.get_remote_sender_id(), pos, aim, moving)


## Guest to host, once its game is ready to display: asks for the path, towers and coins.
@rpc("any_peer", "call_remote", "reliable")
func _guest_ready() -> void:
	_on_guest_ready(multiplayer.get_remote_sender_id())


## Guest to host, reliable: the guest lost part of the stream (its tab slept) and wants the full
## state again (path, towers, coins, announced zones). Honoured only for a ready guest, at most once
## a second.
@rpc("any_peer", "call_remote", "reliable")
func _guest_resync() -> void:
	_on_guest_resync(multiplayer.get_remote_sender_id())


## Guest to host, reliable, once, before the first [method _guest_ready]: the guest's saved
## progression for its hero ([method SaveProgress.to_profile]). The host applies it at most once.
@rpc("any_peer", "call_remote", "reliable")
func _guest_profile(data: Dictionary) -> void:
	_on_guest_profile(multiplayer.get_remote_sender_id(), data)


## Guest to host, reliable: the guest casts the ability in [param slot] toward the world point
## [param aim] (coop 2b). The host validates it and casts with the guest hero's caster, or answers
## with a [code]cast_rejected[/code] event.
@rpc("any_peer", "call_remote", "reliable")
func _guest_cast(slot: StringName, aim: Vector2) -> void:
	_on_guest_cast(multiplayer.get_remote_sender_id(), slot, aim)


## Guest to host, reliable: the guest designates the enemy [param enemy_id] (coop 2b), like a left click
## of the host; the last designation received wins. An unknown id is ignored.
@rpc("any_peer", "call_remote", "reliable")
func _guest_designate(enemy_id: int) -> void:
	_on_guest_designate(multiplayer.get_remote_sender_id(), enemy_id)


## Guest to host, reliable: a choice between two waves (coop 3). [param kind] is [code]card[/code]
## ([code][card_id][/code]), [code]reroll[/code] ([code][][/code]), [code]treasure_item[/code]
## ([code][item_id][/code]), [code]treasure_plan[/code] ([code][plan_id][/code]), [code]ready[/code] ([code][ready, seq][/code], coop 4a) or
## [code]vote[/code] ([code][seq, option][/code], coop 4b); [param payload] is untrusted.
@rpc("any_peer", "call_remote", "reliable")
func _guest_choice(kind: StringName, payload: Array) -> void:
	_on_guest_choice(multiplayer.get_remote_sender_id(), kind, payload)


## Guest side: sends a choice to the host (see [method _guest_choice]).
func send_choice(kind: StringName, payload: Array) -> void:
	_guest_choice.rpc_id(1, kind, payload)


## Guest side: sends the local hero state to the host.
func send_input(pos: Vector2, aim: Vector2, moving: bool) -> void:
	_guest_input.rpc_id(1, pos, aim, moving)


## Guest side: sends the saved progression of its hero to the host (see [method _guest_profile]).
func send_profile(data: Dictionary) -> void:
	_guest_profile.rpc_id(1, data)


## Guest side: asks the host to cast [param slot] toward [param aim] (see [method _guest_cast]).
func send_cast(slot: StringName, aim: Vector2) -> void:
	_guest_cast.rpc_id(1, slot, aim)


## Guest side: designates the enemy [param enemy_id] (see [method _guest_designate]).
func send_designate(enemy_id: int) -> void:
	_guest_designate.rpc_id(1, enemy_id)


## Guest side: tells the host the game is displayed and a full state is wanted.
func send_ready() -> void:
	_guest_ready.rpc_id(1)


## Hook: a snapshot arrived (guest). Default: ignored.
func _on_snapshot(_data: Array) -> void:
	pass


## Guest side: asks the host for the full state again.
func send_resync() -> void:
	_guest_resync.rpc_id(1)


## Hook: an effects batch arrived (guest). Default: ignored.
func _on_fx(_batch: Array) -> void:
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


## Hook: a guest asks for a resync (host). Default: ignored.
func _on_guest_resync(_peer_id: int) -> void:
	pass


## Hook: a guest sent its saved progression (host). [param data] is untrusted. Default: ignored.
func _on_guest_profile(_peer_id: int, _data: Variant) -> void:
	pass


## Hook: a guest casts an ability (host). [param slot] and [param aim] are untrusted. Default: ignored.
func _on_guest_cast(_peer_id: int, _slot: StringName, _aim: Vector2) -> void:
	pass


## Hook: a guest made a choice (host). [param kind] and [param payload] are untrusted. Default: ignored.
func _on_guest_choice(_peer_id: int, _kind: StringName, _payload: Array) -> void:
	pass


## Hook: a guest designates an enemy (host). [param enemy_id] is untrusted. Default: ignored.
func _on_guest_designate(_peer_id: int, _enemy_id: int) -> void:
	pass
