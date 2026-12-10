"""Balance model of Cristal Combo (volet C3): an out-of-game design aid.

Pure functions over the game's JSON data (assets/data/*.json, loaded by
load_data) and the assumptions of tools/balance/targets.json. It estimates,
wave by wave, the total enemy life against the damage a player profile can deal
while the crystal cart travels the path, then the meta progression (crystals,
hero levels, node ceiling, first keystone, hero unlocks).

It is an estimate, not a simulation: every efficiency factor, average card value
and build multiplier lives in targets.json, documented there, so it can be tuned.

Conventions:
- "held" waves (vagues tenues) = waves the profile finishes; a run that holds W
  waves earns the crystals of waves 1..W (crystals_for_run(W)) and that W is the
  run's "reached wave" (vague atteinte) in the report and the targets.
- A wave is held when damage >= total enemy HP x margin.
"""
import heapq
import json
import math
import os

# Tower behaviours that deal damage, with how their single-target DPS is read.
DAMAGE_BEHAVIOURS = ("shooter", "chain_lightning", "flame_cone", "mortar")

# Node / card effect types the model reads. Everything else is ignored (listed
# by ignored_effect_types so the report can say so).
SUM_EFFECTS = (
    "hero_damage_bonus", "damage_bonus", "weapon_fire_rate_bonus", "crit_chance_bonus",
    "crit_multiplier_bonus", "pierce_bonus", "burn_dps_bonus", "tower_fire_rate_bonus",
    "starting_gold_bonus", "gold_per_kill_bonus",
)
PRODUCT_EFFECTS = (
    "weapon_damage_mult", "hero_damage_mult", "weapon_fire_rate_mult", "tower_damage_mult",
    "tower_cost_mult", "upgrade_cost_mult", "gold_per_kill_mult",
)
MODELLED_EFFECTS = SUM_EFFECTS + PRODUCT_EFFECTS + ("extra_arrows",)

def roundi(value):
    """Godot's roundi: rounds half away from zero (Python's round() rounds half to even)."""
    return int(math.floor(abs(value) + 0.5)) * (1 if value >= 0 else -1)


DATA_FILES = {
    "waves": "waves.json",
    "defence": "defence_stats.json",
    "enemy_types": "enemy_types.json",
    "economy": "economy.json",
    "specializations": "specializations.json",
    "abilities": "abilities.json",
    "towers": "towers.json",
    "cards": "cards.json",
    "skill_web": "skill_web.json",
}


def load_data(data_dir):
    """Reads the game's JSON files of data_dir into one dict (see DATA_FILES).

    Adds data["enemies"] = {"types": [...], "base_hp": enemy_base_hp}.
    """
    data = {}
    for key, name in DATA_FILES.items():
        with open(os.path.join(data_dir, name), encoding="utf-8") as handle:
            data[key] = json.load(handle)
    data["enemies"] = {"types": data["enemy_types"]["types"],
                       "base_hp": float(data["defence"]["enemy_base_hp"])}
    return data


# --------------------------------------------------------------------------- waves

