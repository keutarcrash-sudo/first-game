# Coop étape 4a — Dictat pur et ce qui est commun aux deux modes : Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Entre les vagues, en coop, tous les écrans affichent un **quadrillage façon bataille navale** sur le terrain pendant la préparation et un **compte à rebours** par écran de décision. Sans compte à rebours, chacun a un bouton **« Prêt »** et l'hôte peut forcer la suite. Les invités **voient la carte du monde** comme l'hôte, avec le lieu qu'il survole. Au magasin, l'hôte choisit **à qui va chaque objet** acheté. Le ralenti des gros impacts ne fige plus la partie des autres.

**Architecture:** L'hôte reste seul juge. Un `PhaseCountdown` (logique pure) compte le temps de l'écran en cours chez l'hôte. Les secondes restantes voyagent dans la ligne d'état de l'instantané. À zéro, l'hôte applique le choix par défaut de l'écran. Un `ReadyBoard` (logique pure) tient la liste des joueurs prêts ; chaque invité s'y inscrit par le RPC générique `_guest_choice` (sorte `ready`). La carte du monde voyage en entier (`WorldMap.to_wire`) au moment où l'hôte l'ouvre ; l'invité l'affiche avec le même `WorldMapScreen` en lecture seule. Le quadrillage est un `Node2D` local, posé sur le terrain chez chaque joueur.

**Tech Stack:** Godot 4.7.2 / GDScript typé ; RPC de `SceneMultiplayer` sur `WebRTCMultiplayerPeer` ; contrôles `extends SceneTree` + ENet en local ; Playwright (Chromium) pour le vrai test.

**Spec:** `docs/superpowers/specs/2026-12-12-coop-design.md` (§4.4 « Commun aux deux modes » et « Dictat pur », §5.3 étape 4). Suite de `docs/superpowers/plans/2026-12-16-coop-etape-3-cagnotte-mort-cartes.md` (lire ses « Décisions » : `ChoiceRound`, `_guest_choice`, événements, `CoopRules`). La Démocrachie (votes, moyenne des positions, tours posées par les invités) est l'étape **4b**, avec son propre plan.

## Global Constraints

- 2 à 3 joueurs ; l'hôte (pair 1) fait autorité sur tout ce qui change la partie (or, objets, lieux, tirages au sort, fin des comptes à rebours).
- Le **solo ne change pas** : pas de quadrillage, pas de compte à rebours, pas de bouton « Prêt », même ralenti des impacts.
  - Tous les contrôles de `tests/unit/` passent, sauf `fusion_rules_check`, `ult_boost_check` et `tower_reserve_check`, cassés avant la coop.
  - `--quit-after 300` tourne sans erreur.
- Anti-objectifs (spec §2) :
  - des écrans différents d'un joueur à l'autre : même compte à rebours, même lieu, même cagnotte ;
  - **un joueur qui bloque l'équipe indéfiniment entre deux vagues**.
- Règles du projet :
  - données JSON validées, interface en code, pas d'autoload ;
  - `##` sur l'API publique, typage statique, textes en français ;
  - aucun `.uid`, `.import` ni `.godot` commité. Après un nouveau `class_name` : `godot --headless --path . --import`, puis `git checkout .godot/global_script_class_cache.cfg` avant de commiter.
- Les nouveaux RPC sont déclarés **une seule fois** dans `src/net/coop_net_base.gd`. Ce plan n'en ajoute **aucun** : il réutilise `_guest_choice` et `_event`.
- Les chiffres de la coop sont en données (`assets/data/coop.json`), jamais dans le code.

## Décisions prises pour ce plan

- **Découpage** : l'étape 4 de la spec est coupée en **4a** (ce plan : commun + Dictat pur) et **4b** (Démocrachie). La 4a laisse le mode Démocrachie se jouer **comme le Dictat pur** (l'hôte décide), avec le quadrillage, le compte à rebours et « Prêt » déjà là. Coût si faux : l'utilisateur attend la 4b pour tester les votes.
- **Comptes à rebours** (`coop.json` → `countdown_seconds`) : `{"map": 45, "place": 45, "build": 45}`.
  - Ils ne tournent que si l'hôte a laissé le compte à rebours activé dans le salon (`LobbyState.countdown_enabled`, déjà envoyé à tous).
  - Le choix des cartes et le trésor gardent leur délai de 60 s de l'étape 3 (`choice_timeout_seconds`), sans affichage nouveau.
  - Chaque passage dans `MAP`, `PLACE` (magasin ou repos) ou `BUILD` relance le compte à rebours de cet écran depuis le début.
  - Exception (décidée pendant la construction) : avec un compte à rebours, « Retour à la carte » depuis un repos n'est possible qu'**une fois** entre deux vagues ; ensuite le repos se termine. Sinon l'hôte pourrait relancer les comptes à rebours sans fin.
