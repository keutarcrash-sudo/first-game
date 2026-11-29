# Arbre B1 — Cases clés, toile agrandie et chemins communs : Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ajouter la règle « une case clé par héros », agrandir la toile et livrer les 3 chemins communs complets (Ingénieur, Gardien, Marchand) avec leurs nouveaux effets.

**Architecture:** `SkillWeb` gagne la règle des clés, un texte de prix à payer (`drawback`) par case et le nettoyage des cases devenues non reliées. Les nouveaux effets sont de nouveaux types d'effets de cartes (validés par `CardCatalog`, appliqués par `PlayerModifiers`), lus là où ils agissent (tours, cristal, or, magasin, trésor, choix de cartes). La toile (`skill_web.json`) est réorganisée autour d'un centre plus grand.

**Tech Stack:** Godot 4.7.2 / GDScript typé ; JSON dans `assets/data/`.

**Spec:** `docs/superpowers/specs/2026-11-29-arbre-b-chemins-cles-design.md` (§3, §4.4, §6 ligne B1, **§10bis**).

## Global Constraints

- Chemin : ~8 petites cases (5 cristaux), 3 remarquables (15), 1 clé (40) au bout.
- Une seule case clé posée par héros ; refus exact : « Tu as déjà une case clé : refais l'arbre pour en changer. »
- Les 45 ids du volet A restent valides ; une case posée qui n'est plus reliée à son départ est retirée et son prix entièrement rendu au chargement.
- Clés dessinées plus grandes (forme distincte) ; l'infobulle montre le prix à payer en rouge.
- Ingénieur (petites : portée, cadence, prix des tours) — *Tour bonus* : une tour de base gratuite d'un type débloqué au début de la partie · *Surchauffe* : les tours de niveau 3 tirent 15 % plus vite · *Atelier* : améliorations −15 % · clé **Architecte** : dégâts des tours +50 %, dégâts du héros −30 %.
- Gardien (petites : PV du cristal, PV des tours) — *Relève rapide* : les épaves se relèvent en 1 s · *Rempart* : le cristal subit −15 % de dégâts · *Réparation* : le cristal récupère 10 % de ses PV max à chaque vague réussie · clé **Bastion** : cristal +100 % de PV max, tes tours ont −30 % de PV.
- Marchand (petites : or par ennemi, or de départ, ramassage) — *Intérêts* : à chaque vague réussie, +1 or par tranche de 50 or gardés (max +10) · *Bon client* : −15 % sur les prix du magasin · *Fouineur* : un objet de plus proposé au trésor · clé **Avarice** : +60 % d'or des ennemis tués (pas l'or de départ ni les Intérêts), une carte de moins proposée à chaque choix.
- Tous les multiplicateurs se multiplient entre eux ; un prix à payer s'applique vraiment.
- Plafond de cases et gains de cristaux inchangés.
- Données JSON validées (null + `push_error` nommant le fichier et la clé) ; interface en code ; pas d'autoload ; aucun `uid=`/`.uid`/`.import` ; `##` et typage statique.

## Décisions prises pour ce plan

- Case : clé optionnelle `"drawback": "<texte>"` (non vide si présente ; **obligatoire** pour une case `keystone`).
- Nouveaux types d'effets (ajoutés à `CardCatalog.EFFECT_NUMBER_KEYS`, valeurs > 0) et leurs lecteurs :

  | Type | Clés | Lu par |
  |---|---|---|
  | `tower_fire_rate_bonus` | `value` (fraction, +0,05 = 5 %) | cadence de toutes les tours (comme `tier3_fire_rate_bonus`, pour toutes) |
  | `tower_damage_mult` | `value` (×) | dégâts de toutes les tours (Architecte 1,5) |
  | `hero_damage_mult` | `value` (×) | dégâts du héros et de ses compétences (Architecte 0,7) |
  | `tower_hp_mult` | `value` (×) | `TowerStats.max_hp_for` via un facteur passé aux tours (Bastion 0,7 ; petites cases Gardien 1,05) |
  | `revive_time_mult` | `value` (×) | durée de relève (Relève rapide : 0,5 → 1 s) |
  | `crystal_max_hp_mult` | `value` (×) | PV max du cristal au choix du héros, après les bonus fixes (Bastion 2,0) |
  | `crystal_heal_per_wave` | `value` (fraction des PV max) | soin à chaque vague réussie (Réparation 0,10) |
  | `gold_interest` | `per`, `max` | +1 or par `per` or gardés, au plus `max`, à chaque vague réussie (Intérêts 50 / 10) |
  | `shop_price_mult` | `value` (×) | prix du magasin (Bon client 0,85) |
  | `treasure_choices_bonus` | `value` (entier) | objets proposés au trésor (Fouineur 1) |
  | `cards_offered_malus` | `value` (entier) | cartes proposées à chaque choix, jamais moins de 1 (Avarice 1) |

  Réutilisés tels quels : `tower_range_bonus`, `tower_cost_mult`, `upgrade_cost_mult` (Atelier 0,85), `tier3_fire_rate_bonus` (Surchauffe 0,15), `free_tower` (Tour bonus), `crystal_damage_reduction` (Rempart 0,15), `gold_per_kill_mult` (Avarice 1,6), `gold_per_kill_bonus`, `pickup_radius_mult`, et les effets propres `crystal_max_hp_bonus`, `starting_gold_bonus`.
