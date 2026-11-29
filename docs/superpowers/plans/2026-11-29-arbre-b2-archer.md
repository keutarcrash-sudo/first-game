# Arbre B2 — Chemins de l'archer et zone eau-archer : Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ajouter à la toile les 3 chemins de l'archer (Tireur d'élite, Mitrailleur, Chasseur) et la zone mixte eau-archer, avec leurs nouveaux effets.

**Architecture:** Comme en B1 : chaque nouvel effet est un type d'effet de carte (validé par `CardCatalog`, appliqué par `PlayerModifiers`) lu là où il agit — l'arme et les flèches du héros (`ArcherWeapon`, `Hero._fire`, `HeroBullet`), l'ennemi (exécution, marque, ralentissement), les compétences (`AbilityCaster`). Les effets propres aux flèches ne font rien pour un héros qui n'a pas d'arc.

**Tech Stack:** Godot 4.7.2 / GDScript typé ; JSON dans `assets/data/`.

**Spec:** `docs/superpowers/specs/2026-11-29-arbre-b-chemins-cles-design.md` (§3, §4.1, §5 ligne « Eau et archer », §6 ligne B2, **§10bis**).

## Global Constraints

- Chemin : ~8 petites cases (5 cristaux), 3 remarquables (15), 1 clé (40) au bout ; une seule clé par héros (déjà en place).
- **Tireur d'élite** — *Tir chargé* : immobile 1 s → le prochain tir fait ×2 · *Point faible* : critiques sur ennemi marqué ×1,5 (tout le coup) · *Exécution* : un coup du héros achève un ennemi sous 10 % de PV · clé **Un seul tir** : cadence −50 %, dégâts ×2,5, critique garanti sur un ennemi à pleine vie.
- **Mitrailleur** — *Ricochet* : chaque flèche rebondit 1 fois vers l'ennemi le plus proche (200 px) · *Rafale* : chaque 5e tir part en éventail de 3 flèches · *Adrénaline* : chaque ennemi tué donne +5 % de cadence pendant 3 s (cumul 5) · clé **Tempête de flèches** : +3 flèches par tir (éventail), chacune fait −60 % de dégâts.
- **Chasseur** — *Proie* : à la mort d'un ennemi marqué, la marque passe à l'ennemi le plus proche · *Instinct* : −15 % de recharge des compétences · *Piège* : la Roulade laisse un piège (40 dégâts, rayon 70, 1 fois) · clé **Traqueur** : −40 % de recharge des compétences, arme normale −25 % de dégâts.
- **Zone eau et archer** (≈4 cases, dont 1 remarquable ; petites : marque, ralentissement) — *Flèches de givre* : un ennemi marqué est ralenti de 25 %.
- Tous les multiplicateurs se multiplient (Tir chargé ×2 et Un seul tir ×2,5 = ×5) ; un prix à payer s'applique vraiment ; aucun effet ne plante avec un autre héros (un effet de flèche ne fait rien sans arc).
- Effets en chaîne via le plafond par image ; tout effacé hors combat ; chiffres de dégâts ; coups marqués « héros ».
- Données JSON validées (null + `push_error` nommant le fichier et la clé) ; interface en code ; pas d'autoload ; aucun `uid=`/`.uid`/`.import` ; `##` et typage statique.

## Décisions prises pour ce plan

- Nouveaux types d'effets (ajoutés à `CardCatalog.EFFECT_NUMBER_KEYS`, valeurs > 0) :

  | Type | Clés | Effet |
  |---|---|---|
  | `weapon_damage_mult` | `value` (×) | dégâts de l'arme normale du héros (pas les compétences ; tous les héros) — Un seul tir 2,5 ; Tempête 0,4 ; Traqueur 0,75 |
  | `weapon_fire_rate_mult` | `value` (×) | cadence de l'arme normale (tous les héros) — Un seul tir 0,5 |
  | `ability_cooldown_global_mult` | `value` (×) | recharge de toutes les compétences — Instinct 0,85 ; Traqueur 0,6 |
  | `charged_shot` | `still_time`, `mult` | flèches : immobile `still_time` s → le prochain tir × `mult` (1,0 / 2,0) |
  | `marked_crit_mult` | `value` | flèches : un critique sur un ennemi marqué × `value` (1,5) |
  | `full_hp_crit` | — | flèches : critique garanti sur un ennemi à pleine vie |
  | `execute` | `threshold` | tout coup du héros (flèches, compétences) qui laisse l'ennemi sous `threshold` de ses PV max le tue (0,10) |
  | `ricochet` | `count`, `range` | flèches : après un coup, part vers l'ennemi le plus proche pas encore touché à ≤ `range` (1 / 200) |
  | `volley` | `every`, `arrows`, `spread_deg` | flèches : chaque `every`-ième tir part en éventail de `arrows` (5 / 3 / 12) |
  | `adrenaline` | `per_kill`, `duration`, `max_stacks` | tout héros : chaque ennemi tué par le héros → +`per_kill` de cadence pendant `duration` s, cumul `max_stacks` (0,05 / 3 / 5) |
  | `extra_arrows` | `count`, `spread_deg` | flèches : +`count` flèches par tir en éventail (3 / 10) |
  | `mark_transfer` | `range` | à la mort d'un ennemi marqué, la marque (durée restante, au moins 1 s) passe à l'ennemi vivant le plus proche à ≤ `range` (300) |
  | `roll_trap` | `damage`, `radius`, `lifetime` | la Roulade laisse un piège au point de départ : au premier ennemi qui entre, `damage` dans `radius` puis disparaît (40 / 70 / 10) |
  | `marked_slow` | `factor` | un ennemi marqué est ralenti à `factor` (0,75) |

