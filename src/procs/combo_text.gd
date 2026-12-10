## Writes the one-line description of a combo from its data (see [ProcRules]).
## Pure text: "Combo : un ennemi marqué touché par un canon prend ×2 dégâts".
class_name ComboText
extends RefCounted

const STATES := {
	"marked": "marqué", "slowed": "ralenti", "burning": "en feu",
	"frozen": "gelé", "wet": "trempé", "stunned": "étourdi",
}
const SOURCES := {"cannon": "un canon", "hero": "tes tirs"}


## The line for [param combo] (a combo dictionary). Empty dictionary gives "".
## An unknown state or source gives the generic "Combo : <display_name>".
static func describe(combo: Dictionary) -> String:
	if combo.is_empty():
		return ""
	var name: String = str(combo.get("display_name", combo.get("id", "")))
	var state: String = str(combo.get("requires_state", ""))
	var source: String = str(combo.get("source", ""))
	if not STATES.has(state) or not SOURCES.has(source):
		return "Combo : %s" % name
	return "Combo : un ennemi %s touché par %s prend ×%s dégâts" % [
		STATES[state], SOURCES[source], format_number(float(combo.get("damage_multiplier", 1.0)))]


## French decimal: comma, no trailing zero (2.0 gives "2", 1.5 gives "1,5").
static func format_number(value: float) -> String:
	var text: String = String.num(value, 2)
	if text.contains("."):
		text = text.rstrip("0").rstrip(".")
	return text.replace(".", ",")