- Toile : repère d'environ 3200 × 2400 px ; départs sur trois bords ; centre élargi avec les trois chemins communs qui partent du centre dans trois directions ; les coins des héros gardent leurs cases et laissent la place pour leurs 3 chemins (volets B2–B4). Après B1 : ~45 + 36 ≈ 81 cases.

## Review Focus

1. **Sauvegarde du volet A après réaménagement** : une case posée devenue non reliée est retirée et remboursée en entier ; les autres restent ; jamais d'erreur. → Task 1 (`skill_web_check`).
2. **Deux clés** : la 2e est refusée avec le texte exact ; après « Refaire l'arbre », une autre clé peut être posée. → Task 1.
3. **Avarice + Plus de choix + carte « 4 cartes »** : le nombre de cartes proposées ne descend jamais sous 1. → Task 2 (`modifiers_check`).
4. **Bastion avec F5 et tours évoluées** : PV des tours ×0,7 aussi pour évoluées et légendaires, la fraction de vie reste juste. → Task 2 (relecture).
5. **Intérêts avec peu d'or** : 49 or → 0 ; 1000 or → 10 au plus. → Task 2 (`modifiers_check`).

## Vérification

Godot indisponible ici : contrôles écrits et relus, lancés par l'utilisateur ; partie de l'utilisateur V-1…V-5 (fin de Task 3), captures dans `production/qa/evidence/arbre-b1/`.

---

### Task 1: Règle des cases clés, prix à payer et nettoyage des cases non reliées

**Files:**
- Modify: `src/meta/skill_web.gd`, `src/meta/save_progress.gd` (appel du nettoyage au chargement), `src/game/main.gd` (sauvegarde si le nettoyage a rendu des cristaux), `tests/unit/meta/skill_web_check.gd`, `tests/unit/meta/save_progress_check.gd`