- « Ennemi tué par le héros » (Adrénaline) = mort dont la source n'est pas une tour (l'attribution existante `by_tower == false`).
- Après B2 : ~81 + ~40 ≈ 121 cases.

## Review Focus

1. **Tempête de flèches + Rafale + Ricochet ensemble** : 4 flèches × éventail de 3 tous les 5 tirs, chacune rebondit une fois : pas d'explosion du nombre de flèches (une flèche ricochée ne refait ni rafale ni éventail), le jeu ne fige pas. → Task 2 (relecture).
2. **Exécution sur un ennemi déjà mort ou libéré dans la même image** : rien ne se passe deux fois (pas de double or, pas de double mort). → Task 2.
3. **Proie quand aucun ennemi n'est à portée ou quand tout meurt en même temps** : rien, aucune erreur. → Task 2.
4. **Maître du feu ou de l'eau avec des cases de l'archer** : les effets de flèches ne font rien, Instinct/Traqueur/Adrénaline/arme ×/Exécution marchent. → Task 2 (relecture).
5. **Adrénaline au plafond** : 5 cumuls au plus, chaque cumul expire 3 s après son ennemi ; plus rien hors combat. → Task 1 (`modifiers_check`).

## Vérification

Godot indisponible ici : contrôles écrits et relus, lancés par l'utilisateur ; partie de l'utilisateur V-1…V-5 (fin de Task 3), captures dans `production/qa/evidence/arbre-b2/`.

---

### Task 1: Types d'effets, carnet de bonus et réglages de l'arme

