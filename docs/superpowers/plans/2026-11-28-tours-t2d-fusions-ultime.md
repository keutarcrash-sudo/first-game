# Tours T2d — Fusions légendaires et boost par l'ultime : Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Deux tours évoluées voisines peuvent fusionner en une des 6 tours légendaires ; l'ultime du héros booste les tours proches pendant 5 s.

**Architecture:** Les légendaires sont des définitions de tour dans une section `legendaries` de `towers.json` (comportement propre, planche, paires de fusion), jamais achetables. Une règle pure `FusionRules` liste les fusions possibles pour une tour posée ; `TowerReserve.fuse` remplace deux fiches par une fiche légendaire. Le boost de l'ultime est un état temporaire par tour, lu par les comportements à chaque coup direct, comme les bonus d'amplificateur.

**Tech Stack:** Godot 4.7.2 / GDScript typé ; JSON dans `assets/data/`.

**Spec:** `docs/superpowers/specs/2026-11-28-tours-t2d-fusions-ultime-design.md` (§2.1–2.3, **§2.4 règles tranchées**, §3 et ses précisions).

## Global Constraints

- Fusion : deux tours **posées**, **évoluées**, de la **paire exacte** du §2.4, centres ≤ 120 px ; gratuite, en construction, depuis le panneau (toutes les fusions possibles listées) ; la légendaire prend la place de la tour du panneau ; une fiche, à vie, ni amélioration ni évolution ni fusion ; `_paid_counts` inchangé.
- Légendaires : jamais achetables ni « débloquées » ; ignorées par les pastilles d'achat, Kit de terrain, Tour de renfort (`least_owned_kind` ne compte que les tours normales), F2, F3 ; comptent comme leurs **deux types d'origine** pour les liens ; boostées par les autres amplificateurs (sauf le Cœur du réseau) ; halo arc-en-ciel, étoile multicolore ; rayon 18, taille ×1,2.
- Valeurs exactes du §2.2, §2.4 et §3, en données (null + `push_error` nommant le fichier et la clé).
- Effets en chaîne via le `ChainLimiter` ; tout effacé hors COMBAT ; coups `by_tower = true` × multiplicateurs (cartes, amplificateur, Fondations) ; chiffres de dégâts.
- Interface en code ; pas d'autoload ; aucun `uid=`/`.uid`/`.import` ; `##` et typage statique.

## Décisions prises pour ce plan

- `towers.json` : section `"legendaries"`, chaque entrée : `id`, `label`, `behaviour`, `sheet`, `height_px` (110 × 1,2), `radius` 18, `link_kinds` (ses deux types d'origine), `fusion` (`{ "a": { "kind", "branch" }, "b": { "kind", "branch" } }`, `b.kind` = `"*"` pour le Cœur du réseau avec `a` = amplificateur évolué de n'importe quelle branche), et ses valeurs :
  - `choc_thermique` (behaviour `thermal_shock`) : `radius_aura` 180, `tick` 1.0, `burn_dps` 8, `burn_duration` 3, `freeze` 0.5, `blast_damage` 40, `blast_radius` 70 ;
  - `tempete_electrique` (`storm`) : `range` 260, `interval` 1.0, `damage` 20, `jumps` 6, `jump_range` 120, `freeze` 0.4, `shard_damage` 12, `shard_hops` 3 ;
  - `vortex_de_feu` (`vortex`) : `radius_aura` 200, `pull_speed` 60, `pull_stop` 40, `dps` 12 ;
  - `artillerie_celeste` (`sky_artillery`) : `interval` 2.5, `shells` 6, `damage` 40, `blast_radius` 90, `flight` 1.0 ;
  - `eruption` (`eruption`) : `interval` 3.0, `range` 300, `geysers` 5, `damage` 30, `burn_dps` 6, `burn_duration` 3, `stun` 0.4, `geyser_radius` 50 ;
  - `coeur_du_reseau` (`network_core`) : `damage_bonus` 0.25 (+ cadence ou partage d'états repris de l'amplificateur fusionné : stockés dans la fiche à la fusion).
- `TowerRecord` gagne `legendary: bool` et `fused_from: Dictionary` (kind/branch des deux sources, utile au Cœur du réseau).
- Boost de l'ultime : `towers.json` section `"ult_boost"` : `{ "radius": 300, "duration": 5.0, "archer": { "crit_chance": 0.25, "crit_mult": 2.0 }, "maitre_feu": { "burn_dps": 6, "burn_duration": 3 }, "maitre_eau": { "wet": 2.0, "slow": 0.7, "slow_duration": 1.0 } }`.
- Mode test : `F5` = toutes les tours posées passent niveau 3 (branche A si aucune) et évoluent.

