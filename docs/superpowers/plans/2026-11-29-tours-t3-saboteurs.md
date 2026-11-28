# Tours T3 — Saboteurs et tours attaquables : Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Un nouvel ennemi, le saboteur, attaque les tours posées ; une tour à 0 PV devient une épave que le héros relève en restant 2 s près d'elle.

**Architecture:** La vie d'une tour est une petite règle pure `TowerHealth` (PV, épave, progression de relève) tenue par chaque nœud `Tower` pendant le combat seulement ; le placeur exclut les épaves des liens, des bonus d'amplificateur et du boost de l'ultime. Le saboteur est un troisième composant de comportement d'ennemi (`saboteur`, à côté de `kamikaze` et `artillery`) qui choisit la tour debout la plus proche parmi les enfants du nœud des tours.

**Tech Stack:** Godot 4.7.2 / GDScript typé ; JSON dans `assets/data/`.

**Spec:** `docs/superpowers/specs/2026-11-29-tours-t3-saboteurs-design.md` (§3, §4, §5, **§9bis précisions**).

## Global Constraints

- Saboteur : vague 4, `base_count` 1, `per_wave` 0.5 ; PV ×0,8, vitesse ×1,3 ; frappe **dès le contact** puis toutes les 1 s, 10 dégâts ; cible la tour **posée debout** la plus proche, la garde tant qu'elle est debout ; aucune tour debout → va au cristal comme un gobelin (dégâts de contact puis disparaît) ; gelé ou étourdi : ni marche ni frappe ; contour orange vif pulsé ; planche du gobelin.
- Seuls les saboteurs frappent les tours ; gobelins, kamikazes, artilleurs inchangés.
- PV des tours : 80 de base, ×1,5 évoluée, ×2,5 légendaire ; amplificateur attaquable ; vie seulement en COMBAT, pleine à chaque pose, oubliée en fin de vague.
- Barre de vie dès qu'abîmée ; clignotement rouge au coup ; flèche rouge au bord de l'écran pour une tour frappée dans les 1,5 dernières s et hors écran.
- Épave : grise, ne fait rien (tir, aura, effets de lien, amplificateur, Nexus, Cœur du réseau), plus de liens, pas de boost de l'ultime (boost en cours perdu), ignorée des saboteurs ; ce qu'elle avait déjà lancé finit normalement.
- Relève : héros à ≤ 60 px du **centre** pendant 2 s continues (sinon la progression retombe à 0) ; revient à 50 % des PV ; illimité ; seules les épaves se relèvent.
- F5 en combat : la tour garde sa fraction de vie (une épave reste une épave).
- F6 (debug) : 3 saboteurs, seulement en COMBAT.
- Valeurs en données (null + `push_error` nommant le fichier et la clé) ; interface en code ; pas d'autoload ; aucun `uid=`/`.uid`/`.import` ; `##` et typage statique.

## Décisions prises pour ce plan

- `towers.json` : nouveau bloc `"durability": { "base_hp": 80, "evolved_mult": 1.5, "legendary_mult": 2.5, "revive_radius": 60, "revive_time": 2.0, "revive_fraction": 0.5, "hit_flash": 0.15, "alert_window": 1.5 }`.
- `enemy_types.json` : `{ "id": "saboteur", "hp_mult": 0.8, "speed_mult": 1.3, "sheet": "res://assets/sprites/goblin", "height_px": 84.0, "behaviour": "saboteur", "display_name": "saboteur", "display_plural": "saboteurs", "start_wave": 4, "base_count": 1, "per_wave": 0.5, "tower_damage": 10.0, "strike_interval": 1.0, "outline_color": [1.0, 0.54, 0.12] }`.
- Le saboteur trouve les tours en lisant les enfants `Tower` du nœud des tours (celui que `TowerPlacer.setup` reçoit) : le spawner le reçoit par `set_tower_targets(towers: Node2D)` et le passe à chaque ennemi.
- La relève est vérifiée par chaque `Tower` dans son `_physics_process`, avec le héros donné par `TowerPlacer.set_hero(hero: Hero)`.

## Review Focus

