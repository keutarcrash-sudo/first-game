## Integration check for SignalingClient against the real Node server
## (tools/signaling/server.js, launched on a free port and always killed at the end).
## Run with: godot --headless -s res://tests/unit/net/signaling_client_check.gd
## Prints "SIGNALING CLIENT OK" or "SIGNALING CLIENT FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

var _pid: int = -1


func _init() -> void:
	_main()


func _main() -> void:
	var failed: String = await _run()
	if _pid > 0:
		OS.kill(_pid)
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("SIGNALING CLIENT OK")
	else:
		print("SIGNALING CLIENT FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _free_port() -> int:
	var probe := TCPServer.new()
	for candidate in range(24700, 24800):
		if probe.listen(candidate, "127.0.0.1") == OK:
			probe.stop()
			return candidate
	return 0


## Waits for [param sig] to fire (collecting its arguments) or [param seconds] to pass.
func _wait(sig: Signal, seconds: float = 5.0) -> Array:
	var box: Array = [false, []]
	var cb := func(a: Variant = null, b: Variant = null) -> void:
		box[0] = true
		box[1] = [a, b]
	sig.connect(cb)
	var waited := 0.0
	while not box[0] and waited < seconds:
		await create_timer(0.05).timeout
		waited += 0.05
	sig.disconnect(cb)
	return box


func _client() -> SignalingClient:
	var client := SignalingClient.new()
	client.connect_timeout = 3.0
	root.add_child(client)
	return client


func _run() -> String:
	var port: int = _free_port()
	if port == 0:
		return "no free port"
	OS.set_environment("PORT", str(port))
	var server_js: String = ProjectSettings.globalize_path("res://tools/signaling/server.js")
	_pid = OS.create_process("node", [server_js])
	if _pid <= 0:
		return "node launch"
	var url := "ws://127.0.0.1:%d" % port
	await create_timer(1.0).timeout

	var host := _client()
	host.connect_to(url)
	host.create_room()
	var created: Array = await _wait(host.room_created)
	if not created[0]:
		return "room_created fires"
	var code: String = created[1][0]
	if code.length() != 4 or created[1][1] != 1:
		return "created code and id 1"

	var guest := _client()
	guest.connect_to(url)
	guest.join_room(code)
	var host_seen: Array = [false]
	host.peer_joined.connect(func(id: int) -> void: host_seen[0] = id == 2)
	var joined: Array = await _wait(guest.room_joined)
	if not joined[0] or joined[1][0] != code or joined[1][1] != 2:
		return "room_joined id 2"
	await create_timer(0.3).timeout
	if not host_seen[0]:
		return "host sees peer_joined 2"

	var payload := {"kind": "offer", "sdp": "abc"}
	var at_guest: Array = [{}, 0]
	guest.signal_received.connect(func(from_id: int, data: Dictionary) -> void: at_guest[0] = data; at_guest[1] = from_id)
	host.send_signal(2, payload)
	await create_timer(0.4).timeout
	if at_guest[0] != payload or at_guest[1] != 1:
		return "signal host -> guest"
	var at_host: Array = [{}, 0]
	host.signal_received.connect(func(from_id: int, data: Dictionary) -> void: at_host[0] = data; at_host[1] = from_id)
	guest.send_signal(1, {"kind": "answer", "sdp": "xyz"})
	await create_timer(0.4).timeout
	if at_host[0] != {"kind": "answer", "sdp": "xyz"} or at_host[1] != 2:
		return "signal guest -> host"

	var stranger := _client()
	stranger.connect_to(url)
	stranger.join_room("ZZZZ")
	var err: Array = await _wait(stranger.room_error)
	if not err[0] or err[1][0] != "not_found":
		return "unknown code -> not_found"

	var left: Array = await _wait_peer_left(host, guest)
	if not left[0] or left[1] != 2:
		return "peer_left on guest close"
	var guest2 := _client()
	guest2.connect_to(url)
	guest2.join_room(code)
	var hl: Array = [false]
	guest2.host_left.connect(func() -> void: hl[0] = true)
	await _wait(guest2.room_joined)
	host.close()
	await create_timer(0.5).timeout
	if not hl[0]:
		return "host_left on host close"

	# Host's server dies after the room exists -> disconnected (not failed).
	var port2: int = _free_port()
	OS.set_environment("PORT", str(port2))
	var pid2: int = OS.create_process("node", [server_js])
	await create_timer(1.0).timeout
	var lone := _client()
	lone.connect_to("ws://127.0.0.1:%d" % port2)
	lone.create_room()
	var made: Array = await _wait(lone.room_created)
	var failed_seen: Array = [false]
	lone.failed.connect(func() -> void: failed_seen[0] = true)
	OS.kill(pid2)
	var dc: Array = await _wait(lone.disconnected)
	if not made[0] or not dc[0] or failed_seen[0]:
		return "server killed after room -> disconnected only"

	var dead := _client()
	dead.connect_to("ws://127.0.0.1:%d" % _free_port())
	dead.create_room()
	var fail: Array = await _wait(dead.failed)
	if not fail[0]:
		return "closed port -> failed"
	return ""


func _wait_peer_left(host: SignalingClient, guest: SignalingClient) -> Array:
	var box: Array = [false, 0]
	host.peer_left.connect(func(id: int) -> void: box[0] = true; box[1] = id)
	guest.close()
	await create_timer(0.5).timeout
	return box
