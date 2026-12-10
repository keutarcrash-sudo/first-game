"""Runs the balance model on the game's current data and writes tools/balance/report.md.

Usage: python3 tools/balance/run.py [--data DIR] [--targets FILE] [--report FILE]
Exit code: 0 when every target of targets.json is met, 1 otherwise (the failed
targets are printed). Reads the old and the new format of waves.json.
"""
import argparse
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import model  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(HERE))


def _fmt(value):
    return "{:,.0f}".format(value).replace(",", " ")


def profile_table(data, targets, name, progression, held):
    """Markdown table of one profile: per wave, enemy HP, damage per hero, held or not."""
    heroes = [s["id"] for s in data["specializations"]["specializations"]]
    margin = float(targets["margin"])
    profiles = {h: model.profile_for(data, targets, name, h, progression) for h in heroes}
    last = min(int(targets["max_wave"]), max(held[name].values()) + 3)
    head = "| Vague | Ennemis | PV totaux | PV × marge | " + " | ".join(
        "Dégâts %s | Tenue" % h for h in heroes) + " |"
    lines = [head, "|" + "---|" * (4 + 2 * len(heroes))]
    for wave in range(1, last + 1):
        hp = model.wave_enemy_hp(wave, data["waves"], data["enemies"])
        cells = ["%d%s" % (wave, " (finale)" if model.is_final_wave(wave, data["waves"]) else ""),
                 str(model.wave_enemy_count(wave, data["waves"], data["enemies"])), _fmt(hp), _fmt(hp * margin)]
        for h in heroes:
            dmg = model.profile_damage(profiles[h], wave, data)
            reached = wave <= held[name][h]
            cells += [_fmt(dmg), "oui" if dmg >= hp * margin and reached else ("oui*" if dmg >= hp * margin else "non")]
        lines.append("| " + " | ".join(cells) + " |")
    lines.append("")
    lines.append("Vague atteinte : " + ", ".join("%s **%d**" % (h, held[name][h]) for h in heroes)
                 + ". (oui* : vague tenable seule, mais une vague précédente a déjà été perdue.)")
    return lines


def progression_table(hero, result):
    lines = ["#### %s" % hero, "",
             "Chemin vers la case clé : %s (%d cases)." % (" → ".join(result["path"]) or "aucun", len(result["path"])),
             "", "| Partie | Vague atteinte | Cristaux gagnés | Total gagné | Niveau | Plafond | Cases posées | Case clé |",
             "|---|---|---|---|---|---|---|---|"]
    for r in result["rows"]:
        lines.append("| %d | %d | %d | %d | %d | %d | %d | %s |" % (
            r["run"], r["held"], r["gained"], r["earned"], r["level"], r["slots"], r["placed"],
            "oui" if r["keystone"] else "non"))
    lines += ["", "1re case clé : partie **%s** ; monde 1 fini : partie **%s**." % (
        result["first_keystone_run"] or "jamais", result["world1_run"] or "jamais"), ""]
    return lines


def build_report(data, targets, results, failed):
    prog = results["progression"]
    waves_format = "nouveau (curve)" if "curve" in data["waves"] else "ancien (liste + growth)"
    lines = ["# Rapport d'équilibrage (modèle C3)", "",
             "Généré par `python3 tools/balance/run.py` à partir de `assets/data/*.json` et "
             "`tools/balance/targets.json`. C'est une estimation (voir les hypothèses de targets.json).", "",
             "- Format de waves.json : %s." % waves_format,
             "- Marge : une vague est tenue si dégâts possibles ≥ PV totaux × %s." % targets["margin"],
             "- « Vague atteinte » = vagues tenues d'affilée depuis la vague 1 (ce sont elles qui rapportent les cristaux).",
             "- Effets de case ignorés par le modèle : %s." % ", ".join(model.ignored_effect_types(data["skill_web"])),
             "- Cartes : valeur moyenne par carte (`card_bonus_per_wave` du profil), le détail de cards.json n'est pas lu.",
             "", "## Objectifs", "",
             "| Objectif | Mesuré | Attendu | Tenu |", "|---|---|---|---|"]
    for t in targets["targets"]:
        value = model.measure(t, results)
        lo, hi = t.get("min"), t.get("max")
        ok = value is not None and (lo is None or value >= lo) and (hi is None or value <= hi)
        lines.append("| %s | %s | %s | %s |" % (t["label"], "jamais" if value is None else value,
                                                 model._range_text(lo, hi), "oui" if ok else "**non**"))
    lines += ["", "**%d objectif(s) non tenu(s).**" % len(failed) if failed else "**Tous les objectifs sont tenus.**", ""]
    lines += ["## Profils", ""]
    for name in model.profile_names(targets):
        lines += ["### %s" % name, ""]
        lines += profile_table(data, targets, name, prog, results["held"]) + [""]
    lines += ["## Progression", "",
              "Déblocages (parties du héros de départ, %s) : " % prog["unlock_hero"]
              + ", ".join("%s partie **%s**" % (s, r or "jamais") for s, r in prog["unlocks"].items()) + ".", ""]
    for hero, result in prog["heroes"].items():
        lines += progression_table(hero, result)
    return "\n".join(lines) + "\n"


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--data", default=os.path.join(ROOT, "assets", "data"))
    parser.add_argument("--targets", default=os.path.join(HERE, "targets.json"))
    parser.add_argument("--report", default=os.path.join(HERE, "report.md"))
    args = parser.parse_args(argv)
    data = model.load_data(args.data)
    with open(args.targets, encoding="utf-8") as handle:
        targets = json.load(handle)
    data["assumptions"] = targets.get("assumptions", {})
    results = model.evaluate(data, targets)
    failed = model.check_targets(data, targets, results)
    with open(args.report, "w", encoding="utf-8") as handle:
        handle.write(build_report(data, targets, results, failed))
    held = results["held"]
    for name in model.profile_names(targets):
        print("%-9s " % name + "  ".join("%s=%d" % (h, w) for h, w in held[name].items()))
    prog = results["progression"]
    for hero, result in prog["heroes"].items():
        print("%-11s 1re clé partie %s, monde 1 partie %s, chemin %d cases" % (
            hero, result["first_keystone_run"], result["world1_run"], len(result["path"])))
    print("déblocages : " + ", ".join("%s partie %s" % (s, r) for s, r in prog["unlocks"].items()))
    print("rapport : %s" % os.path.relpath(args.report, ROOT))
    if failed:
        print("\n%d objectif(s) non tenu(s) :" % len(failed))
        for line in failed:
            print("  - " + line)
        return 1
    print("\nTous les objectifs sont tenus.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
