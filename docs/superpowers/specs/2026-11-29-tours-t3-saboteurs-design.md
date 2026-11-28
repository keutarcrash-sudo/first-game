# Tours T3 — Saboteurs et tours attaquables : Design

> **Date** : 2026-11-29
> **Statut** : en relecture par l'utilisateur
> **Suit** : T2d (fusions, boost par l'ultime). Dernière couche du chantier des tours prévu au T1 (« T3 : tours attaquables par les ennemis »).

---

## 1. Intention

L'utilisateur veut un **combat plus vivant** : le héros ne défend plus seulement le cristal, il doit aussi **courir défendre ses tours**. Un nouvel ennemi, le **saboteur**, ignore le cristal et attaque les tours. Une tour détruite devient une **épave** que le héros peut **relever** en combat. Rien n'est jamais perdu : le build (niveaux, évolutions, légendaires) reste intact d'une vague à l'autre.

## 2. Ce qui a été validé avec l'utilisateur

- Raison : combat plus vivant, défendre ses tours.
- Tour détruite = épave hors service, **réparable en combat** par le héros (option B) ; sinon elle revient réparée dans la réserve à la vague suivante.
- **Seuls les saboteurs** attaquent les tours ; gobelins, kamikazes et artilleurs ne changent pas.
- Le brouillon du saboteur et des tours face à lui (§3, §4) : « oui ça me va ».
- Approche 1 (§7).
- Les valeurs chiffrées sont des **propositions de Claude**, réglables en données.

## 3. Le saboteur

| Élément | Règle |
|---|---|
| Apparition | à partir de la **vague 4** : 1, puis +0,5 par vague (règles `start_wave` / `base_count` / `per_wave` existantes) ; l'annonce de vague le compte (« 1 saboteur », « 2 saboteurs ») |
| Stats | PV ×0,8, vitesse ×1,3 |
| Cible | la **tour posée debout la plus proche** de lui au moment où il choisit |
| Attaque | s'arrête au contact de la tour (rayon de la tour + le sien) et la frappe **toutes les 1 s** (10 dégâts) |
| Changement de cible | quand sa tour devient une épave, il choisit la tour debout la plus proche ; il garde sa cible tant qu'elle est debout |
| Plus de tour debout | il va vers le cristal et le frappe comme un gobelin (dégâts de contact, puis disparaît) ; si une tour se relève, il la reprend pour cible |
| États | gelé ou étourdi : il ne marche pas et ne frappe pas ; poussé, aspiré, ralenti comme les autres |
| Apparence | planche du gobelin, **contour orange vif** pulsé autour de lui pour le lire d'un coup d'œil dans la foule |

Il est tué normalement par le héros, ses compétences et les tours (attribution, or, chiffres de dégâts inchangés).

## 4. Les tours attaquables

### 4.1 Vie

| Tour | PV *(proposition)* |
|---|---|
| de base (niveau 1 à 3, non évoluée) | 80 (≈ 8 coups de saboteur) |
| évoluée | ×1,5 → 120 |
| légendaire | ×2,5 → 200 |

L'amplificateur est attaquable comme les autres. Valeurs dans `towers.json`, bloc commun (pas une valeur par tour).

- La vie existe **seulement pendant le combat** : chaque tour posée commence la vague pleine, et à la fin de la vague tout est oublié (la tour retourne dans la réserve comme aujourd'hui).
- Une **barre de vie** apparaît au-dessus de la tour dès qu'elle est abîmée.
- Une tour frappée **clignote en rouge** brièvement.
- Si une tour frappée dans les **1,5 dernières secondes** est **hors de l'écran**, une **petite flèche rouge** au bord de l'écran montre où elle est (dans l'esprit du pointeur du cristal).

### 4.2 Épave

À 0 PV, la tour devient une **épave** :
- elle reste à sa place, dessinée grise et éteinte (image assombrie, halo éteint) ;
- elle **ne fait plus rien** : pas de tir, pas d'aura, pas d'effet de lien, pas de bonus d'amplificateur, de Nexus ni de Cœur du réseau ;
- elle **ne forme plus de liens** (les traits disparaissent) jusqu'à ce qu'elle se relève ;
- le boost de l'ultime ne la touche pas (et un boost en cours est perdu pour elle) ;
- les saboteurs l'ignorent.

### 4.3 Relève par le héros

- Le héros se tient à **60 px** ou moins d'une épave pendant **2 s** : un cercle de progression se remplit autour d'elle.
- S'il s'éloigne avant la fin, la progression **retombe à zéro**.
- Le héros peut tirer et lancer ses compétences pendant ce temps (il doit juste rester près).
- La tour se relève avec **50 % de ses PV** et reprend tout ce qu'elle faisait (liens recalculés).
- Pas de limite au nombre de relèves.
- Pas de réparation d'une tour abîmée mais debout : seules les épaves se relèvent.

### 4.4 Fin de vague

Épaves et tours abîmées retournent dans la réserve comme aujourd'hui ; à la vague suivante elles se reposent pleines. Rien n'est perdu.

## 5. Mode test

Nouvelle touche **F6** (debug uniquement, comme F1–F5) : fait apparaître **3 saboteurs** près du bord du terrain pendant un combat. Ainsi on teste dès la vague 1.

## 6. Non-objectifs

- Pas d'autres ennemis qui attaquent les tours (gobelins, kamikazes, artilleurs inchangés).
- Pas de perte définitive de tour.
- Pas de cartes, objets ou compétences de défense des tours pour l'instant (idées pour plus tard : « Blindage », « tes tours se relèvent seules »…).
- Pas de nouvelle planche de dessin.
- Pas de refonte de l'arbre de compétences (chantier suivant).

## 7. Approches

| Approche | Pour | Contre |
|---|---|---|
| **1. Le saboteur comme nouveau comportement d'ennemi + une vie sur chaque tour posée (choisie)** : un composant `saboteur` comme `kamikaze` et `artillery`, déclaré dans `enemy_types.json` ; chaque tour posée reçoit une petite partie « vie / épave / relève » qui vit seulement pendant le combat | Suit exactement l'existant ; peu de fichiers ; facile à tester ; rien à sauvegarder | Un futur boss qui frappe les tours devra rebrancher la même logique (la partie « vie de tour » sera prête) |
| 2. Un système de « cibles » commun (cristal et tours), chaque ennemi choisit la sienne | Prêt pour boss et futurs ennemis | Retouche le déplacement de tous les ennemis existants ; risque de casser ce qui marche pour un besoin absent |

## 8. Contraintes

- Règles du projet : données JSON validées (saboteur dans `enemy_types.json`, vie des tours dans `towers.json`, réglages de relève), interface en code, pas d'autoload, pas de `.uid`/`.import` écrits par les agents, `##` et typage statique.
- Hors combat, tout est effacé (épaves, barres, flèches, progression de relève).
- Le mode test (F1–F6) permet de tout essayer.

## 9. Ce qui est laissé au constructeur

- Les visuels exacts (contour du saboteur, épave, barre, cercle de relève, flèche), dans le style néon BD.
- Où vit l'état « vie / épave » (nœud de tour ou petit objet à part) et comment le placeur exclut les épaves des liens et bonus.
- Comment le saboteur trouve les tours posées.

## 9bis. Précisions (relecture du design, choix de Claude)

- Le saboteur frappe **dès le contact**, puis toutes les 1 s.
- Ce qu'une tour a déjà lancé avant de tomber (obus en vol, flaque de lave, nuage de vapeur) **finit normalement** ; seuls les nouveaux effets s'arrêtent.
- **F5** en plein combat : la tour garde sa fraction de vie (une tour à 50 % reste à 50 % de ses nouveaux PV).
- Les **60 px** de la relève se mesurent depuis le **centre** de la tour.

## 10. Questions ouvertes

Aucune.