def wave_params(wave, waves_cfg):
    """{"enemy_count", "hp_multiplier", "path_length"} of wave (1-based).

    Reads both formats of waves.json:
    - old: a "waves" list then "growth" added per wave after the last listed one
      (same rule as WaveCurve.get_wave);
    - new: a "curve" object: count = min(count_cap, round(base_count +
      count_per_wave x (w-1))); hp = 1 + hp_linear_per_wave x (w-1) up to
      exp_from_wave, then x hp_growth per wave; path = min(path_cap,
      path_base + path_per_wave x (w-1)).
    """
    if "curve" in waves_cfg:
        c = waves_cfg["curve"]
        n = wave - 1
        count = min(int(c["count_cap"]), roundi(c["base_count"] + c["count_per_wave"] * n))
        exp_from = int(c["exp_from_wave"])
        if wave <= exp_from:
            hp = 1.0 + c["hp_linear_per_wave"] * n
        else:
            hp = (1.0 + c["hp_linear_per_wave"] * (exp_from - 1)) * c["hp_growth"] ** (wave - exp_from)
        path = min(float(c["path_cap"]), c["path_base"] + c["path_per_wave"] * n)
        return {"enemy_count": max(1, count), "hp_multiplier": hp, "path_length": path}
    listed = waves_cfg["waves"]
    index = wave - 1
    if index < len(listed):
        w = listed[index]
        return {"enemy_count": roundi(w["enemy_count"]), "hp_multiplier": float(w["hp_multiplier"]),
                "path_length": float(w["path_length"])}
    steps = index - len(listed) + 1
    last = listed[-1]
    g = waves_cfg["growth"]
    return {
        "enemy_count": roundi(last["enemy_count"] + g["enemy_count_per_wave"] * steps),
        "hp_multiplier": last["hp_multiplier"] + g["hp_multiplier_per_wave"] * steps,
        "path_length": last["path_length"] + g["path_length_per_wave"] * steps,
    }


def is_final_wave(wave, waves_cfg):
    """True for the last wave of a world (wave % waves_per_world == 0)."""
    per_world = int(waves_cfg.get("world", {}).get("waves_per_world", 0))
    return per_world > 0 and wave > 0 and wave % per_world == 0


def wave_composition(wave, waves_cfg, enemy_cfg):
    """Type id -> enemy count of wave (EnemyTypes.count_for x final_count_mult, rounded)."""
    params = wave_params(wave, waves_cfg)
    mult = float(waves_cfg["world"]["final_count_mult"]) if is_final_wave(wave, waves_cfg) else 1.0
    result = {}
    for t in enemy_cfg["types"]:
        start = int(t["start_wave"])
        if wave < start:
            continue
        base = params["enemy_count"] if int(t["base_count"]) == -1 else int(t["base_count"])
        count = base + math.floor(float(t.get("per_wave", 0.0)) * (wave - start))
        count = roundi(count * mult)
        if count > 0:
            result[t["id"]] = count
    return result


def wave_enemy_count(wave, waves_cfg, enemy_cfg):
    """Total number of enemies of wave (all types)."""
    return sum(wave_composition(wave, waves_cfg, enemy_cfg).values())


def wave_enemy_hp(wave, waves_cfg, enemy_cfg):
    """Total HP of every enemy of wave: sum of count x hp_mult x base_hp x hp_multiplier."""
    params = wave_params(wave, waves_cfg)
    hp_mult = {t["id"]: float(t["hp_mult"]) for t in enemy_cfg["types"]}
    base = float(enemy_cfg.get("base_hp", 1.0))
    comp = wave_composition(wave, waves_cfg, enemy_cfg)
    return sum(count * hp_mult[i] for i, count in comp.items()) * base * params["hp_multiplier"]


def wave_duration(wave, waves_cfg, crystal_speed):
    """Seconds the cart travels the path of wave (the wave ends when it arrives)."""
    return wave_params(wave, waves_cfg)["path_length"] / float(crystal_speed)


# --------------------------------------------------------------------------- profiles

def aggregate_effects(effects):
    """Sums the *_bonus effects and multiplies the *_mult ones of a list of effect dicts."""
    agg = {k: 0.0 for k in SUM_EFFECTS}
    agg.update({k: 1.0 for k in PRODUCT_EFFECTS})
    agg["extra_arrows"] = 0.0
    for e in effects:
        kind = e.get("type")
        if kind in SUM_EFFECTS:
            agg[kind] += float(e.get("value", 0.0))
        elif kind in PRODUCT_EFFECTS:
            agg[kind] *= float(e.get("value", 1.0))
        elif kind == "extra_arrows":
            agg[kind] += float(e.get("count", 0.0))
    return agg


def ignored_effect_types(web_cfg):
    """Sorted effect types of the web that the model does not read."""
    return sorted({e["type"] for n in web_cfg["nodes"] for e in n.get("effects", [])
                   if e["type"] not in MODELLED_EFFECTS})


