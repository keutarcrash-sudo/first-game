# Reprise du projet (fichier suivi par git)

> Copie durable du point d'étape : `production/session-state/active.md` n'est pas envoyé sur GitHub,
> donc une session sur une autre machine ou une copie neuve ne le voit pas. Lire CE fichier en premier.
> Mis à jour : 2026-12-12.

## Priorité actuelle : la coop

**Où on en est (2026-12-12)** : design validé (`docs/superpowers/specs/2026-12-12-coop-design.md`). **Étape 1 (salon et connexion) construite et testée** : plan `docs/superpowers/plans/2026-12-12-coop-etape-1-salon.md`, tâches 1–7 faites (serveur `tools/signaling/`, `src/net/`, menu Solo/Coop, salon ; test réel à 3 navigateurs `tools/coop_test/run.sh` → THREE_BROWSERS OK ; captures `production/qa/evidence/coop-etape1-*.png` ; relecture finale faite et corrigée). **Tâche 8 faite (2026-12-12)** : serveur sur Render (`wss://serveur-coop.onrender.com`, Blueprint lié à la branche `claude/eager-lovelace-rllwt1` — à basculer sur `main`), PR #1 fusionnée, export web publié sur itch.io (dossier `Documents/GitHub/cristal-web`, zip des fichiers `index.*`), **testé par l'utilisateur sur son PC à 2 fenêtres : « Partie lancée ! » des deux côtés**. Reste : test entre deux maisons avec l'ami (relais TURN seulement si « Connexion directe impossible »). Ensuite : plan de l'étape 2 (plusieurs héros pendant une vague ; passer à `OfflineMultiplayerPeer` au lieu de `multiplayer_peer = null`).

**Étape 2a (une vague à plusieurs) construite (2026-12-12)** : plan `docs/superpowers/plans/2026-12-12-coop-etape-2a-vague-a-plusieurs.md`, 8 tâches + relecture finale + correctifs (commits f15ca56..530c2fa sur `claude/eager-lovelace-rllwt1`). L'hôte fait tourner le monde (`src/net/coop_host.gd`), l'invité déplace son héros et voit le monde (`coop_guest.gd`, `world_view.gd`, vues dans `src/net/views/`) ; RPC partagés dans `coop_net_base.gd` (méthodes finales + crochets `_on_*`) ; resynchronisation après un onglet en arrière-plan ; bandeau « Connexion à l'hôte… » ; fin de partie après 15 s sans nouvelles de l'hôte. Test réel `tools/coop_test/run.sh wave_together` → WAVE TOGETHER OK ; captures `production/qa/evidence/coop-etape2a-*.png`. Règle provisoire de mort en coop : réapparition gratuite au cristal à 50 % PV. **Reste** : exporter et tester sur itch.io avec l'utilisateur, puis plan 2b (capacités et objets de l'invité, effets visuels, nombres de dégâts, désignation ; interpolation sur l'horloge de l'hôte ; anim de mort de l'invité ; contrôles nuls kamikaze/or). Le cache `.godot/global_script_class_cache.cfg` commité est en retard : lancer `--import` avant les contrôles.