**Interfaces:**
- Produces: `SkillWeb.WebNode.drawback: String` ; `SkillWeb.KEYSTONE_REFUSAL: String` (le texte exact) ; `func keystone_of(spec_id: String, progress: SaveProgress) -> String` (id de la clé posée ou "") ; `func prune_unreachable(progress: SaveProgress) -> int` (retire des cases posées de chaque héros celles qu'on ne peut plus atteindre depuis son départ par ses cases posées, rend leur prix entier, renvoie le total rendu) ; `SaveProgress.load_web` appelle `prune_unreachable` et met `converted = true` si quelque chose a été rendu (pour réécrire).

- [ ] **Step 1: Write the checks** : `skill_web_check` — avec une toile en mémoire contenant deux clés reliées au départ : 1re clé posée → OK ; 2e → `refusal == KEYSTONE_REFUSAL` ; après `respec` → la 2e se pose ; une clé sans `drawback` → chargement `null` ; `drawback` vide → `null`. `prune_unreachable` : héros avec A–B–C posées, puis la toile change pour que C ne soit plus relié → C retirée, `crystals` + prix de C, retour = prix de C, A et B restent ; rien à retirer → 0. `save_progress_check` — un format 2 dont une case n'est plus reliée → `converted == true` et cristaux rendus.
- [ ] **Step 2: Run, expect FAIL.** **Step 3: Implement.** **Step 4: Run, expect `SKILL WEB OK` et `SAVE PROGRESS OK`.**
- [ ] **Step 5: Commit** `feat: règle des cases clés et nettoyage des cases non reliées`.

### Task 2: Les nouveaux effets des chemins communs

**Files:**
- Modify: `src/cards/card_catalog.gd` (types), `src/cards/player_modifiers.gd` (application + getters), et les lecteurs : cadence et dégâts des tours (`src/towers/tower_behaviour.gd` / contexte), dégâts du héros (là où `hero_damage_multiplier` est lu), `src/towers/tower_stats.gd` ou `tower.gd` (PV ×), `src/towers/tower_placer.gd` (durée de relève ×), `src/game/main.gd` (PV max du cristal ×, soin et intérêts à chaque vague réussie, prix du magasin, objets du trésor), `src/cards/card_pool.gd` (malus de cartes), `src/world/shop_screen.gd`, `src/world/treasure_screen.gd`, `tests/unit/cards/modifiers_check.gd`

**Interfaces:**
- Consumes: rien des autres tâches.
- Produces (sur `PlayerModifiers`) : `tower_fire_rate_factor() -> float` (intervalle × 1/(1+bonus)), `tower_damage_factor() -> float`, `hero_damage_factor() -> float` (multiplie `hero_damage_multiplier()` partout où il est lu), `tower_hp_factor() -> float`, `revive_time_factor() -> float`, `crystal_max_hp_factor() -> float`, `crystal_heal_per_wave() -> float`, `gold_interest(gold: int) -> int`, `shop_price_factor() -> float`, `treasure_choices_bonus() -> int`, `cards_offered_malus() -> int`. Les multiplicateurs de même type se multiplient ; les bonus s'additionnent.

- [ ] **Step 1: Write the checks** dans `modifiers_check` : `tower_damage_mult` 1,5 et `hero_damage_mult` 0,7 → facteurs 1,5 et 0,7 ; deux `tower_hp_mult` 1,05 → 1,1025 ; `gold_interest` (per 50, max 10) : 49 → 0, 50 → 1, 1000 → 10 ; `cards_offered_malus` 1 avec 3 cartes de base et aucun bonus → 2, avec base 1 → 1 (plancher) ; `revive_time_mult` 0,5 → 0,5 ; types inconnus des cartes avant → maintenant validés.
- [ ] **Step 2: Run, expect FAIL.** **Step 3: Implement** l'application et chaque lecteur (Intérêts et Réparation au même endroit que les cristaux de fin de vague ; Intérêts ajoutés après Avarice, donc jamais multipliés ; PV du cristal : bonus fixes puis ×, appliqués au choix du héros).
- [ ] **Step 4: Run, expect `MODIFIERS OK`** et les autres checks toujours OK.
- [ ] **Step 5: Commit** `feat: nouveaux effets des chemins communs (tours, cristal, or)`.

### Task 3: Toile agrandie, chemins communs et affichage des clés

**Files:**
- Modify: `assets/data/skill_web.json` (réaménagement + ~36 cases des chemins Ingénieur, Gardien, Marchand), `src/meta/skill_web_screen.gd` (forme et taille des clés, prix à payer en rouge dans l'infobulle), `tests/unit/meta/skill_web_check.gd` (compte de cases : entre 75 et 90 ; 3 clés ; chaque clé a un `drawback`)

**Interfaces:**
- Consumes: Task 1 (`drawback`, règle des clés), Task 2 (types d'effets).

- [ ] **Step 1: Mettre à jour le check** (comptes ci-dessus ; les 45 ids du volet A existent toujours ; toutes les cases atteignables).
- [ ] **Step 2: Implement** la toile (chaque chemin : ~8 petites de sa famille, ses 3 remarquables, sa clé au bout ; descriptions courtes en français comme les cases existantes ; donner des noms différents aux cases qui avaient un nom en double) et l'affichage.
- [ ] **Step 3: Run, expect `SKILL WEB OK`.**
- [ ] **Step 4: Commit** `feat: toile agrandie et chemins communs`.
- [ ] **Step 5: Partie de l'utilisateur** (captures dans `production/qa/evidence/arbre-b1/`) :
  - V-1 : la sauvegarde du volet A se charge ; si des cases ont été retirées, les cristaux sont rendus.
  - V-2 : F7 plusieurs fois, poser une clé (Architecte) → dégâts des tours visiblement plus forts, héros plus faible ; une 2e clé est refusée avec le message.
  - V-3 : Gardien → Relève rapide (épave relevée en 1 s avec F6), Réparation (le cristal remonte après une vague), Bastion (cristal ×2, tours plus fragiles).
  - V-4 : Marchand → Intérêts (or en plus à la fin de vague), Bon client au magasin, Fouineur au trésor, Avarice (une carte de moins, plus d'or).
  - V-5 : Ingénieur → Tour bonus au début, Surchauffe, Atelier.
