## Integration check of the Démocrachie votes on the world map and at the rest (coop 4b): the real
## main scene three times (host + 2 guests) over ENet on 127.0.0.1, with an injected host clock and
## seed; clicks go through the screens' own buttons. Also: Dictat pur still moves at once.
## Run with: godot --headless -s res://tests/unit/net/coop_vote_check.gd
## Prints "COOP VOTE OK" or "COOP VOTE FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.


## Keeps the `[coop]` lines printed, to check the log format and what the guests were told.
class Spy:
	extends Logger

	var lines: PackedStringArray = []

	func _log_message(message: String, _error: bool) -> void:
		if message.begins_with("[coop]"):
			lines.append(message.strip_edges())

	func count(line: String) -> int:
		return lines.count(line)


var _spy := Spy.new()
var _mains: Array[Node] = []  # Host, guest A, guest B.
var _clients: Array[ENetMultiplayerPeer] = []
var _ids: Array[int] = [1]
var _host: CoopHost
var _state: GameState
var _run_map: WorldRun
var _fake_ms := 1000


func _init() -> void:
	_main()


func _main() -> void:
	OS.add_logger(_spy)
	var failed: String = await _run()
	failed = _errors.verdict(failed)
	paused = false
	print("COOP VOTE %s" % ("OK" if failed.is_empty() else "FAIL: " + failed))
	quit(0 if failed.is_empty() else 1)


func _wait() -> void:
	await create_timer(0.25).timeout


func _expire() -> void:
	_fake_ms += 46_000
	await _wait()


func _branch(branch_name: String, peer: ENetMultiplayerPeer) -> Node:
	var branch := Node.new()
	branch.name = branch_name
	root.add_child(branch)
	var api := SceneMultiplayer.new()
	set_multiplayer(api, NodePath("/root/" + branch_name))
	api.multiplayer_peer = peer
	var main: Node = (load("res://src/game/main.tscn") as PackedScene).instantiate()
	main.name = "Main"
	branch.add_child(main)
	_mains.append(main)
	return main


func _map(i: int) -> WorldMapScreen:
	return _mains[i].get("_map_screen")


func _rest(i: int) -> RestScreen:
	return _mains[i].get("_rest_screen")


## Player [param i] clicks place [param index] of the first column.
func _click_place(i: int, index: int) -> void:
	(_map(i).get("_buttons")[index] as Button).pressed.emit()


func _click_rest(i: int, option: String) -> void:
	var names := {"heal": "_hero_button", "repair": "_crystal_button", "continue": "_back_button"}
	(_rest(i).get(names[option]) as Button).pressed.emit()


func _ready_button(i: int) -> ReadyButton:
	for child: Node in _mains[i].get_children():
		if child is ReadyButton:
			return child
	return null


func _tally() -> Dictionary:
	return (_host.get("_vote") as SingleVote).tally()


## Number of voters' dots player [param i] sees under [param option] (a place index or a rest choice).
func _dots(i: int, option: Variant) -> int:
	if option is int:
		return (_map(i).get("_vote_dots").get(option, []) as Array).size()
	return (_rest(i).get("_dots")[option] as VoteDots).colors().size()


## A new choosing map at the start of the world, every place of the first column of type [param type].
func _open_map(type: StringName) -> void:
	for place: Dictionary in _run_map.map.columns[0]:
		place["type"] = type
	_run_map.start_world(_run_map.map)
	if _state.phase == GameState.Phase.MAP:
		_state.begin_build()  # A new screen: a new number and countdown.
	_state.begin_map()
	_mains[0].call("_open_map", true)
	_fake_ms += 1000  # A snapshot goes out: the guests' phase follows.
	await _wait()


## Enters a rest with the hero and the crystal hurt by [param hero_lost] / [param crystal_lost].
func _open_rest(hero_lost: float, crystal_lost: float) -> void:
	await _open_map(WorldMap.REST)
	for hero: Hero in (_mains[0].get("_roster") as HeroRoster).all():
		hero.health().current = hero.health().max_hp - hero_lost
	var crystal: Crystal = _mains[0].get("_crystal")
	crystal.current_hp = crystal.max_hp - crystal_lost
	_mains[0].call("_on_place_chosen", 0)
	await _wait()