**Étape 2a fusionnée sur `main` (PR #3).** **Étape 2b (compétences et effets) construite (2026-12-14)** : plan `docs/superpowers/plans/2026-12-14-coop-etape-2b-competences-et-effets.md`, 9 tâches + relecture finale Opus + correctifs (commits e59fd21..b9b5353 sur `claude/eager-lovelace-rllwt1`). L'invité joue avec sa sauvegarde (profil envoyé à l'hôte, recalculé avec sa `SkillWeb`) ; A/E/R débloqués automatiquement après les vagues 2/4/6 (en attendant les cartes par joueur de l'étape 3) ; compétences de l'invité prédites puis validées par l'hôte (`_guest_cast`, tolérance 0,5 s, `cast_rejected`) ; canal `_fx` (copies visuelles sans dégâts, chiffres de dégâts, morts, or, états des tours, `src/net/fx_codec.gd`) ; désignation par l'invité (la dernière gagne) ; pseudo + couleur d'équipe (`team_colors` dans `net.json`, `NameTag`) ; interpolation sur l'horloge de l'hôte. Test réel `tools/coop_test/run.sh wave_together` → WAVE TOGETHER OK ; captures `production/qa/evidence/coop-etape2b-*.png`. **Reste** : PR vers `main`, export + test itch.io avec l'utilisateur ; puis étape 3 (cartes, objets, progression par joueur ; facteur Bastion de l'invité non appliqué en 2b).

**Étape 2b fusionnée sur `main` (PR #4), testée par l'utilisateur sur itch.io (2026-12-16).** **Étape 3 (cagnotte, mort qui coûte, cartes) construite (2026-12-16)** : plan `docs/superpowers/plans/2026-12-16-coop-etape-3-cagnotte-mort-cartes.md`, 8 tâches + relecture finale Opus + correctifs (commits fc663c7..ee1e4c1). Règles en données `assets/data/coop.json` (`CoopRules`) ; mort : retour au cristal payé par la cagnotte (20/35/50 %, min 15 or), puis le cristal (0,5 PV par or manquant, `Crystal.pay_hp`) ; « CAGNOTTE » sur le HUD ; une carte par joueur et un trésor par joueur (`ChoiceRound`, RPC `_guest_choice`, délai 60 s → première carte) ; cartes d'équipe des invités appliquées aux modificateurs de l'hôte (`team_effect_types`), plafonds des cartes d'équipe comptés pour l'équipe ; repos qui soigne tous les héros ; cristaux de l'invité dans sa sauvegarde + écran de fin du solo. Raccourcis debug F8 (tuer les invités) et F9 (détruire le cristal). Test réel `tools/coop_test/run.sh between_waves` → BETWEEN WAVES OK ; captures `production/qa/evidence/coop-etape3-*.png`. **Reste** : PR vers `main`, export + test itch.io ; puis étape 4 (Dictat pur / Démocrachie : l'invité pourra poser des tours, votes, quadrillage, compte à rebours, magasin « à qui va l'objet ») ; chiffres de la mort à régler avec `tools/balance/`.
- Godot tourne dans le cloud : télécharger `Godot_v4.7.2-stable_linux.x86_64.zip` depuis les releases GitHub dans le scratchpad, `--import`, puis `-s res://tests/unit/.../x_check.gd`. Ne jamais commiter les `.uid` générés ni `.godot/`.
- 3 contrôles des tours cassés AVANT la coop (fusion_rules, ult_boost, tower_reserve : « Invalid cast bool → Array ») : tâche séparée proposée.

L'utilisateur veut jouer avec des potes : « ce qui me fait vibrer, c'est de jouer avec des potes », « j'ai pensé ce jeu pour jouer à plusieurs », un ami a testé et veut jouer ensemble ; « le projet va se décider beaucoup autour de ça ».
- Lancer `superpowers:brainstorming` sur la coop : locale (même écran) ou en ligne, nombre de joueurs, ce qui est partagé (cristal, or, cartes, tours, arbre), web (itch.io) ou PC, faisabilité dans Godot 4.7.2 sur le code solo existant.
- `design/game-brief.md` dit « Pas de multijoueur » : c'est à revoir avec l'utilisateur (il a demandé la coop en priorité).
- Méthode : garder toute la rigueur de conception (brainstorming → design → relecture du design → plan) ; exécution moins chère (implémenteurs Sonnet, relecture par tâche seulement si risqué, une relecture finale Opus, messages courts, une conversation par sujet).

## En pause : volet C3 (équilibrage) — PAS terminé

- Plan : `docs/superpowers/plans/2026-12-10-volet-c3-equilibrage.md` ; design : `docs/superpowers/specs/2026-12-10-volet-c3-equilibrage-design.md`.
- Fait : Task 1 (modèle `tools/balance/`, relu) c0be1b8..5af446b ; Task 2 (vagues façon Zombies + or qui suit les vagues) 5af446b..7241486 — tous les objectifs de difficulté du modèle passent.
- Reste : Task 3 (raretés des cartes + effet `rarity_luck`), Task 4 (toile rééquilibrée, clés à ~6 cases, remboursement unique, sauvegarde v3), puis UNE relecture finale de 5af446b..HEAD. Objectifs encore en échec (pour Task 4) : cle_archer, cle_eau, deblocage_feu, deblocage_eau, distance_cles_archer, distance_cles_communes (`python3 tools/balance/run.py`).
- Points ouverts : `count_cap` ne limite que les gobelins ; chemins plus courts après la vague 6 (`path_cap` 1800) alors que le testeur voulait des chemins plus longs ; feu/eau font moins de dégâts que l'archer au début.

## Fait récemment

C1 (apparition hors du chariot, zone touchable, animation de l'or), C2 (combos expliqués, textes relus, barre de niveau du héros), B1–B2 (toile 122 cases, chemins communs et de l'archer, cases clés), arbre A, tours T1–T3. Jeu publié sur itch.io (export web : threads décochés, sans débogage, fichiers `index.*`).

## Ensuite

C4 (protection du cristal : cartes de soin/bouclier du cristal plutôt que soin du héros ; ennemis qui restent accrochés au chariot ; chemins plus longs et décors), puis B3/B4 (chemins du feu et de l'eau).

## Sur le PC de l'utilisateur (Windows)

Les hooks du projet ont besoin de bash : installer Git for Windows (git-scm.com) pour travailler en local ; sinon utiliser claude.ai/code.