def resolve_profile(targets, name, hero, run=None, tree_effects=None):
    """A concrete profile: targets["profiles"][name] for hero, with its tree effects.

    For name "debutant" and a run index, the skill values (efficiencies, card value,
    gold spent) go linearly from the beginner's (run 1) to the habitue's
    (progression.habitue_from_run and later).
    """
    profiles = targets["profiles"]
    profile = dict(profiles[name])
    if name == "debutant" and run is not None and run > 1:
        last = max(2, int(targets.get("progression", {}).get("habitue_from_run", 4)))
        t = min(1.0, (run - 1) / float(last - 1))
        for key in ("hero_efficiency", "tower_efficiency", "card_bonus_per_wave", "gold_spent"):
            a, b = float(profiles["debutant"][key]), float(profiles["habitue"][key])
            profile[key] = a + (b - a) * t
    profile["name"] = name
    profile["hero"] = hero
    profile["tree"] = aggregate_effects(tree_effects or [])
    return profile


def _spec(data, hero):
    for s in data["specializations"]["specializations"]:
        if s["id"] == hero:
            return s
    raise KeyError("unknown hero '%s'" % hero)


def _pieces_mult(profile, wave, applies):
    mult = 1.0
    for piece in profile.get("pieces", []):
        if wave >= int(piece.get("from_wave", 1)) and piece.get("applies", "all") in (applies, "all"):
            mult *= float(piece["mult"])
    return mult


def _card_mult(profile, wave):
    """One card per wave won: wave w has w - 1 cards, each worth card_bonus_per_wave."""
    return 1.0 + float(profile.get("card_bonus_per_wave", 0.0)) * max(0, wave - 1)


def hero_dps(profile, wave, data):
    """Hero damage per second on wave: weapon x crit x pierce x abilities x tree x cards x efficiency."""
    a = data.get("assumptions", {})
    tree = profile["tree"]
    weapon = _spec(data, profile["hero"])["weapon"]
    damage = float(weapon["damage"]) * (1.0 + tree["hero_damage_bonus"] + tree["damage_bonus"])
    damage *= tree["weapon_damage_mult"] * tree["hero_damage_mult"]
    rate = float(weapon["fire_rate"]) * (1.0 + tree["weapon_fire_rate_bonus"]) * tree["weapon_fire_rate_mult"]
    chance = min(1.0, float(weapon.get("crit_chance", 0.0)) + tree["crit_chance_bonus"])
    crit_mult = float(weapon.get("crit_multiplier", 1.0)) + tree["crit_multiplier_bonus"]
    if weapon.get("crit_chance", 0.0) == 0.0 and tree["crit_chance_bonus"] > 0 and crit_mult <= 1.0:
        crit_mult = float(a.get("tree_crit_default_mult", 2.0))  # crit added by the tree on a weapon without crits
    crit = 1.0 + chance * (crit_mult - 1.0)
    pierce = float(weapon.get("pierce", 1)) + tree["pierce_bonus"]
    hits = 1.0 + max(0.0, pierce - 1.0) * float(a.get("pierce_share", 0.3))
    hits *= 1.0 + tree["extra_arrows"] * float(a.get("extra_arrow_share", 0.35))
    dps = damage * rate * crit * hits
    burn = float(weapon.get("burn_damage_per_second", 0.0))
    if burn > 0:
        dps += (burn + tree["burn_dps_bonus"]) * float(a.get("burn_targets", 1.5))
    unlocked = sum(1 for w in data["abilities"].get("unlock_after_waves", []) if w < wave)
    dps *= 1.0 + float(a.get("ability_bonus_per_unlock", 0.1)) * unlocked
    return (dps * float(profile.get("hero_efficiency", 1.0)) * _card_mult(profile, wave)
            * _pieces_mult(profile, wave, "hero"))


