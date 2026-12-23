## Logic check for LobbyState (pure lobby model, no networking).
## Run with: godot --headless -s res://tests/unit/net/lobby_state_check.gd
## Prints "LOBBY STATE OK" or "LOBBY STATE FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const MODES := ["dictat", "democrachie"]


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	if failed.is_empty():
		print("LOBBY STATE OK")
	else:
		print("LOBBY STATE FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _make() -> LobbyState:
	return LobbyState.new(3, PackedStringArray(MODES))


func _run() -> String:
	var lobby: LobbyState = _make()
	if lobby.mode_id != "dictat" or not lobby.countdown_enabled:
		return "defaults: first mode, countdown on"
	if not lobby.add_player(1, "Hôte") or not lobby.add_player(2, "A") or not lobby.add_player(3, "B"):
		return "3 adds accepted"
	if lobby.add_player(4, "C"):
		return "4th player refused"
	if lobby.add_player(2, "Dup"):
		return "duplicate id refused"
	if not lobby.set_spec(1, "warrior") or not lobby.set_spec(2, "warrior"):
		return "same hero for two players accepted"
	if lobby.set_ready(3, true):
		return "ready without hero refused"
	if lobby.can_start():
		return "cannot start when players not ready"
	lobby.set_ready(1, true)
	if not lobby.set_ready(2, true):
		return "ready with hero accepted"
	if lobby.can_start():
		return "cannot start while one player is not ready"
	lobby.remove_player(3)
	if not lobby.can_start():
		return "can start with 2 ready players"
	lobby.set_spec(2, "mage")
	if lobby.players()[1]["ready"]:
		return "set_spec resets ready"
	if lobby.can_start():
		return "cannot start after ready reset"
	if lobby.set_spec(9, "mage") or lobby.set_ready(9, true) or lobby.set_name(9, "x"):
		return "unknown peer refused"
	if not lobby.add_player(5, "Libre"):
		return "removing a player frees the seat"
	var solo: LobbyState = _make()
	solo.add_player(1, "Seul")
	solo.set_spec(1, "warrior")
	solo.set_ready(1, true)
	if solo.can_start():
		return "cannot start with 1 player"
	if lobby.set_mode("x"):
		return "unknown mode refused"
	if not lobby.set_mode("democrachie") or lobby.mode_id != "democrachie":
		return "valid mode accepted"
	lobby.set_countdown(false)
	if LobbyState.clean_name("   ") != "Joueur":
		return "blank name -> Joueur"
	if LobbyState.clean_name("x".repeat(30)).length() != 16:
		return "name cut to 16"
	if LobbyState.clean_name("  Zoé ") != "Zoé":
		return "name stripped"
	if not lobby.set_name(1, "y".repeat(30)) or lobby.players()[0]["name"].length() != 16:
		return "set_name cleans"
	var copy: LobbyState = LobbyState.from_dict(lobby.to_dict())
	if copy == null:
		return "from_dict returns a lobby"
	if copy.players() != lobby.players() or copy.mode_id != lobby.mode_id or copy.countdown_enabled != lobby.countdown_enabled:
		return "round trip players/mode/countdown"
	if copy.to_dict() != lobby.to_dict():
		return "round trip exact"
	if copy.add_player(6, "Z") and copy.add_player(7, "W"):
		return "round trip keeps max_players"
	if LobbyState.from_dict({"players": 5}) != null:
		return "malformed dict -> null"
	return ""
