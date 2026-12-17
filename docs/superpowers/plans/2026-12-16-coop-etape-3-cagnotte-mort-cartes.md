# Coop étape 3 — Cagnotte, mort qui coûte, cartes et trésors par joueur : Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** En coop, l'or forme une **cagnotte d'équipe** ; un héros mort revient tout de suite au cristal mais **la cagnotte paie, puis le cristal saigne** ; après chaque vague **chacun choisit sa carte** parmi 3 sur son écran (relance payée par la cagnotte), **chacun reçoit son objet** au trésor, le repos soigne tous les héros, et l'invité **gagne ses cristaux** dans sa propre sauvegarde, comme en solo.

**Architecture:** L'hôte reste seul juge : il tire au sort l'offre de **chaque** joueur (un `CardPool` et un `ItemPool` par invité, construits avec les modificateurs et la toile de cet invité), attend les choix de tous dans un `ChoiceRound`, puis applique chaque carte : la part « héros » au héros du joueur, la part « équipe » (tours, cristal, or) aux modificateurs d'équipe de l'hôte, que lisent les tours et le cristal. L'invité affiche les mêmes écrans de choix que le solo, envoie son choix par un RPC générique `_guest_choice(kind, payload)` et n'applique une carte à son héros local qu'à la confirmation de l'hôte.

**Tech Stack:** Godot 4.7.2 / GDScript typé ; RPC de `SceneMultiplayer` sur `WebRTCMultiplayerPeer` ; contrôles `extends SceneTree` + ENet en local ; Playwright (Chromium) pour le vrai test.

