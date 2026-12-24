# Coop étape 4b — Démocrachie : Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** En mode **Démocrachie**, entre les vagues, **chaque joueur décide** et la **majorité tranche** :
- carte du monde, repos et magasin se votent ;
- en préparation, chacun prépare son **plan de tours** (achats, améliorations, évolutions, fusions, placement de toutes les tours) ;
- à la fin du compte à rebours (ou quand tous sont prêts), l'hôte achète ce que la majorité veut, puis pose chaque tour à la **position moyenne** de ses placements ;
- le **hasard** départage les égalités.

**Architecture:**
- **Logique pure et testée**, dans `src/net/democracy/` :
  - `MajorityVote` (majorité par exemplaire, budget, tirage des égalités) ;
  - `SingleVote` (un choix parmi plusieurs) ;
  - `PlacementAverage` (moyenne, emplacement valable le plus proche) ;
  - `TowerPlan` (le plan d'un joueur, sérialisable).
- **L'hôte reste seul juge** : il reçoit les votes et les plans par le RPC générique `_guest_choice` (sortes `vote` et `plan`), les résout avec son propre `_rng` et applique le résultat avec le code du solo (`TowerReserve`, `TowerPlacer`).
- **Plan local** : chaque joueur, hôte compris, prépare son plan sur une **copie locale de la réserve** (`TowerReserve.from_wire`) avec la cagnotte comme budget, de sorte que les prix affichés sont exacts. Ses tours prévues sont dessinées en « fantômes » par un `PlanView`. Le vrai `TowerPlacer` de l'hôte est muet pendant la préparation en Démocrachie.

**Tech Stack:** Godot 4.7.2 / GDScript typé ; RPC de `SceneMultiplayer` sur `WebRTCMultiplayerPeer` ; contrôles `extends SceneTree` + ENet en local ; Playwright (Chromium) pour le vrai test.

**Spec:** `docs/superpowers/specs/2026-12-12-coop-design.md` (§4.4 « Démocrachie », §5.3 étape 4). Suite de `docs/superpowers/plans/2026-12-23-coop-etape-4a-dictat-et-commun.md` (lire ses « Décisions » : compte à rebours, `ReadyBoard` avec numéro d'écran, carte chez l'invité, « Pour qui ? », objets d'équipe une fois par équipe).

## Global Constraints

- 2 à 3 joueurs. L'hôte (pair 1) fait autorité : il résout chaque vote et chaque plan, tire au sort les égalités avec son `_rng`, et seul il change la partie.
- Le **solo ne change pas**, ni le mode **Dictat pur** (étape 4a).
  - Tous les contrôles de `tests/unit/` passent, sauf `fusion_rules_check`, `ult_boost_check` et `tower_reserve_check`, cassés avant la coop.
  - `--quit-after 300` tourne sans erreur.
- Anti-objectifs (spec §2) :
  - des écrans différents d'un joueur à l'autre : même résultat de vote partout, mêmes tours au même endroit ;
  - **un joueur qui bloque l'équipe indéfiniment** : le compte à rebours de 4a, ou « Prêt » + l'hôte qui force, termine toujours le vote.
- Règles du projet :
  - données JSON validées, interface en code, pas d'autoload ;
  - `##` sur l'API publique, typage statique, textes en français ;
  - aucun `.uid`, `.import` ni `.godot` commité. Après un nouveau `class_name` : `godot --headless --path . --import`, puis `git checkout .godot/global_script_class_cache.cfg` avant de commiter.
- **Aucun nouveau RPC** : les invités parlent par `_guest_choice(kind, payload)` (payload non fiable, toujours validé), l'hôte par `_event`. Chaque vote ou plan porte le **numéro d'écran** (`seq`) de 4a. Un envoi d'un ancien écran est ignoré.
- Les chiffres de la coop sont en données (`assets/data/coop.json`).

## Décisions prises pour ce plan

- **Quand on vote** : en Démocrachie, la carte (mode choix), le repos, le magasin et la préparation deviennent des **écrans de vote**.
  - Chaque clic d'un joueur, **hôte compris**, enregistre ou change **son** vote ; il ne fait rien d'autre tout de suite.
  - L'écran se résout :
    - à la fin du compte à rebours ;
    - sans compte à rebours, quand tous sont « Prêt » ;
    - quand l'hôte appuie sur **« Forcer »** (nouveau bouton de l'hôte en Démocrachie sans compte à rebours ; il remplace l'avance immédiate du Dictat).
  - Cartes, trésor et carte en consultation ne changent pas.
- **Votes à un seul choix** (`SingleVote`) : carte du monde (un lieu atteignable) et repos (`heal` = soigner les héros, `repair` = réparer le cristal, `continue` quand les deux sont pleins).
  - Le choix qui a **la majorité** (plus de la moitié des votants) gagne.
  - Sinon, **tirage au sort immédiat** entre les choix les plus votés.
  - Personne n'a voté → tirage au sort parmi toutes les options.
  - Un joueur qui n'a pas voté ne compte pas.
  - Exemples à tester : `{A:2, B:1}` → A ; `{A:1, B:1}` → A ou B ; `{A:1, B:1, C:1}` → A, B ou C ; aucun vote → une des options.
- **Majorité par exemplaire** (`MajorityVote`, spec §4.4) : chaque joueur donne une liste `article → nombre d'exemplaires`.
  - Le k-ième exemplaire d'un article passe si **plus de la moitié des votants** en ont demandé au moins k.
  - Exemple de la spec, à tester tel quel : `{cannon:2, frost:1}`, `{cannon:1, frost:1}`, `{mortar:1}` → `{cannon:1, frost:1}`.
  - **Budget** : les exemplaires qui passent sont triés par nombre de voix décroissant, puis tirés au sort à égalité, et achetés dans cet ordre tant que la cagnotte suffit. Un exemplaire trop cher est sauté et le suivant essayé.
  - Un article = une chaîne :
    - `buy:<kind>` (acheter une tour) ;
    - `up:<record_id>:<branch>` (un niveau d'amélioration ; la branche est vide pour le niveau 3) ;
    - `evolve:<record_id>` ;
    - `fuse:<record_a>:<record_b>:<legendary_id>` ;
    - au magasin : `item:<item_id>:<peer_id>` et `repair`.
  - Une branche est donc un article distinct (spec : « les choix de branche se votent de la même façon »).
- **Plan de tours** (`TowerPlan`, un par joueur, préparation en Démocrachie) :
  - `buys: Dictionary` (kind → nombre) ;
  - `ups: Dictionary` (article `up:` → nombre de niveaux) ;
  - `evolves: Array[int]` ;
  - `fuses: Array[String]` ;
  - `spots: Dictionary` (étiquette de tour → `Vector2`).
  - Le plan est envoyé à l'hôte à chaque changement : `_guest_choice(&"plan", [seq, wire])`, le dernier reçu compte.
  - Le budget local refuse un plan plus cher que la cagnotte : le joueur ne peut pas ajouter un achat qu'il ne peut pas payer, avec les prix exacts de sa copie de réserve.
- **Étiquettes des tours** (spec : « canon 1, canon 2, glace 1 ») :
  - les tours déjà possédées sont numérotées par type, dans l'ordre de leur `id` (« Canon 1 », « Canon 2 », « Glace 1 ») ; une légendaire porte son nom + numéro ;
  - un achat prévu prend le numéro suivant de son type : le 1ᵉʳ canon acheté par **n'importe quel** joueur s'appelle « Canon 3 » chez tous ;
  - le k-ième canon acheté d'un plan correspond au k-ième exemplaire de `buy:cannon` du vote ;
  - l'étiquette s'affiche sous chaque fantôme et sur la barre de réserve.
- **Placement** (`PlacementAverage`) : pour chaque tour qui existe après les achats, l'hôte fait la moyenne des positions que les joueurs lui ont données.
  - Un joueur qui ne l'a pas placée ne compte pas.
  - Si la moyenne n'est pas valable (hors terrain, sur le cristal, sur une tour déjà posée), on prend **l'emplacement valable le plus proche** : recherche en anneaux de `placement_search_step` = `20` px jusqu'à `placement_search_max` = `600` px (dans `coop.json`).
  - Les tours sont posées dans l'ordre de leur étiquette ; chacune compte pour les suivantes.
  - Une tour que **personne** n'a placée est posée à l'emplacement valable le plus proche du **point de départ du cristal**.
  - Une tour sans aucun emplacement valable reste en réserve et l'hôte écrit `push_warning`.
- **Validité d'un emplacement** : la règle de `TowerPlacer._is_spot_valid` est sortie dans une fonction pure `PlacementRules.is_spot_valid(spot: Vector2, radius: float, field_rect: Rect2, crystal_pos: Vector2, crystal_radius: float, occupied: Array) -> bool`, avec `occupied` = `[[pos, radius], …]`. `TowerPlacer` l'appelle, son comportement ne change pas, et l'invité s'en sert pour griser ses fantômes. Le cristal à l'arrêt pendant la préparation est à la même position pour tous.
- **Ordre de résolution de la préparation** :
  1. achats (`buy:`) ;
  2. améliorations (`up:`), niveau par niveau, refusées si le prix dépasse ce qui reste ;
  3. évolutions (`evolve:`, gratuites, refusées si `EvolutionRules` dit non) ;
  4. toutes les tours sont posées (placement ci-dessus) ;
  5. fusions (`fuse:`, gratuites), appliquées seulement si les deux tours sont voisines **après** le placement (`TowerPlacer.fusion_options`) ; sinon ignorées, et toutes les fenêtres affichent « Fusion impossible : tours trop loin » ;
  6. la vague démarre.
- **Ce que l'hôte envoie à l'ouverture de la préparation** : l'événement `plan_open(seq, reserve_wire, gold, cost_factor, upgrade_factor, unlocked_kinds, evolvable_ids, fusion_pairs)`.
  - `reserve_wire` = `TowerReserve.to_wire()` (tours, niveaux, branches, prix déjà payés) ;
  - `fusion_pairs` = `[[a, b, legendary_id], …]`, les paires possibles **par type**, sans tenir compte de la distance.
  - L'invité reconstruit sa copie de réserve et son budget.
  - Après la résolution : `plan_resolved(summary: String)` (« Achetés : Canon 3, Glace 2 · Améliorés : Canon 1 → Feu »), montré à tous en bannière.
- **Interface du plan** (hôte et invités, préparation en Démocrachie) :
  - la barre d'achat et la barre de réserve habituelles, branchées sur la **copie locale** ;
  - clic sur le terrain = poser le fantôme de la tour choisie ; clic sur un fantôme = le panneau d'amélioration habituel en mode plan (améliorer, branche, évoluer, fusionner ajoutent au plan ; « Ramasser » retire le fantôme) ;
  - un compteur « Ton plan : 85 / 120 or » ;
  - les fantômes : sprite de la tour à 50 % d'opacité et étiquette dessous.
  - Le quadrillage de 4a reste.
  - Les plans des autres joueurs ne sont **pas** montrés : on se coordonne à la voix, comme le veut la spec. C'est un choix de ce plan ; on pourra les montrer plus tard.
- **Votes visibles** (carte, repos, magasin) : chaque écran montre, sous chaque option, des pastilles aux couleurs des joueurs qui l'ont choisie.
  - Événement `votes(seq, tally: Dictionary)`, avec `tally` = option → `[peer_id, …]` pour les votes à un choix et article → `{peer_id: count}` pour le magasin.
  - L'événement est envoyé à chaque changement.
- **Magasin en Démocrachie** :
  - clic sur un objet → « Pour qui ? » de 4a ; un choix **ajoute** la proposition `item:<id>:<peer>` à son vote (un 2ᵉ clic sur la même proposition la retire) ;
  - « Réparer le cristal » ajoute ou retire `repair` ; plusieurs `repair` comptent comme des exemplaires ;
  - « Partir » = « Prêt » ;
  - les règles d'objet de 4a s'appliquent à la résolution (déjà possédé, spécialisation, objet d'équipe déjà possédé → l'exemplaire est sauté).
- **Journal pour le test navigateur** :
  - `[coop] vote peer=%d kind=%s option=%s` ;
  - `[coop] vote_resolved kind=%s result=%s tie=%s` ;
  - `[coop] plan peer=%d buys=%d spots=%d` ;
  - `[coop] plan_resolved bought=%d placed=%d`.

## Review Focus

1. **Plan qui demande plus que la cagnotte**, par exemple un invité truqué ou une cagnotte qui a baissé depuis l'envoi : l'hôte n'achète jamais au-delà de la cagnotte ; les exemplaires trop chers sont sautés, pas payés à crédit. → Task 1 et Task 7.
2. **Invité qui part en plein vote ou en pleine préparation** : son vote et son plan ne comptent plus. La majorité se calcule sur ceux qui restent. Les tours qu'il était seul à placer vont près du cristal. → Task 2, Task 5 et Task 7.
3. **Égalité au tirage** : le résultat est le même sur tous les écrans, puisque seul l'hôte tire au sort. Deux parties avec la même graine donnent le même résultat. → Task 1, Task 2 et Task 4.
4. **Emplacements tous pris autour de la moyenne**, par exemple trois joueurs qui posent tout au même endroit : chaque tour trouve une place valable différente, aucune ne se chevauche. Une tour sans aucune place reste en réserve sans planter. → Task 3.
5. **Vote ou plan d'un écran précédent qui arrive en retard** (mauvais `seq`) ou abîmé : ignoré, sans plantage. → Task 4 et Task 5.

---

### Task 1: Majorité par exemplaire

**Files:**
- Create: `src/net/democracy/majority_vote.gd` (`class_name MajorityVote`, `RefCounted`, fonctions statiques)
- Test: `tests/unit/net/majority_vote_check.gd`

**Interfaces:**
- Produces:
  - `static func passing_copies(ballots: Array[Dictionary]) -> Array[Dictionary]` : chaque entrée vaut `{article: String, copy: int, votes: int}`, avec `copy` à partir de 1, seulement pour les exemplaires qui ont la majorité ;
  - `static func buy_order(copies: Array[Dictionary], rng: RandomNumberGenerator) -> Array[Dictionary]` : tri par `votes` décroissant ; à égalité, ordre tiré par `rng` ; pour un même article, l'exemplaire k avant k+1 ;
  - `static func resolve(ballots: Array[Dictionary], price_of: Callable, budget: int, rng: RandomNumberGenerator) -> Array[Dictionary]` : les exemplaires achetés, dans l'ordre ; `price_of = func(article: String, copy: int) -> int`, avec `-1` = impossible, donc sauté.

- [ ] **Step 1: Write the failing cases.**
  - L'exemple de la spec (3 votants) → `cannon` exemplaire 1 et `frost` exemplaire 1 seulement.
  - 2 votants `{cannon:2}` et `{cannon:1}` → 1 seul canon : le 2ᵉ exemplaire n'a qu'1 voix sur 2, ce n'est pas plus de la moitié.
  - Aucun bulletin → rien.
  - Budget 100 avec deux exemplaires à 60 et le même nombre de voix → un seul acheté, et lequel dépend de la graine ; la même graine donne le même résultat.
  - Un exemplaire à `-1` est sauté et le suivant est acheté.
  - Les nombres négatifs ou non entiers d'un bulletin comptent pour 0.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement** les trois fonctions.
- [ ] **Step 4: Run** → OK. Commit.

### Task 2: Vote à un seul choix

**Files:**
- Create: `src/net/democracy/single_vote.gd` (`class_name SingleVote`, `RefCounted`)
- Test: `tests/unit/net/single_vote_check.gd`

**Interfaces:**
- Produces :
  - `begin(options: Array[String], voters: Array[int]) -> void` ;
  - `cast(peer_id: int, option: String) -> bool` (faux pour un pair inconnu ou une option hors liste ; un nouveau vote remplace l'ancien) ;
  - `drop(peer_id: int) -> void` ;
  - `tally() -> Dictionary` (option → `Array[int]` des pairs) ;
  - `resolve(rng: RandomNumberGenerator) -> Dictionary` → `{option: String, tie: bool}`.

- [ ] **Step 1: Write the failing cases.** Les quatre exemples des « Décisions ». En plus :
  - un vote changé compte une seule fois ;
  - `drop` d'un pair retire son vote ;
  - une option inconnue est refusée ;
  - même graine → même tirage.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** → OK. Commit.

### Task 3: Règles d'emplacement et moyenne des positions

**Files:**
- Create:
  - `src/towers/placement_rules.gd` (`class_name PlacementRules`, statique) ;
  - `src/net/democracy/placement_average.gd` (`class_name PlacementAverage`, statique) ;
  - `src/net/democracy/tower_labels.gd` (`class_name TowerLabels`, statique).
- Modify: `src/towers/tower_placer.gd` (`_is_spot_valid` appelle `PlacementRules.is_spot_valid` ; nouvelle méthode publique `occupied_spots() -> Array` et `place_record_at(record: TowerRecord, spot: Vector2) -> bool`, qui pose sans payer), `assets/data/coop.json` et `src/net/coop_rules.gd` (`placement_search_step` = `20`, `placement_search_max` = `600`)
- Test: `tests/unit/towers/placement_rules_check.gd`, `tests/unit/net/placement_average_check.gd`, `tests/unit/net/tower_labels_check.gd`, `tests/unit/net/coop_rules_check.gd`

**Interfaces:**
- Produces:
  - `PlacementRules.is_spot_valid(...)`, la signature des « Décisions » ;
  - `PlacementAverage.mean(points: Array[Vector2]) -> Vector2` ;
  - `PlacementAverage.nearest_valid(target: Vector2, radius: float, is_valid: Callable, step: float, max_distance: float) -> Vector2`, qui renvoie `Vector2.INF` quand rien n'est valable ;
  - `TowerLabels.labels(records: Array[TowerRecord], names: Dictionary) -> Dictionary` (id → « Canon 1 ») ;
  - `TowerLabels.next_label(kind: StringName, records: Array[TowerRecord], extra_of_kind: int, names: Dictionary) -> String`.

- [ ] **Step 1: Write the failing cases.**
  - `placement_rules_check` : les mêmes cas que le comportement actuel de `TowerPlacer`. Un point hors terrain, sur le cristal ou sur une tour est refusé ; un point libre est accepté.
  - `placement_average_check` :
    - la moyenne de `(0,0)` et `(100,0)` vaut `(50,0)` ;
    - `nearest_valid` sur une cible déjà valable rend la cible ;
    - sur une cible occupée, il rend un point à distance ≤ `step` du bord de l'obstacle ;
    - avec trois tours posées l'une après l'autre sur la même cible, on obtient trois points valables qui ne se chevauchent pas ;
    - sans place valable dans `max_distance`, il rend `Vector2.INF`.
  - `tower_labels_check` :
    - canons d'id 4 et 9 + glace d'id 6 → « Canon 1 » (4), « Canon 2 » (9), « Glace 1 » (6) ;
    - `next_label(&"cannon", …, 1, …)` → « Canon 4 ».
  - `coop_rules_check` : les deux nouvelles clés, et un refus si elles sont ≤ 0.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement.** Les noms des types viennent de `TowerStats` (`label`).
- [ ] **Step 4: Run** → OK, puis tous les contrôles : le solo pose ses tours exactement comme avant. Commit.

### Task 4: Votes de la carte du monde et du repos

**Files:**
- Modify: `src/net/coop_host.gd`, `src/net/coop_guest.gd`, `src/game/main.gd`, `src/world/world_map_screen.gd` (mode vote : chez l'hôte et l'invité, un clic sur un lieu atteignable émet `place_voted(index)` sans fermer l'écran ; pastilles de couleur sous chaque lieu), `src/world/rest_screen.gd` (mode vote : les boutons émettent `rest_voted(option)` et l'écran reste ouvert ; pastilles), `src/ui/ready_button.gd` (bouton « Forcer » de l'hôte)
- Test: `tests/unit/net/` (nouveau `coop_vote_check.gd`, hôte + 2 invités en ENet local, horloge et graine injectées)

**Interfaces:**
- Consumes :
  - `SingleVote` (Task 2) ;
  - de 4a : `begin_countdown`, `countdown_expired`, `all_ready`, `seq` de `ReadyBoard`, `map_shown`, et le choix par défaut de chaque écran.
- Produces :
  - `CoopHost.mode_is_democracy() -> bool` ;
  - `_guest_choice(&"vote", [seq: int, option: String])` ;
  - les événements `votes(seq, tally)` et `vote_resolved(kind: String, option: String, tie: bool)` ;
  - `ReadyButton.signal force_pressed`.

- [ ] **Step 1: Write the failing cases** (`coop_vote_check`, Démocrachie, compte à rebours actif) :
  - carte : l'hôte vote A, l'invité 1 vote A, l'invité 2 vote B → à zéro, le lieu A est choisi ; `vote_resolved` arrive chez les deux invités ;
  - 1 contre 1 contre 1 → l'un des trois, le même pour tous ; même graine → même lieu ;
  - personne ne vote → un lieu atteignable ;
  - un vote avec un mauvais `seq` ou une option inconnue → ignoré ;
  - un invité qui part → son vote disparaît de `votes` ;
  - repos : 2 votes `repair` contre 1 `heal` → le cristal est réparé ; quand tout est plein, `continue` est la seule option ;
  - sans compte à rebours : tous « Prêt » → résolution ; « Forcer » de l'hôte → résolution immédiate ;
  - **Dictat pur inchangé** : un clic de l'hôte avance tout de suite.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement.**
  - En Démocrachie, la résolution remplace le choix par défaut de 4a pour ces écrans, avec la même porte d'entrée : `countdown_expired`, `all_ready` ou « Forcer », qui appellent la même fonction.
  - Les écrans gardent leur look ; le mode vote ajoute seulement les pastilles et une ligne « Votez ! » sous le titre.
  - Journal des « Décisions ».
- [ ] **Step 4: Run** → OK, puis tous les contrôles. Commit.

### Task 5: Magasin en Démocrachie

**Files:**
- Modify: `src/world/shop_screen.gd` (mode vote : les propositions du joueur sont marquées sur chaque carte, avec les pastilles et le total des voix ; « Partir » = « Prêt »), `src/net/coop_host.gd`, `src/net/coop_guest.gd` (l'invité a aussi son écran de magasin en Démocrachie : l'hôte envoie `shop_shown(seq, item_ids, repair_cost, repair_hp, crystal_full)` à l'entrée), `src/game/main.gd`
- Test: `tests/unit/net/` (nouveau `coop_shop_vote_check.gd`)

**Interfaces:**
- Consumes : `MajorityVote.resolve` (Task 1), `CoopHost.can_receive`, `give_shop_item` et `RecipientPicker` (4a).
- Produces :
  - `_guest_choice(&"vote", [seq, ballot: Dictionary])` au magasin (article → nombre) ;
  - les événements `shop_shown(...)` et `votes(seq, tally)` (article → `{peer: count}`).

- [ ] **Step 1: Write the failing cases.**
  - 3 joueurs :
    - `item:aimant:2` voulu par l'hôte et l'invité 1 → l'invité 2 (pair 2) reçoit l'aimant ;
    - `item:bottes:1` voulu par un seul joueur → rien ;
    - 2 `repair` contre 1 → 1 réparation.
  - Une cagnotte trop petite pour deux articles qui passent → seul le plus voté est acheté ; à égalité, la graine décide.
  - Un objet d'équipe déjà possédé → sauté.
  - Un bulletin abîmé (valeur non entière, article inconnu, mauvais `seq`) → ignoré.
  - Un invité qui part → son bulletin ne compte plus.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement.** À la résolution, chaque exemplaire passe par `give_shop_item`, ou par la réparation de 4a, qui revérifie tout.
- [ ] **Step 4: Run** → OK, puis tous les contrôles. Commit.

### Task 6: Plan de tours (modèle et réseau)

**Files:**
- Create: `src/net/democracy/tower_plan.gd` (`class_name TowerPlan`, `RefCounted`)
- Modify: `src/towers/tower_reserve.gd` (`to_wire() -> Array`, `static from_wire(data: Array, stats: TowerStats) -> TowerReserve`, `null` si abîmé), `src/net/coop_host.gd` (`plan_open` à l'entrée en préparation, `plan` reçu et gardé par pair, `drop` au départ), `src/net/coop_guest.gd` (reçoit `plan_open`, garde la copie de réserve)
- Test: `tests/unit/net/tower_plan_check.gd`, `tests/unit/towers/` (nouveau `tower_reserve_wire_check.gd`), `tests/unit/net/` (nouveau `coop_plan_check.gd`)

**Interfaces:**
- Produces :
  - `TowerPlan` : `buys`, `ups`, `evolves`, `fuses`, `spots` (« Décisions ») ;
  - `cost(reserve: TowerReserve, cost_factor: float, upgrade_factor: float) -> int`, calculé sur une **copie** de la réserve, dans l'ordre achats puis améliorations ; `-1` si un article est impossible ;
  - `to_wire() -> Array` et `static from_wire(data: Array) -> TowerPlan` (`null` si abîmé) ;
  - `ballot() -> Dictionary` (articles `buy:`, `up:`, `evolve:`, `fuse:` → nombre) ;
  - `CoopHost.plans() -> Dictionary` (pair → `TowerPlan`, hôte compris).

- [ ] **Step 1: Write the failing cases.**
  - `tower_reserve_wire_check` : aller-retour à l'identique (ids, types, niveaux, branches, évolution, légendaire, prix déjà payés) : `price_of_next` et `upgrade_cost` donnent les mêmes valeurs sur la copie. Une entrée abîmée → `null`.
  - `tower_plan_check` :
    - 2 canons achetés avec `cost_factor` 1 → `cost` = prix du 1ᵉʳ + prix du 2ᵉ (le prix monte) ;
    - une amélioration impossible → `-1` ;
    - aller-retour du fil ;
    - `ballot()` d'un plan connu ;
    - `from_wire` refuse les types faux.
  - `coop_plan_check` :
    - en préparation Démocrachie, l'invité reçoit `plan_open` avec une réserve identique à celle de l'hôte ;
    - il envoie un plan → `plans()` le contient ;
    - un 2ᵉ plan le remplace ;
    - un plan au mauvais `seq` → ignoré ;
    - un invité qui part → son plan disparaît ;
    - le Dictat n'envoie jamais `plan_open`.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** → OK, puis tous les contrôles. Commit.

### Task 7: Résolution de la préparation chez l'hôte

**Files:**
- Create: `src/net/democracy/build_resolver.gd` (`class_name BuildResolver`, `RefCounted` : applique les plans à la vraie réserve et au vrai placeur)
- Modify: `src/game/main.gd` (en Démocrachie : `countdown_expired(&"build")`, `all_ready(&"build")` ou « Forcer » → résoudre, puis `_cycle.request_next_wave()` ; la barre d'espace de l'hôte = « Forcer »), `src/net/coop_host.gd` (`plan_resolved`)
- Test: `tests/unit/net/build_resolver_check.gd` (réserve, placeur et état réels, sans réseau), `tests/unit/net/coop_plan_check.gd` (bout à bout)

**Interfaces:**
- Consumes : `MajorityVote` (Task 1), `PlacementAverage`, `TowerLabels`, `TowerPlacer.place_record_at` et `occupied_spots` (Task 3), `TowerPlan` (Task 6).
- Produces : `BuildResolver.resolve(plans: Dictionary, reserve: TowerReserve, placer: TowerPlacer, state: GameState, modifiers: PlayerModifiers, crystal: Crystal, rules: CoopRules, rng: RandomNumberGenerator) -> Dictionary` → `{bought: Array[String], upgraded: Array[String], placed: int, left_in_reserve: int, fusions_refused: int, summary: String}`.

- [ ] **Step 1: Write the failing cases** (`build_resolver_check`, cagnotte 300) :
  - l'exemple de la spec en plans → 1 canon et 1 glace achetés, la cagnotte baisse de leurs deux prix ;
  - « Canon 1 » placé par deux joueurs en `(400,400)` et `(600,400)` → posé en `(500,400)` ;
  - deux tours dont la moyenne tombe au même endroit → la 2ᵉ est posée à la place valable la plus proche, sans chevauchement ;
  - une tour placée par personne → posée près du départ du cristal ;
  - une amélioration voulue par 2 joueurs sur 3 → faite et payée ; voulue par 1 seul → non ;
  - une fusion votée mais des tours trop loin après placement → `fusions_refused == 1`, les deux tours restent ;
  - un plan d'invité qui demande plus que la cagnotte → jamais de cagnotte négative.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement** dans l'ordre de résolution des « Décisions ». Le résumé est en français. Journal `plan_resolved`.
- [ ] **Step 4: Run** → OK, puis tous les contrôles. Commit.

### Task 8: Interface du plan (fantômes, barres, panneau)

**Files:**
- Create: `src/net/democracy/plan_view.gd` (`class_name PlanView`, `Node2D` : fantômes et étiquettes), `src/net/democracy/plan_controller.gd` (`class_name PlanController`, `Node` : clics sur le terrain, achat ou pose ou ramassage dans le plan, budget, envoi du plan)
- Modify:
  - `src/ui/tower_reserve_bar.gd` et la barre d'achat : peuvent être branchées sur une réserve de plan ; les étiquettes s'affichent ;
  - `src/ui/tower_upgrade_panel.gd` : mode plan ; ses boutons ajoutent au plan au lieu d'appliquer ; « Ramasser » retire le fantôme ; évolution et fusion d'après `evolvable_ids` / `fusion_pairs` de `plan_open` ;
  - `src/towers/tower_placer.gd` : `set_planning(on: bool)`, muet quand c'est vrai ;
  - `src/game/main.gd` et `src/net/coop_guest.gd` (l'invité a enfin ses barres de tours en préparation Démocrachie) ;
  - `src/ui/crystal_hud.gd` : « Ton plan : X / Y or ».
- Test: `tests/unit/net/` (nouveau `plan_controller_check.gd`, sans réseau : clics simulés → contenu du plan)

**Interfaces:**
- Consumes : `TowerPlan` et la copie de réserve (Task 6), `TowerLabels` et `PlacementRules` (Task 3).
- Produces :
  - `PlanController.setup(reserve_copy: TowerReserve, budget: int, factors: Dictionary, placement: Callable, labels_names: Dictionary) -> void` ;
  - `signal plan_changed(plan: TowerPlan)`.

- [ ] **Step 1: Write the failing cases** (`plan_controller_check`) :
  - choisir le canon puis cliquer sur un point valable → `buys = {cannon:1}`, fantôme « Canon 3 » à cet endroit, budget diminué du prix ;
  - un 2ᵉ clic au même endroit → refusé (chevauchement) ;
  - un achat au-delà du budget → refusé, le plan ne change pas ;
  - poser « Canon 1 » (tour existante) → `spots` contient « Canon 1 », coût 0 ;
  - améliorer « Canon 1 » branche `fire` → `ups` contient `up:<id>:fire` = 1 ;
  - « Ramasser » sur le fantôme d'un achat → l'achat disparaît du plan, le budget revient ;
  - `plan_changed` est émis à chaque changement.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement.** Le placeur de l'hôte est mis en mode plan à l'entrée en préparation Démocrachie et rendu à la sortie. En Dictat, rien ne change. Lancer une partie Démocrachie à deux navigateurs à la main (`tools/coop_test/run.sh` jusqu'à la préparation) et garder une capture du plan chez l'invité : `production/qa/evidence/coop-etape4b-plan-invite.png`. Regarder la capture.
- [ ] **Step 4: Run** → OK, puis tous les contrôles. Commit.

### Task 9: Test réel dans le navigateur, captures et reprise

**Files:**
- Create: `tools/coop_test/democrachie.js` (scénario `democrachie` de `run.sh`, export de débogage comme `dictat`)
- Modify: `tools/coop_test/run.sh`, `tools/coop_test/README.md`, `production/reprise.md`
- Evidence: `production/qa/evidence/coop-etape4b-*.png`

- [ ] **Step 1: Write the scenario** (hôte + 1 invité, mode Démocrachie, compte à rebours actif) :
  1. Vague 1 jouée ; carte en mode choix ; l'hôte et l'invité votent pour **deux lieux différents** → `vote_resolved kind=map … tie=true`, le même lieu sur les deux écrans. Capturer les pastilles chez l'invité.
  2. Préparation :
     - l'hôte prévoit 1 canon posé en un point P ; l'invité prévoit 1 canon posé en un point Q ;
     - à zéro, `plan_resolved bought=1 placed=` : **un seul** canon acheté, puisque 2 voix sur 2 font la majorité, posé au milieu de P et Q.
     - Capturer le plan de l'invité (fantôme « Canon 1 ») et le résultat sur les deux écrans.
  3. Sortie `DEMOCRACHIE OK` (code 0) ou `DEMOCRACHIE FAIL: <étape>` (code 1).
- [ ] **Step 2: Run** `tools/coop_test/run.sh democrachie` → OK. Relancer `dictat`, `between_waves`, `wave_together` et `three_browsers` → OK.
- [ ] **Step 3: Look** at every capture.
- [ ] **Step 4: Update** `production/reprise.md` (paragraphe « Étape 4b construite », ce qui reste : PR de l'étape 4, test itch.io avec un ami, étape 5) et le README. Commit.
