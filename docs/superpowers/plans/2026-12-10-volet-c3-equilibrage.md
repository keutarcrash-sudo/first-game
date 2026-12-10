# Volet C3 — Équilibrage : Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Une difficulté qui monte régulièrement (façon Zombies), des builds qui se multiplient, des raretés cohérentes et une toile qu'on sent, avec un modèle de calcul qui vérifie les objectifs de rythme.

**Architecture:** Un modèle Python hors jeu (`tools/balance/`) lit les données du jeu, estime vague par vague l'équilibre entre la vie des ennemis et les dégâts possibles (profils de joueur), et la progression (cristaux, niveaux, case clé, déblocages) ; il échoue si un objectif n'est pas tenu. Les tâches suivantes changent les données (et les quelques lecteurs nécessaires) puis relancent le modèle.

**Tech Stack:** Python 3 (sans dépendance) pour le modèle ; Godot 4.7.2 / GDScript typé ; JSON dans `assets/data/`.

**Spec:** `docs/superpowers/specs/2026-12-10-volet-c3-equilibrage-design.md` (§2 objectifs, §3 règles, **§8bis précisions**).

## Global Constraints

- Objectifs (§2), pour les trois héros : 1ʳᵉ partie sans arbre → vague **4–5** ; après **3–5 parties** → monde 1 fini (8 vagues) ; **5ᵉ–6ᵉ partie** du même héros → 1ʳᵉ case clé ; **~20 parties** → mondes **2–3**, un build assemblé fait la différence.
- Vagues : une seule formule continue ; PV doux au début puis **×1,10 par vague** ; nombre d'ennemis régulier et **plafonné** ; dernière vague d'un monde un peu plus dense sans mur ; aucun hasard ajouté.
- Raretés : commune = petit bonus général (+8 à +15 %) ; peu commune = pièce de rôle ; rare = ouvre un build ; épique = définit un build ; légendaire = pièce « god run ».
- Toile : petites cases ~+6–8 % ; remarquables plus fortes ; clé du héros à **~6 cases** de son départ ; clés communes à **~8 cases** du départ le plus proche ; total de cases proche de l'actuel ; ids existants gardés.
- §8bis : or par ennemi qui grandit avec la vague ; **toutes les cases rendues une fois** après C3 (remboursement complet, cristaux gagnés et niveaux gardés, message « L'arbre a été rééquilibré : tes cristaux t'ont été rendus ») ; déblocage feu vers la 2ᵉ–3ᵉ partie, eau vers la 5ᵉ–6ᵉ.
- Nouvel effet de case : chance de rareté.
- Les descriptions touchées suivent les nouvelles valeurs (audit `tools/text_audit/check_descriptions.py` relancé).
- Données JSON validées ; pas d'autoload ; aucun `uid=`/`.uid`/`.import` ; `##` et typage statique.

## Décisions prises pour ce plan

