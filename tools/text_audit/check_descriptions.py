#!/usr/bin/env python3
"""Audit helper: compare the numbers written in player-facing descriptions with
the numbers implied by the data they describe (cards, items, skill web nodes,
abilities, specializations).

It prints observations (suspect texts), never a verdict, and always exits 0.
It is not a CI gate: a flagged text may be fine, a silent one may still be unclear.

Flags:
  NO_NUMBER     - the entry has numeric effects but its text cites none of their numbers.
  EFFECT_SILENT - one numeric effect of the entry is not cited at all (e.g. a hidden malus).
  UNEXPLAINED   - the text contains a number that no effect / value explains.

Usage: python3 tools/text_audit/check_descriptions.py [data_dir]
"""
import json
import os
import re
import sys

DATA = sys.argv[1] if len(sys.argv) > 1 else os.path.join(
    os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "data")

# Effects whose numbers are technical (layout, floors) and need not be cited.
TECHNICAL_EFFECTS = {"mortar_twin_offset"}
# Keys never required to appear (secondary tuning), still allowed if they do.
SECONDARY_KEYS = {"min_factor", "spread_deg", "range", "lifetime", "radius"}
# Number words a player reads in place of digits.
WORDS = {
    "un": 1, "une": 1, "deux": 2, "double": 2, "doublent": 2, "double.": 2,
    "trois": 3, "triple": 3, "triplés": 3, "triplé": 3, "quatre": 4, "cinq": 5,
}
# Numbers that are game context, not effect values: « niveau 3 », « vague 1 », « (R) ».
CONTEXT_RE = re.compile(r"(niveau|niv\.|vague)\s+\d+", re.IGNORECASE)
NUM_RE = re.compile(r"\d+(?:,\d+)?")


def key(x):
    return round(float(x), 3)


def forms(v):
    """Every way a player could read the number v in a text."""
    v = float(v)
    out = {key(v), key(abs(v) * 100)}
    if 0 < v <= 4:
        out.add(key(abs(1 - v) * 100))
    if v != 0:
        out.add(key(1 / v)) if v < 1 and abs(1 / v - round(1 / v)) < 1e-6 else None
    return out


def numbers_in(text):
    text = CONTEXT_RE.sub(" ", text)
    found = {key(n.replace(",", ".")) for n in NUM_RE.findall(text)}
    words = {WORDS[w] for w in re.findall(r"[a-zéèêàâ]+\.?", text.lower()) if w in WORDS}
    return found, {key(w) for w in words}


def numeric_items(d):
    for k, v in d.items():
        if k in ("type",):
            continue
        if isinstance(v, bool) or not isinstance(v, (int, float)):
            continue
        yield k, v


def load(name):
    with open(os.path.join(DATA, name), encoding="utf-8") as f:
        return json.load(f)


def main():
    combos = {c["id"]: c for c in load("procs.json").get("combos", [])}
    abilities = {a["id"]: a for a in load("abilities.json")["abilities"]}
    specs = {s["id"]: s for s in load("specializations.json")["specializations"]}
    suspects = []

    def effect_forms(e):
        """(required forms, allowed forms) for one effect."""
        req, allowed = set(), set()
        if e["type"] in TECHNICAL_EFFECTS:
            for _, v in numeric_items(e):
                allowed |= forms(v)
            return req, allowed
        if e["type"] == "unlock_combo" and e.get("combo_id") in combos:
            # The card screen prints the combo line (ComboText) under the text:
            # the multiplier may be cited, it need not be.
            return set(), forms(combos[e["combo_id"]]["damage_multiplier"])
        for k, v in numeric_items(e):
            f = forms(v)
            allowed |= f
            if k not in SECONDARY_KEYS:
                req |= f
        if not req:
            req = set(allowed)
        return req, allowed

    def check(kind, entry_id, text, effects, extra_allowed=()):
        digits, words = numbers_in(text)
        cited = digits | words
        allowed = set(extra_allowed)
        any_numeric = False
        for e in effects:
            req, alw = effect_forms(e)
            allowed |= alw
            if req:
                any_numeric = True
                if not (req & cited):
                    suspects.append((kind, entry_id, "EFFECT_SILENT", "%s non cité" % e["type"], text))
        if any_numeric and not (cited & allowed):
            suspects.append((kind, entry_id, "NO_NUMBER", "aucun chiffre d'effet", text))
        for n in sorted(digits - allowed):
            suspects.append((kind, entry_id, "UNEXPLAINED", "chiffre %s inexpliqué" % n, text))

    for c in load("cards.json")["cards"]:
        check("carte", c["id"], c["description"], c["effects"])
    for i in load("items.json")["items"]:
        check("objet", i["id"], i["description"], i.get("effects", []))
    for n in load("skill_web.json")["nodes"]:
        # A keystone's downside is shown apart (« Prix à payer : <drawback> »): read both.
        check("case", n["id"], (n["description"] + " " + n.get("drawback", "")).strip(), n["effects"])
    for a in abilities.values():
        allowed = set()  # The cooldown is shown apart: a text citing it is suspect.
        for _, v in numeric_items(a["values"]):
            allowed |= forms(v)
        spec = specs.get(a.get("spec_id"), {})
        for _, v in numeric_items(spec.get("weapon", {})):
            allowed |= forms(v)
        digits, _ = numbers_in(a["description"])
        for n in sorted(digits - allowed):
            suspects.append(("compétence", a["id"], "UNEXPLAINED", "chiffre %s inexpliqué" % n, a["description"]))
        if not digits:
            suspects.append(("compétence", a["id"], "NO_NUMBER", "aucun chiffre (vague ?)", a["description"]))
    for s in specs.values():
        allowed = set()
        for block in ("weapon", "freeze"):
            for _, v in numeric_items(s.get(block, {})):
                allowed |= forms(v)
        for cid in s.get("combo_ids", []):
            if cid in combos:
                allowed |= forms(combos[cid]["damage_multiplier"])
        for field in ("description", "stats_line"):
            digits, _ = numbers_in(s.get(field, ""))
            for n in sorted(digits - allowed):
                suspects.append(("spécialisation", s["id"], "UNEXPLAINED", "%s : chiffre %s inexpliqué" % (field, n), s[field]))

    for kind, eid, flag, why, text in suspects:
        print("%-14s %-28s %-13s %s\n    « %s »" % (kind, eid, flag, why, text))
    print("\n%d texte(s) suspect(s)." % len(suspects))
    return 0


if __name__ == "__main__":
    sys.exit(main())