def gold_per_kill(wave, data, tree):
    """Gold of one kill on wave, as the game: roundi((roundi(gold_per_kill x (1 + growth x (w-1)))
    + bonus) x mult) (PlayerModifiers.gold_per_kill)."""
    eco = data["economy"]
    base = roundi(float(eco["gold_per_kill"]) * (1.0 + float(eco.get("gold_per_kill_growth", 0.0)) * (wave - 1)))
    return roundi((base + tree["gold_per_kill_bonus"]) * tree["gold_per_kill_mult"])


def gold_available(profile, wave, data):
    """Gold the player can have spent by the middle of wave: start + kills of earlier
    waves + mid_wave_gold_share of this wave's kills."""
    tree = profile["tree"]
    share = float(data.get("assumptions", {}).get("mid_wave_gold_share", 0.5))
    gold = float(data["economy"]["starting_gold"]) + tree["starting_gold_bonus"]
    for w in range(1, wave + 1):
        kills = wave_enemy_count(w, data["waves"], data["enemies"]) * (share if w == wave else 1.0)
        gold += kills * gold_per_kill(w, data, tree)
    return gold


def tower_kind_dps(kind, data):
    """Raw DPS of one level-1 tower of kind, x the multi-hit assumption of its behaviour."""
    t = data["towers"]["towers"][kind]
    multi = data.get("assumptions", {}).get("tower_multi_hit", {})
    behaviour = t["behaviour"]
    if behaviour == "shooter":
        dps = float(t["damage"]) / float(t["fire_interval"])
    elif behaviour in ("chain_lightning", "mortar"):
        dps = float(t["damage"]) / float(t["interval"])
    elif behaviour == "flame_cone":
        dps = float(t["dps"]) + float(t.get("burn_dps", 0.0))
    else:
        return 0.0
    return dps * float(multi.get(behaviour, 1.0))


def buy_towers(budget, kinds, data, tree, max_towers):
    """Greedy purchases with budget gold: each step buys the new tower or upgrade with
    the best DPS per gold. Returns (dps, towers as [kind, level] lists, gold spent)."""
    a = data.get("assumptions", {})
    reserve = data["towers"]["reserve"]
    level_mult = [float(x) for x in a.get("upgrade_dps_mult", [1.0, 1.5, 2.0])]
    # As TowerReserve: upgrade factor = tower_cost_mult x upgrade_cost_mult, rounded per cost.
    upgrade_costs = [roundi(float(c) * tree["tower_cost_mult"] * tree["upgrade_cost_mult"])
                     for c in reserve["upgrade_costs"]]
    kinds = [k for k in kinds if data["towers"]["towers"][k]["behaviour"] in DAMAGE_BEHAVIOURS]
    base_dps = {k: tower_kind_dps(k, data) for k in kinds}
    paid = {k: 0 for k in kinds}
    towers = []
    spent = 0.0
    while True:
        best = None  # (dps per gold, cost, action)
        if len(towers) < max_towers:
            for k in kinds:
                cost = roundi((data["towers"]["towers"][k]["base_cost"] + reserve["price_step"] * paid[k])
                             * tree["tower_cost_mult"])
                if spent + cost <= budget and (best is None or base_dps[k] / cost > best[0]):
                    best = (base_dps[k] / cost, cost, ("buy", k))
        for i, (k, level) in enumerate(towers):
            if level >= min(len(level_mult), len(upgrade_costs) + 1):
                continue
            cost = upgrade_costs[level - 1]
            gain = base_dps[k] * (level_mult[level] - level_mult[level - 1])
            if spent + cost <= budget and cost > 0 and (best is None or gain / cost > best[0]):
                best = (gain / cost, cost, ("upgrade", i))
        if best is None:
            break
        spent += best[1]
        action, arg = best[2]
        if action == "buy":
            paid[arg] += 1
            towers.append([arg, 1])
        else:
            towers[arg][1] += 1
    dps = sum(base_dps[k] * level_mult[level - 1] for k, level in towers)
    return dps, towers, spent