func _run() -> String:
	await process_frame
	var port := 0
	var server := ENetMultiplayerPeer.new()
	for candidate in range(25100, 25200):
		if server.create_server(candidate, 3) == OK:
			port = candidate
			break
	if port == 0:
		return "no free port"
	_branch("Host", server)
	for branch_name: String in ["GuestA", "GuestB"]:
		var client := ENetMultiplayerPeer.new()
		if client.create_client("127.0.0.1", port) != OK:
			return "client create"
		_branch(branch_name, client)
		_clients.append(client)
		var waited := 0
		while client.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED and waited < 300:
			await process_frame
			waited += 1
		if client.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
			return "connect"
		_ids.append(client.get_unique_id())
	await _wait()

	var host_main: Node = _mains[0]
	var spec_id: String = (host_main.get("_specs") as SpecializationCatalog).specs[0].id
	var players: Array[Dictionary] = []
	for peer_id: int in _ids:
		players.append({"peer_id": peer_id, "name": "J%d" % players.size(), "spec_id": spec_id})
	for main: Node in _mains:
		main.set("_progress", SaveProgress.new())
		main.get("_start_menu").visible = false
	host_main.call("_on_spec_chosen", (host_main.get("_specs") as SpecializationCatalog).specs[0])
	_host = host_main.call("start_coop_host", players, false, true)
	if _host == null or not _host.mode_is_democracy():
		return "host in Démocrachie"
	_host.set_clock(func() -> int: return _fake_ms)
	for i: int in [1, 2]:
		if _mains[i].call("start_coop_guest", _ids[i], spec_id, players, false, true) == null:
			return "guest %d" % i
	await create_timer(1.0).timeout
	_state = host_main.get("_state")
	_run_map = host_main.get("_world_run")
	var column: Array = _run_map.map.columns[0]
	while column.size() < 3:
		column.append((column[0] as Dictionary).duplicate(true))
	var rng: RandomNumberGenerator = host_main.get("_rng")
	var rules: CoopRules = host_main.get("_coop_rules")
	_host.set_countdown(rules, true)

	# Map: every click is a vote; 2 against 1, decided at zero.
	await _open_map(WorldMap.SHOP)
	if _host.vote_kind() != &"map":
		return "a choosing map is voted"
	for i: int in 3:
		if not _map(i).visible or not (_map(i).get("_waiting_label") as Label).visible or (_map(i).get("_waiting_label") as Label).text != "Votez !":
			return "the map says « Votez ! » (player %d)" % i
	_click_place(0, 1)
	await _wait()
	if _state.phase != GameState.Phase.MAP or not _map(0).visible:
		return "the host's click only votes"
	_click_place(0, 0)  # He changes his mind.
	_click_place(1, 0)
	_click_place(2, 1)
	await _wait()
	for i: int in 3:
		if not _map(i).visible or _dots(i, 0) != 2 or _dots(i, 1) != 1:
			return "the dots (player %d): %d / %d" % [i, _dots(i, 0), _dots(i, 1)]
	if _map(1).get("_vote_dots")[1] != [(host_main.get("_team_colors") as PackedColorArray)[2 if _ids[2] > _ids[1] else 1]]:
		return "a dot has its player's colour"
	if _spy.count("[coop] vote peer=%d kind=map option=0" % _ids[1]) != 1:
		return "the vote is logged"
	await _expire()
	if _state.phase != GameState.Phase.PLACE or _run_map.node != 0:
		return "the majority's place is entered: phase %d node %d" % [_state.phase, _run_map.node]
	if _spy.count("[coop] vote_resolved kind=map result=0 tie=false") != 1 or _spy.count("[coop] got vote_resolved kind=map result=0 tie=false") != 2:
		return "vote_resolved reaches both guests: %s" % str(_spy.lines)
	for i: int in 3:
		if _map(i).visible:
			return "the map closes (player %d)" % i

	# One each: one of the three, the same for everyone, the same with the same seed.
	var drawn: Array[int] = []
	for turn: int in 2:
		await _open_map(WorldMap.SHOP)
		_spy.lines.clear()
		for i: int in 3:
			_click_place(i, i)
		await _wait()
		rng.seed = 11
		await _expire()
		if _state.phase != GameState.Phase.PLACE or _spy.count("[coop] got vote_resolved kind=map result=%d tie=true" % _run_map.node) != 2:
			return "a tie is drawn and told (turn %d): %s" % [turn, str(_spy.lines)]
		drawn.append(_run_map.node)
	if drawn[0] != drawn[1]:
		return "same seed, same place: %s" % str(drawn)

	# Nobody votes: a reachable place.
	await _open_map(WorldMap.SHOP)
	await _expire()
	if _state.phase != GameState.Phase.PLACE or not [0, 1, 2].has(_run_map.node):
		return "no vote: a reachable place"

	# Wrong screen number, unknown option or damaged payload: ignored.
	await _open_map(WorldMap.SHOP)
	var guest: CoopGuest = _mains[1].get("_coop_guest")
	var seq: int = guest.get("_vote_seq")
	for payload: Array in [[seq - 1, "0"], [seq, "9"], [seq, 0], ["x", "0"], [seq], [seq, "0", 1], [seq, ""]]:
		guest.send_choice(&"vote", payload)
	await _wait()
	if not _tally().is_empty():
		return "bad votes are ignored: %s" % str(_tally())
	for args: Array in [[], [1], ["1", {}], [seq, []], [seq, {"0": 3, 1: [1], "1": ["a"]}]]:
		guest.call("_on_event", &"votes", args)
	for args: Array in [[], [1.0, 1.0, true], [1, 1.0, true, true]]:
		guest.call("_on_event", &"rest_shown", args)
	if _rest(1).visible:
		return "damaged events are ignored"
	await _expire()

	# Rest: 2 « repair » against 1 « heal ».
	await _open_rest(30.0, 30.0)
	if _host.vote_kind() != &"rest":
		return "the rest is voted"
	for i: int in 3:
		if not _rest(i).visible or not (_rest(i).get("_vote_label") as Label).visible:
			return "every player sees the rest (player %d)" % i
	_click_rest(0, "heal")
	_click_rest(1, "repair")
	_click_rest(2, "repair")
	await _wait()
	var crystal: Crystal = host_main.get("_crystal")
	var hero: Hero = host_main.get("_hero")
	var crystal_before: float = crystal.current_hp
	if _state.phase != GameState.Phase.PLACE or crystal.current_hp != crystal_before:
		return "a rest click only votes"
	for i: int in 3:
		if _dots(i, "repair") != 2 or _dots(i, "heal") != 1:
			return "the rest's dots (player %d)" % i
	# A resync gives the rest and its votes back.
	_fake_ms += 2000
	_rest(1).close()
	guest.send_resync()
	await _wait()
	if not _rest(1).visible or _dots(1, "repair") != 2:
		return "a resync gives the rest back"
	await _expire()
	if _state.phase != GameState.Phase.BUILD or crystal.current_hp <= crystal_before or hero.health().current != hero.health().max_hp - 30.0:
		return "the crystal is repaired, not the heroes"
	for i: int in 3:
		if _rest(i).visible:
			return "the rest closes (player %d)" % i

	# All full: « Continuer » is the only choice.
	await _open_rest(0.0, 0.0)
	for i: int in 3:
		var back: Button = _rest(i).get("_back_button")
		if not back.visible or back.text != "Continuer" or not (_rest(i).get("_hero_button") as Button).disabled or not (_rest(i).get("_crystal_button") as Button).disabled:
			return "a full rest only offers « Continuer » (player %d)" % i
	(_mains[1].get("_coop_guest") as CoopGuest).send_choice(&"vote", [guest.get("_vote_seq"), "heal"])
	_click_rest(2, "continue")
	await _wait()
	if _tally().keys() != ["continue"]:
		return "only « continue » can be voted: %s" % str(_tally())
	await _expire()
	if _state.phase != GameState.Phase.BUILD:
		return "continue: the build phase"

	# Without a countdown: « Prêt » from everyone decides.
	_host.set_countdown(rules, false)
	await _open_map(WorldMap.SHOP)
	var force: Button = _ready_button(0).get("_force_button")
	if not force.visible or (_ready_button(1).get("_force_button") as Button).visible:
		return "« Forcer » is the host's only"
	_click_place(0, 2)
	for i: int in 3:
		(_ready_button(i).get("_button") as Button).button_pressed = true
		await _wait()
		if i < 2 and _state.phase != GameState.Phase.MAP:
			return "not everybody is ready yet"
	if _state.phase != GameState.Phase.PLACE or _run_map.node != 2:
		return "all ready: the vote is decided"
	if _host.vote_kind() != &"shop" or not force.visible:
		return "the shop entered is voted too, with its « Forcer »"

	# « Forcer »: at once (once armed, 0.6 s after the vote opened).
	await _open_map(WorldMap.SHOP)
	_click_place(1, 1)
	await create_timer(0.8).timeout
	force.pressed.emit()
	if _state.phase != GameState.Phase.PLACE or _run_map.node != 1:
		return "« Forcer » decides at once"
	await _wait()

	# A guest leaves in the middle of a vote: its vote no longer counts.
	_host.set_countdown(rules, true)
	await _open_map(WorldMap.SHOP)
	_click_place(2, 2)
	_click_place(1, 1)
	await _wait()
	if _dots(0, 2) != 1 or _dots(1, 2) != 1:
		return "both guests voted"
	_clients[1].close()
	await create_timer(0.8).timeout
	if _tally().has("2") or _dots(0, 2) != 0 or _dots(1, 2) != 0 or _dots(1, 1) != 1:
		return "the leaver's vote is gone: %s" % str(_tally())
	await _expire()
	if _state.phase != GameState.Phase.PLACE or _run_map.node != 1:
		return "the vote goes on without him"

	# Dictat pur: the host's click moves at once.
	_host.set_democracy(false)
	await _open_map(WorldMap.REST)
	_click_place(0, 1)
	if _state.phase != GameState.Phase.PLACE or _run_map.node != 1 or _host.vote_kind() != &"" or _map(0).visible:
		return "Dictat pur: the click enters the place"
	hero.health().current = hero.health().max_hp - 30.0
	_mains[0].call("_open_rest")
	_click_rest(0, "heal")
	if _state.phase != GameState.Phase.BUILD or _rest(0).visible:
		return "Dictat pur: the rest click applies at once"
	return ""
