# Coop étape 1 — Salon et connexion : Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Depuis la version web, jusqu'à 3 joueurs se retrouvent dans un même salon grâce à un code, choisissent leur héros, l'hôte choisit le mode et lance ; le solo est inchangé.

**Architecture:** Un petit serveur Node (« serveur pour se trouver ») associe un code à une partie et relaie les messages de connexion WebRTC. Dans le jeu, une couche `src/net/` : config réseau en données, code de partie, client du serveur, connexion WebRTC en étoile (l'hôte = pair 1, chaque invité relié à l'hôte seulement), modèle du salon pur et synchronisation du salon par RPC (l'hôte valide et renvoie l'état). Un menu de départ Solo / Coop précède le choix du héros ; « Lancer » affiche pour l'instant un écran d'attente (l'étape 2 branchera la vraie partie).

**Tech Stack:** Godot 4.7.2 / GDScript typé (`WebRTCMultiplayerPeer`, `WebRTCPeerConnection`, `WebSocketPeer`, RPC de `SceneMultiplayer`) ; Node 22 + paquet `ws` pour le serveur ; Playwright (Chromium) pour le test à 3 navigateurs.

**Spec:** `docs/superpowers/specs/2026-12-12-coop-design.md` (§4.1 salon, §4.7 déconnexion, §5.2 architecture, §5.3 étape 1).

## Global Constraints

- 2 à **3 joueurs** maximum, hôte compris ; doublons de héros permis ; chacun choisit parmi **ses** héros débloqués (`SkillWeb.unlocked_spec_ids`).
- Code : **4 caractères**, alphabet sans caractères ambigus `ABCDEFGHJKMNPQRSTUVWXYZ23456789` (ni O, 0, I, 1, L).
- L'hôte choisit le mode **« Dictat pur »** ou **« Démocrachie »** et peut couper le compte à rebours ; il lance quand tous sont prêts.
- L'hôte qui part : écran « L'hôte a quitté la partie », retour au menu. Un invité qui part : retiré du salon.
- Liaison directe WebRTC ; l'hôte fait autorité (ids de pair : hôte = 1).
- **Le solo ne change pas** (mêmes écrans après « Solo »).
- Règles du projet : données JSON validées (`load_from_file` renvoie `null` + `push_error`), interface en code, pas d'autoload, `##` sur l'API publique, typage statique, textes en français, aucun `uid=`/`.uid`/`.import` écrit à la main ni commité par les agents.

## Décisions prises pour ce plan

- **Godot disponible dans le cloud** : `Godot_v4.7.2-stable_linux.x86_64` téléchargé depuis les releases GitHub dans le scratchpad ; les contrôles se lancent avec `godot --headless --path . -s res://tests/unit/<dossier>/<x>_check.gd` (affiche `… OK`, code de sortie 1 en échec), après un `--import` initial. Ne pas commiter les `.uid` ni `.godot/` générés.
- **WebRTC n'existe pas dans Godot bureau sans extension** : la logique est testée avec `ENetMultiplayerPeer` en local (même API RPC), et la vraie connexion WebRTC est testée dans le navigateur (Task 7).
- **Protocole du serveur** (JSON sur WebSocket) :
  - client → serveur : `{"type":"create"}` ; `{"type":"join","code":"KX7Q"}` ; `{"type":"signal","to":<id>,"data":{…}}` ; `{"type":"lock"}` (hôte, partie lancée).
  - serveur → client : `{"type":"created","code":"KX7Q","id":1}` ; `{"type":"joined","code":"KX7Q","id":<n>}` ; `{"type":"peer_joined","id":<n>}` (à l'hôte) ; `{"type":"peer_left","id":<n>}` (à l'hôte) ; `{"type":"signal","from":<id>,"data":{…}}` ; `{"type":"host_left"}` ; `{"type":"error","reason":"not_found"|"full"|"started"|"bad_request"}`.
  - ids : hôte 1, invités 2, 3, 4… (jamais réutilisés dans une salle). Une salle disparaît quand l'hôte se déconnecte. `data` relayé tel quel : `{"kind":"offer"|"answer","sdp":…}` ou `{"kind":"candidate","media":…,"index":…,"name":…}`. Ping WebSocket toutes les 25 s.
- **Connexion WebRTC** : l'hôte fait `WebRTCMultiplayerPeer.create_server()` ; à chaque `peer_joined`, il crée une `WebRTCPeerConnection` (initialisée avec `ice_servers`), l'ajoute (`add_peer(conn, id)`) et **crée l'offre**. L'invité fait `create_client(id)`, ajoute une connexion vers le pair 1 et répond. Délai max de connexion directe : `connect_timeout` s → « Connexion directe impossible ».
- **Hébergement du serveur** : Render (offre gratuite, liée au dépôt GitHub, sans carte bancaire). Il s'endort après inactivité : premier lancement jusqu'à ~50 s, d'où le message « Connexion au serveur… (jusqu'à une minute au premier lancement) ». Le relais de secours (TURN) est **optionnel** dans `net.json` (liste `ice_servers`) ; sans lui, STUN Google seulement.
- **Pseudo** : champ dans le salon, 1 à 16 caractères après `strip_edges()`, défaut « Joueur », gardé dans `user://coop.cfg` (section `player`, clé `name`).
- **L'hôte fait confiance** au héros annoncé par un invité s'il existe dans le catalogue (jeu entre amis).
- Pendant l'étape 1, rejoindre une partie déjà lancée est refusé (`started`) ; le retour d'un joueur est l'étape 5.