1. **Cible libérée ou devenue épave** (fin de vague qui libère les nœuds, autre saboteur qui l'abat dans la même image) : le saboteur vérifie `is_instance_valid` et `is_wrecked()` à chaque image et rechoisit, jamais d'erreur. → Task 3 (relecture + cas `nearest_standing` avec épaves).
2. **Aucune tour posée ou toutes en épave** : le saboteur va au cristal, frappe une fois et disparaît ; si une tour se relève avant, il la reprend. → Task 3 (`nearest_standing` renvoie -1 sur liste vide ou tout en épave).
3. **Amplificateur / Nexus / Cœur du réseau en épave** : ses bonus disparaissent pour toutes les tours et reviennent à la relève ; les liens d'une épave disparaissent puis se reforment. → Task 2 (relecture du placeur).
4. **Héros qui sort du cercle à 1,9 s** : la progression retombe à 0 ; deux épaves voisines progressent chacune de leur côté. → Task 1 (`tower_health_check`).
5. **Coups sur une épave, F5 en plein combat** : une épave ne prend plus de dégâts ; changer les PV max garde la fraction, une épave reste à 0. → Task 1 (`tower_health_check`).

## Vérification

Godot indisponible ici : contrôles écrits et relus, lancés par l'utilisateur (`godot --headless -s res://tests/unit/...`) ; partie de l'utilisateur avec le mode test (F1, F2, F6, F5) V-1…V-6 (fin de Task 4), captures dans `production/qa/evidence/tours-t3/`.

---

### Task 1: Vie des tours (règle pure et données)

**Files:**
- Create: `src/towers/tower_health.gd`, `tests/unit/towers/tower_health_check.gd`
- Modify: `assets/data/towers.json` (bloc `durability`), `src/towers/tower_stats.gd` (lecture/validation du bloc, toutes les clés > 0, `revive_fraction` dans ]0, 1])

