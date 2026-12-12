# Reprise du projet (fichier suivi par git)

> Copie durable du point d'étape : `production/session-state/active.md` n'est pas envoyé sur GitHub,
> donc une session sur une autre machine ou une copie neuve ne le voit pas. Lire CE fichier en premier.
> Mis à jour : 2026-12-12.

## Priorité actuelle : la coop

**Où on en est (2026-12-12)** : brainstorming fait, design écrit : `docs/superpowers/specs/2026-12-12-coop-design.md` (en relecture par l'utilisateur). Décidé : en ligne, chacun chez soi, 2 à 3 joueurs (3 héros existants, doublons permis) ; modes « Dictat pur » (le créateur décide tout) et « Démocrachie » (moyenne des positions, votes à la majorité, hasard en cas d'égalité) dès le début ; quadrillage bataille navale ; cagnotte d'or d'équipe ; mort = retour instantané payé par la cagnotte puis par les PV du cristal ; progression personnelle solo + coop ; liaison directe WebRTC (hôte = créateur). Prochaine étape : relecture du design, puis `superpowers:writing-plans` pour l'étape 1 (salon et connexion). `game-brief.md` mis à jour.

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