## Review Focus

1. **Code tapé en minuscules, avec espaces ou caractère ambigu** (`" kx7q "`, `"KX0Q"`) : normalisé en `KX7Q` ; un code invalide est refusé avant l'envoi avec « Code invalide ». → Task 2 (`room_code_check`).
2. **Serveur injoignable ou qui se réveille** : message d'attente, puis « Serveur injoignable » après `connect_timeout`, retour possible au menu, rien ne gèle. → Task 5 (`signaling_client_check` : URL fermée → signal `failed`).
3. **L'hôte quitte le salon** : les invités voient « L'hôte a quitté la partie » et reviennent au menu ; un invité qui part libère sa place et disparaît de la liste de tous. → Task 1 (test serveur `host_left`/`peer_left`) et Task 4 (`lobby_sync_check`).
4. **4ᵉ joueur, ou partie déjà lancée** : « Partie pleine » / « Partie déjà lancée », sans casser le salon des autres. → Task 1 (tests `full`, `started`).
5. **Signalisation réussie mais liaison directe impossible** : après `connect_timeout`, « Connexion directe impossible », le joueur est retiré du salon de l'hôte. → Task 5 (`CoopSession` : minuterie testée avec un faux pair qui ne se connecte jamais).

---

### Task 1: Le serveur pour se trouver