- **À zéro**, l'hôte applique le choix par défaut :
  - carte en mode choix → un lieu atteignable **tiré au sort** par l'hôte (`_rng`) ;
  - carte en consultation → « C'est parti ! » ;
  - magasin → « Partir » ;
  - repos → « Soigner les héros » si un héros n'a pas tous ses PV, sinon « Réparer le cristal » s'il n'est pas plein, sinon « Continuer » ;
  - préparation → la vague démarre (`WaveCycle.request_next_wave`).
  - Le repos a aussi un compte à rebours (clé `place`), parce que sinon l'hôte pourrait bloquer l'équipe indéfiniment (anti-objectif).
- **Affichage** : un grand nombre de secondes en haut au centre (« 45 »), sur une couche au-dessus de la carte et du magasin, chez l'hôte et chez les invités ; il devient rouge sous 10 s. L'instantané porte les secondes restantes : la ligne d'état devient `[phase, wave, gold, countdown]`, avec `countdown = -1` quand rien ne tourne. Une ligne à 3 valeurs reste acceptée (`-1`).
- **Sans compte à rebours** : un bouton **« Prêt »** (en bas à droite) pendant `MAP`, `PLACE` et `BUILD`, chez chaque joueur, avec « Prêts : 1/3 » à côté.
  - Un clic inscrit le joueur ; un second clic le désinscrit.
  - Chaque nouvel écran remet tout le monde à « pas prêt ».
  - L'invité envoie `_guest_choice(&"ready", [true/false])`. L'hôte diffuse l'événement `ready_count(ready: int, total: int)`.
  - **Tous prêts** → l'hôte applique le même choix par défaut qu'à zéro.
  - En Dictat pur, les boutons habituels de l'hôte (« C'est parti ! », « Partir », un lieu, la barre d'espace) restent la façon normale de passer à la suite : c'est le « l'hôte peut forcer la suite » de la spec.
- **Quadrillage** (`coop.json` → `grid_cell_size` = `200` pixels de terrain) : l'arène fait 2400 × 1600, donc 12 colonnes `A`…`L` et 8 lignes `1`…`8`.
  - Il est visible **seulement en `BUILD`**, **seulement en coop**, chez tous les joueurs.
  - Lignes fines et nom de la case (« B3 ») en petit dans le coin haut-gauche de chaque case, style néon discret, sous les tours et les héros.
  - Au-delà de `Z`, les colonnes continuent en `AA`, `AB`… ; jamais atteint avec les chiffres actuels, mais pas de plantage.
- **Carte du monde chez l'invité** (Dictat : « les autres voient en direct ce qu'il fait, lieu survolé ») :
  - Quand l'hôte ouvre la carte, il envoie l'événement fiable `map_shown(map_wire: Array, run: Array, preview: String, choosing: bool)`, avec `run = [world, column, node, visited]`.
  - L'invité reconstruit un `WorldRun` local et ouvre son `WorldMapScreen` en **lecture seule** : pas de clic sur un lieu, pas de bouton « C'est parti ! », le texte « L'hôte choisit… » sous le titre.
  - Survol chez l'hôte → `map_hover(index)`, avec `-1` en sortant d'un lieu, envoyé au plus 10 fois par seconde. Chez l'invité, le lieu survolé est entouré de la couleur d'équipe de l'hôte.
  - Fermeture (lieu choisi, « C'est parti ! », fin du compte à rebours) → `map_closed()`.
  - Pendant que la carte de l'invité est ouverte, sa bannière se cache (`GuestBanner.set_screen_open`).
- **Magasin « à qui va l'objet »** (Dictat, et Démocrachie en attendant la 4b) :
  - En coop, un clic de l'hôte sur un objet abordable ouvre un petit choix « Pour qui ? » : un bouton par joueur (pseudo, couleur d'équipe) et « Annuler ».
  - Un joueur ne peut pas recevoir l'objet (bouton grisé) s'il l'a déjà (`owns_item`) ou si l'objet est réservé à une autre spécialisation que son héros.
  - L'hôte paie avec la cagnotte, puis :
    - pour lui : `_modifiers.take_item` ;
    - pour un invité : `main.apply_guest_item(hero, item)` de l'étape 3 (part héros à son héros, part équipe aux modificateurs de l'hôte) + l'événement `item_taken(peer_id, item_id)` déjà connu de l'invité ; l'objet apparaît dans sa barre.
  - Tous les écrans affichent « Pseudo reçoit Objet ». L'objet quitte l'étal comme en solo.
  - En solo, le clic achète tout de suite comme avant.
