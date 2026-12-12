# Coop étape 2a — Une vague à plusieurs : Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Après « Lancer », 2 ou 3 joueurs jouent la même partie : chacun dirige son héros et tire, tous voient les mêmes ennemis, le même cristal, les mêmes tours, l'or et les attaques annoncées ; l'hôte décide de tout entre les vagues ; le solo est inchangé.

**Architecture:** L'hôte fait tourner la vraie partie (le `main.gd` actuel) avec un héros de plus par invité, piloté par les entrées reçues. Chaque invité fait tourner `main.gd` en **mode invité** : pas de simulation (ni vagues, ni ennemis, ni dégâts) ; il affiche des **vues** (ennemis, héros, pièces, tours, zones) mises à jour par des instantanés envoyés par l'hôte 20 fois par seconde, et il déplace **son propre héros lui-même** (réponse immédiate), en envoyant sa position et sa visée à l'hôte. Les tirs des héros sont des **événements** : chaque écran dessine les flèches/boules en visuel seul, seul l'hôte calcule les dégâts.

**Tech Stack:** Godot 4.7.2 / GDScript typé ; RPC de `SceneMultiplayer` sur le `WebRTCMultiplayerPeer` de l'étape 1 ; tests ENet en local + Playwright (Chromium) pour le vrai test.

**Spec:** `docs/superpowers/specs/2026-12-12-coop-design.md` (§4.2 pendant une vague, §5.2 architecture, §5.3 étape 2).

## Découpage de l'étape 2