## Review Focus

1. **Fusion puis reprise / fin de vague** : la légendaire revient dans la réserve comme une seule fiche, se repose gratuitement, garde son effet ; les deux tours d'origine ont disparu pour de bon. → Task 1 (`fusion_rules_check` + relecture).
2. **Pastilles, Kit, Renfort, F2, F3** : aucun ne fait apparaître ni ne donne une légendaire. → Task 1.
3. **Choc thermique dans une grosse vague** : les explosions de mort s'enchaînent sans figer le jeu (plafond par image). → Task 2.
4. **Cœur du réseau + autres amplificateurs** : le plus fort par bonus, pas d'addition. → Task 3.
5. **Ultime lancé loin des tours / pendant la construction** : rien ne se passe ; le boost s'efface en fin de vague. → Task 4 (`ult_boost_check`).

## Vérification

Godot indisponible : contrôles écrits et relus, lancés par l'utilisateur ; partie de l'utilisateur avec le mode test (F1, F2, F3, F5) V-1…V-8 (fin de Task 4), captures dans `production/qa/evidence/tours-t2d/`.

---

### Task 1: Mécanique de fusion, filtres et F5

**Files:**
- Create: `src/towers/fusion_rules.gd`, `tests/unit/towers/fusion_rules_check.gd`
- Modify: `assets/data/towers.json` (section `legendaries`, sans comportements actifs pour l'instant : chaque `behaviour` existe mais peut être un comportement vide à ce stade), `src/towers/tower_stats.gd` (lecture et validation de `legendaries` ; `defs()` reste les tours normales ; `legendary_defs()`, `def_of` trouve les deux), `tower_def.gd`, `tower_record.gd`, `tower_reserve.gd` (`fuse(a, b, legendary_id) -> TowerRecord`, `least_owned_kind` ignore les légendaires), `tower_placer.gd` (fusion : libère les deux nœuds, pose la légendaire à la place de la tour du panneau ; `LinkRules` reçoit les `link_kinds`), `link_rules.gd` (une tour peut avoir plusieurs types pour former des liens), `tower_behaviour.gd` (`create` connaît les 6 comportements, vides pour l'instant), `src/ui/tower_upgrade_panel.gd` (liste des fusions possibles, panneau d'une légendaire), `tower_reserve_bar.gd` (étoile multicolore), `src/towers/tower.gd` (halo arc-en-ciel, ×1,2), `src/game/debug_cheats.gd` + `project.godot` (F5), `src/game/main.gd`

**Interfaces:**
- Produces: `class_name FusionRules extends RefCounted` : `static func options(record: TowerRecord, neighbours: Array[TowerRecord], legendaries: Array[TowerDef]) -> Array[Dictionary]` (`{ "legendary": StringName, "partner": TowerRecord }` pour chaque fusion possible avec une voisine à ≤ 120 px — le placeur filtre les voisines) ; `TowerReserve.fuse(...)` ; `TowerUpgradePanel` signal `fuse_requested(record, partner, legendary_id)`.

- [ ] **Step 1: Write `fusion_rules_check.gd`** : Volcan (cannon/incendiaire évolué) + Cœur de l'hiver (frost/blizzard évolué) → `choc_thermique` ; même paire non évoluée → rien ; mauvaise branche → rien ; amplificateur évolué + Tesla évoluée → `coeur_du_reseau` ; tour proposant deux fusions → deux options ; `fuse` retire les deux fiches, ajoute une fiche `legendary`, ne touche pas aux prix ; `least_owned_kind` ignore la légendaire ; une légendaire n'a aucune option.
- [ ] **Step 2: Run, expect FAIL** ; **Step 3: implement** ; **Step 4: expect `FUSION_RULES OK`** (et `link_rules_check`, `tower_reserve_check`, `evolution_rules_check` toujours valides).
- [ ] **Step 5: Commit** `feat: mécanique de fusion des tours légendaires`.

### Task 2: Choc thermique, Tempête électrique, Vortex de feu

**Files:**
- Create: `src/towers/behaviours/thermal_shock_behaviour.gd`, `storm_behaviour.gd`, `vortex_behaviour.gd`
- Modify: `src/towers/tower_effects.gd` (explosion de mort du Choc thermique), `src/towers/tower_behaviour.gd`

- [ ] **Step 1: Choc thermique** — toutes les 1 s, dans l'aura : brûlure (8/s, 3 s, `by_tower`) et gel court 0,5 s (`brief_freeze`) ; à la mort d'un ennemi à la fois brûlé et gelé dans l'aura : explosion 40 dégâts, rayon 70, via le plafond (chaîne possible).
- [ ] **Step 2: Tempête électrique** — toutes les 1 s : éclair 20 dégâts, 6 rebonds (120 px, sans répétition), cible désignée prioritaire puis la plus proche dans 260 ; chaque touché gèle 0,4 s (`brief_freeze`) ; un ennemi tué par l'éclair projette des éclats sautant sur 3 ennemis (12 dégâts), via le plafond.
- [ ] **Step 3: Vortex de feu** — aura 200 : `pull_towards(tour, 60, 40)` et 12 dégâts/s continus (`take_dot_damage`, `by_tower`).
- [ ] **Step 4: Relecture** du point 3 du Review Focus ; **Commit** `feat: légendaires Choc thermique, Tempête électrique et Vortex de feu`.

### Task 3: Artillerie céleste, Éruption, Cœur du réseau

**Files:**
- Create: `src/towers/behaviours/sky_artillery_behaviour.gd`, `eruption_behaviour.gd`, `network_core_behaviour.gd`
- Modify: `src/towers/tower_placer.gd` (`_amp_at` : le Cœur du réseau compte comme un amplificateur qui couvre tout le terrain, avec les bonus de son amplificateur d'origine ; combiné par maximum ; pas sur lui-même), `src/towers/mortar_shell.gd` si réutilisé

- [ ] **Step 1: Artillerie céleste** — toutes les 2,5 s, 6 obus (annonce cyan, 1 s de vol) sur les ennemis les plus proches du **cristal**, n'importe où ; 40 dégâts, rayon 90 ; via le plafond.
- [ ] **Step 2: Éruption** — toutes les 3 s : fissure de 300 px vers l'ennemi le plus proche (portée 300), puis 5 geysers le long (rayon 50) : 30 dégâts, brûlure 6/s 3 s, étourdissement 0,4 s ; via le plafond ; visuel fissure + geysers.
- [ ] **Step 3: Cœur du réseau** — ne tire pas ; amplificateur global (+25 % dégâts + cadence Surrégime ou partage Nexus de son amplificateur d'origine, lus dans `fused_from`) pour toutes les tours posées ; anneau pulsé visuel.
- [ ] **Step 4: Relecture** du point 4 du Review Focus ; **Commit** `feat: légendaires Artillerie céleste, Éruption et Cœur du réseau`.

### Task 4: Boost des tours par l'ultime

**Files:**
- Create: `src/towers/ult_boost_rules.gd`, `tests/unit/towers/ult_boost_check.gd`
- Modify: `assets/data/towers.json` (section `ult_boost`), `src/towers/tower_stats.gd`, `src/abilities/ability_caster.gd` (`signal ultimate_cast(position: Vector2)` après un lancer réussi du slot `&"r"`), `src/towers/tower_placer.gd` (boost des tours à ≤ 300 px pendant 5 s, effacé hors COMBAT ; exposé aux comportements via `TowerContext`), comportements qui frappent (canon, Tesla, mortier, lance-flammes, légendaires) : appliquer le boost sur chaque coup direct, `src/game/main.gd`

**Interfaces:**
- Produces: `class_name UltBoostRules extends RefCounted` : `static func boosted(tower_positions: Dictionary, hero_position: Vector2, radius: float) -> Array[int]` ; `static func hit_effect(spec_id: StringName, values: Dictionary, roll: float) -> Dictionary` (`{ "crit": bool, "crit_mult": float, "burn": Vector2, "wet": float, "slow": Vector2 }`).

- [ ] **Step 1: Write `ult_boost_check.gd`** : tours à 250 px et 350 px → seule la première ; archer `roll` 0,2 → critique ×2, `roll` 0,3 → pas de critique ; feu → brûlure (6, 3) ; eau → trempé 2 s et ralenti (0,7, 1 s).
- [ ] **Step 2: Run, expect FAIL** ; **Step 3: implement** (signal, boost temporaire, application sur les coups directs seulement — pas les tics de brûlure ni la lave ; critique tiré par la tour avec un RNG injecté, `crit = true` pour l'affichage jaune) ; **Step 4: expect `ULT_BOOST OK`.**
- [ ] **Step 5: Commit** `feat: boost des tours par l'ultime`.
- [ ] **Step 6: Playtest de l'utilisateur avec le mode test** (F1, F2, F3, F5) : V-1 panneau : fusions proposées, fusion, légendaire dans la réserve ; V-2 légendaire reprise et reposée ; V-3 Choc thermique ; V-4 Tempête électrique et Vortex de feu ; V-5 Artillerie céleste et Éruption ; V-6 Cœur du réseau ; V-7 ultime de chaque héros près des tours ; V-8 aucun ralentissement aux hautes vagues.