- **Ralenti local** (spec §4.4 « le ralenti des gros impacts devient un effet visuel local ») : chez l'hôte d'une partie coop, `ImpactFeedback` ne touche plus `Engine.time_scale` (nouveau `set_hitstop_enabled(false)`), mais la secousse de caméra reste. Chez l'invité, rien ne change (son `Engine.time_scale` ne fige que son propre écran). En solo, rien ne change.
- **Journal pour le test navigateur** :
  - l'hôte écrit `[coop] countdown kind=%s left=%d` à chaque début d'écran, `[coop] countdown_expired kind=%s` et `[coop] shop_give peer=%d item=%s` ;
  - l'invité écrit `[coop] map_shown choosing=%s` et `[coop] got countdown=%d` (au plus une fois par seconde).
- **Raccourci debug F7** (`DebugCheats`, builds de débogage seulement) : sur la carte en mode choix, entre dans un **magasin** atteignable s'il y en a un. Il sert au test navigateur.

## Review Focus

1. **Compte à rebours qui expire pendant un clic de l'hôte**, par exemple « Partir » cliqué dans la même image que le zéro : on ne passe à la suite qu'une fois, aucune phase sautée, aucun double `begin_build`. → Task 3.
2. **Invité qui part pendant `MAP`, `PLACE` ou `BUILD`** : « Prêts : x/y » se recalcule sans lui. S'il était le dernier pas prêt, la suite arrive. → Task 4.
3. **Invité qui arrive en retard ou qui resynchronise pendant que la carte est ouverte** : il reçoit la carte (`map_shown`) dans l'envoi complet (`_send_world_to`), pas un écran vide ni une bannière fausse. → Task 5.
4. **Objet donné à un invité qui part pendant le choix « Pour qui ? »** : le bouton de ce joueur disparaît. Un clic arrivé après son départ ne paie rien et ne donne rien. → Task 6.
5. **Instantané d'un hôte ancien (ligne d'état à 3 valeurs) ou valeur abîmée** dans `countdown` : l'invité n'affiche pas de nombre et ne plante pas. → Task 3.

---

### Task 1: Règles en données et ralenti local

**Files:**
- Modify: `assets/data/coop.json`, `src/net/coop_rules.gd`, `src/visuals/impact_feedback.gd`, `src/game/main.gd` (dans `start_coop_host`)
- Test: `tests/unit/net/coop_rules_check.gd`, `tests/unit/visuals/impact_hitstop_check.gd` (nouveau)

**Interfaces:**
- Produces:
  - `CoopRules.countdown_seconds(kind: StringName) -> float`, avec `kind` ∈ `&"map"`, `&"place"`, `&"build"` ; une sorte inconnue → `0.0` ;
  - `CoopRules.grid_cell_size: float` ;
  - `ImpactFeedback.set_hitstop_enabled(enabled: bool) -> void` (par défaut `true`).

- [ ] **Step 1: Write the failing cases.**
  - `coop_rules_check` : le vrai fichier donne `countdown_seconds(&"map") == 45.0`, `&"place"` 45, `&"build"` 45, `grid_cell_size == 200.0`. Sont refusés : une durée ≤ 0, une clé de `countdown_seconds` manquante, `grid_cell_size` ≤ 0.
  - `impact_hitstop_check` : après `set_hitstop_enabled(false)`, un gros impact laisse `Engine.time_scale == 1.0`. Avec la valeur par défaut, il le change comme avant.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement** avec les valeurs des « Décisions ». `start_coop_host` appelle `_impact.set_hitstop_enabled(false)`.