def tower_dps(profile, wave, data):
    """Tower damage per second on wave, from the gold available (gold_spent fraction)."""
    tree = profile["tree"]
    kinds = list(data["towers"].get("starting_unlocked", [])) + list(profile.get("extra_tower_kinds", []))
    kinds = list(dict.fromkeys(kinds))
    budget = gold_available(profile, wave, data) * float(profile.get("gold_spent", 0.0))
    max_towers = int(data.get("assumptions", {}).get("max_towers", 12))
    dps, _, _ = buy_towers(budget, kinds, data, tree, max_towers)
    dps *= (1.0 + tree["tower_fire_rate_bonus"]) * tree["tower_damage_mult"] * (1.0 + tree["damage_bonus"])
    return (dps * float(profile.get("tower_efficiency", 0.0)) * _card_mult(profile, wave)
            * _pieces_mult(profile, wave, "towers"))


def profile_damage(profile, wave, data):
    """Damage the profile can deal during wave (hero + towers, over the cart's travel)."""
    duration = wave_duration(wave, data["waves"], data["defence"]["crystal_speed"])
    return (hero_dps(profile, wave, data) + tower_dps(profile, wave, data)) * duration


def wave_holds(profile, wave, data, margin):
    """True when the profile's damage on wave reaches the wave's HP x margin."""
    return profile_damage(profile, wave, data) >= wave_enemy_hp(wave, data["waves"], data["enemies"]) * margin


def furthest_wave(profile, data, margin, max_wave=60):
    """Number of waves held in a row from wave 1 (0 to max_wave)."""
    for wave in range(1, max_wave + 1):
        if not wave_holds(profile, wave, data, margin):
            return wave - 1
    return max_wave


# --------------------------------------------------------------------------- progression

def crystals_for_wave(wave, web_cfg, hp_fraction=0.7):
    """SkillWeb.crystals_for_wave: base + floor(w / waves_per_extra) + floor(intact x hp)."""
    c = web_cfg["crystals"]
    return int(c["base"]) + max(wave, 0) // int(c["waves_per_extra"]) \
        + math.floor(float(c["intact_bonus"]) * min(1.0, max(0.0, hp_fraction)))


def crystals_for_run(reached_wave, web_cfg, hp_fraction=0.7):
    """Crystals of a run that held reached_wave waves: sum of waves 1..reached_wave."""
    return sum(crystals_for_wave(w, web_cfg, hp_fraction) for w in range(1, reached_wave + 1))


def earned_for_level(level, web_cfg):
    """Earned crystals to reach level (L -> L+1 costs first_step + step_growth x (L-1))."""
    lv = web_cfg["levels"]
    return sum(int(lv["first_step"]) + int(lv["step_growth"]) * (l - 1) for l in range(1, level))


def level_for(earned, web_cfg):
    """Hero level for an earned crystal total."""
    level = 1
    while earned >= earned_for_level(level + 1, web_cfg):
        level += 1
    return level


def slots_for(earned, web_cfg):
    """Node ceiling: base_slots + level (the start node is outside it)."""
    return int(web_cfg["levels"]["base_slots"]) + level_for(earned, web_cfg)


def node_cost(node, web_cfg):
    """Crystal price of a node (0 for a start)."""
    return int(web_cfg["sizes"].get(node["size"], 0))


def keystone_owner(node_id, owners):
    """Owner of a keystone from its id prefix in owners (targets.json keystone_owners):
    a hero id or "common". An id that matches no prefix counts as "common"."""
    for prefix, owner in (owners or {}).items():
        if not prefix.startswith("_") and node_id.startswith(prefix):
            return owner
    return "common"


def _web_graph(web_cfg):
    """(nodes by id, undirected links by id) of the web."""
    nodes = {n["id"]: n for n in web_cfg["nodes"]}
    links = {i: set(n.get("links", [])) for i, n in nodes.items()}
    for i, n in nodes.items():
        for j in n.get("links", []):
            if j in links:
                links[j].add(i)
    return nodes, links


def _start_of(web_cfg, hero):
    return next((n["id"] for n in web_cfg["nodes"] if n.get("start_for") == hero), None)


