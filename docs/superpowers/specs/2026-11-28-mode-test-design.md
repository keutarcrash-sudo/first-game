# Mode test (raccourcis de développement) : Design (court)

> **Date** : 2026-11-28
> **Statut** : validé par l'utilisateur (« oui fais le mode test d'abord »)

## Intention

L'utilisateur n'arrive pas à atteindre les évolutions en jouant normalement (or et chance). Un mode test avec raccourcis permet d'essayer en quelques minutes tout ce qu'on construit (évolutions, puis liens, reliques, fusions).

## Ce qui est validé

| Touche | Effet |
|---|---|
| **F1** | +1000 d'or |
| **F2** | débloque toutes les tours |
| **F3** | donne tous les objets et toutes les cartes clés d'évolution (Condensateur, Réservoir sous pression, Artillerie lourde, Gel mordant ; Lunette, Zéro absolu et Combustion seulement si elles conviennent au héros choisi) |
| **F4** | termine la vague en cours tout de suite (comme si le cristal arrivait) |

- Actif **seulement en lancement depuis Godot ou en version de débogage** (`OS.is_debug_build()`), jamais dans la version web publiée.
- Un petit texte « MODE TEST » discret en bas à droite quand il est actif ; un bandeau court confirme chaque raccourci (« +1000 OR », « TOUTES LES TOURS »…).

## Non-objectifs

- Pas de menu, pas de sauvegarde, pas d'effet sur la progression permanente (points de l'arbre) : F4 ne compte pas comme une vague gagnée pour les points de fin de partie ? — *choix de Claude* : F4 suit exactement le chemin normal d'une fin de vague (cartes, carte du monde), pour pouvoir tester tout l'enchaînement ; les points de fin de partie peuvent donc être faussés pendant une partie de test, ce qui est accepté.

## Approche

Un petit nœud `DebugCheats` (pas un autoload), créé par `main` seulement en version de débogage, qui écoute F1–F4 et appelle les fonctions publiques existantes (or de `GameState`, `PlayerModifiers.unlock_tower` / `take` / `take_item`, fin de vague du `WaveSpawner`). Les actions de saisie sont déclarées dans `project.godot`.

## Contraintes

Règles du projet (interface en code, pas d'autoload, pas de `.uid`/`.import` écrits par les agents, `##` et typage statique). Aucune règle de jeu ne change hors mode test.
