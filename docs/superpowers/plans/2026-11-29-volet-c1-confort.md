# Volet C1 — Apparition, visée et ramassage de l'or : Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Les ennemis n'apparaissent plus sur le chariot, ils sont plus faciles à toucher, et le ramassage de l'or est animé.

**Architecture:** Le choix du point d'apparition devient une règle pure testable (`SpawnPoint`). L'ennemi sépare sa zone touchable (forme de collision) de son rayon de corps. Le champ d'or émet un signal à chaque ramassage, qu'un petit effet du HUD transforme en animation.

**Tech Stack:** Godot 4.7.2 / GDScript typé ; JSON dans `assets/data/`.

**Spec:** `docs/superpowers/specs/2026-11-29-volet-c1-confort-design.md`.

## Global Constraints

- Apparition : jusqu'à `spawn_attempts` (12) directions ; garder le premier point (ramené dans le terrain) à ≥ `min_spawn_distance` (350) du cristal ; sinon le plus éloigné des essais.
- Zone touchable : rayon `max(rayon du corps, height_px × hit_radius_ratio)`, `hit_radius_ratio` 0,32 ; rayon du corps inchangé pour tout le reste ; `bullet_radius` 5 → 8.
- Or : pièce volante vers le compteur (~0,4 s), « +N » doré au point de ramassage, rebond du compteur ; l'or est ajouté au ramassage comme aujourd'hui.
- Données JSON validées (null + `push_error` nommant le fichier et la clé) ; interface en code ; pas d'autoload ; aucun `uid=`/`.uid`/`.import` ; `##` et typage statique.

## Review Focus

1. **Cristal dans un coin du terrain** : les 12 essais ne trouvent pas 350 px → le point le plus éloigné, jamais sur le cristal, toujours dans le terrain. → Task 1 (`spawn_point_check`).
2. **Artilleur / kamikaze** : leur portée et leur explosion se mesurent toujours au corps, pas à la zone touchable. → Task 1 (relecture).
3. **Beaucoup de pièces ramassées en même temps** (fin de vague avec aimant) : pas de saccade ; les effets se libèrent seuls ; rien ne reste hors combat. → Task 2 (relecture).

## Vérification

Godot indisponible ici : contrôles écrits et relus, lancés par l'utilisateur ; partie de l'utilisateur V-1…V-3 (fin de Task 2).

---

### Task 1: Point d'apparition et zone touchable

**Files:**
- Create: `src/waves/spawn_point.gd`, `tests/unit/waves/spawn_point_check.gd`
- Modify: `assets/data/defence_stats.json` (`min_spawn_distance` 350, `spawn_attempts` 12), `src/crystal/defence_stats.gd` (lecture et validation), `src/waves/wave_spawner.gd` (`_random_spawn_point` utilise `SpawnPoint.pick`), `assets/data/enemy_types.json` ou `defence_stats.json` (`hit_radius_ratio` 0,32 — au choix, documenté), `src/enemies/enemy.gd` (forme de collision au rayon touchable ; `radius()` reste le corps), `assets/data/hero_stats.json` (`bullet_radius` 8)

**Interfaces:**
- Produces: `class_name SpawnPoint extends RefCounted` : `static func pick(center: Vector2, distance: float, min_distance: float, attempts: int, field: Rect2, rng: RandomNumberGenerator) -> Vector2`.

- [ ] **Step 1: Write `spawn_point_check.gd`** (`SPAWN POINT OK`, rng à graine fixe) : cristal au centre d'un terrain 2000 × 1400 → point à ~450 px ; cristal dans un coin (20, 20) → point dans le terrain et à ≥ 350 px ; terrain trop petit (300 × 300, cristal au centre) → point dans le terrain, le plus éloigné des essais, jamais égal au centre ; `attempts` 1 → aucune erreur.
- [ ] **Step 2: Run, expect FAIL.** **Step 3: Implement** (le spawner passe son propre `RandomNumberGenerator` si il en a un, sinon un nouveau).
- [ ] **Step 4: Run, expect `SPAWN POINT OK`** et `ENEMY TYPES OK`.
- [ ] **Step 5: Commit** `fix: ennemis hors du chariot et zone touchable à la taille du dessin`.

### Task 2: Animation du ramassage de l'or

**Files:**
- Create: `src/ui/gold_pickup_fx.gd`
- Modify: `src/economy/gold_field.gd` (`signal coin_collected(world_position: Vector2, amount: int)` émis au ramassage), `src/ui/crystal_hud.gd` (point d'arrivée = position du texte d'or ; rebond du texte), `src/game/main.gd` (câblage), `assets/data/economy.json` + `src/game/economy_stats.gd` (bloc `gold_fx` : `fly_time` 0,4, `popup_time` 0,6, `bounce_scale` 1,15)

**Interfaces:**
- Consumes: `GoldField.coin_collected`.
- Produces: `class_name GoldPickupFx extends CanvasLayer` : `func setup(hud: CrystalHud, settings: Dictionary) -> void` ; `func play(world_position: Vector2, amount: int) -> void`.

- [ ] **Step 1: Implement** (conversion monde → écran par la transformation de la caméra ; pièces volantes et « +N » dessinés en code, couleur or ; chaque effet se libère à la fin ; tout effacé quand la phase quitte COMBAT ; plusieurs pièces la même image : un seul rebond).
- [ ] **Step 2: Run** les checks existants : toujours OK.
- [ ] **Step 3: Commit** `feat: animation du ramassage de l'or`.
- [ ] **Step 4: Partie de l'utilisateur** :
  - V-1 : jouer plusieurs vagues avec le chariot près des bords → plus aucun ennemi n'apparaît sur lui.
  - V-2 : viser des gobelins en mouvement → les flèches touchent quand elles passent sur le dessin.
  - V-3 : ramasser de l'or → la pièce vole vers le compteur, « +N » s'affiche, le compteur rebondit.
