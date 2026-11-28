# Arbre A — Toile, cristaux et niveau des héros : Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Remplacer l'arbre de 8 cases par une toile à la Path of Exile (~45 cases), payée en cristaux gagnés à chaque manche par le héros joué, avec un niveau par héros qui plafonne le nombre de cases.

**Architecture:** Une règle pure `SkillWeb` (lue depuis `assets/data/skill_web.json`) décide de tout : gains de cristaux, niveaux, plafond, pose, remise à zéro, déblocage des héros, effets d'un héros. `SaveProgress` passe au format 2 (par héros) et convertit l'ancien format. En partie, au choix du héros, les effets de ses cases passent au carnet `PlayerModifiers` comme des effets de cartes (sans compter comme des cartes prises). Un nouvel écran `SkillWebScreen` (glisser, zoomer, onglets) s'ouvre depuis l'écran de mort et le choix du héros.

**Tech Stack:** Godot 4.7.2 / GDScript typé ; JSON dans `assets/data/` ; sauvegarde JSON dans `user://`.

**Spec:** `docs/superpowers/specs/2026-11-29-arbre-a-toile-cristaux-design.md` (§3–§7, **§11bis précisions**).

## Global Constraints

- Cristaux par manche réussie (chariot arrivé) : `5 + floor(n / 2)` avec n = n° de vague **global**, + bonus `floor(5 × vie restante / vie max)` du cristal à l'arrivée ; au héros joué ; sauvegardés tout de suite ; « +N cristaux » affiché ; total de la partie sur l'écran de mort. Lieux bonus : rien.
- Niveau : départ niveau 1 ; L → L+1 demande `20 + 5 × (L − 1)` cristaux gagnés **en plus** ; le total gagné ne baisse jamais. Plafond de cases = `4 + niveau` (le départ du héros, gratuit, ne compte pas).
- Pose : reliée à une case déjà posée par ce héros (ou son départ) ; payable ; sous le plafond ; sinon message de refus.
- Tailles : petite 5, remarquable 15, clé 40 (aucune clé en A).
- Remise à zéro : toutes les cases du héros retirées (sauf le départ), rend `floor(0,5 × cristaux dépensés)` ; niveau inchangé.
- Déblocage : Maître du feu quand **n'importe quel** héros atteint le niveau 3, Maître de l'eau au niveau 6 ; les cases « Maître du feu / de l'eau » disparaissent.
- Migration : 1 ancien point = 1 cristal ; anciens points non dépensés + prix des anciennes cases achetées → cristaux de l'archer **disponibles et gagnés** ; un Maître du feu / de l'eau débloqué par l'ancien arbre reste débloqué.
- Application : au choix du héros, seulement les effets de ses cases (pas de cumul de cartes, pas de drapeau légendaire, pas dans la liste des cartes prises) ; PV du cristal et or de départ appliqués à ce moment-là.
- Première toile : ~45 cases, effets existants seulement (cartes + effets propres de l'ancien arbre) ; 3 départs (archer, feu, eau) sur les bords ; centre commun ~15 ; ~10 par coin (familles du spec §5.2).
- Écran : onglet par héros débloqué ; cristaux, niveau, cases posées / plafond ; glisser (clic maintenu) et zoom (molette) ; survol = nom, effet, prix ; « Refaire l'arbre » avec confirmation ; depuis l'écran de mort et l'écran de choix du héros.
- Données JSON validées (null + `push_error` nommant le fichier et la clé) ; sauvegarde versionnée, jamais effacée sans conversion ; interface en code ; pas d'autoload ; aucun `uid=`/`.uid`/`.import` écrit ; `##` et typage statique.

## Décisions prises pour ce plan

- `assets/data/skill_web.json` remplace `skill_tree.json` ; `src/meta/skill_web.gd` remplace `src/meta/skill_tree.gd` (les deux anciens fichiers et le `.uid` de `skill_tree.gd` sont supprimés avec `git rm` en Task 3, quand plus rien ne les lit).
- Format :
  ```
  { "crystals": { "base": 5, "waves_per_extra": 2, "intact_bonus": 5 },
    "levels": { "first_step": 20, "step_growth": 5, "base_slots": 4 },
    "respec_refund": 0.5,
    "sizes": { "small": 5, "notable": 15, "keystone": 40 },
    "hero_unlocks": [ { "spec_id": "maitre_feu", "level": 3 }, { "spec_id": "maitre_eau", "level": 6 } ],
    "legacy": { "prices": { "<ancien id>": <prix>, … }, "spec_unlocks": { "spec_maitre_feu": "maitre_feu", "spec_maitre_eau": "maitre_eau" } },
    "nodes": [ { "id", "display_name", "description", "size": "small|notable|keystone|start", "start_for": "<spec id ou ''>", "position": [x, y], "links": [ids], "effects": [ … ] } ] }
  ```
  Les liens sont non orientés (déclarés d'un côté suffit ; le chargeur les rend symétriques) ; une case `start` coûte 0 et a un `start_for` ; toute case est atteignable depuis au moins un départ (sinon erreur de chargement).
- Effets de case : les types des cartes (validés par la règle des cartes) + les effets propres de l'ancien arbre `crystal_max_hp_bonus`, `starting_gold_bonus`, `start_card_choice`, `unlock_cards` (`card_ids`), `cards_offered_bonus`.
- `CardCatalog` expose `static func is_effect_valid(effect: Variant, where: String, path: String, rules: ProcRules, abilities: AbilityCatalog) -> bool` (l'actuel `_is_effect_valid` renommé, appels mis à jour).
- Sauvegarde format 2 (même `SAVE_PATH`) : `{ "version": 2, "heroes": { "<spec id>": { "crystals": int, "earned": int, "nodes": [ids] } }, "legacy_unlocked": [spec ids] }`.
- Mode test : **F7** (`debug_crystals`) = +100 cristaux disponibles et gagnés à **chaque** héros du catalogue, sauvegardés.

## Review Focus

1. **Ancien fichier de sauvegarde** (points dépensés + Maître du feu acheté) : archer avec tous les points en cristaux disponibles et gagnés, feu toujours jouable, fichier réécrit au format 2. → Task 2 (`save_progress_check`).
2. **Sauvegarde qui cite une case disparue ou un héros inconnu** : la case est retirée (prix inconnu, rien de rendu), le héros inconnu ignoré, avertissement, jamais d'erreur. → Task 2.
3. **Clic sur une case non reliée, au-delà du plafond ou trop chère** : refusée avec un message clair, rien ne change. → Task 1 (`skill_web_check`).
4. **Mort pendant une vague** : les cristaux des vagues déjà réussies sont gardés, aucun pour la vague perdue ; l'écran de mort montre le total de la partie. → Task 3 (relecture du câblage).
5. **Refaire l'arbre puis reposer** : niveau inchangé, 50 % rendus arrondis à l'inférieur, le départ reste posé. → Task 1.

## Vérification

Godot indisponible ici : contrôles écrits et relus, lancés par l'utilisateur (`godot --headless -s res://tests/unit/meta/<file>.gd`) ; partie de l'utilisateur V-1…V-6 (fin de Task 4), captures dans `production/qa/evidence/arbre-a/`.

---

### Task 1: La toile et ses règles (données + `SkillWeb`)

**Files:**
- Create: `assets/data/skill_web.json` (réglages + ~45 cases), `src/meta/skill_web.gd`, `tests/unit/meta/skill_web_check.gd`
- Modify: `src/cards/card_catalog.gd` (`is_effect_valid` public)

**Interfaces:**
- Produces: `class_name SkillWeb extends RefCounted` :
  - `static func load_from_file(path: String, catalog: CardCatalog, specs: SpecializationCatalog, rules: ProcRules, abilities: AbilityCatalog) -> SkillWeb` (et `static func from_data(data: Variant, source: String, …mêmes catalogues) -> SkillWeb`) ;
  - `class Node extends RefCounted` : `id: String`, `display_name`, `description`, `size: StringName`, `start_for: String`, `position: Vector2`, `links: PackedStringArray`, `effects: Array[Dictionary]`, `cost: int` ;
  - `func nodes() -> Array[SkillWeb.Node]`, `func node(id: String) -> SkillWeb.Node`, `func start_of(spec_id: String) -> SkillWeb.Node` ;
  - `func crystals_for_wave(wave_number: int, hp_fraction: float) -> int` ;
  - `func level_for(earned: int) -> int`, `func crystals_to_next_level(earned: int) -> int`, `func slots_for(earned: int) -> int` ;
  - `func refusal(spec_id: String, node_id: String, progress: SaveProgress) -> String` ("" = posable) et `func allocate(spec_id: String, node_id: String, progress: SaveProgress) -> String` (refus ou "" après pose) ;
  - `func respec(spec_id: String, progress: SaveProgress) -> int` (cristaux rendus) ;
  - `func unlocked_spec_ids(progress: SaveProgress, specs: SpecializationCatalog) -> PackedStringArray` (disponibles au départ ∪ `legacy_unlocked` ∪ seuils de niveau atteints par n'importe quel héros) ;
  - `func effects_for(spec_id: String, progress: SaveProgress) -> Array[Dictionary]` (effets de cartes seulement, des cases posées), et les effets propres : `crystal_max_hp_bonus(spec_id, progress) -> float`, `starting_gold_bonus(spec_id, progress) -> int`, `has_start_card_choice(spec_id, progress) -> bool`, `unlocked_card_ids(spec_id, progress) -> PackedStringArray`, `cards_offered_bonus(spec_id, progress) -> int` ;
  - `func legacy_price(old_id: String) -> int` (-1 si inconnu), `func legacy_spec_unlock(old_id: String) -> String`.
- Consumes (Task 2, même interface utilisée ici en mémoire) : `SaveProgress` format 2 — `func hero(spec_id: String) -> SaveProgress.HeroProgress` (créé vide si absent) avec `crystals: int`, `earned: int`, `nodes: PackedStringArray` ; `legacy_unlocked: PackedStringArray`. **Task 1 crée la classe `SaveProgress` format 2 minimale (champs + `hero()`) ; Task 2 y ajoute la lecture, l'écriture et la migration.**

- [ ] **Step 1: Write `skill_web_check.gd`** (`SKILL WEB OK` / `SKILL WEB FAIL: <cas>`) avec le `skill_web.json` livré : il charge ; entre 40 et 50 cases ; 3 départs (archer, maitre_feu, maitre_eau) ; toutes atteignables ; `crystals_for_wave(1, 1.0) == 10`, `(1, 0.0) == 5`, `(8, 0.5) == 11`, `(9, 0.99) == 13` ; `level_for(0) == 1`, `(19) == 1`, `(20) == 2`, `(44) == 2`, `(45) == 3`, `(75) == 4` ; `slots_for(0) == 5` ; pose d'une case non reliée → refus non vide ; reliée mais 3 cristaux → refus ; au plafond → refus ; pose valide → cristaux − prix, case ajoutée ; `respec` après 2 petites (10 dépensés) → rend 5, seul le départ reste posé, `earned` inchangé ; `unlocked_spec_ids` : archer seul à 0, + feu quand un héros a `earned` 45, + eau quand un héros a `earned` ≥ seuil du niveau 6 (= 20+25+30+35+40 = 150) ; `effects_for` ne renvoie que des effets de cartes ; données invalides (lien vers une case inconnue, case non atteignable, `size` inconnue, effet inconnu) → `null`.
- [ ] **Step 2: Run, expect FAIL.**
- [ ] **Step 3: Implement** `SkillWeb`, le `SaveProgress` minimal, `skill_web.json` (positions dans un repère d'environ 2000 × 1400 px, départs sur trois bords, effets répartis selon le spec §5.2, coûts par taille), et `CardCatalog.is_effect_valid`.
- [ ] **Step 4: Run, expect `SKILL WEB OK`** (et `modifiers_check`, `item_catalog_check` toujours OK).
- [ ] **Step 5: Commit** `feat: toile de compétences et ses règles`.

### Task 2: Sauvegarde format 2 et conversion

**Files:**
- Modify: `src/meta/save_progress.gd` (format 2 complet), Create: `tests/unit/meta/save_progress_check.gd`

**Interfaces:**
- Consumes: Task 1 (`SkillWeb.node`, `legacy_price`, `legacy_spec_unlock`).
- Produces: `static func load_from_file(path: String, web: SkillWeb) -> SaveProgress` ; `static func from_data(data: Variant, source: String, web: SkillWeb) -> SaveProgress` ; `func to_data() -> Dictionary` ; `func save_to_file(path: String) -> bool` ; `func add_crystals(spec_id: String, amount: int) -> void` (disponibles et gagnés) ; `var converted: bool` (vrai si le fichier lu était au format 1, pour réécrire tout de suite).

- [ ] **Step 1: Write `save_progress_check.gd`** (`SAVE PROGRESS OK`), sans fichier (`from_data`) : format 1 `{ version 1, total_points 12, owned_ids ["cristal_renforce", "spec_maitre_feu"] }` → archer `crystals == earned == 12 + 10 + 15`, `legacy_unlocked == ["maitre_feu"]`, `converted == true` ; format 2 aller-retour `to_data` → `from_data` identique ; case inconnue de la toile dans un héros → retirée avec un avertissement, rien n'est rendu (son prix n'est plus connu) ; héros inconnu → ignoré ; `crystals` négatif ou version inconnue → progression vide sans erreur ; `add_crystals("archer", 7)` → `crystals` et `earned` + 7.
- [ ] **Step 2: Run, expect FAIL.** **Step 3: Implement.** **Step 4: Run, expect `SAVE PROGRESS OK`** et `SKILL WEB OK`.
- [ ] **Step 5: Commit** `feat: sauvegarde par héros et conversion de l'ancienne`.

### Task 3: Cristaux en partie, application de la toile et F7

**Files:**
- Modify: `src/game/main.gd` (charge `SkillWeb` ; `_progress` format 2, réécrit si `converted` ; liste des héros = `unlocked_spec_ids` ; dans `_on_spec_chosen` : `_modifiers.apply_tree_effects(_web.effects_for(...))`, `_crystal.add_max_hp(...)`, `_state.add_gold(...)`, pool de cartes avec les effets propres ; à chaque vague réussie : cristaux au héros joué, sauvegarde, bannière « +N cristaux », total de la partie ; `_lose` ne calcule plus de points), `src/cards/player_modifiers.gd` (`func apply_tree_effects(effects: Array[Dictionary]) -> void` : `_apply_effect` de chacun puis un seul `changed.emit()`), `src/crystal/crystal.gd` (`func add_max_hp(amount: float) -> void` : max et vie actuelle augmentent, `health_changed` émis), `src/meta/death_screen.gd` (bilan : vague atteinte, cristaux de la partie, boutons « Arbre » et « Rejouer » ; plus d'arbre dessiné), `src/game/debug_cheats.gd` + `project.godot` (F7), suppression de `src/meta/skill_tree.gd`, `.uid` associé et `assets/data/skill_tree.json`
- Hook de fin de manche : là où `waves_completed` augmente (`src/game/wave_cycle.gd` `_on_wave_finished`) — exposer `signal wave_won(wave_number: int)` émis à cet endroit, que `main.gd` écoute ; la vie restante lue sur `Crystal.current_hp / max_hp` à ce moment.

**Interfaces:**
- Consumes: Tasks 1–2.
- Produces: `DeathScreen` : `signal tree_pressed`, `signal replay_pressed`, `func open(wave_reached: int, crystals_earned: int) -> void` ; `main.gd` : `func _open_web(return_to: StringName) -> void` (utilisé en Task 4).

- [ ] **Step 1: Implement.**
- [ ] **Step 2: Run** tous les checks de `tests/unit/` : toujours OK (aucun ne doit lire `skill_tree`).
- [ ] **Step 3: Relecture ciblée** du Review Focus 4.
- [ ] **Step 4: Commit** `feat: cristaux par manche et toile appliquée en partie (+ F7)`.

### Task 4: L'écran de la toile

**Files:**
- Create: `src/meta/skill_web_screen.gd`
- Modify: `src/meta/death_screen.gd` (bouton « Arbre » ouvre l'écran, retour à l'écran de mort), `src/specs/specialization_choice_screen.gd` (bouton « Arbre » ; niveau affiché sur chaque héros), `src/game/main.gd` (`_open_web`, rafraîchit la liste des héros débloqués au retour)

**Interfaces:**
- Consumes: Task 1 (`SkillWeb`), Task 2 (`SaveProgress`), Task 3 (`DeathScreen.tree_pressed`).
- Produces: `class_name SkillWebScreen extends CanvasLayer` : `signal closed` ; `func setup(web: SkillWeb, specs: SpecializationCatalog) -> void` ; `func open(progress: SaveProgress, unlocked: PackedStringArray, focus_spec: String) -> void` ; il appelle `allocate` / `respec`, sauvegarde par `signal progress_changed` (main sauvegarde).

- [ ] **Step 1: Implement** : onglets des héros débloqués ; bandeau cristaux / niveau (et cristaux jusqu'au suivant) / cases posées / plafond ; toile dessinée en code (liens, cases : départ, petite, remarquable ; posée = couleur du héros, posable = contour clair, autre = grisée), glisser au clic maintenu, zoom molette entre 0,4 et 1,5 centré sur la souris ; infobulle au survol ; clic = `allocate`, refus montré ; « Refaire l'arbre » → confirmation → `respec`, montant rendu affiché ; « Retour ». Fonctionne pendant la pause (écran de mort) : `process_mode = PROCESS_MODE_ALWAYS`.
- [ ] **Step 2: Run** tous les checks : toujours OK.
- [ ] **Step 3: Commit** `feat: écran de la toile de compétences`.
- [ ] **Step 4: Partie de l'utilisateur** (captures dans `production/qa/evidence/arbre-a/`) :
  - V-1 : premier lancement avec l'ancienne sauvegarde → l'archer a ses cristaux et un niveau, les héros débloqués le restent.
  - V-2 : finir une vague → « +N cristaux » ; plus quand le cristal arrive intact.
  - V-3 : écran de choix du héros → « Arbre » → onglets, glisser, zoom, survol, pose de cases reliées ; refus clair sinon.
  - V-4 : F7 → niveaux qui montent, plafond qui grandit, Maître du feu puis de l'eau débloqués au retour.
  - V-5 : jouer avec des cases de dégâts / PV du cristal / or de départ → les effets se voient dès le début de la partie.
  - V-6 : « Refaire l'arbre » → moitié des cristaux rendue, niveau inchangé ; mourir → bilan avec les cristaux de la partie, bouton « Arbre ».