- **2a (ce plan)** : héros (déplacement, tir de l'arme, PV), ennemis, cristal, or, tours posées par l'hôte et leurs tirs simples, zones annoncées, HUD de base, entre-vagues décidé par l'hôte.
- **2b (plan suivant)** : compétences A/E/R et objets 1/2 pour les invités, effets visuels de toutes les tours et compétences chez les invités, chiffres de dégâts et effets de mort, désignation de cible au clic par les invités.

## Global Constraints

- 2 à 3 joueurs ; l'hôte = pair 1 fait autorité sur tout ce qui change la partie (dégâts, PV, or, morts, vagues, tirages au sort).
- Le **solo ne change pas** : mêmes écrans, mêmes règles, tous les contrôles existants de `tests/unit/` passent (sauf les 3 contrôles des tours déjà cassés avant la coop : `fusion_rules_check`, `ult_boost_check`, `tower_reserve_check`).
- Règles du projet : données JSON validées, interface en code, pas d'autoload, `##` sur l'API publique, typage statique, textes en français, aucun `.uid`/`.import`/`.godot` commité.
- Anti-objectif du design : **son propre héros ne doit jamais saccader** ; mêmes ennemis et même cristal sur tous les écrans.

## Décisions prises pour ce plan

- **Déplacement de l'invité décidé par l'invité** (« le design laisse au constructeur la façon de lisser et corriger ») : l'invité simule son héros localement et envoie `{pos, aim, moving}` 30 fois/s ; l'hôte place le héros de l'invité à cette position (bornée au terrain, vitesse max × 1,5 sinon ignorée). Les PV restent décidés par l'hôte.
- **Entrées du héros abstraites** : `HeroInput` (classe de base) avec `move_vector() -> Vector2`, `aim_point() -> Vector2` ; `LocalHeroInput` lit le clavier et la souris (comportement actuel) ; `RemoteHeroInput` est rempli par le réseau. `Hero` lit **uniquement** son `HeroInput`.
- **Liste des héros** : `HeroRoster` (`all() -> Array[Hero]`, `local() -> Hero`, `add(hero)`, `remove(hero)`) remplace la référence unique au héros dans `WaveSpawner`, `Enemy`, `KamikazeBehaviour`, `ArtilleryBehaviour`, `GoldField`, `TowerPlacer`. Les attaques touchent **chaque** héros dans la zone ; la pièce est ramassée par le premier héros à portée ; la caméra et le HUD suivent `local()`.
- **Mort d'un héros en coop (provisoire jusqu'à l'étape 3)** : à 0 PV, il réapparaît au cristal tout de suite avec 50 % de ses PV, sans coût ; en coop, seule la chute du cristal fait perdre. En solo, rien ne change.
- **Instantané** (hôte → invités, RPC `unreliable_ordered`, 20/s) : `{t: int (ms), heroes: [[peer_id, x, y, aim_x, aim_y, hp, max_hp, anim]], enemies: [[id, type_id, x, y, hp_ratio, flags]], crystal: [x, y, hp, max_hp], state: [phase, wave_number, gold]}`. `flags` = bits : brûlé 1, trempé 2, gelé 4, marqué 8, désigné 16.
- **Événements fiables** (RPC `reliable`) : `coin_dropped(id, x, y, amount)`, `coin_gone(id)`, `tower_placed(id, def_id, x, y, level)`, `tower_changed(id, level, hp_ratio, wrecked)`, `tower_removed(id)`, `zone_started(id, x, y, radius, duration, follow_enemy_id)`, `zone_ended(id)`, `path_set(points: PackedVector2Array)`, `shot(peer_id_or_0_for_tower, kind, x, y, dir_x, dir_y, speed, range, color)`, `run_ended(victory: bool, wave_number: int)`.
- **Détecter ce qui apparaît sans toucher chaque système** : `CoopHost` écoute `child_entered_tree` / `child_exiting_tree` des parents existants — `Enemies` (ennemis), `Towers` (tours), `Hazards` (zones `TelegraphZone`), `Bullets` (tirs `HeroBullet` et projectiles des tours → événement `shot`) — et `GoldField` émet deux nouveaux signaux `coin_added(id, at, amount)` / `coin_removed(id)`.
- **Ids réseau** : l'hôte donne un entier croissant à chaque ennemi, pièce, tour et zone (`NetIds`), stocké en métadonnée `net_id` sur le nœud.
- **Vues chez l'invité** (`src/net/views/`) : petites classes d'affichage qui réutilisent `SpriteSheet` / `DirectionalSprite` et les hauteurs de `VisualStats` ; elles n'ont aucune logique de jeu. Interpolation : affichage 100 ms en retard, entre les deux instantanés qui encadrent ce moment.
- **Entre les vagues** : l'hôte joue comme en solo (carte du monde, cartes, magasin, pose des tours, Espace). L'invité voit un bandeau « L'hôte prépare la suite… » hors des phases `BUILD`/`COMBAT`, et pendant `BUILD` il voit le chemin et les tours posées. Les invités n'ont pas de cartes en 2a.
- **Lancement** : à `LobbySync.launched`, l'hôte démarre la partie normale avec son héros (sans écran de choix) et ajoute un héros par invité avec la spécialisation choisie dans le salon ; chaque invité démarre `main.gd` en mode invité avec sa spécialisation.
- Journal pour le test navigateur : `print("[coop] tick heroes=%d enemies=%d coins=%d towers=%d phase=%d wave=%d")` toutes les 2 s chez chacun (hôte : monde réel ; invité : vues).

## Review Focus

1. **Le solo après le passage à `HeroRoster`/`HeroInput`** : déplacement, tir vers la souris, kamikazes et artilleurs qui blessent, or ramassé, tours réparées par le héros — identiques. → Task 1 et Task 2 (contrôles + tous les contrôles existants).
2. **Instantané perdu ou en retard** (`unreliable`) : l'invité n'affiche ni téléportation ni ennemi fantôme ; un ennemi absent de 3 instantanés de suite disparaît. → Task 4 (`world_view_check`).
3. **Invité qui envoie une position absurde** (hors terrain, saut de 2000 px) : l'hôte l'ignore ou la borne. → Task 5 (`coop_host_check`).
4. **Deux héros dans la même explosion de kamikaze** : tous les deux blessés, une seule explosion. → Task 2 (`hero_roster_check`).
5. **Défaite** : le cristal tombe → tous les écrans montrent la fin avec le numéro de vague, retour au menu possible ; la mort d'un héros ne fait pas perdre en coop. → Task 5 et Task 7.

---

### Task 1: Entrées du héros abstraites

**Files:**
- Create: `src/hero/hero_input.gd`, `src/hero/local_hero_input.gd`, `src/hero/remote_hero_input.gd`, `tests/unit/hero/hero_input_check.gd`
- Modify: `src/hero/hero.gd` (lignes ~168-171 `move_direction()` et ~229 visée), `src/abilities/ability_caster.gd` (lectures de `_hero.get_global_mouse_position()` ~253, ~321, ~447 → `_hero.input().aim_point()`)

**Interfaces:**
- Produces: `class_name HeroInput extends RefCounted` : `func move_vector() -> Vector2`, `func aim_point() -> Vector2` (point visé dans le monde). `LocalHeroInput.new(reference: Node2D)` (lit `Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")` et `reference.get_global_mouse_position()`). `RemoteHeroInput` : `var move: Vector2`, `var aim: Vector2`. `Hero.set_input(input: HeroInput) -> void`, `Hero.input() -> HeroInput` ; par défaut un `LocalHeroInput` sur lui-même (le solo ne change pas). `Hero.set_remote_position(position: Vector2) -> void` (utilisé à la Task 5 : place le héros, sans `move_and_slide`).

- [ ] **Step 1: Write `hero_input_check`** (`HERO INPUT OK`) : un `Hero` réel (scène `src/hero/hero.tscn`) avec `RemoteHeroInput` `move = Vector2.RIGHT` avance vers la droite après quelques images de physique ; `aim = position + Vector2(0, 100)` → la direction de visée devient vers le bas ; avec `move = Vector2.ZERO`, il ne bouge pas.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → OK ; puis **tous** les contrôles de `tests/unit/` → OK (sauf les 3 déjà cassés).
- [ ] **Step 5: Commit** `refactor: entrées du héros abstraites (coop 2a)`.

### Task 2: Plusieurs héros dans le monde

**Files:**
- Create: `src/hero/hero_roster.gd`, `tests/unit/hero/hero_roster_check.gd`
- Modify: `src/waves/wave_spawner.gd` (`set_enemy_types(..., roster: HeroRoster, ...)`), `src/enemies/enemy.gd` (`setup_type`), `src/enemies/kamikaze_behaviour.gd`, `src/enemies/artillery_behaviour.gd` (chaque héros de `roster.all()` dans la zone est blessé), `src/economy/gold_field.gd` (`setup(state, roster, …)` : premier héros à portée), `src/towers/tower_placer.gd` (`set_heroes(roster)` : réparation par n'importe quel héros), `src/game/main.gd` (crée le roster avec `_hero` ; caméra, HUD, cartes et compétences restent sur `_hero`)

**Interfaces:**
- Consumes: Task 1.
- Produces: `class_name HeroRoster extends RefCounted` : `func add(hero: Hero) -> void`, `func remove(hero: Hero) -> void`, `func all() -> Array[Hero]` (sans les héros libérés), `func local() -> Hero` (le premier ajouté), `signal changed`. Dans `main.gd` : `var _roster: HeroRoster`.

- [ ] **Step 1: Write `hero_roster_check`** (`HERO ROSTER OK`) : `all()` ignore un héros libéré ; `local()` = le premier ; l'impact de `ArtilleryBehaviour._resolve_impact` (rendu appelable avec un roster) blesse les 2 héros dans le rayon et pas un 3ᵉ hors du rayon ; `GoldField` : une pièce à portée du 2ᵉ héros seulement est ramassée et l'or ajouté une fois.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → OK, puis tous les contrôles → OK (sauf les 3 déjà cassés) et `--quit-after 300` sans erreur de script.
- [ ] **Step 5: Commit** `refactor: liste des héros pour les ennemis, l'or et les tours (coop 2a)`.

### Task 3: Instantanés, événements et ids réseau

**Files:**
- Create: `src/net/net_ids.gd`, `src/net/world_snapshot.gd`, `tests/unit/net/world_snapshot_check.gd`

**Interfaces:**
- Produces:
  - `class_name NetIds extends RefCounted` : `func id_of(node: Node) -> int` (donne un id à la première demande, le garde en métadonnée `net_id`) ; `static func peek(node: Node) -> int` (0 si aucun).
  - `class_name WorldSnapshot extends RefCounted` : champs typés `t: int`, `heroes: Array`, `enemies: Array`, `crystal: Array`, `state: Array` (format exact des « Décisions ») ; `func to_wire() -> Array` / `static func from_wire(data: Variant) -> WorldSnapshot` (`null` si mal formé : mauvais nombre de champs, types faux) ; `static func flags_for(burning: bool, wet: bool, frozen: bool, marked: bool, designated: bool) -> int`.

- [ ] **Step 1: Write `world_snapshot_check`** (`WORLD SNAPSHOT OK`) : aller-retour `from_wire(to_wire())` identique ; `from_wire` d'un tableau tronqué, d'un `String`, d'un ennemi à 5 champs → `null` ; `flags_for(true, false, true, false, false)` = 5 ; deux nœuds reçoivent des ids différents et le même nœud garde le sien ; `peek` d'un nœud neuf = 0.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → OK.
- [ ] **Step 5: Commit** `feat: instantanés et ids réseau du monde (coop 2a)`.

### Task 4: Vues de l'invité

**Files:**
- Create: `src/net/views/enemy_view.gd`, `src/net/views/hero_view.gd`, `src/net/views/coin_view.gd`, `src/net/views/tower_view.gd`, `src/net/views/zone_view.gd`, `src/net/world_view.gd`, `tests/unit/net/world_view_check.gd`

**Interfaces:**
- Consumes: Task 3 ; `SpriteSheet`, `DirectionalSprite`, `VisualStats`, `EnemyTypes` (feuilles par type), feuilles des tours (`TowerStats` + `TowerDef.sheet_path`).
- Produces: `class_name WorldView extends Node2D` : `func setup(visuals: VisualStats, enemy_sheets: Dictionary, hero_sheets: Dictionary, tower_sheets: Dictionary, local_peer_id: int) -> void` ; `func push_snapshot(snapshot: WorldSnapshot, received_ms: int) -> void` ; `func on_event(name: StringName, args: Array) -> void` (noms des « Décisions ») ; `func counts() -> Dictionary` (`heroes`, `enemies`, `coins`, `towers`, `zones`) ; `signal path_changed(points: PackedVector2Array)`. Le héros **local** de l'invité n'a pas de vue (il est simulé localement, Task 6). Affichage 100 ms en retard avec interpolation ; un ennemi absent de 3 instantanés de suite est retiré.

- [ ] **Step 1: Write `world_view_check`** (`WORLD VIEW OK`) avec des instantanés fabriqués : un ennemi apparaît au 1ᵉʳ instantané, sa position affichée à mi-chemin entre deux instantanés est interpolée, il disparaît après 3 instantanés sans lui ; un instantané plus ancien que le dernier reçu est ignoré ; `coin_dropped`/`coin_gone`, `tower_placed`/`tower_removed`, `zone_started`/`zone_ended` font varier `counts()` ; le héros dont `peer_id == local_peer_id` n'a pas de vue.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → OK.
- [ ] **Step 5: Commit** `feat: vues du monde chez l'invité (coop 2a)`.

### Task 5: L'hôte de la partie coop

**Files:**
- Create: `src/net/coop_host.gd`, `tests/unit/net/coop_host_check.gd`
- Modify: `src/economy/gold_field.gd` (signaux `coin_added(id: int, at: Vector2, amount: int)` et `coin_removed(id: int)`), `src/game/main.gd` (crochets minimes : donner à `CoopHost` le roster, le spawner, le crystal, l'état, le champ d'or, le placeur et le parent des zones ; règle provisoire de mort en coop)

**Interfaces:**
- Consumes: Tasks 1-3 ; `HeroRoster`, `WaveSpawner` (signaux d'apparition), `GoldField` (`drop`/ramassage), `TowerPlacer`, `GameState`.
- Produces: `class_name CoopHost extends Node` (nom de nœud `"CoopNet"`, même chemin que `CoopGuest` chez l'invité) : `func setup(world: Dictionary, players: Array[Dictionary]) -> void` (`world` : `roster`, `spawner`, `crystal`, `state`, `gold_field`, `placer`, `hazards`, `hero_factory: Callable(spec_id: String) -> Hero`) ; ajoute un héros par invité (`RemoteHeroInput`) ; RPC reçu `_guest_input(pos: Vector2, aim: Vector2, moving: bool)` (`any_peer`, `unreliable_ordered`) ; envoie l'instantané 20/s et les événements fiables ; `signal guest_hero_died(peer_id: int)` ; règle provisoire : héros à 0 PV → réapparaît au cristal avec 50 % PV ; seule `crystal.destroyed` termine la partie (`run_ended` envoyé).
- Les RPC de diffusion (`_snapshot(data: Array)`, `_event(name: StringName, args: Array)`) sont déclarés **à l'identique** dans `CoopHost` et `CoopGuest` (même chemin, mêmes noms) ; documenter cette contrainte.

- [ ] **Step 1: Write `coop_host_check`** (`COOP HOST OK`) : ENet en local comme `lobby_sync_check`, côté invité un `CoopGuest` minimal qui enregistre ce qu'il reçoit (ou un double avec les mêmes RPC) ; un monde réduit (roster + crystal + `GameState` + `GoldField`) : l'invité reçoit des instantanés avec 2 héros ; une entrée `pos` valide déplace le héros invité côté hôte ; une `pos` hors terrain est bornée ; un saut de 2000 px est ignoré ; un `drop` d'or envoie `coin_dropped` ; le héros invité à 0 PV réapparaît au cristal avec 50 % PV ; `crystal.take_damage` jusqu'à 0 envoie `run_ended(false, wave)`.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → OK, puis tous les contrôles → OK (sauf les 3 déjà cassés).
- [ ] **Step 5: Commit** `feat: hôte de la partie coop (coop 2a)`.

### Task 6: L'invité de la partie coop

**Files:**
- Create: `src/net/coop_guest.gd`, `src/net/guest_banner.gd`, `tests/unit/net/coop_guest_check.gd`
- Modify: `src/game/main.gd` (mode invité : pas de `WaveSpawner`/`WaveCycle`/écrans de carte, de cartes, de magasin ; `GameState` recopié depuis l'instantané ; `PathView` nourri par `path_changed` ; crystal sans déplacement propre, position et PV appliqués ; HUD de base : PV du cristal, PV de son héros, or de l'équipe, vague ; barre de construction cachée), `src/hero/hero.gd` (option « tirs visuels seulement » : `set_visual_only_shots(enabled: bool)`), `src/hero/hero_bullet.gd` (`set_visual_only(enabled: bool)` : aucun test de touche, s'arrête à sa portée)

**Interfaces:**
- Consumes: Tasks 1, 3, 4, 5 (noms des RPC).
- Produces: `class_name CoopGuest extends Node` (nom `"CoopNet"`) : `func setup(world_view: WorldView, local_hero: Hero, state: GameState, crystal: Crystal) -> void` ; envoie `_guest_input` 30/s ; applique les PV de son héros depuis l'instantané (son héros local n'est jamais blessé localement) ; dessine les `shot` des autres en `HeroBullet` visuels ; `signal run_ended(victory: bool, wave_number: int)`. `GuestBanner` : bandeau « L'hôte prépare la suite… » visible hors `BUILD`/`COMBAT`.

- [ ] **Step 1: Write `coop_guest_check`** (`COOP GUEST OK`) : sans réseau, en appelant les méthodes de réception directement : un instantané met à jour `GameState` (phase, vague, or) et les PV du crystal et du héros local ; un `shot` crée un `HeroBullet` visuel qui ne blesse pas un ennemi placé sur sa route ; le bandeau est visible en phase `MAP`, caché en `COMBAT` ; `run_ended` est relayé.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → OK, puis tous les contrôles → OK (sauf les 3 déjà cassés) et `--quit-after 300` sans erreur.
- [ ] **Step 5: Commit** `feat: invité de la partie coop (coop 2a)`.

### Task 7: Lancer la partie depuis le salon

**Files:**
- Modify: `src/net/lobby_screen.gd` (à `launched` : signal `coop_started(state: LobbyState, is_host: bool, my_peer_id: int)` au lieu de la vue « Partie lancée ! »), `src/game/main.gd` (hôte : `_on_spec_chosen` avec sa spécialisation + `CoopHost.setup` ; invité : mode invité + `CoopGuest.setup` ; fin de partie : hôte = écran de défaite actuel, invité = écran « Défaite — vague N » avec « Retour au menu » ; la session coop est quittée au retour au menu)

**Interfaces:**
- Consumes: Tasks 5-6 ; `LobbyState.players()`.

- [ ] **Step 1: Implement** ; **Step 2: Run** tous les contrôles → OK (sauf les 3 déjà cassés) ; `--quit-after 300` sans erreur.
- [ ] **Step 3: Commit** `feat: la partie coop démarre depuis le salon (coop 2a)`.

### Task 8: Test réel à plusieurs navigateurs

**Files:**
- Create: `tools/coop_test/wave_together.js` ; Modify: `tools/coop_test/run.sh` (choix du scénario par argument, défaut : l'ancien), `tools/coop_test/README.md`
- Create: `production/qa/evidence/coop-etape2a-*.png`

- [ ] **Step 1:** `wave_together.js` : hôte + 1 invité (puis 2 si le rendu logiciel suit) ; salon, Prêt, Lancer ; l'hôte arrive à la préparation (passer les écrans d'avant-vague en cliquant ou avec Espace selon ce que le jeu affiche — lire `[coop]` et les captures) ; l'hôte lance la vague (Espace) ; l'invité maintient **D** 1 s → le journal de l'hôte montre la position du héros invité changée ; pendant le combat, l'invité compte `enemies > 0` et la même valeur à ±2 près que l'hôte ; attendre la fin de la vague ou la défaite et vérifier que les deux écrans changent de phase ensemble.
- [ ] **Step 2:** Captures gardées : hôte en combat, invité en combat (on voit les deux héros et les ennemis), invité pendant la préparation (bandeau ou tours visibles), fin de partie côté invité.
- [ ] **Step 3: Run** `tools/coop_test/run.sh wave_together` → `WAVE TOGETHER OK` ; l'ancien scénario `THREE_BROWSERS OK` passe toujours.
- [ ] **Step 4: Commit** `test: une vague à plusieurs testée dans le navigateur (captures)`.