- [ ] **Step 4: Run** → OK, puis tous les contrôles. Commit.

### Task 2: Quadrillage

**Files:**
- Create: `src/world/battle_grid.gd` (`class_name BattleGrid`, `Node2D`)
- Modify: `src/game/main.gd` (le crée en coop, chez l'hôte et chez l'invité, au-dessus du sol et sous les tours)
- Test: `tests/unit/world/battle_grid_check.gd`

**Interfaces:**
- Produces:
  - `static func column_name(index: int) -> String` (0 → `"A"`, 11 → `"L"`, 25 → `"Z"`, 26 → `"AA"`) ;
  - `static func cell_name(column: int, row: int) -> String` (`(1, 2)` → `"B3"`) ;
  - `func setup(field_rect: Rect2, cell_size: float, state: GameState) -> void` ;
  - `func cell_at(point: Vector2) -> Vector2i` (`(-1, -1)` hors terrain) ;
  - `func columns() -> int`, `func rows() -> int`.
  - Visible seulement quand `state.phase == BUILD`.

- [ ] **Step 1: Write the failing cases.**
  - Les noms ci-dessus.
  - Avec un terrain de 2400 × 1600 et des cases de 200 : `columns() == 12`, `rows() == 8`, `cell_at(Vector2(250, 650)) == Vector2i(1, 3)` (« B4 »), `cell_at(Vector2(-5, 10)) == Vector2i(-1, -1)`.
  - Avec un terrain de 2500 × 1600 : 13 colonnes (une case partielle compte).
  - Visible en `BUILD`, caché en `COMBAT` et en `MAP`.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement.** Dessin dans `_draw()` :
  - lignes fines aux couleurs du néon, alpha ~0,25 ;
  - nom de la case en petit, avec la police de `NeonFonts`, dans le coin haut-gauche de chaque case ;
  - aucun nœud par case ; un seul redessin par changement de phase.
