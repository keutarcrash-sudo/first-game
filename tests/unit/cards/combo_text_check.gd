## Logic check for ComboText. Run with:
## godot --headless -s res://tests/unit/cards/combo_text_check.gd
## Prints "COMBO TEXT OK" or "FAIL: <case>" then quits.
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.


func _init() -> void:
	var failed: String = _run()
	failed = _errors.verdict(failed)
	print("COMBO TEXT OK" if failed.is_empty() else "FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _combo(state: String, source: String, mult: float) -> Dictionary:
	return {"id": "x", "display_name": "Nom X", "source": source, "requires_state": state, "damage_multiplier": mult}


func _run() -> String:
	var rules: ProcRules = ProcRules.load_from_file("res://assets/data/procs.json")
	if rules == null:
		return "procs.json"
	if ComboText.describe(rules.combo_data("marque_canon")) != "Combo : un ennemi marqué touché par un canon prend ×2 dégâts":
		return "marque_canon"
	if ComboText.describe(rules.combo_data("frost_cannon")) != "Combo : un ennemi ralenti touché par un canon prend ×3 dégâts":
		return "frost_cannon"
	if ComboText.describe(rules.combo_data("feu_heros")) != "Combo : un ennemi en feu touché par tes tirs prend ×2 dégâts":
		return "feu_heros"
	if not rules.combo_data("inconnu").is_empty():
		return "combo_data unknown"
	if ComboText.describe(_combo("marked", "cannon", 1.5)) != "Combo : un ennemi marqué touché par un canon prend ×1,5 dégâts":
		return "1.5"
	if ComboText.describe(_combo("weird", "cannon", 2.0)) != "Combo : Nom X":
		return "unknown state"
	if ComboText.describe({}) != "":
		return "empty"
	return ""
