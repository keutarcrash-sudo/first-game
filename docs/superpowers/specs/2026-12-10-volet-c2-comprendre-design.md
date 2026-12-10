# Volet C2 — Comprendre le jeu : Design (court)

> **Date** : 2026-12-10
> **Statut** : validé par l'utilisateur (« oui ça me va, écris le design »)
> **Suit** : C1. Retours du testeur : « ajouter de meilleurs descriptifs de chaque choix, ex : ça veut dire quoi "combine marque + canon" » ; « on comprend pas comment le niveau du héros monte, y'a combien de niveaux ? ». L'utilisateur : « plus de visibilité sur l'avancée de nos niveaux, peut-être une barre de progression ».

## Ce qui est fait

1. **Lignes de combo générées.** Sous une carte qui active un combo, la ligne écrite à la main « Combine avec : Marque + Canon » est remplacée par une phrase **générée depuis les données du combo** (source, état, multiplicateur), par ex. « Combo : un ennemi **marqué** touché par un **canon** prend **×2** dégâts ». La clé `combines_with` des cartes n'est plus affichée.
2. **Tous les textes relus.** Cartes, objets, cases de la toile, compétences, spécialisations : chaque description dit exactement ce que fait l'effet, avec ses chiffres réels (pris dans les effets). **Aucune valeur ne change** (l'équilibrage est C3).
3. **Niveau du héros visible**, barre « Niv. N ▓▓▓░░ x / y cristaux → niv. N+1 » :
   - écran de choix du héros (une barre par héros) ;
   - fin de vague : la barre apparaît avec « +N cristaux » ; si un niveau est passé, bannière « NIVEAU N ! +1 case dans l'arbre » ;
   - écran de mort : barre avant → après la partie ;
   - toile : barre en haut, à côté des cristaux ; bouton « ? » qui explique en 3 lignes comment on gagne des cristaux et à quoi sert le niveau (pas de niveau maximum).
4. **Désignation au clic** : le clic pour désigner une cible et le viseur qui s'allume au survol utilisent la zone touchable (celle des tirs depuis C1), plus le rayon du corps.

## Approche

Une seule façon raisonnable : générer ce qui peut l'être depuis les données (lignes de combo, barre de niveau à partir des règles de `SkillWeb`) pour que les textes restent justes quand C3 changera les valeurs, et réécrire à la main le reste des descriptions dans les fichiers de données.

## Contraintes

Données JSON validées ; interface en code ; pas d'autoload ; pas de `.uid`/`.import` écrits par les agents ; `##` et typage statique ; textes en français, courts.

## Laissé au constructeur

La mise en forme exacte de la barre et de la bannière, dans le style néon BD.