**Interfaces:**
- Produces: `class_name TowerHealth extends RefCounted` : `func _init(max_hp: float)` ; `var hp: float` (lecture) ; `func max_hp() -> float` ; `func fraction() -> float` ; `func is_wrecked() -> bool` ; `func is_damaged() -> bool` (hp < max et pas épave) ; `func take_hit(amount: float) -> bool` (true seulement au coup qui la met en épave ; sans effet sur une épave) ; `func tick_revive(hero_near: bool, delta: float, revive_time: float, revive_fraction: float) -> bool` (true à l'image de la relève ; progression remise à 0 dès que `hero_near` est faux) ; `func revive_progress() -> float` (0…1) ; `func set_max_hp(value: float) -> void` (garde la fraction).
- Produces: `TowerStats.max_hp_for(record: TowerRecord) -> float` (base × `legendary_mult` si légendaire, sinon × `evolved_mult` si évoluée) et `TowerStats.revive_radius`, `revive_time`, `revive_fraction`, `hit_flash`, `alert_window: float`.

- [ ] **Step 1: Write `tower_health_check.gd`** (style des autres checks : imprime `TOWER HEALTH OK` ou `TOWER HEALTH FAIL: <cas>`) : `max_hp_for` donne 80 / 120 / 200 pour base / évoluée / légendaire avec le `towers.json` livré ; 8 coups de 10 sur 80 → le 8ᵉ renvoie true, les 7 premiers false ; un coup sur une épave renvoie false et `hp` reste 0 ; `tick_revive(true, 1.0, 2.0, 0.5)` deux fois → la 2ᵉ renvoie true et `hp == 40` ; `tick_revive(true, 1.9…)` puis `tick_revive(false, …)` puis `tick_revive(true, 0.2…)` → pas relevée ; `set_max_hp(120)` à 40/80 → 60/120 ; `set_max_hp` sur une épave → reste épave à 0 ; `towers.json` sans `durability.base_hp` → `null` (fixture en mémoire).
- [ ] **Step 2: Run, expect FAIL** (`TowerHealth` inconnu).
- [ ] **Step 3: Implement** `TowerHealth` et la lecture du bloc dans `TowerStats`.
- [ ] **Step 4: Run, expect `TOWER HEALTH OK`** (et `tower_reserve_check`, `fusion_rules_check` toujours OK).
- [ ] **Step 5: Commit** `feat: vie des tours (règle et données)`.

### Task 2: Tours abîmées, épaves et relève en jeu

**Files:**
- Modify: `src/towers/tower.gd` (tient un `TowerHealth` créé dans `setup` avec `max_hp_for` ; `_physics_process` : pas de `physics_tick` du comportement en épave, relève avec le héros, `set_max_hp` quand `record.evolved` change ; dessin : barre de vie au-dessus quand abîmée, image et halo gris en épave, clignotement rouge `hit_flash` s, cercle de progression de relève), `src/towers/tower_placer.gd` (`set_hero`, connexion des signaux de chaque tour posée ; à `wrecked` / `revived` : `_refresh_links`, retrait du boost de l'ultime à l'épave ; `_link_entries`, `_amp_at`, `boost_near` ignorent les épaves), `src/game/main.gd` (`_placer.set_hero(hero)`)

**Interfaces:**
- Consumes: Task 1.
- Produces: `Tower` : `signal wrecked`, `signal revived`, `signal hit` ; `func take_tower_damage(amount: float) -> void` ; `func is_wrecked() -> bool` ; `func seconds_since_hit() -> float` (INF si jamais frappée) ; `func set_revive(hero: Hero, radius: float, time: float, fraction: float) -> void` (appelé par le placeur à la pose). `TowerPlacer.set_hero(hero: Hero) -> void`.

- [ ] **Step 1: Implement** les changements ci-dessus ; la relève compare `hero.global_position.distance_to(global_position) <= revive_radius` (centre de la tour) ; tout ne vit qu'entre la pose et `return_all_towers` (rien à effacer en plus).
- [ ] **Step 2: Run** tous les checks de `tests/unit/towers/` : toujours OK (aucun ne doit dépendre de la vie).
- [ ] **Step 3: Relecture ciblée** : Review Focus 3 (liens, amplificateur, Nexus, Cœur du réseau, boost) tracée à la lecture du placeur.
- [ ] **Step 4: Commit** `feat: tours abîmées, épaves et relève par le héros`.

### Task 3: Le saboteur et la touche F6

**Files:**
- Create: `src/enemies/saboteur_behaviour.gd`, `tests/unit/enemies/saboteur_rules_check.gd`
- Modify: `assets/data/enemy_types.json` (entrée `saboteur`), `src/enemies/enemy_types.gd` (`BEHAVIOURS` + `"saboteur": ["tower_damage", "strike_interval", "outline_color"]`, `outline_color` = tableau de 3 nombres), `tests/unit/enemies/enemy_types_check.gd` (4 types ; saboteur : vague 3 → 0, 4 → 1, 5 → 1, 6 → 2), `src/enemies/enemy.gd` (composant créé dans `setup_type` ; `set_tower_targets(towers: Node2D)` ; dans `_physics_process`, si saboteur avec une tour cible : marche vers elle, au contact (rayon tour + sien) s'arrête et frappe via le composant, ne touche pas le cristal ; sans cible : chemin du gobelin ; gelé/étourdi : ni marche ni frappe ; contour orange pulsé dans `_draw`), `src/waves/wave_spawner.gd` (`set_tower_targets`, passé à chaque ennemi ; `spawn_extra(type_id: String, count: int) -> void` pour F6), `src/game/main.gd` (câblage), `src/game/debug_cheats.gd` + `project.godot` (action `debug_saboteurs` sur F6, bannière, refus hors COMBAT)

**Interfaces:**
- Consumes: Task 2 (`Tower.is_wrecked`, `Tower.take_tower_damage`).
- Produces: `class_name SaboteurBehaviour extends RefCounted` : `func _init(type: Dictionary)` ; `func set_towers(towers: Node2D) -> void` ; `func target(from: Vector2) -> Tower` (garde la cible tant qu'elle est valide et debout, sinon rechoisit ; null = aucune) ; `func tick_strike(tower: Tower, delta: float) -> void` (frappe tout de suite au premier contact, puis toutes les `strike_interval` s ; minuterie remise à zéro en changeant de cible) ; `func outline_color() -> Color` ; `static func nearest_standing(from: Vector2, candidates: Array[Dictionary]) -> int` (`{ "position": Vector2, "wrecked": bool }`, indice de la plus proche debout, -1 si aucune).

- [ ] **Step 1: Write `saboteur_rules_check.gd`** (`SABOTEUR RULES OK`) : liste vide → -1 ; toutes en épave → -1 ; trois tours, la plus proche en épave → la deuxième plus proche ; égalité de distance → la première de la liste ; et mise à jour d'`enemy_types_check.gd` (4 types, comptes ci-dessus, clé `tower_damage` manquante → `null`).
- [ ] **Step 2: Run, expect FAIL.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run, expect `SABOTEUR RULES OK` et `ENEMY TYPES OK`.**
- [ ] **Step 5: Commit** `feat: le saboteur attaque les tours (+ F6 en mode test)`.

### Task 4: Flèche d'alerte et vérification en jeu

**Files:**
- Create: `src/ui/tower_alert_pointer.gd` (dans l'esprit de `crystal_pointer.gd` : pour chaque tour non épave avec `seconds_since_hit() <= alert_window` hors de l'écran, une petite flèche rouge au bord, vers elle)
- Modify: `src/game/main.gd` (ajout du pointeur, nœud des tours et `alert_window`)

**Interfaces:**
- Consumes: `Tower.seconds_since_hit()`, `TowerStats.alert_window`.

- [ ] **Step 1: Implement** le pointeur (visible seulement en COMBAT).
- [ ] **Step 2: Run** tous les checks : toujours OK.
- [ ] **Step 3: Commit** `feat: flèche d'alerte des tours attaquées hors écran`.
- [ ] **Step 4: Partie de l'utilisateur** (captures dans `production/qa/evidence/tours-t3/`) :
  - V-1 : F1, F2, pose 3 tours, lance la vague, F6 → 3 saboteurs au contour orange foncent sur la tour la plus proche, la frappent ; barre de vie et clignotement rouge.
  - V-2 : laisse tomber une tour → épave grise, plus de tir, ses liens disparaissent.
  - V-3 : reste près de l'épave → cercle qui se remplit en 2 s, la tour se relève à moitié de vie ; s'éloigner avant la fin remet le cercle à zéro.
  - V-4 : épave d'un amplificateur → les tours voisines perdent leur bonus, le retrouvent à la relève.
  - V-5 : saboteur sur une tour hors écran → flèche rouge au bord.
  - V-6 : toutes les tours en épave → les saboteurs vont au cristal ; à la vague suivante, toutes les tours reviennent pleines dans la réserve.
