# Volet C1 — Apparition des ennemis, visée et ramassage de l'or : Design (court)

> **Date** : 2026-11-29
> **Statut** : validé par l'utilisateur (« niquel »)
> **Suit** : retours du premier testeur externe (version itch.io). Premier des 4 volets C (C1 bugs et confort, C2 compréhension et progression visible, C3 équilibrage, C4 nouveau contenu).

## Intention

Corriger ce qui gêne le plus en jouant, d'après le testeur : « certains ennemis spawn sur le payload », « hitbox compliquée à viser », « animation de récupération d'or ».

## Ce qui est fait (valeurs : propositions de Claude, réglables en données)

1. **Apparition des ennemis** : aujourd'hui un ennemi apparaît à `spawn_distance` (450 px) du cristal dans une direction au hasard, puis le point est ramené dans le terrain — près d'un bord il peut tomber à côté du chariot. Désormais : jusqu'à **12 directions** essayées, on garde la première dont le point (ramené dans le terrain) est à **≥ 350 px** du cristal ; sinon le point le plus éloigné des essais. Nouvelles clés `defence_stats.json` : `min_spawn_distance` 350, `spawn_attempts` 12.
2. **Visée** : un gobelin est dessiné haut de 84 px mais sa zone touchable est un cercle de rayon 16. Désormais la **zone touchable** (forme de collision que les projectiles touchent) a un rayon `max(rayon du corps, height_px × hit_radius_ratio)` avec `hit_radius_ratio` **0,32** (≈ 27 px, soit ~54 px de large, la taille des anneaux d'état déjà dessinés). Le **rayon du corps** (déplacement, contact avec le cristal, poussées, distances des tours) ne change pas. Rayon des projectiles du héros : `bullet_radius` 5 → **8**.
3. **Ramassage de l'or** : quand le héros ramasse une pièce, une petite pièce **s'envole jusqu'au compteur d'or** du HUD (~0,4 s), un **« +N » doré** apparaît au point de ramassage, et le texte du compteur fait un **petit rebond** à l'arrivée. L'or est ajouté au moment du ramassage, comme aujourd'hui (l'animation est seulement visuelle). Réglages dans un petit bloc de données (`gold_fx`).

## Approches

Une seule façon raisonnable par point : corriger le tirage du point d'apparition (plutôt que pousser l'ennemi après coup) ; séparer zone touchable et corps (plutôt que grossir le corps, qui changerait les déplacements et le contact) ; une animation purement visuelle branchée sur un signal de ramassage (plutôt que retarder l'ajout d'or).

## Contraintes

- Données JSON validées, interface en code, pas d'autoload, pas de `.uid`/`.import` écrits par les agents, `##` et typage statique.
- Les chiffres de dégâts, les tours et les compétences ne changent pas de comportement hormis la zone touchable plus grande.

## Laissé au constructeur

L'apparence exacte de la pièce volante et du « +N », et le point d'arrivée précis sur le compteur.