**Spec:** `docs/superpowers/specs/2026-12-12-coop-design.md` (§4.3 cagnotte et mort, §4.4 « Commun aux deux modes », §4.6 progression personnelle, §5.3 étape 3). Suite de `docs/superpowers/plans/2026-12-14-coop-etape-2b-competences-et-effets.md` (lire ses « Décisions » : profil de l'invité, `_guest_cast`, canal `_fx`, `CoopNetBase`).

## Global Constraints

- 2 à 3 joueurs ; l'hôte = pair 1 fait autorité sur tout ce qui change la partie (or, PV, morts, cartes, objets, tirages au sort).
- Le **solo ne change pas** : mêmes écrans, mêmes règles, la mort du héros fait toujours perdre ; tous les contrôles de `tests/unit/` passent (sauf `fusion_rules_check`, `ult_boost_check`, `tower_reserve_check`, cassés avant la coop) et `--quit-after 300` sans erreur.
- Anti-objectifs : des écrans différents d'un joueur à l'autre (même cagnotte partout) ; **un joueur qui bloque l'équipe indéfiniment entre deux vagues**.
- Règles du projet : données JSON validées, interface en code, pas d'autoload, `##` sur l'API publique, typage statique, textes en français, aucun `.uid`/`.import`/`.godot` commité. Après un nouveau `class_name` : `godot --headless --path . --import`, puis `git checkout .godot/global_script_class_cache.cfg` avant de commiter.
- Les nouveaux RPC sont déclarés **une seule fois** dans `src/net/coop_net_base.gd` (méthodes finales qui transfèrent à des crochets `_on_*`), jamais redéfinis dans `CoopHost`/`CoopGuest`.
- Les chiffres de la coop sont en données (`assets/data/coop.json`), jamais dans le code.

## Décisions prises pour ce plan

- **La cagnotte existe déjà** : seul l'hôte a un `GameState.gold`, que l'instantané recopie chez l'invité ; tout l'or ramassé par n'importe quel héros y va. L'étape 3 la **nomme** : en coop, le mot « OR » de la ligne d'état du HUD devient « CAGNOTTE » (hôte et invités).
- **Prix du retour** (§4.3) : chaque mort de la partie (toute l'équipe, hôte compris) avance d'un cran dans `respawn_cost_fractions` = `[0.20, 0.35, 0.50]` (le dernier se répète) ; prix = `max(respawn_min_gold, round(cagnotte × fraction))` avec `respawn_min_gold` = `15`. La cagnotte paie ce qu'elle peut ; le reste est payé par le cristal à `crystal_hp_per_gold` = `0.5` PV par or manquant. Ce paiement **ignore** la réduction de dégâts du cristal (`Crystal.pay_hp`, nouveau). Le cristal à 0 PV → défaite habituelle. Chiffres provisoires, à régler avec `tools/balance/` quand C3 reprendra.
- **Retour** : au cristal, 50 % des PV (déjà fait en 2a), **compétences en recharge** : `AbilityCaster.start_all_cooldowns()` (nouveau) sur le caster du héros chez l'hôte et sur le caster local de l'invité à `hero_respawned`. Tous les écrans affichent « Pseudo revient : −N or » (et « −M PV cristal » s'il y en a).
- **Effets d'équipe** (§4.6 « s'additionnent ») : chaque type d'effet de carte ou d'objet est classé dans `coop.json` → `team_effect_types` (liste) ; tout type absent est un effet « héros ». Quand un invité prend une carte ou un objet, l'hôte : (1) `take`/`take_item` sur les modificateurs du héros de l'invité (les compteurs de cartes et les effets héros vivent là) ; (2) applique les seuls effets d'équipe aux modificateurs de l'hôte (`PlayerModifiers.apply_effects`, nouveau, sans pile ni liste de cartes prises). Les tours, le cristal et l'économie lisent toujours `_modifiers` de l'hôte. Un contrôle refuse tout type d'effet présent dans `cards.json`/`items.json` qui n'est **ni** dans `team_effect_types` **ni** dans `hero_effect_types` (l'autre liste de `coop.json`) : un nouvel effet ne peut pas être oublié.
- **`damage_bonus`** (lu par les héros **et** les tours via `damage_multiplier`) est classé **héros** : la carte d'un invité augmente ses dégâts, pas ceux des tours. Coût si faux : un invité qui prend ces cartes renforce moins l'équipe que l'hôte.
- **Bastion de l'invité** (report de 2b) : son `crystal_max_hp_factor` multiplie aussi le cristal, appliqué une fois avec son profil.
- **Cartes** (§4.4) : à `CARD_CHOICE`, l'hôte tire l'offre de chaque invité prêt avec son `CardPool` (construit à la réception du profil : cartes débloquées et bonus d'offre recalculés par la `SkillWeb` de l'hôte, `is_ability_unlocked` = le caster du héros de l'invité) ; la carte « Nouvelle compétence » entre dans l'offre de l'invité comme chez l'hôte et **remplace le déblocage automatique de 2b** (`_unlock_guest_abilities` et `AbilityCaster.unlock_due` disparaissent). Les « Plans » et cartes de tours se vérifient contre les tours débloquées de l'**équipe** (modificateurs de l'hôte). Relance : n'importe quel joueur, payée par la cagnotte, refusée si elle ne suffit pas.
- **Attente** : un `ChoiceRound` liste les pairs dont on attend le choix (hôte compris). La phase suivante démarre quand il est vide. Un invité qui part en est retiré. Pour ne bloquer personne avant l'étape 4 (compte à rebours, « Prêt »), un choix non fait après `choice_timeout_seconds` = `60` est tranché par l'hôte : **première carte / premier objet de l'offre**. Pendant l'attente, l'hôte voit « En attente de : Pseudo, Pseudo » ; un invité qui a choisi voit « En attente des autres joueurs… ».
- **Trésor** (§4.4) : chaque joueur reçoit sa propre offre (son `ItemPool`, ses emplacements `treasure_slots` + son Fouineur), avec le même tirage de « Plans » que le solo ; un plan pris débloque la tour pour l'équipe (prendre un plan déjà débloqué ne fait rien). Plus aucun objet pour un joueur → l'or de repli va à la cagnotte, une fois par joueur.
- **Repos** : l'hôte choisit (l'étape 4 apportera le vote) ; « Soigner » soigne **chaque** héros de `rest_hero_heal_fraction` × **ses** PV max. **Magasin et carte du monde** : l'hôte décide seul, les objets achetés vont à **son** héros (l'étape 4 apportera « à qui va chaque objet » et les votes). L'invité voit « L'hôte choisit la suite… » pendant `MAP` et `PLACE` hors trésor.
- **Progression de l'invité** (§4.6) : à chaque vague gagnée, l'hôte envoie `wave_won(wave, crystal_ratio)` ; l'invité calcule ses cristaux avec **sa** `SkillWeb` (`crystals_for_wave`), les ajoute à **sa** sauvegarde, l'enregistre, montre « +N cristaux » et la barre de niveau comme en solo. Son écran de fin montre le total de la partie et la barre de niveau (`DeathScreen.open` du solo au lieu de `open_guest`).
- **Protocole** (nouveaux) : RPC `_guest_choice(kind: StringName, payload: Array)` (`any_peer`, `reliable`), sortes `card` `[card_id]`, `reroll` `[]`, `treasure_item` `[item_id]`, `treasure_plan` `[card_id]`. Événements fiables de l'hôte : `cards_offered(card_ids: Array, reroll_cost: int, can_reroll: bool)`, `card_taken(peer_id, card_id)`, `treasure_offered(item_ids: Array, plan_id: String)` (`""` = pas de plan), `item_taken(peer_id, item_id)`, `waiting(pending_peer_ids: Array)`, `respawn_paid(peer_id, gold: int, crystal_hp: float)`, `wave_won(wave: int, crystal_ratio: float)`. Les cartes voyagent par **id** ; « Nouvelle compétence » garde l'id `UNLOCK_CARD_PREFIX + slot`.
- Journal pour le test navigateur : l'hôte écrit `[coop] choice peer=%d kind=%s ok=%s` et `[coop] respawn peer=%d gold=%d crystal_hp=%.1f` ; l'invité écrit `[coop] crystals +%d`.

## Review Focus

1. **Invité qui part pendant un choix** (cartes ou trésor) : il sort de l'attente, la partie continue pour les autres. → Task 2 (`choice_round_check`) et Task 4 (`coop_choice_check`).
2. **Choix truqué ou en double** : un `card_id` absent de **son** offre, un deuxième choix, un choix arrivé hors phase ou après la fin de l'attente → ignoré, rien n'est appliqué deux fois. → Task 4.
3. **Relance en boucle avec une cagnotte presque vide** : chaque relance coûte, aucune ne fait passer la cagnotte sous 0, l'offre affichée est la dernière tirée. → Task 4.
4. **Deux morts dans la même image, cristal presque vide** : chaque mort paie dans l'ordre, la défaite n'arrive qu'une fois, aucun héros ne revient après la défaite. → Task 3.
5. **Carte d'invité qui touche les tours** (plan, réduction du coût des tours, portée) : la tour et le prix changent pour toute l'équipe ; une carte héros de l'invité ne change rien au héros de l'hôte. → Task 5.

---

### Task 1: Règles de la coop en données

**Files:**
- Create: `assets/data/coop.json`, `src/net/coop_rules.gd`, `src/net/respawn_cost.gd`
- Test: `tests/unit/net/coop_rules_check.gd`, `tests/unit/net/respawn_cost_check.gd`

**Interfaces:**
- Produces: `CoopRules.load_from(path: String) -> CoopRules` (`null` + `push_error` si invalide) avec `respawn_cost_fractions: PackedFloat32Array`, `respawn_min_gold: int`, `crystal_hp_per_gold: float`, `choice_timeout_seconds: float`, `team_effect_types: PackedStringArray`, `hero_effect_types: PackedStringArray`, `is_team_effect(type: String) -> bool` ; `RespawnCost.price(death_index: int, pot: int, rules: CoopRules) -> int` (`death_index` à partir de 0) et `RespawnCost.split(price: int, pot: int, rules: CoopRules) -> Dictionary` → `{"gold": int, "crystal_hp": float}`.

- [ ] **Step 1: Write the failing cases.** `respawn_cost_check` : cagnotte 200 → prix 40, 70, 100, 100 pour les morts 0, 1, 2, 3 ; cagnotte 20, mort 0 → 15 (minimum) ; `split(15, 10)` → `{gold: 10, crystal_hp: 2.5}` ; `split(40, 200)` → `{gold: 40, crystal_hp: 0.0}` ; cagnotte 0 → `{gold: 0, crystal_hp: 7.5}`. `coop_rules_check` : le vrai `coop.json` se charge ; fraction négative, `crystal_hp_per_gold` ≤ 0, liste de fractions vide, type présent dans les deux listes → refusé ; **chaque** type d'effet de `cards.json` et `items.json` est dans exactement une des deux listes.
- [ ] **Step 2: Run** les deux contrôles → FAIL (classes absentes).
- [ ] **Step 3: Implement.** `coop.json` avec les valeurs des « Décisions » ; les deux listes de types sont remplies en lisant qui lit chaque effet dans `PlayerModifiers` (effet lu seulement par tours, cristal, économie, magasin, trésor ou réserve = équipe ; `heal_crystal`, `free_tower`, `unlock_tower` = équipe ; `damage_bonus` = héros).
- [ ] **Step 4: Run** → OK, puis tous les contrôles.
- [ ] **Step 5: Commit** `feat: règles de la coop en données (prix du retour, effets d'équipe)`.

### Task 2: Attendre le choix de chacun

**Files:**
- Create: `src/net/choice_round.gd`
- Test: `tests/unit/net/choice_round_check.gd`

**Interfaces:**
- Produces: `ChoiceRound` (`RefCounted`) : `begin(peers: Array[int], offers: Dictionary) -> void` (`offers` : pair → `Array` d'ids proposés), `offer_of(peer: int) -> Array`, `set_offer(peer: int, ids: Array) -> void` (relance), `resolve(peer: int, id: String) -> bool` (vrai seulement si le pair est attendu et `id` est dans **son** offre), `drop(peer: int) -> void`, `pending() -> Array[int]` (triés), `is_done() -> bool`, `expire() -> Dictionary` (pair encore attendu → premier id de son offre, puis le tour est fini), `signal done`.

- [ ] **Step 1: Write the failing cases** : 3 pairs → `pending() == [1, 2, 3]` ; `resolve(2, "x")` avec `"x"` hors de l'offre de 2 → faux, toujours attendu ; bon id → vrai puis un 2ᵉ `resolve(2, …)` → faux ; `drop(3)` puis `resolve(1, …)` → `done` émis une seule fois ; `expire()` avec 1 et 3 attendus → `{1: offre[0], 3: offre[0]}` et `is_done()` ; un pair à l'offre vide est résolu par `expire()` avec `""` ; `set_offer` remplace ce que `resolve` accepte ; `begin([], {})` → `done` émis tout de suite.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → OK, puis tous les contrôles.
- [ ] **Step 5: Commit** `feat: attente des choix de chaque joueur (coop 3)`.

### Task 3: Mort qui coûte

**Files:**
- Modify: `src/net/coop_host.gd` (`_respawn` paie, compteur de morts, `respawn_paid`, journal), `src/net/coop_guest.gd` (`hero_respawned` → recharges ; `respawn_paid` → bandeau), `src/crystal/crystal.gd` (`pay_hp`), `src/abilities/ability_caster.gd` (`start_all_cooldowns`), `src/game/main.gd` (charge `CoopRules`, la passe à `CoopHost.setup` sous la clé `"rules"`, bandeau chez l'hôte, mot « CAGNOTTE »), le HUD qui écrit la ligne « … · OR … · … »
- Test: `tests/unit/net/coop_host_check.gd`, `tests/unit/abilities/ability_caster_remote_check.gd`, `tests/unit/crystal/` (contrôle existant du cristal, sinon `crystal_pay_check.gd`)

**Interfaces:**
- Consumes: `CoopRules`, `RespawnCost` (Task 1).
- Produces: `Crystal.pay_hp(amount: float) -> void` (sans facteur de dégâts ; à 0 → `destroyed` comme `take_damage`) ; `AbilityCaster.start_all_cooldowns() -> void` (chaque emplacement débloqué repart à sa recharge pleine, `cooldowns_changed` émis) ; `CoopHost.deaths() -> int` ; `CrystalHud.set_pot_label(coop: bool)` (ou le nom de la méthode du HUD qui écrit la ligne d'état).

- [ ] **Step 1: Write the failing cases** : cagnotte 200, un invité meurt → cagnotte 160, cristal inchangé, événement `respawn_paid(2, 40, 0.0)`, ses recharges pleines ; 2ᵉ mort (hôte) → −56 sur 160 ; cagnotte 4 et cristal à 3 PV → cagnotte 0, cristal détruit **une** fois (`destroyed` compté), aucun `hero_respawned` après ; deux héros tués dans la même image avec cristal à 6 PV et cagnotte 0 → le premier paie 7,5 → défaite, le second ne revient pas ; `pay_hp` ignore `set_damage_factor(0.5)` ; `start_all_cooldowns` laisse un emplacement verrouillé à 0.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement** (le paiement se fait dans `_respawn` avant `revive` ; rien n'est payé si la partie est finie). **Step 4: Run** → OK, puis tous les contrôles et `--quit-after 300` en solo.
- [ ] **Step 5: Commit** `feat: la mort coûte à l'équipe — la cagnotte paie, puis le cristal saigne (coop 3)`.

### Task 4: Une carte par joueur

**Files:**
- Modify: `src/net/coop_net_base.gd` (RPC `_guest_choice` + crochet ; `send_choice(kind, payload)`), `src/net/coop_host.gd` (pools des invités, offres, validation, relance, attente, délai), `src/net/coop_guest.gd` (ouvre l'écran de cartes, envoie le choix, applique `card_taken`), `src/game/main.gd` (le choix de l'hôte passe par le `ChoiceRound` ; `_end_card_choice` quand il est fini ; suppression de `_unlock_guest_abilities`), `src/abilities/ability_caster.gd` (suppression de `unlock_due`), `src/cards/card_catalog.gd` (`get_card`), `src/net/guest_banner.gd` (textes d'attente)
- Test: `tests/unit/net/coop_choice_check.gd` (nouveau), `tests/unit/net/coop_cast_check.gd` (le cas de déblocage automatique devient : la carte « Nouvelle compétence » est dans l'offre de l'invité après la vague 2)

**Interfaces:**
- Consumes: `ChoiceRound` (Task 2), `CoopRules.choice_timeout_seconds` (Task 1), `main.apply_guest_card(hero: Hero, card: CardDef)` (Task 5 l'enrichit ; ici elle fait `take` sur les modificateurs du héros, ou `unlock` du caster pour « Nouvelle compétence »).
- Produces: `CardCatalog.get_card(id: String) -> CardDef` (`null` si inconnu) ; `CoopHost.begin_card_round(host_offer: Array[CardDef]) -> void`, `CoopHost.host_chose(card_id: String) -> void`, `signal card_round_done` ; `CoopGuest.set_card_screen(screen: CardChoiceScreen, catalog: CardCatalog)`.

- [ ] **Step 1: Write the failing cases** : à `CARD_CHOICE`, l'invité reçoit `cards_offered` avec 3 ids tirés de **son** pool (cartes de sa spécialisation) ; il choisit l'id 2 → `card_taken(2, id)`, carte appliquée au héros de l'invité **seulement** ; un id hors de son offre, un 2ᵉ choix, un choix en `BUILD` → ignorés (`ok=false` au journal) ; relance avec cagnotte 30 et coût 25 → cagnotte 5, nouvelle offre ; relance suivante → refusée, cagnotte 5 ; l'hôte a choisi, l'invité non → phase toujours `CARD_CHOICE`, `waiting([2])` envoyé ; l'invité se déconnecte → `MAP` ; délai écoulé (horloge injectée) → première carte de l'offre appliquée, `MAP` ; après la vague 2, l'offre de l'invité contient `UNLOCK_CARD_PREFIX + "a"` et la prendre débloque A chez l'hôte et chez l'invité.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → OK, puis tous les contrôles et `--quit-after 300` en solo.
- [ ] **Step 5: Commit** `feat: chaque joueur choisit sa carte (coop 3)`.

### Task 5: Effets d'équipe et héros des invités

**Files:**
- Modify: `src/cards/player_modifiers.gd` (`apply_effects`), `src/game/main.gd` (`apply_guest_card`, `apply_guest_item` ; branchements du héros de l'invité : `hero_heal_requested`, survie — PV max et régénération —, seconde chance, soin par vague ; Bastion de l'invité), `src/net/coop_host.gd` (facteur de cristal du profil)
- Test: `tests/unit/net/coop_team_effects_check.gd` (nouveau), `tests/unit/net/coop_host_check.gd`

**Interfaces:**
- Consumes: `CoopRules.is_team_effect` (Task 1), `apply_guest_card` (appelée par la Task 4).
- Produces: `PlayerModifiers.apply_effects(effects: Array[Dictionary]) -> void` (applique, émet `changed` une fois, sans pile) ; `main.apply_guest_card(hero: Hero, card: CardDef) -> void`, `main.apply_guest_item(hero: Hero, item: ItemDef) -> void`.

- [ ] **Step 1: Write the failing cases** : un invité prend une carte de coût des tours → `tower_cost(100)` de l'hôte baisse ; un plan → la tour est débloquée pour l'équipe ; une carte de vitesse → la vitesse du héros de l'invité monte, celle du héros de l'hôte non ; une carte `hero_max_hp_bonus` → PV max du héros de l'invité +bonus ; `heal_crystal` d'un invité soigne le cristal ; `damage_bonus` d'un invité ne change pas `damage_multiplier()` de l'hôte ; profil Bastion de l'invité → PV max du cristal × son facteur, une seule fois.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → OK, puis tous les contrôles et `--quit-after 300` en solo.
- [ ] **Step 5: Commit** `feat: les cartes des invités renforcent l'équipe (coop 3)`.

### Task 6: Trésor pour chacun, repos pour tous

**Files:**
- Modify: `src/game/main.gd` (`_open_treasure` en coop : une offre par joueur, attente, or de repli par joueur ; `_on_rest_hero_chosen` soigne tous les héros ; achats du magasin → héros de l'hôte), `src/net/coop_host.gd` (pools d'objets des invités, `treasure_offered`, validation `treasure_item`/`treasure_plan`, `item_taken`), `src/net/coop_guest.gd` (ouvre l'écran du trésor, applique `item_taken` ; bandeau « L'hôte choisit la suite… » pendant `MAP`/`PLACE` hors trésor), `src/net/guest_banner.gd`
- Test: `tests/unit/net/coop_choice_check.gd`

**Interfaces:**
- Consumes: `ChoiceRound`, `apply_guest_item`, `apply_guest_card` (plans).
- Produces: `CoopHost.begin_treasure_round(host_offer: Array) -> void` (ids d'objets, plus l'id du plan éventuel), `signal treasure_round_done` ; `CoopGuest.set_treasure_screen(screen: TreasureScreen, items: ItemCatalog, cards: CardCatalog)`.

- [ ] **Step 1: Write the failing cases** : au trésor, l'invité reçoit des ids de **son** pool ; il prend l'objet → `item_taken(2, id)`, objet sur son héros seulement ; un id hors offre → ignoré ; un plan pris par l'invité → tour débloquée pour l'équipe ; offre vide pour l'invité → cagnotte + `treasure_fallback_gold` une fois ; la phase passe à `BUILD` quand tout le monde a choisi (ou délai, ou départ) ; repos « Soigner » → chaque héros soigné de `rest_hero_heal_fraction` × ses PV max ; achat au magasin → objet sur le héros de l'hôte.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → OK, puis tous les contrôles et `--quit-after 300` en solo.
- [ ] **Step 5: Commit** `feat: trésor pour chacun et repos pour toute l'équipe (coop 3)`.

### Task 7: Les cristaux de l'invité

**Files:**
- Modify: `src/net/coop_host.gd` (`wave_won` envoyé à la vague gagnée), `src/net/coop_guest.gd` (`signal wave_won_received(wave: int, crystal_ratio: float)`), `src/game/main.gd` (chez l'invité : cristaux, sauvegarde, bandeau « +N cristaux », barre de niveau, total pour l'écran de fin ; `_on_guest_run_ended` ouvre `DeathScreen.open` avec le total et la barre)
- Test: `tests/unit/net/coop_guest_check.gd`, `tests/unit/net/coop_host_check.gd`

**Interfaces:**
- Consumes: `SkillWeb.crystals_for_wave`, `SaveProgress.add_crystals`, `HeroLevelBar` (déjà utilisés par `_on_wave_won` du solo).
- Produces: `main.guest_crystals_this_game() -> int`.

- [ ] **Step 1: Write the failing cases** : l'hôte gagne la vague 3 avec cristal à 80/100 → l'invité reçoit `wave_won(3, 0.8)` une fois ; l'invité ajoute `crystals_for_wave(3, 0.8)` cristaux à **sa** spécialisation dans une sauvegarde de test (chemin injecté, jamais la vraie) ; deux vagues → total = somme ; un `wave_won` reçu deux fois pour la même vague → compté une fois ; une vague perdue → rien.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement** (même ordre que le solo : cristaux, sauvegarde, bandeau avant l'écran de cartes). **Step 4: Run** → OK, puis tous les contrôles et `--quit-after 300` en solo.
- [ ] **Step 5: Commit** `feat: l'invité gagne ses cristaux dans sa sauvegarde (coop 3)`.

### Task 8: Test réel à plusieurs navigateurs

**Files:**
- Create: `tools/coop_test/between_waves.js`, `production/qa/evidence/coop-etape3-*.png`
- Modify: `tools/coop_test/run.sh` (scénario `between_waves`), `tools/coop_test/README.md`

- [ ] **Step 1:** Scénario `between_waves` (hôte + 1 invité) : finir la vague 1 comme `wave_together` ; l'invité voit sa propre offre de cartes et en prend une → journal de l'hôte `[coop] choice peer=2 kind=card ok=true` ; l'hôte a choisi avant l'invité → bandeau « En attente de » visible chez l'hôte ; l'invité relance une fois → la cagnotte baisse sur les deux écrans (même valeur) ; trésor si la carte en propose un (sinon accepter son absence et le dire au README) ; pendant la vague 2, tuer le héros de l'invité (laisser les ennemis le toucher, ou un raccourci de débogage existant) → `[coop] respawn peer=2 gold=…` et bandeau « revient » sur les deux écrans ; l'invité écrit `[coop] crystals +N` après la vague 1.
- [ ] **Step 2:** Captures gardées (échelle 2) : offre de cartes de l'invité, attente chez l'hôte, bandeau de retour payé, « +N cristaux » chez l'invité, « CAGNOTTE » sur les deux HUD. Regarder chaque capture et dire ce qu'elle montre.
- [ ] **Step 3: Run** `tools/coop_test/run.sh between_waves` → `BETWEEN WAVES OK` ; `tools/coop_test/run.sh wave_together` → `WAVE TOGETHER OK` ; `tools/coop_test/run.sh` → `THREE_BROWSERS OK`. Les captures des étapes 1, 2a et 2b ne sont pas réécrites.
- [ ] **Step 4: Commit** `test: cagnotte, mort qui coûte et cartes par joueur testées dans le navigateur (captures)`.