**Files:**
- Modify: `src/cards/card_catalog.gd`, `src/cards/player_modifiers.gd`, `src/specs/archer_weapon.gd` et `src/specs/elemental_weapon.gd` (dégâts × et cadence × de l'arme ; cadence × Adrénaline), `src/abilities/ability_caster.gd` (recharge × globale), le point où un ennemi tué par le héros est connu (pour Adrénaline), `tests/unit/cards/modifiers_check.gd`

**Interfaces:**
- Produces (sur `PlayerModifiers`) : `weapon_damage_factor() -> float`, `weapon_fire_rate_factor() -> float` (inclut Adrénaline en cours), `ability_cooldown_global_factor() -> float`, `func note_hero_kill(now: float) -> void` et `func tick(now: float) -> void` (ou équivalent : cumuls d'Adrénaline datés, au plus `max_stacks`, chacun expire après `duration`) et `func clear_combat_state() -> void` (appelé quand la phase quitte COMBAT), et pour les tâches suivantes : `flag_value` / `has_flag` donnent les clés des types `charged_shot`, `marked_crit_mult`, `full_hp_crit`, `execute`, `ricochet`, `volley`, `extra_arrows`, `mark_transfer`, `roll_trap`, `marked_slow` (types à drapeau, comme `burst_on_crit` ; deux mêmes drapeaux : la plus forte valeur gagne, sauf `count`/`arrows` qui s'additionnent — à documenter).

- [ ] **Step 1: Write the checks** : `weapon_damage_mult` 2,5 puis 0,4 → 1,0 ; `weapon_fire_rate_mult` 0,5 → 0,5 ; `ability_cooldown_global_mult` 0,85 et 0,6 → 0,51 ; Adrénaline (0,05 / 3 / 5) : 7 morts à t=0 → facteur 1,25 ; à t=3,1 → 1,0 ; une mort à t=0 et une à t=2 → à t=3,1 facteur 1,05 ; `clear_combat_state` → 1,0 ; chaque nouveau type est accepté par `is_effect_valid` avec ses clés et refusé sans.
- [ ] **Step 2: Run, expect FAIL.** **Step 3: Implement.** **Step 4: Run, expect `MODIFIERS OK`.**
- [ ] **Step 5: Commit** `feat: effets de l'arme et des compétences de l'archer (carnet de bonus)`.

### Task 2: Comportements des flèches, de la marque et du piège

**Files:**
- Modify: `src/hero/hero.gd` (`_fire` / `_fire_arrow` : Tir chargé, Rafale, Tempête de flèches, éventails), `src/hero/hero_bullet.gd` (Point faible, critique sur pleine vie, Ricochet), `src/enemies/enemy.gd` (Exécution sur les coups du héros, Proie à la mort, Flèches de givre), `src/abilities/ability_caster.gd` (`_cast_dash_crit` : piège), Create: `src/abilities/effects/roll_trap.gd` si un nœud est nécessaire (sinon réutiliser `ground_zone.gd`)
- Test: `tests/unit/hero/archer_shots_check.gd` pour la partie pure (choix du nombre de flèches et des angles, compteur de Rafale, Tir chargé)

**Interfaces:**
- Consumes: Task 1 (getters et drapeaux).
- Produces: `class_name ArcherShotPlan extends RefCounted` (pur) : `static func angles(base_angle: float, extra: int, extra_spread_deg: float, volley_arrows: int, volley_spread_deg: float, volley_now: bool) -> PackedFloat32Array` (angles en radians de toutes les flèches du tir, la flèche principale d'abord, sans doublon d'angle) et `static func volley_now(shot_index: int, every: int) -> bool` (vrai tous les `every` tirs, 1-indexé).

- [ ] **Step 1: Write `archer_shots_check.gd`** (`ARCHER SHOTS OK`) : sans effet → 1 angle égal à la base ; `extra` 3 (10°) → 4 angles symétriques autour de la base ; `volley_now(5, 5)` vrai, `(4, 5)` faux, `(10, 5)` vrai ; Rafale (3 / 12°) + Tempête (3 / 10°) au 5e tir → au plus 4 × 3 = 12 angles ; `every` 0 → jamais (pas de division par zéro).
- [ ] **Step 2: Run, expect FAIL.**
- [ ] **Step 3: Implement** : une flèche issue d'un ricochet ne ricoche plus (compteur `count`), ne déclenche ni Rafale ni éventail ; Tir chargé se recharge seulement immobile (vitesse nulle) pendant `still_time` et s'applique au tir suivant entier ; Exécution passe par la mort normale (or, chiffres, attribution héros) et ignore un ennemi déjà libéré ; Proie et Flèches de givre ignorent les ennemis libérés ; le piège passe par le plafond d'effets en chaîne et disparaît hors combat.
- [ ] **Step 4: Run, expect `ARCHER SHOTS OK`** et les autres checks toujours OK.
- [ ] **Step 5: Commit** `feat: flèches de l'archer (tir chargé, rafale, ricochet, exécution, proie, piège)`.

### Task 3: Les cases de l'archer sur la toile

**Files:**
- Modify: `assets/data/skill_web.json` (3 chemins de l'archer depuis son coin + zone eau-archer entre les deux coins ; ids `ti_*`, `mi_*`, `ch_*`, `ea_ar_*`), `tests/unit/meta/skill_web_check.gd` (compte : entre 110 et 130 ; 6 clés ; chaque clé a un `drawback`)

**Interfaces:**
- Consumes: Tasks 1–2 (types d'effets avec les valeurs du tableau).

- [ ] **Step 1: Mettre à jour le check** (comptes ; les ids existants gardés ; tout atteignable).
- [ ] **Step 2: Implement** la toile (petites cases de chaque chemin dans sa famille : critiques et dégâts critiques pour Tireur d'élite, cadence et flèches traversantes pour Mitrailleur, durée de marque et recharge pour Chasseur ; descriptions courtes en français, noms uniques).
- [ ] **Step 3: Run, expect `SKILL WEB OK`.**
- [ ] **Step 4: Commit** `feat: chemins de l'archer sur la toile`.
- [ ] **Step 5: Partie de l'utilisateur** (captures dans `production/qa/evidence/arbre-b2/`) :
  - V-1 : Tireur d'élite → rester immobile 1 s puis tirer (gros chiffre) ; critique jaune sur un ennemi marqué plus fort ; un ennemi presque mort meurt d'un coup ; clé Un seul tir (tirs lents mais énormes, critique sur les ennemis à pleine vie).
  - V-2 : Mitrailleur → les flèches rebondissent ; tous les 5 tirs un éventail ; la cadence monte en tuant ; clé Tempête (pluie de petites flèches).
  - V-3 : Chasseur → la marque passe d'un ennemi à l'autre ; compétences plus souvent ; piège après la Roulade ; clé Traqueur.
  - V-4 : zone eau-archer → les ennemis marqués ralentissent.
  - V-5 : jouer le Maître du feu avec des cases de l'archer → pas d'erreur, seuls les effets généraux agissent.
