## Check of the guest's crystals in main (coop 3, task 7): a won wave adds the web's crystals to the
## guest's hero in an injected save file, a repeated wave counts once, the total is kept.
## Run with: godot --headless -s res://tests/unit/net/guest_crystals_check.gd
## Prints "GUEST CRYSTALS OK" or "GUEST CRYSTALS FAIL: <case>" then quits (exit 1 on failure).
extends SceneTree

const ScriptErrors := preload("res://tests/support/script_errors.gd")
var _errors := ScriptErrors.new()  # A script error fails the check.

const SAVE := "user://guest_crystals_check.json"


func _init() -> void:
	var failed: String = _run()
	DirAccess.remove_absolute(SAVE)
	failed = _errors.verdict(failed)
	print("GUEST CRYSTALS OK" if failed.is_empty() else "GUEST CRYSTALS FAIL: %s" % failed)
	quit(0 if failed.is_empty() else 1)


func _run() -> String:
	var rules: ProcRules = ProcRules.load_from_file("res://assets/data/procs.json")
	var rarities: CardRarities = CardRarities.load_from_file("res://assets/data/card_rarities.json")
	var specs: SpecializationCatalog = SpecializationCatalog.load_from_file("res://assets/data/specializations.json", rules)
	var abilities: AbilityCatalog = AbilityCatalog.load_from_file("res://assets/data/abilities.json", specs)
	var towers: TowerStats = TowerStats.load_from_file("res://assets/data/towers.json")
	var cards: CardCatalog = CardCatalog.load_from_file("res://assets/data/cards.json", rules, specs, rarities, abilities, towers)
	var web: SkillWeb = SkillWeb.load_from_file("res://assets/data/skill_web.json", cards, specs, rules, abilities)
	if web == null:
		return "load"
	DirAccess.remove_absolute(SAVE)
	var main: Node = (load("res://src/game/main.gd") as GDScript).new()  # Not in the tree: no _ready.
	var spec_id: String = specs.specs[0].id
	main.set("_web", web)
	main.set("_progress", SaveProgress.new())
	main.set("_spec_id", spec_id)
	main.set("_save_path", SAVE)
	var first: int = web.crystals_for_wave(3, 0.8)
	var second: int = web.crystals_for_wave(4, 1.0)
	if int(main.call("guest_earn_crystals", 3, 0.8)) != first:
		return "wave 3 earns the web's crystals"
	var saved: SaveProgress = SaveProgress.load_web(SAVE, web)
	if saved.hero(spec_id).earned != first:
		return "saved in the injected file: %d" % saved.hero(spec_id).earned
	if int(main.call("guest_earn_crystals", 3, 0.8)) != -1:
		return "same wave twice counts once"
	if int(main.call("guest_earn_crystals", 4, 1.0)) != second:
		return "wave 4 earns"
	if int(main.call("guest_crystals_this_game")) != first + second:
		return "total is the sum"
	if SaveProgress.load_web(SAVE, web).hero(spec_id).earned != first + second:
		return "saved total"
	main.free()
	return ""
