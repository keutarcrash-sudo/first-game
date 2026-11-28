# Tours T2c — Liens et reliques : Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 8 liens de duo entre tours voisines de types différents, et 6 reliques (objets) qui changent les règles des tours.

**Architecture:** Une règle pure `LinkRules` calcule, à chaque pose ou reprise, la liste des liens à partir des positions et types des tours posées ; le placeur la garde et la sert aux comportements (`links_of(record)`), comme il sert déjà les bonus d'amplificateur. Chaque coup porte un indicateur « tour / héros » pour attribuer les morts (Batterie, Recyclage). Les reliques sont des objets de `items.json` avec de nouveaux types d'effet lus par `PlayerModifiers`.

**Tech Stack:** Godot 4.7.2 / GDScript typé ; JSON dans `assets/data/`.

**Spec:** `docs/superpowers/specs/2026-11-28-tours-t2c-liens-reliques-design.md` (§3 liens, §4 reliques, **§4bis règles tranchées**).

## Global Constraints

- Lien = deux tours posées de types différents, centres ≤ 120 px ; une tour profite **une seule fois** de chaque type de lien ; marche dès le niveau 1 ; trait néon coloré, nom au survol, aperçu à la pose.
- Valeurs exactes des §3.2, §4 et §4bis, en données (null + `push_error` nommant le fichier et la clé).
- « Tué par une tour » = coup mortel marqué « tour » ; une brûlure appartient au dernier qui l'a posée ou rafraîchie.
- Tout effet en chaîne (étincelles, nuages) via le `ChainLimiter` ; tout est effacé hors COMBAT ; dégâts des liens × multiplicateurs existants, visibles dans les chiffres.
- Tours, branches, évolutions existantes inchangées hors de ces effets. Interface en code ; pas d'autoload ; aucun `uid=`/`.uid`/`.import` ; `##` et typage statique.

## Décisions prises pour ce plan

