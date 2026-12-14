# Coop étape 2b — Compétences, progression et effets chez tous : Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** En coop, chaque invité joue son héros comme en solo — sa sauvegarde (toile) s'applique, ses compétences clic droit / A / E / R partent au clic — et tous les écrans montrent les mêmes effets : compétences, tours, chiffres de dégâts, morts d'ennemis, cible désignée, pseudo et couleur au-dessus de chaque héros.

**Architecture:** L'hôte reste seul juge (dégâts, PV, recharges). L'invité **prédit** sa compétence (recharge affichée tout de suite, roulade jouée tout de suite) et envoie « je lance tel emplacement vers tel point » ; l'hôte la lance avec un `AbilityCaster` propre au héros de l'invité. Les effets visuels voyagent dans un canal **non fiable** (`_fx`, 20 fois par seconde, comme l'instantané) : l'invité recrée les **mêmes classes d'effets** que le solo, mais branchées sur un parent d'ennemis vide, donc sans aucun dégât possible. Les tours dessinées sur leur propre toile (éclair, cône de flammes…) exposent un petit « état visuel » que la vue de tour de l'invité rejoue avec une instance du même comportement.

**Tech Stack:** Godot 4.7.2 / GDScript typé ; RPC de `SceneMultiplayer` sur `WebRTCMultiplayerPeer` ; contrôles `extends SceneTree` + ENet en local ; Playwright (Chromium) pour le vrai test.

**Spec:** `docs/superpowers/specs/2026-12-12-coop-design.md` (§4.2 pendant une vague, §4.6 progression personnelle, §5.2 architecture). Suite de `docs/superpowers/plans/2026-12-12-coop-etape-2a-vague-a-plusieurs.md` (lire ses « Décisions » : format d'instantané, événements, `CoopNetBase`).

## Global Constraints

- 2 à 3 joueurs ; l'hôte = pair 1 fait autorité sur tout ce qui change la partie (dégâts, PV, or, morts, recharges, tirages au sort).
- Le **solo ne change pas** : mêmes écrans, mêmes règles, tous les contrôles de `tests/unit/` passent (sauf `fusion_rules_check`, `ult_boost_check`, `tower_reserve_check`, cassés avant la coop) et `--quit-after 300` sans erreur.
- Anti-objectif : son propre héros ne saccade jamais ; **une compétence part au clic** sur son écran ; mêmes ennemis, mêmes effets sur tous les écrans.
- Règles du projet : données JSON validées, interface en code, pas d'autoload, `##` sur l'API publique, typage statique, textes en français, aucun `.uid`/`.import`/`.godot` commité. Après un nouveau `class_name` : `godot --headless --path . --import`, puis `git checkout .godot/global_script_class_cache.cfg` avant de commiter.
- Les nouveaux RPC sont déclarés **une seule fois** dans `src/net/coop_net_base.gd` (méthodes finales qui transfèrent à des crochets `_on_*`), jamais redéfinis dans `CoopHost`/`CoopGuest`.

## Décisions prises pour ce plan

- **Pas d'objets 1/2** : le jeu n'a aucun objet actif ni touche 1/2 ; les objets sont passifs (magasin, trésor) et arrivent par joueur à l'étape 3. Le §4.2 du design est corrigé dans la Task 1.
- **Sauvegarde de l'invité = comme en solo** (réponse de l'utilisateur : « pas de différence avec l'hôte, il commence avec la sauvegarde de son héros comme en solo ») : au lancement, l'invité envoie sa progression pour sa spécialisation (`SaveProgress.HeroProgress` en dictionnaire) ; l'hôte recalcule avec **sa** `SkillWeb` (pas de confiance aveugle) et applique au héros de l'invité `effects_for` (modificateurs), puis **additionne** `crystal_max_hp_bonus` et `starting_gold_bonus` (§4.6 : les effets communs s'additionnent). L'invité applique les mêmes effets à son héros local (vitesse identique des deux côtés, sinon l'hôte refuserait ses positions). Gains de cristaux et cartes de l'invité : étape 3.
- **Déblocage de A/E/R chez l'invité** : comme pour l'hôte, après les vagues `unlock_after_waves` (2, 4, 6) ; l'hôte reçoit la carte « Nouvelle compétence », l'invité — qui n'a pas encore de cartes — reçoit le déblocage **automatiquement** à ce même moment (événement `ability_unlocked(peer_id, slot)`), jusqu'à ce que l'étape 3 lui donne la vraie carte. *À valider par l'utilisateur à la relecture du plan.*
- **Compétence de l'invité** : touche → si sa recharge locale est prête, l'invité démarre la recharge sur son écran, joue la roulade tout de suite pour les compétences de roulade (`dash_*`), et appelle `_guest_cast(slot: StringName, aim: Vector2)`. L'hôte vérifie (emplacement débloqué, recharge prête à 0,15 s près), met `RemoteHeroInput.aim = aim`, lance via le caster du héros de l'invité ; sinon il renvoie `cast_rejected(slot, cooldown_left)` et l'invité corrige sa recharge.
- **Roulade d'un héros distant** : sur l'hôte, `Hero.dash()` d'un héros qui ne se déplace pas tout seul (`input().moves_hero() == false`) met l'état « roulade » et l'invulnérabilité sans le déplacer ; tant qu'il roule, `CoopHost` accepte des pas jusqu'à la vitesse de roulade × 1,5.
- **Compétences « sur l'écran »** (`hunter_eye`, `tidal_wave`) : le rectangle visé est centré sur **le héros qui lance**, de la taille de l'écran de l'hôte (`AbilityCaster.set_view_rect_provider(provider: Callable)`, par défaut la caméra comme aujourd'hui). Secousse et arrêt sur image : seulement pour le héros local de l'écran.
- **Canal des effets** : RPC `_fx(batch: Array)` (`authority`, `unreliable_ordered`), envoyé avec chaque instantané, aux pairs prêts seulement. `batch` = liste de `[kind: StringName, args: Array]` ; un invité ignore un lot daté de plus de 500 ms (onglet revenu d'arrière-plan). Sortes : `fx_spawn(fx_id, class_key, x, y, params…)`, `fx_end(fx_id, x, y)`, `hit(enemy_id, amount, source, crit)` (cumulé par ennemi et par source dans le lot, au plus 64 entrées), `enemy_died(enemy_id, x, y, type_id, heavy, facing)`, `coin_picked(x, y, amount)`, `tower_fx(tower_id, state: Array)`.
- **Effets recréés chez l'invité** : `Fireball`, `PiercingArrow`, `WaterWave`, `Meteor`, `GroundZone`, `PopBurst`, `MortarShell`, `SteamCloud`, `LavaPool`, `Crater`, la ligne de rebond de glace, les `TelegraphZone` cyan (amies). L'hôte les repère en écoutant `Bullets`, `Hazards` et les enfants directs de `Main` (`child_entered_tree`), filtrés par classe. Chaque classe gagne `fx_params() -> Array` et `static func spawn_visual(parent: Node, params: Array) -> Node2D` dans un registre `src/net/fx_codec.gd` ; l'invité les crée sous son parent `Bullets` avec **un parent d'ennemis vide** (aucun dégât, aucune pièce, aucun signal branché). Les projectiles qui s'arrêtent sur un ennemi (`Fireball`, `PiercingArrow`) se terminent sur `fx_end`.
- **Tours dessinées sur leur toile** : `TowerBehaviour` gagne `func visual_state() -> Array` (défaut `[]`) et `func apply_visual_state(state: Array) -> void` (défaut : rien), implémentés par `chain_lightning`, `storm`, `flame_cone`, `eruption`, `thermal_shock`, `vortex`, `shooter` (les auras `frost_aura`, `amplifier`, `network_core` se dessinent sans état). L'hôte envoie `tower_fx` quand l'état d'une tour change. `TowerView` crée une instance du même comportement (`TowerBehaviour.create(def.behaviour)`) en mode visuel et appelle son `draw`. Les liens entre tours : événement fiable `links_set(pairs: Array)` (paires d'ids de tours).
- **Désignation** : clic gauche de l'invité sur une vue d'ennemi → `_guest_designate(enemy_id: int)` (`any_peer`, `reliable`) → `TargetDesignator.designate(enemy: Enemy)` (nouveau) ; la **dernière désignation l'emporte**, hôte compris. L'instantané porte le bit « désigné » (16) ; `EnemyView` dessine le même anneau pulsé que `TargetDesignator`.
- **Pseudo et couleur** : couleurs d'équipe en données (`assets/data/net.json`, clé `team_colors`, 3 couleurs `#rrggbb`, dans l'ordre des pairs triés) ; un `NameTag` (pseudo + petite barre de PV) au-dessus de chaque héros **sauf le sien** : sur l'hôte au-dessus des héros des invités, chez l'invité dans `HeroView`.
- **Reports de 2a** : interpolation sur l'horloge `t` de l'hôte (décalage = minimum glissant de `reçu − t` sur 2 s) ; héros local de l'invité à 0 PV → animation de mort, entrées et tirs bloqués jusqu'à `hero_respawned` ; tirs attribués par propriétaire (`HeroBullet.owner_peer`) au lieu de la distance de 24 px ; gardes `null` sur le roster dans `kamikaze_behaviour.gd` et `gold_field.gd` ; commentaires « hero » → « heroes ».
- Journal pour le test navigateur : la ligne `[coop] tick …` gagne `fx=%d hits=%d casts=%d` (compteurs depuis le début) chez l'hôte et l'invité ; l'hôte écrit `[coop] cast peer=%d slot=%s ok=%s`.

## Review Focus

1. **Le solo après les changements du caster** (rectangle d'écran, secousse, roulade, déblocage) : mêmes compétences, même visée à la souris, même secousse. → Task 3 (contrôle + tous les contrôles existants).
2. **Invité qui spamme une touche ou lance pendant une roulade** : un seul lancement par recharge côté hôte, recharge de l'invité corrigée par `cast_rejected`. → Task 4 (`coop_cast_check`).
3. **Gros combat** (35 ennemis, beaucoup de tirs) : lot `_fx` borné (cumul par ennemi, 64 entrées au plus, < 8 Ko) ; aucun effet ne blesse quoi que ce soit chez l'invité. → Task 5 et Task 7.
4. **Onglet de l'invité revenu d'arrière-plan** : pas de rafale d'effets périmés (lots de plus de 500 ms ignorés), zones et effets qui finissent seuls. → Task 5.
5. **Ennemi désigné qui meurt, ou deux joueurs qui désignent en même temps** : la dernière désignation reçue par l'hôte gagne, l'anneau disparaît avec l'ennemi sur tous les écrans. → Task 8.

---

### Task 1: Reports de 2a et correction du design

**Files:**
- Modify: `src/net/world_view.gd` (horloge de l'hôte), `src/net/coop_guest.gd` (mort du héros local), `src/hero/hero_bullet.gd` (`owner_peer`), `src/hero/hero.gd` (renseigne `owner_peer` des balles qu'il tire), `src/net/coop_host.gd` (source du tir = `owner_peer`), `src/enemies/kamikaze_behaviour.gd`, `src/economy/gold_field.gd` (gardes `null`, commentaires), `src/towers/tower_placer.gd`, `src/game/main.gd` (commentaires), `docs/superpowers/specs/2026-12-12-coop-design.md` (§4.2 : retirer « objets 1 et 2 », ajouter une ligne « objets passifs par joueur : étape 3 »)
- Test: `tests/unit/net/world_view_check.gd`, `tests/unit/net/coop_guest_check.gd`, `tests/unit/net/coop_host_check.gd`

**Interfaces:**
- Produces: `HeroBullet.owner_peer: int` (0 = tour ou inconnu) ; `Hero.is_dead() -> bool` (nouveau) ; `Hero.net_peer_id: int` (0 en solo ; l'hôte met 1 au sien et le pair de chaque invité) ; `WorldView` interpole sur `t`.

- [ ] **Step 1: Write the failing cases** : `world_view_check` — trois instantanés `t = 0, 50, 100` reçus aux temps locaux `1000, 1090, 1100` (rafale) → la position affichée à `render_at(1175)` est à mi-chemin entre ceux de `t = 50` et `t = 100` ; `coop_guest_check` — un instantané avec le héros local à 0 PV → le héros joue l'animation `death`, `send_input` n'envoie plus rien et un tir local ne crée aucune balle, puis `hero_respawned` → vivant et entrées rétablies ; `coop_host_check` — une balle d'un héros invité tirée à 10 px d'un autre héros est annoncée avec le pair de son propriétaire.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → OK, puis tous les contrôles → OK (sauf les 3 déjà cassés).
- [ ] **Step 5: Commit** `fix: reports de la coop 2a (horloge de l'hôte, mort de l'invité, propriétaire des tirs)`.

### Task 2: Sauvegarde de l'invité appliquée à son héros

**Files:**
- Modify: `src/net/coop_net_base.gd` (RPC `_guest_profile(data: Dictionary)`, `any_peer`, `reliable`, crochet `_on_guest_profile(peer_id, data)` ; `CoopGuest.send_profile(data)`), `src/net/coop_host.gd`, `src/net/coop_guest.gd`, `src/game/main.gd` (invité : envoie son profil avant `send_ready`, applique les effets à son héros local ; hôte : fournit la `SkillWeb` et `SpecializationCatalog` à `CoopHost`)
- Test: `tests/unit/net/coop_host_check.gd`

**Interfaces:**
- Consumes: `SkillWeb.effects_for(spec_id, progress)`, `crystal_max_hp_bonus`, `starting_gold_bonus`, `SaveProgress.HeroProgress` (et son passage en dictionnaire, ex. dans `SaveProgress.to_data`).
- Produces: `CoopHost.setup` accepte dans `world` la clé `web: SkillWeb` ; l'hôte applique le profil **une fois** par pair, avant de répondre à `_guest_ready` (un profil reçu après est ignoré) ; un profil mal formé ou d'une autre spécialisation que celle du salon est ignoré (héros sans bonus).

- [ ] **Step 1: Write the failing cases** : un profil avec un nœud de toile qui augmente les dégâts du héros → le `PlayerModifiers` du héros de l'invité le reflète et celui de l'hôte non ; un nœud « PV max du cristal » → `crystal.max_hp` augmenté de son bonus ; un deuxième profil du même pair → ignoré ; un profil `"abc"` → ignoré sans erreur. (Choisir les nœuds dans `assets/data/skill_web.json`.)
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → OK, puis tous les contrôles.
- [ ] **Step 5: Commit** `feat: la sauvegarde de l'invité s'applique à son héros (coop 2b)`.

### Task 3: Un caster par héros, lançable à distance (risquée : touche au solo)

**Files:**
- Modify: `src/abilities/ability_caster.gd`, `src/hero/hero.gd` (`dash()` d'un héros qui ne se déplace pas tout seul), `src/game/main.gd` (crée un caster par héros d'invité côté hôte, relie `ultimate_cast` au placeur, déblocage auto des invités après les vagues `unlock_after_waves`)
- Create: `tests/unit/abilities/ability_caster_remote_check.gd`

**Interfaces:**
- Produces: `AbilityCaster.set_remote(enabled: bool) -> void` (n'écoute plus le clavier) ; `AbilityCaster.cast_slot(slot: StringName) -> bool` (même chemin que la touche : vrai si lancé) ; `AbilityCaster.set_view_rect_provider(provider: Callable) -> void` (`Callable() -> Rect2`, défaut = rectangle de la caméra actuel) ; `AbilityCaster.set_local_feedback(enabled: bool) -> void` (secousse/arrêt sur image, vrai par défaut) ; `signal cast_done(slot: StringName)`. `main.caster_for(hero: Hero) -> AbilityCaster`.

- [ ] **Step 1: Write the failing check** (`ABILITY CASTER REMOTE OK`) : un caster distant d'un héros d'archer avec `RemoteHeroInput.aim` à droite → `cast_slot(&"primary")` vrai, une `PiercingArrow` part vers la droite ; le rappeler tout de suite → faux (recharge) ; `hunter_eye` avec un fournisseur de rectangle centré sur le héros marque l'ennemi dans ce rectangle et pas celui en dehors ; `set_remote(true)` → un événement clavier `ability_a` ne lance rien ; `dash()` d'un héros dont l'entrée ne le déplace pas → `is_dashing()` vrai et position inchangée.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → OK, puis **tous** les contrôles (le solo !) et `--quit-after 300`.
- [ ] **Step 5: Commit** `feat: compétences lançables pour chaque héros (coop 2b)`.

### Task 4: L'invité lance ses compétences (risquée)

**Files:**
- Modify: `src/net/coop_net_base.gd` (RPC `_guest_cast(slot: StringName, aim: Vector2)` `any_peer` `reliable` + crochet ; `send_cast`), `src/net/coop_host.gd` (validation, `cast_rejected`, `ability_unlocked`, pas de roulade), `src/net/coop_guest.gd` (caster local en mode prédiction), `src/game/main.gd` (invité : `_caster.equip(...)` de sa spécialisation, mode prédiction, barre de compétences visible)
- Create: `tests/unit/net/coop_cast_check.gd`

**Interfaces:**
- Consumes: Task 3.
- Produces: `AbilityCaster.set_predict(sender: Callable) -> void` (`Callable(slot: StringName, aim: Vector2)`) : à la touche, si prêt, démarre la recharge, fait `hero.dash()` pour les compétences de roulade, puis appelle `sender` au lieu de lancer l'effet ; `AbilityCaster.correct_cooldown(slot: StringName, seconds: float) -> void`. Événements hôte → invité : `cast_rejected(slot, cooldown_left)`, `ability_unlocked(peer_id, slot)`.

- [ ] **Step 1: Write `coop_cast_check`** (`COOP CAST OK`, ENet local comme `coop_host_check`) : l'invité envoie `primary` → l'hôte journalise `ok=true` et une flèche part du héros de l'invité vers le point visé ; trois envois de suite → un seul lancement et deux `cast_rejected` ; un emplacement verrouillé (`a` à la vague 1) → refusé ; après la fin de la vague 2, l'invité reçoit `ability_unlocked(son_pair, &"a")` et peut lancer `a` ; pendant une roulade d'invité, un pas de 300 px en 0,1 s est accepté, hors roulade il est refusé.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → OK, puis tous les contrôles.
- [ ] **Step 5: Commit** `feat: l'invité lance ses compétences (coop 2b)`.

### Task 5: Le canal des effets et les effets de compétences

**Files:**
- Create: `src/net/fx_codec.gd`, `tests/unit/net/fx_codec_check.gd`
- Modify: `src/net/coop_net_base.gd` (RPC `_fx(batch: Array)` + crochet), `src/net/coop_host.gd` (écoute `Bullets`/`Hazards`/`Main`, lot par instantané), `src/net/coop_guest.gd` (applique le lot), les classes d'effets `src/abilities/effects/*.gd` (`fireball`, `piercing_arrow`, `water_wave`, `meteor`, `ground_zone`), `PopBurst` (`src/visuals/`), `src/towers/mortar_shell.gd`, `steam_cloud.gd`, `lava_pool.gd`, `crater.gd`, la ligne de glace de `tower_effects.gd`, `src/hazards/telegraph_zone.gd` (zones cyan)

**Interfaces:**
- Produces: `class_name FxCodec extends RefCounted` : `static func key_of(node: Node) -> StringName` (`&""` si non transmis) ; `static func params_of(node: Node) -> Array` ; `static func spawn(key: StringName, parent: Node, params: Array, empty_enemies: Node2D) -> Node2D` (`null` si inconnu ou mal formé). Chaque classe transmise : `func fx_params() -> Array` et `static func spawn_visual(parent: Node, params: Array, empty_enemies: Node2D) -> Node2D`.

- [ ] **Step 1: Write `fx_codec_check`** (`FX CODEC OK`) : pour chaque clé, `spawn(key, parent, params_of(original), vide)` crée un nœud de la même classe à la même position ; une boule de feu recréée qui traverse un `Enemy` réel placé sur sa route ne lui fait **aucun** dégât (l'ennemi n'est pas dans le parent vide) ; des `params` tronqués → `null` sans erreur ; un lot de 200 coups sur 5 ennemis se réduit à ≤ 10 entrées `hit` et à < 8 Ko (`var_to_bytes`) ; un lot daté de 600 ms avant le dernier instantané est ignoré par `CoopGuest`.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → OK, puis tous les contrôles.
- [ ] **Step 5: Commit** `feat: les effets des compétences et des tours se voient chez l'invité (coop 2b)`.

### Task 6: Les tours qui dessinent sur leur toile

**Files:**
- Modify: `src/towers/tower_behaviour.gd` (`visual_state`/`apply_visual_state`), `src/towers/behaviours/chain_lightning_behaviour.gd`, `storm`, `flame_cone`, `eruption`, `thermal_shock`, `vortex`, `shooter` ; `src/net/views/tower_view.gd` (instance visuelle du comportement, `draw`), `src/net/coop_host.gd` (`tower_fx` quand l'état change, `links_set`), `src/net/world_view.gd` (`tower_fx`, `links_set` → lignes de liens)
- Test: `tests/unit/net/world_view_check.gd`, `tests/unit/towers/tower_visual_state_check.gd` (nouveau)

**Interfaces:**
- Produces: `TowerBehaviour.visual_state() -> Array`, `TowerBehaviour.apply_visual_state(state: Array) -> void`, `TowerBehaviour.setup_visual(def: TowerDef, level: int) -> void` (prépare `draw` sans contexte de jeu) ; `TowerView.set_behaviour(def: TowerDef)` ; `WorldView` gère `tower_fx(tower_id, state)` et `links_set(pairs)`.

- [ ] **Step 1: Write the failing cases** : pour chaque comportement listé, un comportement de jeu qui vient de tirer → `visual_state()` non vide ; une instance visuelle qui reçoit cet état puis `draw` sur un `CanvasItem` de test ne plante pas et ne touche aucun ennemi ; `world_view_check` : `tower_fx` sur une tour connue met à jour sa vue, sur une tour inconnue est ignoré ; `links_set([[1, 2]])` dessine un lien, `links_set([])` l'efface.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → OK, puis tous les contrôles.
- [ ] **Step 5: Commit** `feat: éclairs, flammes et liens des tours chez l'invité (coop 2b)`.

### Task 7: Chiffres de dégâts, morts d'ennemis, or ramassé

**Files:**
- Modify: `src/enemies/enemy.gd` (`signal damaged(amount: float, source: StringName, crit: bool)` émis dans `_damage`), `src/ui/damage_numbers.gd` (`report_at(key: int, head: Vector2, amount: float, source: StringName, crit: bool)`, `flush_key(key: int)`), `src/net/coop_host.gd` (`hit`, `enemy_died`, `coin_picked` dans le lot), `src/net/coop_guest.gd` + `src/net/world_view.gd` (chiffres, pose « touché » de `EnemyView`, `DeathEffect` avec la feuille du type, secousse `ImpactFeedback.shake` pour les morts lourdes, `GoldPickupFx`)
- Test: `tests/unit/net/coop_guest_check.gd`, `tests/unit/ui/damage_numbers_check.gd` (existant ou nouveau)

**Interfaces:**
- Produces: `Enemy.damaged` ; `DamageNumbers.report_at` / `flush_key` (le `report(enemy, …)` actuel passe par eux : le solo ne change pas) ; `EnemyView.play_hit() -> void`.

- [ ] **Step 1: Write the failing cases** : un lot avec `hit(7, 12.0, &"hero", true)` sur une vue d'ennemi connue → un chiffre critique de 12 au-dessus de sa tête ; `enemy_died(7, …, heavy=true)` → un `DeathEffect` à sa position, une secousse demandée, et la vue est retirée tout de suite (sans attendre 3 instantanés) ; `coin_picked(x, y, 5)` → un `GoldPickupFx` ; un `hit` sur un ennemi inconnu est ignoré.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → OK, puis tous les contrôles.
- [ ] **Step 5: Commit** `feat: chiffres de dégâts et morts d'ennemis chez l'invité (coop 2b)`.

### Task 8: Désignation par l'invité, pseudos et couleurs

**Files:**
- Modify: `src/towers/target_designator.gd` (`designate(enemy: Enemy) -> void`), `src/net/coop_net_base.gd` (RPC `_guest_designate(enemy_id: int)` + crochet ; `send_designate`), `src/net/coop_host.gd` (résout l'id, bit 16 dans l'instantané), `src/net/coop_guest.gd` (clic gauche en combat → vue d'ennemi sous la souris), `src/net/views/enemy_view.gd` (anneau si désigné), `src/net/views/hero_view.gd` (pseudo + couleur), `assets/data/net.json` + `src/net/net_config.gd` (`team_colors`)
- Create: `src/net/views/name_tag.gd` (pseudo + barre de PV, utilisé au-dessus des héros des invités chez l'hôte et dans `HeroView`)
- Test: `tests/unit/net/coop_host_check.gd`, `tests/unit/net/world_view_check.gd`, `tests/unit/net/net_config_check.gd`

**Interfaces:**
- Produces: `TargetDesignator.designate(enemy: Enemy)` (même effet qu'un clic de l'hôte) ; `NetConfig.team_colors: PackedColorArray` (défaut si la clé manque : 3 couleurs codées dans `NetConfig`, refus si une valeur n'est pas `#rrggbb`) ; `NameTag.setup(name: String, color: Color)`, `NameTag.set_health(ratio: float)` ; `WorldView.setup` reçoit les joueurs (`{peer_id, name}`) pour nommer les vues.

- [ ] **Step 1: Write the failing cases** : l'invité désigne l'ennemi 3 → `designator.target()` est cet ennemi et l'instantané a le bit 16 sur lui ; l'hôte désigne ensuite l'ennemi 4 → c'est lui (dernier gagne) ; l'ennemi désigné meurt → plus aucun bit 16 ; un id inconnu → ignoré ; une vue d'ennemi avec le bit 16 affiche l'anneau ; `HeroView` d'un pair nommé « Zoé » porte un `NameTag` « Zoé » de la couleur de son rang ; `net_config_check` : `team_colors` absent → 3 couleurs par défaut, `"rouge"` → refusé.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → OK, puis tous les contrôles.
- [ ] **Step 5: Commit** `feat: désignation par l'invité, pseudos et couleurs d'équipe (coop 2b)`.

### Task 9: Test réel à plusieurs navigateurs

**Files:**
- Modify: `tools/coop_test/wave_together.js`, `tools/coop_test/README.md`
- Create: `production/qa/evidence/coop-etape2b-*.png`

- [ ] **Step 1:** Prolonger `wave_together.js` : pendant le combat, l'invité fait clic droit vers un ennemi → le journal de l'hôte montre `[coop] cast peer=2 slot=primary ok=true` et le `hits=` de l'invité augmente ; l'hôte lance sa compétence clic droit → le `fx=` de l'invité augmente ; l'invité fait un clic gauche sur un ennemi (coordonnées lues sur une capture) → `designated` visible côté hôte (ajouter `designated=%d` à la ligne `tick` de l'hôte) ; les compteurs d'ennemis restent égaux à ±2.
- [ ] **Step 2:** Captures gardées (échelle 2) : invité qui lance sa compétence, invité qui voit la compétence de l'hôte, chiffres de dégâts chez l'invité, pseudo et couleur au-dessus du héros de l'autre (des deux côtés), ennemi désigné par l'invité vu chez l'hôte.
- [ ] **Step 3: Run** `tools/coop_test/run.sh wave_together` → `WAVE TOGETHER OK` ; `tools/coop_test/run.sh` → `THREE_BROWSERS OK`.
- [ ] **Step 4: Commit** `test: compétences et effets de la coop testés dans le navigateur (captures)`.