def _cheapest_keystone_path(web_cfg, start, accept):
    """Cheapest path (crystals, then node count) from start to a keystone accepted by
    accept(id), without the start, never through a start or another keystone (a hero
    places one keystone). (path, keystone id) or ([], None)."""
    nodes, links = _web_graph(web_cfg)
    queue = [(0, 0, start, [])]
    seen = set()
    while queue:
        cost, length, current, path = heapq.heappop(queue)
        if current in seen:
            continue
        seen.add(current)
        if nodes[current]["size"] == "keystone":
            if accept(current):
                return path, current
            continue
        for nxt in sorted(links[current]):
            if nxt in seen or nodes[nxt]["size"] == "start":
                continue
            heapq.heappush(queue, (cost + node_cost(nodes[nxt], web_cfg), length + 1, nxt, path + [nxt]))
    return [], None


def keystone_choice(web_cfg, hero, owners=None):
    """The keystone the hero aims at: his own keystone (owners prefix map) with the
    cheapest path; if he has none, the nearest common keystone (fallback until the
    hero's own keystones exist). {"path", "keystone", "owner": "own" | "common" | None}."""
    start = _start_of(web_cfg, hero)
    if start is None:
        return {"path": [], "keystone": None, "owner": None}
    path, key = _cheapest_keystone_path(web_cfg, start, lambda i: keystone_owner(i, owners) == hero)
    if key is not None:
        return {"path": path, "keystone": key, "owner": "own"}
    path, key = _cheapest_keystone_path(web_cfg, start, lambda i: keystone_owner(i, owners) == "common")
    return {"path": path, "keystone": key, "owner": "common" if key else None}


def keystone_path(web_cfg, hero, owners=None):
    """Node path (without the start) of keystone_choice."""
    return keystone_choice(web_cfg, hero, owners)["path"]


def _hops_from(web_cfg, start):
    """Fewest nodes (start excluded) from start to every keystone, never through a start
    or another keystone."""
    nodes, links = _web_graph(web_cfg)
    hops = {start: 0}
    frontier = [start]
    result = {}
    while frontier:
        nxt_frontier = []
        for current in frontier:
            for nxt in sorted(links[current]):
                if nxt in hops or nodes[nxt]["size"] == "start":
                    continue
                hops[nxt] = hops[current] + 1
                if nodes[nxt]["size"] == "keystone":
                    result[nxt] = hops[nxt]
                else:
                    nxt_frontier.append(nxt)
        frontier = nxt_frontier
    return result


def keystone_hops(web_cfg, owners=None):
    """Hop counts (nodes from a start, start excluded) of the keystones:
    {"own": {hero: {keystone: hops from his start}}, "common": {keystone: hops from the
    nearest start}}. Keystones of a hero that has no start in the web are left out."""
    starts = {n["start_for"]: n["id"] for n in web_cfg["nodes"] if n.get("size") == "start"}
    from_start = {hero: _hops_from(web_cfg, sid) for hero, sid in starts.items()}
    own = {hero: {} for hero in starts}
    common = {}
    for n in web_cfg["nodes"]:
        if n["size"] != "keystone":
            continue
        owner = keystone_owner(n["id"], owners)
        if owner == "common":
            found = [h[n["id"]] for h in from_start.values() if n["id"] in h]
            common[n["id"]] = min(found) if found else None
        elif owner in own:
            own[owner][n["id"]] = from_start[owner].get(n["id"])
    return {"own": own, "common": common}


def _next_extra_node(web_cfg, placed, hero):
    """After the keystone: the cheapest reachable non-keystone node, preferring nodes
    with modelled damage effects (so the build's tree keeps growing)."""
    nodes = {n["id"]: n for n in web_cfg["nodes"]}
    reach = set(placed)
    reach.update(n["id"] for n in web_cfg["nodes"] if n.get("start_for") == hero)
    candidates = []
    for i, n in nodes.items():
        if i in reach or n["size"] in ("start", "keystone"):
            continue
        linked = any(j in reach for j in n.get("links", [])) or any(i in nodes[j].get("links", []) for j in reach)
        if not linked:
            continue
        useful = any(e["type"] in MODELLED_EFFECTS for e in n.get("effects", []))
        candidates.append((0 if useful else 1, node_cost(n, web_cfg), i))
    return min(candidates)[2] if candidates else None