**Files:**
- Create: `tools/signaling/server.js`, `tools/signaling/package.json` (dépendance `ws`, script `start` = `node server.js`, `test` = `node --test`), `tools/signaling/server.test.js`, `tools/signaling/README.md` (à quoi il sert, lancer en local, **déployer sur Render pas à pas** pour un débutant, mettre l'URL `wss://…` dans `assets/data/net.json`), `render.yaml` à la racine (service web gratuit, `rootDir: tools/signaling`).

**Interfaces:**
- Produces: le protocole des « Décisions » ; `createServer({port, codeAlphabet, codeLength, maxPlayers, rng}) -> {close(): Promise<void>, port: number}` exporté pour les tests ; écoute `process.env.PORT` (défaut 8787) quand lancé directement.

- [ ] **Step 1: Write `server.test.js`** (`node:test`, vrais sockets sur un port libre) : `create` → `created` avec un code de 4 caractères de l'alphabet et `id` 1 ; `join` du bon code → `joined` id 2, l'hôte reçoit `peer_joined` id 2 ; code en minuscules accepté ; code inconnu → `error not_found` ; 4ᵉ connexion → `error full` ; après `lock` → `error started` ; `signal` de 2 vers 1 arrive avec `from: 2` et le `data` intact ; `signal` vers un id absent ignoré sans fermer ; l'invité se ferme → l'hôte reçoit `peer_left` ; l'hôte se ferme → l'invité reçoit `host_left` et le code redevient `not_found` ; JSON invalide → `error bad_request` ; deux salles ne reçoivent jamais les messages l'une de l'autre ; ids jamais réutilisés (2 part, le suivant reçoit 3).
- [ ] **Step 2: Run** `cd tools/signaling && npm install && npm test` → FAIL.
- [ ] **Step 3: Implement `server.js`** (codes uniques tirés avec l'alphabet ; nouveau tirage en cas de collision).
- [ ] **Step 4: Run** `npm test` → tous verts.
- [ ] **Step 5: Commit** `feat: serveur de mise en relation de la coop` (ne pas commiter `node_modules/`, l'ajouter à `.gitignore`).

### Task 2: Config réseau et code de partie

**Files:**
- Create: `assets/data/net.json`, `src/net/net_config.gd`, `src/net/room_code.gd`, `tests/unit/net/room_code_check.gd`, `tests/unit/net/net_config_check.gd`

**Interfaces:**
- Produces:
  - `net.json` : `{"signaling_url": "ws://localhost:8787", "ice_servers": [{"urls": ["stun:stun.l.google.com:19302"]}], "max_players": 3, "code_length": 4, "code_alphabet": "ABCDEFGHJKMNPQRSTUVWXYZ23456789", "connect_timeout": 60, "modes": [{"id": "dictat", "name": "Dictat pur"}, {"id": "democrachie", "name": "Démocrachie"}]}`.
  - `class_name NetConfig extends RefCounted` : `static func load_from_file(path: String) -> NetConfig` ; champs `signaling_url: String`, `ice_servers: Array`, `max_players: int`, `code_length: int`, `code_alphabet: String`, `connect_timeout: float`, `modes: Array[Dictionary]`.
  - `class_name RoomCode extends RefCounted` (statique) : `static func normalize(raw: String) -> String` (majuscules, sans espaces) ; `static func is_valid(code: String, config: NetConfig) -> bool`.

- [ ] **Step 1: Write the checks** : `room_code_check` (`ROOM CODE OK`) : `normalize(" kx7q ")` = `"KX7Q"` ; `is_valid("KX7Q")` vrai ; `"KX0Q"`, `"KXI1"`, `"KX7"`, `"KX7QQ"`, `""` faux. `net_config_check` (`NET CONFIG OK`) : le vrai `net.json` se charge ; `max_players` 3 ; une copie en mémoire sans `signaling_url`, avec `max_players` 1, ou `code_length` 0 → `null` (ajouter `static func from_dict(data: Variant, source: String) -> NetConfig` utilisé par `load_from_file` pour tester sans fichier).
- [ ] **Step 2: Run** les deux contrôles → FAIL.
- [ ] **Step 3: Implement** `NetConfig` (même style de validation qu'`EconomyStats`) et `RoomCode`.
- [ ] **Step 4: Run** → `ROOM CODE OK`, `NET CONFIG OK`.
- [ ] **Step 5: Commit** `feat: config réseau et code de partie (coop)`.

### Task 3: Le modèle du salon

**Files:**
- Create: `src/net/lobby_state.gd`, `tests/unit/net/lobby_state_check.gd`

**Interfaces:**
- Consumes: `NetConfig` (Task 2).
- Produces: `class_name LobbyState extends RefCounted` :
  - `func _init(max_players: int, mode_ids: PackedStringArray)` ; mode par défaut = le premier (`"dictat"`), `countdown_enabled = true`.
  - `func add_player(peer_id: int, name: String) -> bool` (faux si plein ou déjà présent) ; `func remove_player(peer_id: int) -> void` ; `func set_name(peer_id: int, name: String) -> bool` ; `func set_spec(peer_id: int, spec_id: String) -> bool` (remet `ready` à faux) ; `func set_ready(peer_id: int, ready: bool) -> bool` (faux sans héros) ; `func set_mode(mode_id: String) -> bool` ; `func set_countdown(enabled: bool) -> void`.
  - `func players() -> Array[Dictionary]` (`{peer_id, name, spec_id, ready}`, triés par `peer_id`) ; `func can_start() -> bool` (≥ 2 joueurs, tous avec un héros et prêts) ; `func to_dict() -> Dictionary` / `static func from_dict(data: Dictionary) -> LobbyState` (aller-retour exact).
  - `static func clean_name(raw: String) -> String` (`strip_edges`, 16 caractères max, `"Joueur"` si vide).

- [ ] **Step 1: Write `lobby_state_check`** (`LOBBY STATE OK`) : 3 ajouts OK, 4ᵉ refusé ; doublon d'id refusé ; deux joueurs avec le même héros acceptés ; `set_ready` sans héros refusé ; `set_spec` remet `ready` à faux ; `can_start` faux à 1 joueur, faux si un joueur pas prêt, vrai à 2 prêts ; `set_mode("x")` refusé ; `clean_name("   ")` = `"Joueur"`, nom de 30 caractères coupé à 16 ; `from_dict(to_dict())` redonne les mêmes `players()`, mode et compte à rebours ; retirer un joueur libère sa place.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → `LOBBY STATE OK`.
- [ ] **Step 5: Commit** `feat: modèle du salon coop`.

### Task 4: Synchronisation du salon (RPC)

**Files:**
- Create: `src/net/lobby_sync.gd`, `tests/unit/net/lobby_sync_check.gd`

**Interfaces:**
- Consumes: `LobbyState` (Task 3).
- Produces: `class_name LobbySync extends Node` (nom de nœud fixe `"LobbySync"`, même chemin chez tous) :
  - `func setup(state: LobbyState, spec_ids: PackedStringArray) -> void` (héros existants, pour valider).
  - Côté invité : `func request_name(name: String)`, `request_spec(spec_id: String)`, `request_ready(ready: bool)` → RPC `any_peer` vers l'hôte ; l'hôte valide (`multiplayer.get_remote_sender_id()` = le joueur concerné), applique et diffuse.
  - Côté hôte : `func host_add_peer(peer_id: int, name: String)`, `host_remove_peer(peer_id: int)`, `host_set_mode(mode_id: String)`, `host_set_countdown(enabled: bool)`, `host_launch() -> bool` (faux si `not can_start()`).
  - Diffusion : RPC `authority`, `call_local`, `reliable` `_apply_state(data: Dictionary)` ; `_launch()`.
  - Signaux : `state_changed(state: LobbyState)`, `launched(state: LobbyState)`.

- [ ] **Step 1: Write `lobby_sync_check`** (`LOBBY SYNC OK`) : dans un seul `SceneTree`, deux branches `/root/Host` et `/root/Guest`, chacune avec son `SceneMultiplayer` (le contrôle étend `SceneTree` : `set_multiplayer(api, ^"/root/Host")`) et un enfant `LobbySync` ; `ENetMultiplayerPeer` serveur sur `127.0.0.1` port libre, client relié ; attendre quelques images (`await process_frame`) : après `host_add_peer`, l'invité voit 2 joueurs ; `request_spec("archer")` de l'invité → l'hôte et l'invité voient `archer` ; `request_spec("inconnu")` ignoré ; un invité qui tente de changer le héros d'un autre est ignoré ; `host_launch()` faux tant que pas prêts, puis vrai → `launched` reçu des deux côtés ; `host_remove_peer` → l'invité voit 1 joueur.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → `LOBBY SYNC OK`.
- [ ] **Step 5: Commit** `feat: synchronisation du salon coop`.

### Task 5: Client du serveur et session de connexion

**Files:**
- Create: `src/net/signaling_client.gd`, `src/net/coop_session.gd`, `tests/unit/net/signaling_client_check.gd`, `tests/unit/net/coop_session_check.gd`

**Interfaces:**
- Consumes: `NetConfig`, `RoomCode` (Task 2) ; le protocole (Task 1).
- Produces:
  - `class_name SignalingClient extends Node` (`WebSocketPeer` interrogé dans `_process`) : `func connect_to(url: String) -> void` ; `create_room()`, `join_room(code: String)`, `send_signal(to_id: int, data: Dictionary)`, `lock_room()`, `close()` ; signaux `room_created(code: String, my_id: int)`, `room_joined(code: String, my_id: int)`, `peer_joined(id: int)`, `peer_left(id: int)`, `signal_received(from_id: int, data: Dictionary)`, `host_left()`, `room_error(reason: String)`, `failed()` (connexion impossible ou fermée avant la salle).
  - `class_name CoopSession extends Node` : `func setup(config: NetConfig, signaling: SignalingClient, peer_factory: Callable) -> void` (`peer_factory` renvoie une `WebRTCPeerConnection` ; injecté pour les tests) ; `host() -> void`, `join(code: String) -> void`, `leave() -> void` ; installe le `WebRTCMultiplayerPeer` sur `multiplayer` ; signaux `hosting(code: String)`, `joined(code: String)`, `player_connected(peer_id: int)`, `player_disconnected(peer_id: int)`, `ended(message: String)` (messages français : « Code introuvable », « Partie pleine », « Partie déjà lancée », « Serveur injoignable », « Connexion directe impossible », « L'hôte a quitté la partie »).

- [ ] **Step 1: Write `signaling_client_check`** (`SIGNALING CLIENT OK`) : lance `node tools/signaling/server.js` sur un port libre (`OS.create_process`, variable `PORT`), crée deux `SignalingClient` : création → code valide ; l'autre rejoint → `room_joined` id 2 et `peer_joined` chez l'hôte ; un signal fait l'aller-retour ; code inconnu → `room_error("not_found")` ; URL sur un port fermé → `failed` ; tuer le processus à la fin.
- [ ] **Step 2: Write `coop_session_check`** (`COOP SESSION OK`) avec un faux `SignalingClient` (sous-classe qui émet les signaux à la main) et une `peer_factory` qui renvoie un objet jamais connecté : `room_error("full")` → `ended("Partie pleine")` ; `host_left` → `ended("L'hôte a quitté la partie")` ; côté hôte, un invité dont la connexion n'aboutit pas avant `connect_timeout` (mettre 0,2 s dans la config de test) est retiré et `player_disconnected` émis ; côté invité, même délai → `ended("Connexion directe impossible")`.
- [ ] **Step 3: Run** → FAIL. **Step 4: Implement** (offre créée par l'hôte, candidats relayés, voir « Décisions »). **Step 5: Run** → les deux OK.
- [ ] **Step 6: Commit** `feat: client du serveur et session de connexion coop`.

### Task 6: Menu de départ et écran du salon

**Files:**
- Create: `src/ui/start_menu_screen.gd`, `src/net/lobby_screen.gd`, `src/net/coop_prefs.gd`
- Modify: `src/game/main.gd` (lignes ~349-356 : afficher le menu de départ avant `_show_spec_choice()` ; « Solo » appelle `_show_spec_choice()` comme aujourd'hui ; « Coop » ouvre le salon)

**Interfaces:**
- Consumes: Tasks 2-5.
- Produces:
  - `StartMenuScreen` (CanvasLayer, style néon BD des écrans existants) : signaux `solo_pressed`, `coop_pressed`.
  - `LobbyScreen` : `func open(config: NetConfig, specs: Array[SpecializationDef], unlocked: PackedStringArray, prefs: CoopPrefs) -> void` ; signal `closed` (retour au menu) ; vues : *choix* (« Créer une partie », champ code + « Rejoindre », « Retour ») → *attente* (« Connexion au serveur… (jusqu'à une minute au premier lancement) ») → *salon* (code en grand, liste des joueurs avec pseudo, héros, « Prêt » ; son pseudo modifiable ; ses héros débloqués seulement ; chez l'hôte : choix du mode par ses noms de `net.json`, case « Compte à rebours », bouton « Lancer » actif si `can_start()`) → *lancé* (« Partie lancée ! La suite arrive à l'étape 2 », liste des joueurs et mode, « Retour au menu ») ; message d'erreur de `CoopSession.ended` puis retour au *choix*.
  - `CoopPrefs` : `static func load_prefs() -> CoopPrefs`, `name: String`, `func save() -> void` (`user://coop.cfg`).

- [ ] **Step 1: Implement** les trois scripts et le branchement dans `main.gd`.
- [ ] **Step 2: Run** tous les contrôles existants de `tests/unit/` (boucle sur `*_check.gd`) → tous OK (le solo n'a pas bougé).
- [ ] **Step 3: Commit** `feat: menu Solo/Coop et écran du salon`.

### Task 7: Test réel à 3 navigateurs et captures

**Files:**
- Create: `tools/coop_test/export_presets.cfg` (préréglage Web : threads décochés, sans débogage, sortie `index.html`), `tools/coop_test/run.sh` (copie le préréglage à la racine le temps de l'export, exporte dans le scratchpad, le retire), `tools/coop_test/three_browsers.js` (Playwright), `tools/coop_test/README.md`
- Create: `production/qa/evidence/coop-etape1-*.png`

- [ ] **Step 1:** Télécharger `Godot_v4.7.2-stable_export_templates.tpz` (1,3 Go) dans le scratchpad, n'en extraire que le gabarit web sans threads vers `~/.local/share/godot/export_templates/4.7.2.stable/`, supprimer le `.tpz`.
- [ ] **Step 2:** `run.sh` : exporter avec un `net.json` pointant vers `ws://localhost:8787`, servir le dossier en local (`npx http-server` ou `python3 -m http.server`), lancer le serveur de Task 1.
- [ ] **Step 3: `three_browsers.js`** : 3 contextes Chromium ; le 1er clique Coop → Créer, lit le code ; les 2 autres le tapent et rejoignent ; chacun choisit un héros (deux Archers permis) et clique Prêt ; l'hôte choisit « Démocrachie » et lance ; les 3 voient « Partie lancée ! » ; un 4ᵉ contexte reçoit « Partie pleine » ; fermer l'hôte → les autres voient « L'hôte a quitté la partie ». Le jeu dessine dans un canvas : cliquer par coordonnées et vérifier par captures d'écran ; si besoin, ajouter dans `LobbyScreen` un journal `print()` des changements de vue, lu dans la console du navigateur.
- [ ] **Step 4:** Garder les captures : menu de départ, salon de l'hôte à 3 joueurs, salon d'un invité, écran « Partie lancée », « Partie pleine », « L'hôte a quitté la partie ».
- [ ] **Step 5: Commit** `test: salon coop testé à 3 navigateurs (captures)`.

### Task 8: Mise en ligne (avec l'utilisateur)

- [ ] **Step 1:** Guider l'utilisateur pas à pas (compte Render gratuit relié à GitHub, déploiement par `render.yaml`) ; récupérer l'URL `wss://…onrender.com`.
- [ ] **Step 2:** Mettre l'URL dans `assets/data/net.json`, commit `chore: adresse du serveur coop`.
- [ ] **Step 3:** L'utilisateur exporte et publie sur itch.io comme d'habitude, puis fait un salon avec un ami (V-1 : rejoindre avec le code depuis deux maisons). Si la liaison directe échoue chez un des deux (« Connexion directe impossible »), ajouter un relais TURN gratuit dans `ice_servers` (choix de l'offre à ce moment-là).
- [ ] **Step 4:** Mettre à jour `production/reprise.md` (étape 1 faite, prochaine : plan de l'étape 2).