- `towers.json` gagne un bloc `"links"` :
  ```json
  "links": { "distance": 120.0, "list": [
    { "id": "vapeur", "label": "Vapeur", "towers": ["flamethrower", "frost"], "color": "#bfe9ff", "interval": 3.0, "cloud_radius": 70.0, "cloud_duration": 2.0, "slow": 0.7, "wet": 2.0, "search_radius": 140.0 },
    { "id": "supraconducteur", "label": "Supraconducteur", "towers": ["tesla", "frost"], "color": "#7fe0ff", "freeze": 0.3 },
    { "id": "bombe_incendiaire", "label": "Bombe incendiaire", "towers": ["mortar", "flamethrower"], "color": "#ff7a2e", "burn_dps": 6.0, "burn_duration": 3.0 },
    { "id": "obus_charges", "label": "Obus chargés", "towers": ["cannon", "tesla"], "color": "#ffe14d", "spark_damage": 6.0, "spark_range": 100.0 },
    { "id": "grele", "label": "Grêle", "towers": ["mortar", "frost"], "color": "#9fdcff", "slow": 0.6, "slow_duration": 1.5 },
    { "id": "barrage", "label": "Barrage", "towers": ["cannon", "mortar"], "color": "#ff9a1f", "rate_bonus": 0.2 },
    { "id": "plasma", "label": "Plasma", "towers": ["tesla", "flamethrower"], "color": "#ff4fd8", "burning_mult": 2.0 },
    { "id": "resonance", "label": "Résonance", "towers": ["amplifier", "*"], "color": "#b44bff", "damage_bonus": 0.4 } ] }
  ```
  (`"*"` = n'importe quelle autre tour ; `slow` est un facteur de vitesse.)
- Reliques (`items.json`, catégorie `utility` ou `attack`, ouvertes à tous) et nouveaux types d'effet :
  | id | rareté | effet |
  |---|---|---|
  | `tourelles_jumelles` | epic | `twin_turrets` (drapeau) ; `mortar_twin_offset` 40 |
  | `batterie` | rare | `ult_refund_on_tower_kill` 0.5 |
  | `recyclage` | uncommon | `gold_on_tower_kill` 1 |
  | `fondations` | rare | `path_tower_damage_bonus` 0.2 ; `path_distance` 100 |
  | `mecano` | uncommon | `upgrade_cost_mult` 0.7 (type existant, accepté par les objets) |
  | `kit_de_terrain` | rare | `field_kit` (drapeau) |
- `Enemy.take_damage(..., by_tower := false)`, `take_dot_damage(..., by_tower := false)`, `apply_burn(..., by_tower := false)` (la brûlure retient son dernier poseur) ; nouveau `signal died_by_tower(position: Vector2)` émis quand le coup mortel vient d'une tour.
- `AbilityCaster.reduce_cooldown(slot: StringName, seconds: float)` (borné à 0, émet `cooldowns_changed`, rien si verrouillée).

## Review Focus

1. **Tour reprise ou reposée** : les liens se recalculent tout de suite (traits, effets), sans lien fantôme vers une tour retirée. → Task 2 (`link_rules_check` + relecture).
2. **Canon entre deux mortiers** : un seul Barrage ; trois tours en triangle : chaque tour a ses liens, une fois par type. → Task 2.
3. **Mort par brûlure posée par le héros puis rafraîchie par une tour** : comptée tour (Recyclage, Batterie). → Task 1 (`kill_attribution_check`).
4. **Tourelles jumelles + Perforant niveau 3 + Bombardement** : 4 obus au canon, obus principal du mortier doublé seulement, pas d'explosion du nombre d'obus. → Task 4.
5. **Beaucoup de nuages de Vapeur et d'étincelles aux hautes vagues** : plafond par image, aucun ralentissement. → Tasks 3–4.

## Vérification

Godot indisponible : contrôles écrits et relus, lancés par l'utilisateur ; partie de l'utilisateur avec le **mode test** (F1–F4) V-1…V-8 (fin de Task 4), captures dans `production/qa/evidence/tours-t2c/`.

---

### Task 1: Attribution des morts et reliques

**Files:**
- Create: `tests/unit/enemies/kill_attribution_check.gd`
- Modify: `assets/data/items.json` (6 reliques), `src/items/item_catalog.gd` (nouveaux types acceptés, `upgrade_cost_mult` compris), `src/cards/card_catalog.gd` (`EFFECT_NUMBER_KEYS`), `src/cards/player_modifiers.gd` (lecteurs : `twin_turrets()`, `mortar_twin_offset()`, `ult_refund_on_tower_kill()`, `gold_on_tower_kill()`, `path_tower_damage_bonus()`, `path_distance()`, `has_field_kit()`, `signal field_kit_requested`), `src/enemies/enemy.gd`, `src/abilities/ability_caster.gd`, `src/game/wave_cycle.gd` (Recyclage : +1 or après multiplicateurs), `src/game/main.gd` (Batterie, Kit : tout de suite + à chaque nouveau monde), tous les points d'appel de tours qui font des dégâts (passer `by_tower = true` : comportements, `tower_effects.gd`, `mortar_shell.gd`, `lava_pool.gd`, `hero_bullet.gd` pour les obus de tour), `tests/unit/cards/modifiers_check.gd`

**Interfaces:** voir Décisions (signatures `Enemy`, `AbilityCaster.reduce_cooldown`, lecteurs `PlayerModifiers`).

- [ ] **Step 1: Write `kill_attribution_check.gd`** sur la partie pure de l'attribution (extraire une petite fonction statique testable, par exemple `KillAttribution.by_tower(last_hit_by_tower: bool, burn_tick: bool, burn_by_tower: bool) -> bool`) : coup direct de tour → vrai ; coup du héros → faux ; tic de brûlure posée par le héros puis rafraîchie par une tour → vrai ; l'inverse → faux. Étendre `modifiers_check` : chaque relique donne sa valeur ; `upgrade_cost_factor()` = 0,7 avec Mécano seul, 0,7 × 0,8 avec Plans d'ingénieur.
- [ ] **Step 2: Run, expect FAIL** ; **Step 3: implement** ; **Step 4: expect `KILL_ATTRIBUTION OK` / `MODIFIERS OK`.**
- [ ] **Step 5: Commit** `feat: attribution des morts et reliques de tours`.

### Task 2: Calcul et affichage des liens

**Files:**
- Create: `src/towers/link_rules.gd`, `tests/unit/towers/link_rules_check.gd`
- Modify: `assets/data/towers.json` (bloc `links`), `src/towers/tower_stats.gd` (lecture, validation : types de tours existants ou `*`, couleurs, clés requises par lien), `src/towers/tower_placer.gd` (recalcul à la pose / reprise / fin de vague ; `func links_of(record: TowerRecord) -> Array[Dictionary]` ; aperçu de pose), `src/towers/tower.gd` (ou un petit nœud de dessin) pour les traits néon et le survol

**Interfaces:**
- Produces: `class_name LinkRules extends RefCounted` : `static func compute(placed: Array[Dictionary], links: Array[Dictionary], distance: float) -> Dictionary` (entrée `{ "id": int, "kind": StringName, "position": Vector2 }` ; sortie : id de tour → `Array[Dictionary]` des liens qui la touchent, chacun `{ "link": <données du lien>, "partner": int }`, **un seul par type de lien et par tour**, le partenaire le plus proche) ; `static func pairs(...) -> Array[Vector2i]` pour le dessin.
- `TowerPlacer.links_of(record) -> Array[Dictionary]` (vide si non posée).

- [ ] **Step 1: Write `link_rules_check.gd`** : canon + mortier à 100 px → Barrage pour les deux ; à 130 px → rien ; canon + canon → rien ; canon entre deux mortiers → un seul Barrage sur le canon (partenaire le plus proche), chaque mortier en a un ; amplificateur + Tesla → Résonance sur les deux côtés ; triangle canon/Tesla/mortier → canon : Barrage + Obus chargés, Tesla : Obus chargés, mortier : Barrage.
- [ ] **Step 2: Run, expect FAIL** ; **Step 3: implement** (règle, données, placeur, traits, aperçu) ; **Step 4: expect `LINK_RULES OK`.**
- [ ] **Step 5: Commit** `feat: liens entre tours voisines`.

### Task 3: Effets de liens (canon, Tesla, amplificateur)

**Files:**
- Modify: `behaviours/shooter_behaviour.gd` (Barrage, Obus chargés), `chain_lightning_behaviour.gd` (Supraconducteur, Plasma), `mortar_behaviour.gd` (Barrage), `amplifier_behaviour.gd` ou `tower_placer._amp_at` (Résonance), `src/enemies/enemy.gd` si besoin (gel court qui n'arme pas le temps d'attente)

- [ ] **Step 1:** Barrage — intervalle ÷ (1 + 0,2), multiplié avec les autres bonus. Résonance — la contribution de l'amplificateur lié vaut `damage_bonus` 0,40 pour la tour liée ; avec plusieurs amplificateurs, le plus fort. Plasma — Tesla ×2 sur les ennemis en feu. Supraconducteur — le premier ennemi de chaque éclair gèle 0,3 s sans armer le temps d'attente (dernier geleur −1). Obus chargés — chaque obus qui touche lance une étincelle (6 dégâts × multiplicateurs, `by_tower`) vers l'ennemi le plus proche à 100 px, via le plafond, petit trait visible.
- [ ] **Step 2: Relecture** des points 2 et 5 du Review Focus ; **Commit** `feat: effets des liens canon, Tesla et amplificateur`.

### Task 4: Effets de liens (Vapeur, mortier) et reliques en jeu

**Files:**
- Create: `src/towers/steam_cloud.gd`
- Modify: `behaviours/flame_cone_behaviour.gd` / `frost_aura_behaviour.gd` (Vapeur : un seul des deux déclenche le nuage, par exemple la glace), `mortar_shell.gd` (Bombe incendiaire, Grêle : explosion principale et petites explosions de Grappe, pas les cratères), `shooter_behaviour.gd` et `mortar_behaviour.gd` (Tourelles jumelles), `tower_placer.gd` (Fondations : trajet de la vague reçu via `set_path(path: CrystalPath)` à chaque `wave_prepared` ; bonus fixé à la pose pour toute tour sauf amplificateur), `src/game/main.gd` (passer le trajet au placeur)

- [ ] **Step 1:** Vapeur — toutes les 3 s par paire, `SteamCloud` (rayon 70, 2 s) sur l'ennemi le plus proche du milieu des deux tours dans 140 px (rien sinon) : ralentit (facteur 0,7) et trempe 2 s ; via le plafond ; effacé hors COMBAT.
- [ ] **Step 2:** Bombe incendiaire (brûlure 6/s 3 s, `by_tower`) et Grêle (ralenti 0,6 pendant 1,5 s via `apply_timed_slow`).
- [ ] **Step 3:** Tourelles jumelles — canon : chaque tir doublé (Perforant niveau 3 → 4 obus, Canon de siège → 2 obus géants), écart léger ; mortier : obus principal doublé seulement, second impact à 40 px ; Bombardement non doublé.
- [ ] **Step 4:** Fondations renforcées — distance de la tour aux segments du trajet ≤ 100 px à la pose → tous ses dégâts × 1,2 (coups, continus, liens) ; aucun effet sur l'amplificateur.
- [ ] **Step 5: Relecture** des points 4 et 5 du Review Focus ; **Commit** `feat: effets des liens du mortier, Vapeur et reliques en jeu`.
- [ ] **Step 6: Playtest de l'utilisateur avec le mode test** : V-1 traits de liens et noms au survol, aperçu à la pose ; V-2 reprise d'une tour : lien qui disparaît ; V-3 Barrage, Résonance, Plasma ; V-4 Supraconducteur, Obus chargés ; V-5 Vapeur, Bombe incendiaire, Grêle ; V-6 Tourelles jumelles, Fondations ; V-7 Batterie, Recyclage, Mécano, Kit de terrain ; V-8 aucun ralentissement aux hautes vagues.
