"""Tests of the balance model (tools/balance/model.py) on toy data.

Run: python3 -m unittest tools/balance/test_model.py
"""
import copy
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import model  # noqa: E402


def toy_data():
    """A small but complete data set: one hero, one tower, a 4-node web."""
    return {
        "waves": {
            "waves": [
                {"enemy_count": 6, "hp_multiplier": 1.0, "path_length": 900.0},
                {"enemy_count": 9, "hp_multiplier": 1.0, "path_length": 1100.0},
            ],
            "growth": {"enemy_count_per_wave": 3.0, "hp_multiplier_per_wave": 0.25,
                       "path_length_per_wave": 200.0},
            "world": {"waves_per_world": 8, "final_count_mult": 1.5},
        },
        "enemies": {
            "base_hp": 40.0,
            "types": [
                {"id": "goblin", "hp_mult": 1.0, "start_wave": 1, "base_count": -1},
                {"id": "kamikaze", "hp_mult": 0.6, "start_wave": 3, "base_count": 1, "per_wave": 1.0},
            ],
        },
        "defence": {"crystal_speed": 55.0},
        "economy": {"starting_gold": 100, "gold_per_kill": 15},
        "specializations": {"specializations": [{
            "id": "hero", "available_at_start": True,
            "weapon": {"fire_rate": 2.0, "damage": 10.0, "pierce": 1},
        }]},
        "abilities": {"unlock_after_waves": []},
        "towers": {
            "reserve": {"price_step": 25, "upgrade_costs": [80, 150]},
            "starting_unlocked": ["cannon"],
            "towers": {"cannon": {"behaviour": "shooter", "base_cost": 50,
                                  "damage": 10.0, "fire_interval": 1.0}},
        },
        "skill_web": {
            "crystals": {"base": 5, "waves_per_extra": 2, "intact_bonus": 5},
            "levels": {"first_step": 20, "step_growth": 5, "base_slots": 4},
            "sizes": {"small": 5, "notable": 15, "keystone": 40},
            "hero_unlocks": [],
            "nodes": [
                {"id": "start", "size": "start", "start_for": "hero", "links": ["a"], "effects": []},
                {"id": "a", "size": "small", "start_for": "", "links": ["start", "b"], "effects": []},
                {"id": "b", "size": "small", "start_for": "", "links": ["a", "k"], "effects": []},
                {"id": "k", "size": "keystone", "start_for": "", "links": ["b"], "effects": []},
            ],
        },
    }


def toy_targets(hero_efficiency=1.0):
    profile = {"hero_efficiency": hero_efficiency, "tower_efficiency": 0.0,
               "card_bonus_per_wave": 0.0, "gold_spent": 0.0}
    return {
        "margin": 1.0,
        "max_wave": 4,
        "assumptions": {},
        "profiles": {"debutant": dict(profile), "habitue": dict(profile, tree_after_runs=1),
                     "build": dict(profile, tree_after_runs=2)},
        "progression": {"max_runs": 5, "hp_fraction": 0.7, "habitue_from_run": 1},
        "targets": [
            {"id": "key", "label": "clé", "kind": "first_keystone_run", "spec": "hero", "min": 2, "max": 2},
            {"id": "beg", "label": "débutant", "kind": "beginner_wave", "spec": "hero", "min": 1, "max": 2},
            {"id": "w1", "label": "monde 1", "kind": "world1_run", "spec": "hero", "min": 1, "max": 5},
        ],
    }


class WaveTests(unittest.TestCase):
    def test_enemy_hp_strictly_grows_old_format(self):
        data = toy_data()
        # A world's final wave is denser on purpose (final_count_mult): compare normal waves.
        hps = [model.wave_enemy_hp(w, data["waves"], data["enemies"]) for w in range(1, 30)
               if not model.is_final_wave(w, data["waves"])]
        for a, b in zip(hps, hps[1:]):
            self.assertLess(a, b)

    def test_enemy_hp_strictly_grows_new_format(self):
        data = toy_data()
        waves = {"curve": {"base_count": 6, "count_per_wave": 2.5, "count_cap": 45,
                           "hp_linear_per_wave": 0.15, "exp_from_wave": 6, "hp_growth": 1.10,
                           "path_base": 900, "path_per_wave": 150, "path_cap": 2600},
                 "world": {"waves_per_world": 8, "final_count_mult": 1.2}}
        prev = 0.0
        for w in range(1, 40):
            if model.is_final_wave(w, waves):
                continue  # the final wave is denser on purpose; compare normal waves
            hp = model.wave_enemy_hp(w, waves, data["enemies"])
            self.assertLess(prev, hp)
            prev = hp
        p7 = model.wave_params(7, waves)["hp_multiplier"]
        p6 = model.wave_params(6, waves)["hp_multiplier"]
        self.assertAlmostEqual(p7 / p6, 1.10)
        self.assertEqual(model.wave_params(60, waves)["enemy_count"], 45)

    def test_wave_duration(self):
        data = toy_data()
        self.assertAlmostEqual(model.wave_duration(1, data["waves"], 55.0), 900.0 / 55.0)


class FurthestWaveTests(unittest.TestCase):
    def test_zero_damage_holds_nothing(self):
        data = toy_data()
        profile = model.resolve_profile(toy_targets(0.0), "debutant", "hero")
        self.assertEqual(model.furthest_wave(profile, data, 1.0, max_wave=60), 0)

    def test_huge_damage_holds_max_wave(self):
        data = toy_data()
        profile = model.resolve_profile(toy_targets(1e9), "debutant", "hero")
        self.assertEqual(model.furthest_wave(profile, data, 1.0, max_wave=60), 60)


class CrystalTests(unittest.TestCase):
    def test_crystals_for_run_sums_wave_gains(self):
        web = toy_data()["skill_web"]
        expected = sum(5 + n // 2 + int(5 * 0.7) for n in range(1, 5))
        self.assertEqual(model.crystals_for_run(4, web), expected)
        self.assertEqual(model.crystals_for_run(0, web), 0)


class ProgressionTests(unittest.TestCase):
    def test_first_keystone_run(self):
        # Huge damage: every run holds max_wave = 4 waves -> 36 crystals per run.
        # Path a (5) + b (5) + keystone (40) = 50: a and b on run 1, keystone on run 2.
        data = toy_data()
        result = model.simulate_progression(data, toy_targets(1e9))
        hero = result["heroes"]["hero"]
        self.assertEqual(hero["first_keystone_run"], 2)
        self.assertEqual(hero["path"], ["a", "b", "k"])

    def test_check_targets_lists_each_missed_target(self):
        # Held 4 waves on run 1: beginner [1, 2] missed; keystone on run 2 kept;
        # world 1 (8 waves) never cleared since max_wave is 4.
        data = toy_data()
        failed = model.check_targets(data, toy_targets(1e9))
        self.assertEqual(len(failed), 2)
        self.assertTrue(failed[0].startswith("beg"))
        self.assertTrue(failed[1].startswith("w1"))
        relaxed = copy.deepcopy(toy_targets(1e9))
        relaxed["targets"] = relaxed["targets"][:1]
        self.assertEqual(model.check_targets(data, relaxed), [])


if __name__ == "__main__":
    unittest.main()