def simulate_hero(data, targets, hero, max_runs=None):
    """Runs 1..max_runs of one hero from an empty save. Each run: profile "debutant"
    at that run index with the tree placed so far -> waves held -> crystals -> level;
    then nodes are placed along keystone_path while the ceiling and crystals allow
    (then extra nodes, see _next_extra_node)."""
    web = data["skill_web"]
    prog = targets.get("progression", {})
    hp_fraction = float(prog.get("hp_fraction", 0.7))
    max_runs = int(max_runs or prog.get("max_runs", 25))
    margin = float(targets.get("margin", 1.0))
    max_wave = int(targets.get("max_wave", 60))
    nodes = {n["id"]: n for n in web["nodes"]}
    choice = keystone_choice(web, hero, targets.get("keystone_owners"))
    path = choice["path"]
    earned = crystals = 0
    placed = []
    rows = []
    first_keystone = world1 = None
    per_world = int(data["waves"]["world"]["waves_per_world"])
    trees = {0: []}
    for run in range(1, max_runs + 1):
        effects = [e for i in placed for e in nodes[i].get("effects", [])]
        profile = resolve_profile(targets, "debutant", hero, run, effects)
        held = furthest_wave(profile, data, margin, max_wave)
        gained = crystals_for_run(held, web, hp_fraction)
        earned += gained
        crystals += gained
        while True:
            pending = [i for i in path if i not in placed]
            nxt = pending[0] if pending else _next_extra_node(web, placed, hero)
            if nxt is None or len(placed) >= slots_for(earned, web) or crystals < node_cost(nodes[nxt], web):
                break
            crystals -= node_cost(nodes[nxt], web)
            placed.append(nxt)
            if nodes[nxt]["size"] == "keystone" and first_keystone is None:
                first_keystone = run
        if world1 is None and held >= per_world:
            world1 = run
        trees[run] = list(placed)
        rows.append({"run": run, "held": held, "gained": gained, "earned": earned,
                     "level": level_for(earned, web), "slots": slots_for(earned, web),
                     "placed": len(placed), "keystone": first_keystone is not None and first_keystone <= run})
    return {"rows": rows, "path": path, "keystone": choice["keystone"], "keystone_owner": choice["owner"],
            "first_keystone_run": first_keystone,
            "world1_run": world1, "trees": trees}


def simulate_progression(data, targets):
    """Progression of every hero from an empty save, and hero unlocks.

    Returns {"heroes": {spec: simulate_hero result}, "unlocks": {spec: run or None},
    "unlock_hero": spec whose runs drive the unlocks (the first hero available at start)}.
    An unlock happens at the first run after which any hero reaches the unlock level;
    the player is assumed to play the starting hero until then.
    """
    specs = data["specializations"]["specializations"]
    heroes = {s["id"]: simulate_hero(data, targets, s["id"]) for s in specs}
    starter = next((s["id"] for s in specs if s.get("available_at_start")), specs[0]["id"])
    unlocks = {}
    for unlock in data["skill_web"].get("hero_unlocks", []):
        unlocks[unlock["spec_id"]] = next(
            (r["run"] for r in heroes[starter]["rows"] if r["level"] >= int(unlock["level"])), None)
    return {"heroes": heroes, "unlocks": unlocks, "unlock_hero": starter}


