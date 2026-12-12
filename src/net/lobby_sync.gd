## Keeps the online co-op lobby ([LobbyState]) identical on every peer through
## RPC. The host (peer id 1) holds the authoritative state, validates every
## request and broadcasts the result; guests only display what they receive.
## Must be a child named "LobbySync" at the same path on all peers.
class_name LobbySync
extends Node

## Emitted after the lobby state changed (host: after applying; guest: after receiving).
signal state_changed(state: LobbyState)
## Emitted on every peer when the host starts the game.
signal launched(state: LobbyState)

## Current lobby state. On a guest it is replaced by each received snapshot.
var state: LobbyState

var _spec_ids: PackedStringArray = PackedStringArray()


## Sets the initial state and the hero ids a player may pick.
func setup(initial_state: LobbyState, spec_ids: PackedStringArray) -> void:
	state = initial_state
	_spec_ids = spec_ids


## Asks to rename the local player (host applies directly, guest asks the host).
func request_name(player_name: String) -> void:
	if multiplayer.is_server():
		_apply_name(multiplayer.get_unique_id(), player_name)
	else:
		_rpc_name.rpc_id(1, player_name)


## Asks to pick a hero for the local player.
func request_spec(spec_id: String) -> void:
	if multiplayer.is_server():
		_apply_spec(multiplayer.get_unique_id(), spec_id)
	else:
		_rpc_spec.rpc_id(1, spec_id)


## Asks to set the local player's ready flag (named so to avoid clashing with Node.request_ready).
func request_ready_flag(is_ready: bool) -> void:
	if multiplayer.is_server():
		_apply_ready(multiplayer.get_unique_id(), is_ready)
	else:
		_rpc_ready.rpc_id(1, is_ready)


## Host only: adds a newly connected peer and broadcasts the state.
func host_add_peer(peer_id: int, player_name: String) -> void:
	if not _require_host("host_add_peer"):
		return
	if state.add_player(peer_id, player_name):
		_broadcast()


## Host only: removes a peer and broadcasts the state.
func host_remove_peer(peer_id: int) -> void:
	if not _require_host("host_remove_peer"):
		return
	state.remove_player(peer_id)
	_broadcast()


## Host only: selects the game mode.
func host_set_mode(mode_id: String) -> void:
	if _require_host("host_set_mode") and state.set_mode(mode_id):
		_broadcast()


## Host only: turns the start countdown on or off.
func host_set_countdown(enabled: bool) -> void:
	if _require_host("host_set_countdown"):
		state.set_countdown(enabled)
		_broadcast()


## Host only: launches the game on every peer. Returns false if not everyone is ready.
func host_launch() -> bool:
	if not _require_host("host_launch") or not state.can_start():
		return false
	_launch.rpc()
	return true


@rpc("any_peer", "call_remote", "reliable")
func _rpc_name(player_name: String) -> void:
	if multiplayer.is_server():
		_apply_name(multiplayer.get_remote_sender_id(), player_name)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_spec(spec_id: String) -> void:
	if multiplayer.is_server():
		_apply_spec(multiplayer.get_remote_sender_id(), spec_id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_ready(is_ready: bool) -> void:
	if multiplayer.is_server():
		_apply_ready(multiplayer.get_remote_sender_id(), is_ready)


@rpc("authority", "call_local", "reliable")
func _apply_state(data: Dictionary) -> void:
	if multiplayer.is_server():
		state_changed.emit(state)  # the host already holds the truth
		return
	var received: LobbyState = LobbyState.from_dict(data)
	if received == null:
		push_warning("LobbySync: état de salon invalide reçu, ignoré")
		return
	state = received
	state_changed.emit(state)


@rpc("authority", "call_local", "reliable")
func _launch() -> void:
	launched.emit(state)


func _apply_name(peer_id: int, player_name: String) -> void:
	if state.set_name(peer_id, player_name):
		_broadcast()


func _apply_spec(peer_id: int, spec_id: String) -> void:
	if _spec_ids.has(spec_id) and state.set_spec(peer_id, spec_id):
		_broadcast()


func _apply_ready(peer_id: int, is_ready: bool) -> void:
	if state.set_ready(peer_id, is_ready):
		_broadcast()


func _broadcast() -> void:
	_apply_state.rpc(state.to_dict())


func _require_host(method: String) -> bool:
	if multiplayer.is_server():
		return true
	push_warning("LobbySync.%s: réservé à l'hôte" % method)
	return false