- Modèle : `tools/balance/model.py` (fonctions pures), `tools/balance/run.py` (lit `assets/data/*.json`, écrit `tools/balance/report.md`, code de sortie ≠ 0 si un objectif échoue), `tools/balance/test_model.py` (unittest). Profils de joueur : **débutant** (pas d'arbre, cartes moyennes, peu de tours), **habitué** (arbre de 3–5 parties, cartes moyennes), **build assemblé** (case clé + évolutions + combo + rares de son héros). Une vague est « tenue » si les dégâts que le profil peut infliger pendant le trajet du chariot dépassent la vie totale des ennemis avec une marge réglable (`margin` dans un fichier `tools/balance/targets.json` avec les objectifs).
- `waves.json` nouveau format : `"curve": { "base_count": 6, "count_per_wave": 2.5, "count_cap": 45, "hp_linear_per_wave": 0.15, "exp_from_wave": 6, "hp_growth": 1.10, "path_base": 900, "path_per_wave": 150, "path_cap": 2600 }` et `"world": { "waves_per_world": 8, "final_count_mult": 1.2 }` — valeurs de départ, réglées par le modèle. `WaveCurve` lit ce format (plus de table de 3 vagues).
- `economy.json` : `gold_per_kill_growth` (fraction par vague, ex. 0,06) ; l'or d'un ennemi = `round(gold_per_kill × (1 + growth × (vague − 1)))` puis les bonus existants.
- Effet de carte et de case `rarity_luck` {`value`} : s'ajoute au facteur `growth` des raretés au-delà de « commune » dans le tirage (comme si on était plus loin dans les vagues), cumul additif.
- Sauvegarde : version **3** ; en lisant une version 2, toutes les cases posées sont retirées et leur prix d'achat rendu (`crystals` += somme des prix **actuels** ; `earned` inchangé), drapeau `rebalanced` pour afficher le message une fois.

## Review Focus

1. **Vague 30 et plus** : pas d'erreur, PV finis, nombre d'ennemis au plafond, or par ennemi raisonnable. → Task 2 (`wave_curve_check`).
2. **Sauvegarde version 2 avec des cases** : toutes rendues, niveau et cristaux gagnés inchangés, message une seule fois ; version 3 relue → rien n'est rendu une 2ᵉ fois. → Task 4 (`save_progress_check`).
3. **`rarity_luck` très élevé** : les poids restent positifs, la commune peut toujours sortir, aucune division par zéro. → Task 3 (`rarity_draw_check`).
4. **Données modifiées sans relancer le modèle** : chaque tâche qui change des chiffres relance `run.py` et colle le résultat dans son rapport. → Tasks 2–4.

## Vérification

Python disponible ici : `python3 -m unittest tools/balance/test_model.py` et `python3 tools/balance/run.py` sont lancés pour de vrai. Godot indisponible : contrôles GDScript écrits et relus, lancés par l'utilisateur ; partie de l'utilisateur V-1…V-4 (fin de Task 4).

---

### Task 1: Le modèle d'équilibrage

**Files:**
- Create: `tools/balance/model.py`, `tools/balance/run.py`, `tools/balance/targets.json`, `tools/balance/test_model.py`, `tools/balance/README.md` (3 lignes : à quoi il sert, comment le lancer)

**Interfaces:**
- Produces (Python) : `wave_enemy_hp(wave: int, waves_cfg: dict, enemy_cfg: dict) -> float` ; `wave_duration(wave: int, waves_cfg: dict, crystal_speed: float) -> float` ; `profile_damage(profile: dict, wave: int, data: dict) -> float` (dégâts possibles pendant la vague) ; `furthest_wave(profile: dict, data: dict, margin: float, max_wave: int = 60) -> int` ; `crystals_for_run(reached_wave: int, web_cfg: dict, hp_fraction: float = 0.7) -> int` ; `simulate_progression(data: dict, targets: dict) -> dict` (parties → niveau, déblocages, 1ʳᵉ clé par héros) ; `check_targets(data: dict, targets: dict) -> list[str]` (liste des objectifs non tenus).
- `run.py` comprend **l'ancien et le nouveau format** de `waves.json` (Task 2 change le format).

- [ ] **Step 1: Write `test_model.py`** : avec des données jouets : `wave_enemy_hp` croît strictement ; à 0 dégât `furthest_wave` = 0 ; avec des dégâts énormes `furthest_wave` = `max_wave` ; `crystals_for_run(4, …)` = la somme des gains des vagues 1–4 avec la formule de `skill_web.json` (`5 + floor(n/2) + floor(5 × 0,7)`) ; `simulate_progression` sur une toile jouette donne une 1ʳᵉ clé au bon numéro de partie ; `check_targets` renvoie une entrée par objectif manqué.
- [ ] **Step 2: Run** `python3 -m unittest tools/balance/test_model.py` → FAIL.
- [ ] **Step 3: Implement**, puis **Run** → OK.
- [ ] **Step 4: Run** `python3 tools/balance/run.py` sur les données **actuelles** : le rapport montre les objectifs manqués d'aujourd'hui (attendu : la 1ʳᵉ clé trop tard, etc.). Coller le résumé dans le rapport de tâche.
- [ ] **Step 5: Commit** `feat: modèle d'équilibrage (outil hors jeu)`.

### Task 2: Courbe des vagues et or qui grandit

**Files:**
- Modify: `assets/data/waves.json` (format `curve`), `src/waves/wave_curve.gd` (lecture et validation du nouveau format, `get_wave(n)` depuis la formule ; dernière vague du monde × `final_count_mult`), `assets/data/enemy_types.json` (comptes réglés si le modèle le demande), `assets/data/economy.json` + `src/game/economy_stats.gd` (`gold_per_kill_growth`), `src/game/wave_cycle.gd` (or par ennemi selon la vague), Create: `tests/unit/waves/wave_curve_check.gd`

**Interfaces:**
- Consumes: Task 1 (`run.py`).
- Produces: `WaveCurve.get_wave(wave_number: int) -> Dictionary` (mêmes clés qu'aujourd'hui : `enemy_count`, `hp_multiplier`, `path_length`) ; `EconomyStats.gold_per_kill_growth: float`.

- [ ] **Step 1: Write `wave_curve_check.gd`** (`WAVE CURVE OK`) : `hp_multiplier` strictement croissant de 1 à 40 ; à partir de `exp_from_wave`, rapport entre deux vagues = `hp_growth` (à 1e-6 près) ; `enemy_count` jamais au-dessus de `count_cap` (sauf la dernière vague d'un monde, × `final_count_mult`) ; vague 60 : valeurs finies ; `path_length` ≤ `path_cap` ; format invalide (clé manquante) → `null`.
- [ ] **Step 2: Implement** ; régler les valeurs de `curve` et `gold_per_kill_growth` avec `run.py` jusqu'à ce que les objectifs de difficulté (vague 4–5 débutant, monde 1 habitué) soient tenus.
- [ ] **Step 3: Run** `python3 tools/balance/run.py` (coller le résumé) ; relire `wave_curve_check` à la main (Godot absent).
- [ ] **Step 4: Commit** `feat: difficulté progressive façon Zombies et or qui suit les vagues`.

### Task 3: Raretés et cartes réalignées, chance de rareté

**Files:**
- Modify: `assets/data/cards.json` (raretés et valeurs selon la grille des Global Constraints ; descriptions touchées réécrites), `assets/data/card_rarities.json` si besoin, `src/cards/card_catalog.gd` (type `rarity_luck`), `src/cards/player_modifiers.gd` (`rarity_luck() -> float`), `src/cards/card_rarities.gd` et/ou `src/cards/card_pool.gd` (le tirage utilise `growth` × (vague + bonus de chance) — documenter la formule exacte), `tests/unit/cards/rarity_draw_check.gd`

**Interfaces:**
- Produces: effet `rarity_luck` {`value`} ; `PlayerModifiers.rarity_luck() -> float`.

- [ ] **Step 1: Write the checks** : sans chance → tirage identique à aujourd'hui (même graine, mêmes cartes) ; avec `rarity_luck` 5 → la part des rares et plus augmente sur 2000 tirages à graine fixe ; `rarity_luck` 1000 → aucun poids négatif, aucune erreur, la commune reste possible si c'est la seule rareté disponible.
- [ ] **Step 2: Implement**, puis réaligner les cartes (lister dans le rapport chaque carte changée : avant → après, et pourquoi) ; relancer l'audit des descriptions.
- [ ] **Step 3: Run** `python3 tools/balance/run.py` (coller le résumé).
- [ ] **Step 4: Commit** `feat: raretés des cartes réalignées sur la puissance et chance de rareté`.

### Task 4: Toile rééquilibrée et remboursement unique

**Files:**
- Modify: `assets/data/skill_web.json` (valeurs des petites cases et remarquables, chemins raccourcis, positions, `levels`, `crystals`, `hero_unlocks`, au moins une remarquable `rarity_luck` par héros), `src/meta/save_progress.gd` (version 3, remboursement unique, drapeau `rebalanced`), `src/game/main.gd` (message une fois), `tests/unit/meta/skill_web_check.gd` (distances : clé de chaque héros ≤ 7 cases de son départ, clés communes ≤ 9 du départ le plus proche ; ids anciens présents), `tests/unit/meta/save_progress_check.gd`

**Interfaces:**
- Consumes: Tasks 1–3.
- Produces: `SaveProgress.rebalanced: bool` (vrai juste après la conversion 2 → 3).

- [ ] **Step 1: Write the checks** : distances ci-dessus ; version 2 avec 3 cases → `nodes` vides, `crystals` += somme des prix actuels, `earned` inchangé, `rebalanced` vrai ; aller-retour version 3 → `rebalanced` faux, rien rendu.
- [ ] **Step 2: Implement** ; régler la toile et la progression avec `run.py` jusqu'à ce que **tous** les objectifs soient tenus (1ʳᵉ clé à la 5ᵉ–6ᵉ partie pour chaque héros, feu 2ᵉ–3ᵉ, eau 5ᵉ–6ᵉ) ; relancer l'audit des descriptions.
- [ ] **Step 3: Run** `python3 tools/balance/run.py` → **aucun objectif manqué** (coller le rapport complet).
- [ ] **Step 4: Commit** `feat: toile rééquilibrée et cristaux rendus une fois`.
- [ ] **Step 5: Partie de l'utilisateur** :
  - V-1 : premier lancement → message « L'arbre a été rééquilibré… », cristaux rendus, niveau inchangé.
  - V-2 : une partie sans arbre (nouveau héros ou sans cases) → on tient jusqu'à la vague 4–5 environ, chaque vague un peu plus dure, pas de mur.
  - V-3 : poser quelques cases → l'effet se sent ; une case clé atteignable en quelques parties.
  - V-4 : cartes → la rareté correspond à la puissance ; avec une case de chance, plus de rares.