def profile_for(data, targets, name, hero, progression):
    """Report profile name for hero: debutant = run 1 without tree; habitue / build =
    the tree the progression placed after their tree_after_runs runs."""
    spec = targets["profiles"][name]
    effects = []
    after = int(spec.get("tree_after_runs", 0))
    if after > 0:
        trees = progression["heroes"][hero]["trees"]
        tree = trees.get(after, trees[max(trees)])
        nodes = {n["id"]: n for n in data["skill_web"]["nodes"]}
        effects = [e for i in tree for e in nodes[i].get("effects", [])]
    return resolve_profile(targets, name, hero, None, effects)


def profile_names(targets):
    """Profile names of targets.json (keys starting with "_" are documentation)."""
    return [name for name in targets["profiles"] if not name.startswith("_")]


def with_assumptions(data, targets):
    """A shallow copy of data carrying targets["assumptions"] (read by the damage model)."""
    return dict(data, assumptions=targets.get("assumptions", {}))


def evaluate(data, targets):
    """Every measured value the targets refer to. Returns {"data": data with the
    assumptions, "progression": ..., "held": {profile: {hero: waves}}, "hops":
    keystone_hops, "max_wave": int}."""
    data = with_assumptions(data, targets)
    progression = simulate_progression(data, targets)
    margin = float(targets.get("margin", 1.0))
    max_wave = int(targets.get("max_wave", 60))
    held = {}
    for name in profile_names(targets):
        held[name] = {}
        for spec in data["specializations"]["specializations"]:
            profile = profile_for(data, targets, name, spec["id"], progression)
            held[name][spec["id"]] = furthest_wave(profile, data, margin, max_wave)
    return {"data": data, "progression": progression, "held": held,
            "hops": keystone_hops(data["skill_web"], targets.get("keystone_owners")), "max_wave": max_wave}


def measure(target, results):
    """The value a target row checks (None when never reached / not measurable).

    Kinds: beginner_wave, build_wave, profile_wave (profile), profile_gap (profile_a -
    profile_b waves held), world1_run, first_keystone_run, unlock_run,
    own_keystone_hops (farthest own keystone of spec), common_keystone_hops (farthest
    common keystone from its nearest start)."""
    kind = target["kind"]
    prog = results["progression"]
    if kind == "beginner_wave":
        return results["held"]["debutant"][target["spec"]]
    if kind == "build_wave":
        return results["held"]["build"][target["spec"]]
    if kind == "profile_wave":
        return results["held"][target["profile"]][target["spec"]]
    if kind == "profile_gap":
        held = results["held"]
        return held[target["profile_a"]][target["spec"]] - held[target["profile_b"]][target["spec"]]
    if kind == "world1_run":
        return prog["heroes"][target["spec"]]["world1_run"]
    if kind == "first_keystone_run":
        return prog["heroes"][target["spec"]]["first_keystone_run"]
    if kind == "unlock_run":
        return prog["unlocks"].get(target["spec"])
    if kind == "own_keystone_hops":
        hops = [h for h in results["hops"]["own"].get(target["spec"], {}).values() if h is not None]
        return max(hops) if hops else None
    if kind == "common_keystone_hops":
        hops = results["hops"]["common"].values()
        return None if not hops or None in hops else max(hops)
    raise ValueError("unknown target kind '%s'" % kind)


def is_met(value, target):
    """True when value lies in [target min, target max] (a missing bound is open)."""
    lo, hi = target.get("min"), target.get("max")
    return value is not None and (lo is None or value >= lo) and (hi is None or value <= hi)


def range_text(target):
    """The expected range of a target row as text."""
    lo, hi = target.get("min"), target.get("max")
    if lo is not None and hi is not None:
        return "[%s, %s]" % (lo, hi)
    return ">= %s" % lo if lo is not None else "<= %s" % hi


def check_targets(data, targets, results=None):
    """One line per target row not met: "<id>: <label> — mesuré X, attendu [min, max]"."""
    if results is None:
        results = evaluate(data, targets)
    failed = []
    for target in targets["targets"]:
        value = measure(target, results)
        if not is_met(value, target):
            failed.append("%s: %s — mesuré %s, attendu %s" % (
                target["id"], target["label"], "jamais" if value is None else value, range_text(target)))
    return failed