- [ ] **Step 4: Run** → OK. Lancer une partie coop à 2 navigateurs (`tools/coop_test/run.sh wave_together` va jusqu'à la préparation) et garder une capture de la préparation avec le quadrillage, chez l'hôte et chez l'invité : `production/qa/evidence/coop-etape4a-quadrillage-hote.png` et `…-invite.png`. Regarder les deux captures. Commit.

### Task 3: Compte à rebours

**Files:**
- Create: `src/net/phase_countdown.gd` (`class_name PhaseCountdown`, `RefCounted`), `src/ui/countdown_label.gd` (`class_name CountdownLabel`, `CanvasLayer`)
- Modify: `src/net/world_snapshot.gd` (4ᵉ valeur de la ligne d'état), `src/net/coop_host.gd`, `src/net/coop_guest.gd`, `src/game/main.gd`, `src/world/world_map_screen.gd`, `src/world/shop_screen.gd`, `src/world/rest_screen.gd` (une méthode `close()` publique chacun, qui cache l'écran sans émettre de signal)
- Test: `tests/unit/net/phase_countdown_check.gd`, `tests/unit/net/world_snapshot_check.gd`, `tests/unit/net/` (nouveau `coop_countdown_check.gd` : hôte + invité en ENet local, comme `coop_choice_check`)

**Interfaces:**
- Produces:
  - `PhaseCountdown` :
    - `begin(kind: StringName, seconds: float, now_ms: int) -> void` ;
    - `stop() -> void` ;
    - `seconds_left(now_ms: int) -> int` (arrondi au-dessus ; `-1` quand rien ne tourne) ;
    - `poll(now_ms: int) -> bool` (`true` une seule fois, au passage à zéro) ;
    - `kind() -> StringName`.
  - `CoopHost` :
    - `set_countdown(rules: CoopRules, enabled: bool) -> void` ;
    - `begin_countdown(kind: StringName) -> void` ;
    - `stop_countdown() -> void` ;
    - `signal countdown_expired(kind: StringName)`.
  - `CountdownLabel` :
    - `show_seconds(seconds: int) -> void` (`-1` = caché) ;
    - couche `CountdownLabel.LAYER` au-dessus de `WorldMapScreen` et de `ShopScreen`.
  - Ligne d'état : `[phase, wave, gold, countdown]`.

- [ ] **Step 1: Write the failing cases.**
  - `phase_countdown_check` :
    - `begin(&"map", 45, 0)` → `seconds_left(0) == 45`, `seconds_left(44_100) == 1`, `seconds_left(45_000) == 0` ;
    - `poll` est `false` avant 45 000 ms, `true` une seule fois à 45 000, puis `false` ;
    - `stop()` → `-1`, plus de `poll` vrai ;
    - un nouveau `begin` repart de zéro.
  - `world_snapshot_check` : aller-retour avec `countdown = 12`. Une ligne à 3 valeurs donne `-1`. Une valeur non entière donne `-1`.
  - `coop_countdown_check` (horloge injectée) :
    - l'hôte passe en `MAP`, l'invité lit 45, puis 44 après 1 s ;
    - à 45 s, `countdown_expired(&"map")` part **une** fois ;
    - un `stop_countdown()` juste avant zéro → rien ne part ;
    - compte à rebours désactivé → `-1` partout.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement.**
  - Chez l'hôte, `main` appelle `begin_countdown` à chaque entrée en `MAP`, en `PLACE` (magasin ou repos ; pas le trésor) et en `BUILD`, et `stop_countdown` en `COMBAT`, `CARD_CHOICE` et à la défaite.
  - `countdown_expired` → choix par défaut des « Décisions ». L'écran ouvert est fermé par `close()`, puis on passe par la **même** fonction que le bouton (`_on_place_chosen`, `_on_map_closed`, `_end_place`, `_on_rest_*`, `_cycle.request_next_wave`). Ces fonctions vérifient déjà la phase, donc un clic et le zéro dans la même image ne font passer qu'une fois.
  - Chez l'invité, la 4ᵉ valeur alimente un `CountdownLabel` ; même chose chez l'hôte avec son propre `PhaseCountdown`.
  - Journal des « Décisions ».
- [ ] **Step 4: Run** → OK, puis tous les contrôles. Commit.

### Task 4: « Prêt » sans compte à rebours

**Files:**
- Create: `src/net/ready_board.gd` (`class_name ReadyBoard`, `RefCounted`), `src/ui/ready_button.gd` (`class_name ReadyButton`, `CanvasLayer` : le bouton « Prêt » et « Prêts : x/y »)
- Modify: `src/net/coop_host.gd` (sorte `ready` dans `_accept_choice`, événement `ready_count`, départ d'un invité), `src/net/coop_guest.gd`, `src/game/main.gd`
- Test: `tests/unit/net/ready_board_check.gd`, `tests/unit/net/coop_countdown_check.gd` (cas « Prêt » ajoutés)

**Interfaces:**
- Consumes: le choix par défaut de la Task 3 (la même fonction est appelée).
- Produces:
  - `ReadyBoard` :
    - `begin(peers: Array[int]) -> void` ;
    - `set_ready(peer_id: int, ready: bool) -> bool` (`false` pour un pair inconnu) ;
    - `drop(peer_id: int) -> void` ;
    - `ready_count() -> int`, `total() -> int` ;
    - `all_ready() -> bool` (`false` quand `total() == 0`) ;
    - `signal all_became_ready` (une fois par `begin`).
  - `CoopHost` : `signal all_ready(kind: StringName)` ; `host_set_ready(ready: bool) -> void`.
  - `ReadyButton` :
    - `signal toggled(ready: bool)` ;
    - `show_for_screen() -> void` (remet à « pas prêt » et montre) ;
    - `hide_button() -> void` ;
    - `set_count(ready: int, total: int) -> void`.

- [ ] **Step 1: Write the failing cases.**
  - `ready_board_check` :
    - 3 pairs ; 2 prêts → `all_ready()` faux ; le 3ᵉ prêt → vrai et `all_became_ready` émis une fois ;
    - un pair qui se désinscrit puis se réinscrit → pas de 2ᵉ émission dans le même `begin` ;
    - `drop` du seul pair pas prêt → `all_became_ready` émis ;
    - pair inconnu → `false`.
  - `coop_countdown_check` (compte à rebours désactivé) :
    - l'invité envoie `ready`, puis l'hôte → `all_ready(&"build")` et la vague démarre ;
    - `ready_count` arrive chez l'invité (1/2, puis 2/2) ;
    - `ready` hors `MAP`, `PLACE` ou `BUILD` → ignoré ;
    - l'invité qui part → la suite arrive si l'hôte était prêt.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement.**
  - Le bouton n'existe qu'en coop sans compte à rebours.
  - Il apparaît à chaque entrée en `MAP`, `PLACE` (pas le trésor) et `BUILD` ; il se cache ailleurs.
  - Sa couche est au-dessus de la carte et du magasin.
- [ ] **Step 4: Run** → OK, puis tous les contrôles. Commit.

### Task 5: La carte du monde chez l'invité

**Files:**
- Modify:
  - `src/world/world_map.gd` : `to_wire() -> Array`, `static from_wire(data: Array) -> WorldMap` (`null` si abîmé) ;
  - `src/world/world_run.gd` : `to_wire() -> Array` = `[world, column, node, visited]`, `apply_wire(data: Array) -> bool` ;
  - `src/world/world_map_screen.gd` : `open_read_only(run: WorldRun, preview_text: String, rest_tooltip: String) -> void`, `set_highlight(index: int, color: Color) -> void`, `signal place_hovered(index: int)` émis chez l'hôte ;
  - `src/net/coop_host.gd` : `announce_map(run: WorldRun, preview: String, choosing: bool)`, `announce_map_hover(index: int)` limité à 10 par seconde, `announce_map_closed()` ; la carte ouverte est renvoyée dans `_send_world_to` ;
  - `src/net/coop_guest.gd` : `set_map_screen(screen: WorldMapScreen)` ;
  - `src/game/main.gd`.
- Test: `tests/unit/world/world_map_check.gd` et `tests/unit/world/world_run_check.gd` (aller-retour), `tests/unit/net/` (nouveau `coop_map_check.gd`)

**Interfaces:**
- Produces: événements `map_shown(map_wire: Array, run: Array, preview: String, choosing: bool)`, `map_hover(index: int)`, `map_closed()`.

- [ ] **Step 1: Write the failing cases.**
  - `world_map_check` :
    - une carte générée avec une graine fixe fait l'aller-retour `to_wire`/`from_wire` à l'identique (types et liens de chaque lieu) ;
    - `from_wire` refuse un type inconnu, un lien hors de la colonne suivante, une colonne vide ;
    - `WorldRun` fait l'aller-retour.
  - `coop_map_check` :
    - l'hôte ouvre la carte en mode choix → l'invité a un `WorldMapScreen` visible, en lecture seule ;
    - `map_hover(2)` → le lieu 2 est entouré chez l'invité ;
    - `map_closed` → l'écran de l'invité se cache ;
    - un invité qui fait `resync` pendant que la carte est ouverte la reçoit ;
    - un clic simulé sur un lieu chez l'invité ne fait rien.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement.**
  - `_open_map` de l'hôte appelle `announce_map`.
  - Chaque sortie de `MAP` appelle `announce_map_closed`.
  - En lecture seule, les lieux ne clignotent pas et ne sont pas cliquables ; le bouton « C'est parti ! » est caché ; une ligne « L'hôte choisit… » s'affiche sous le titre.
  - Journal des « Décisions ».
- [ ] **Step 4: Run** → OK, puis tous les contrôles. Commit.

### Task 6: Magasin « à qui va l'objet »

**Files:**
- Create: `src/world/recipient_picker.gd` (`class_name RecipientPicker`, `Control` : « Pour qui ? », un bouton par joueur et « Annuler »)
- Modify: `src/world/shop_screen.gd` (mode coop : le clic ouvre le choix au lieu d'acheter), `src/net/coop_host.gd` (`can_receive(peer_id: int, item: ItemDef) -> bool`, `give_shop_item(peer_id: int, item_id: String) -> bool`), `src/game/main.gd` (`_on_item_bought` reçoit le destinataire), `src/net/coop_guest.gd` (bannière « Pseudo reçoit Objet »), `src/game/debug_cheats.gd` (F7)
- Test: `tests/unit/world/` (nouveau `recipient_picker_check.gd`), `tests/unit/net/` (nouveau `coop_shop_check.gd`)

**Interfaces:**
- Consumes:
  - `main.apply_guest_item(hero, item)` (étape 3) ;
  - l'événement `item_taken(peer_id, item_id)` (étape 3) ;
  - `PlayerModifiers.owns_item(id)` ;
  - `ItemDef.requires_spec`.
- Produces:
  - `ShopScreen.set_recipients(players: Array[Dictionary]) -> void`, avec des entrées `{peer_id: int, name: String, color: Color, spec_id: String}` ; une liste vide = le solo, achat direct ;
  - `signal item_bought(item: ItemDef, peer_id: int)`, avec `peer_id == 1` pour l'hôte et en solo ;
  - `ShopScreen.set_can_receive(check: Callable) -> void`, avec `check = func(peer_id: int, item: ItemDef) -> bool` ;
  - un nouvel événement `shop_given(peer_id: int, item_id: String)` diffusé à tous, pour la bannière.

- [ ] **Step 1: Write the failing cases.**
  - `recipient_picker_check` :
    - 3 joueurs, l'un a déjà l'objet → son bouton est grisé ;
    - « Annuler » ne donne rien ;
    - un objet réservé à l'archer grise les héros feu et eau.
  - `coop_shop_check` :
    - l'hôte donne un objet à l'invité → la cagnotte baisse du prix ;
    - les modificateurs du héros de l'invité possèdent l'objet ;
    - l'invité reçoit `item_taken` et `shop_given` ;
    - le même objet ne peut plus lui être donné ;
    - donner à un invité parti → `false`, la cagnotte ne bouge pas ;
    - en solo, l'achat direct reste identique, et les contrôles existants ne changent pas.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement.**
  - Le choix « Pour qui ? » se ferme si l'invité choisi part.
  - Les objets d'équipe passent par `apply_guest_item`, qui fait déjà la séparation héros/équipe.
  - F7 en mode choix sur la carte : `_on_place_chosen` sur le premier magasin atteignable.
  - Journal des « Décisions ».
- [ ] **Step 4: Run** → OK, puis tous les contrôles. Commit.

### Task 7: Test réel dans le navigateur, captures et reprise

**Files:**
- Create: `tools/coop_test/dictat.js` (nouveau scénario de `run.sh`, debug comme `between_waves`)
- Modify: `tools/coop_test/run.sh` (scénario `dictat`), `tools/coop_test/README.md`, `production/reprise.md`
- Evidence: `production/qa/evidence/coop-etape4a-*.png`

- [ ] **Step 1: Write the scenario** (hôte + 1 invité, compte à rebours activé, mode Dictat pur) :
  1. Jouer la vague 1 (comme `between_waves`) ; arrivée sur la carte en mode choix.
  2. Les deux écrans montrent le compte à rebours (`got countdown=` chez l'invité) ; l'invité voit la carte (`map_shown choosing=true`). Capturer les deux écrans.
  3. L'hôte survole un lieu ; la capture de l'invité montre le lieu entouré.
  4. L'hôte appuie sur **F7** (magasin), achète un objet abordable pour l'invité (`shop_give peer=`) ; la capture de l'invité montre « reçoit » et l'objet dans sa barre.
  5. L'hôte part du magasin. En préparation, le quadrillage est visible sur les deux écrans (capture). Personne ne touche à rien jusqu'à `countdown_expired kind=build` ; la vague 2 démarre seule.
  6. Sortie `DICTAT OK` (code 0), ou `DICTAT FAIL: <étape>` (code 1).
  7. Faire tourner une 2ᵉ partie sans compte à rebours : les deux joueurs cliquent « Prêt » en préparation → la vague démarre (capture de « Prêts : 2/2 »).
- [ ] **Step 2: Run** `tools/coop_test/run.sh dictat` → `DICTAT OK`. Relancer `between_waves`, `wave_together` et `three_browsers` → OK.
- [ ] **Step 3: Look** at every capture (la lire, pas seulement vérifier qu'elle existe). Elle montre ce que son nom dit.
- [ ] **Step 4: Update** `production/reprise.md` (paragraphe « Étape 4a construite », ce qui reste : PR, test itch.io, 4b Démocrachie) et le README du test. Commit.
