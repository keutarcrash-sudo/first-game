# Tours T2c — Liens entre tours voisines et reliques de tours : Design

> **Date** : 2026-11-28
> **Statut** : en relecture par l'utilisateur
> **Suit** : T2b (évolutions). Contenu validé avec l'utilisateur dans la proposition « plus riche » (« tout me va ! ») ; T2d (fusions + boost par l'ultime) viendra ensuite.

---

## 1. Intention

Ajouter deux couches de build : le **placement** compte (deux tours de types différents posées côte à côte forment un **lien** avec un bonus de duo), et de nouveaux **objets « reliques »** changent les règles des tours. Toujours l'esprit « god run » : des combinaisons qui s'empilent.

## 2. Ce qui a été validé avec l'utilisateur

- Les 8 liens et les 6 reliques ci-dessous (noms et idées), dans le découpage T2b → T2c → T2d.
- Les valeurs chiffrées et les règles fines du présent document sont des **propositions de Claude**, réglables en données.

## 3. Les liens

### 3.1 Règle générale

| Élément | Règle |
|---|---|
| Formation | deux tours posées de **types différents** dont les centres sont à **120 px** ou moins |
| Nombre | une tour peut être dans plusieurs liens (avec des voisines différentes) ; deux mêmes types ne comptent qu'**une fois** par paire de tours |
| Visuel | un trait néon entre les deux tours, de la couleur du lien, et le nom du lien au survol de l'une d'elles ; en construction, l'aperçu de pose montre les liens que la tour formerait |
| Niveau / évolution | les liens marchent dès le niveau 1, évoluées ou non |
| Fin de vague | les liens disparaissent avec les tours et se reforment à la pose suivante |

### 3.2 Les 8 liens

| Duo | Lien | Effet |
|---|---|---|
| Lance-flammes + Glace | **Vapeur** | toutes les 3 s, un nuage de vapeur (rayon 70, 2 s) entre les deux tours : ralentit de 30 % et **trempe** 2 s |
| Tesla + Glace | **Supraconducteur** | chaque coup de la Tesla gèle 0,3 s (en respectant le temps d'attente avant de regeler) |
| Mortier + Lance-flammes | **Bombe incendiaire** | les ennemis touchés par l'explosion du mortier **brûlent** (6 dégâts/s, 3 s) |
| Canon + Tesla | **Obus chargés** | chaque obus qui touche libère une **étincelle** vers l'ennemi le plus proche à 100 px (6 dégâts) |
| Mortier + Glace | **Grêle** | les explosions du mortier ralentissent de 40 % pendant 1,5 s |
| Canon + Mortier | **Barrage** | les deux tours tirent **20 % plus vite** |
| Tesla + Lance-flammes | **Plasma** | la Tesla fait **×2** sur les ennemis en feu |
| Amplificateur + n'importe quelle tour | **Résonance** | le bonus de dégâts de l'amplificateur passe de +25 % à **+40 %** sur cette tour |

Le lien « Bombe incendiaire » s'appelle ainsi pour ne pas se confondre avec la branche **Napalm** du lance-flammes.

## 4. Les 6 reliques (nouveaux objets)

Objets passifs comme les 12 existants (magasin, trésor, prix selon la rareté, une seule fois chacun, ouverts à tous les héros).

| Relique | Rareté | Effet |
|---|---|---|
| **Tourelles jumelles** | épique | le canon et le mortier tirent **2 projectiles** par tir (légèrement écartés) |
| **Batterie** | rare | chaque ennemi tué par une tour réduit de **0,5 s** la recharge de ta compétence ultime (R) |
| **Recyclage** | peu commune | **+1 or** par ennemi tué par une tour |
| **Fondations renforcées** | rare | les tours posées à moins de **100 px du trajet** du cristal font **+20 %** de dégâts |
| **Mécano** | peu commune | les améliorations coûtent **30 % de moins** (se multiplie avec Plans d'ingénieur et Ingénieur chevronné) |
| **Kit de terrain** | rare | **+1 tour de base gratuite** de chaque type débloqué tout de suite, puis à chaque nouveau monde |

« Tué par une tour » = le coup mortel vient d'une tour (sources de dégâts des tours, effets en chaîne compris), pas du héros ni de ses compétences.

## 4bis. Précisions (relecture du design)

- **« Tué par une tour »** *(choix de Claude)* :
  - Chaque coup porte l'information « vient d'une tour » ou « vient du héros ». Cela vaut aussi pour les effets en chaîne et les dégâts de liens.
  - Une brûlure appartient au **dernier** qui l'a posée ou rafraîchie.
  - Le coup mortel décide qui a tué l'ennemi.
- **Batterie** *(choix de Claude)* : un ennemi tué par une tour retire 0,5 s à la recharge en cours de l'ultime (R). Rien ne se passe si R est verrouillée ou déjà prête.
- **Recyclage** *(choix de Claude)* : le +1 or s'ajoute **après** les multiplicateurs d'or (Bourse percée). Il tombe au sol comme le reste de l'or.
- **Fondations renforcées** *(choix de Claude)* :
  - La distance se mesure au tracé du trajet de la vague, connu dès la construction. Elle est fixée au moment de la pose.
  - Le bonus couvre tous les dégâts de la tour : coups, dégâts continus et effets de liens.
  - Il ne fait rien sur un amplificateur.
- **Kit de terrain** *(choix de Claude)* : il donne une tour de chaque type débloqué, **amplificateur compris**.
- **Tourelles jumelles** *(choix de Claude)* :
  - **Canon :** chaque tir du canon est doublé, quel que soit ce tir (Perforant niveau 3 : 4 obus ; Canon de siège : 2 obus géants).
  - **Mortier :** seul son obus principal est doublé, pas les obus en plus du Bombardement, pour éviter l'explosion du nombre d'obus. Le second obus tombe 40 px plus loin.
- **Plusieurs liens identiques** *(choix de Claude)* : une tour ne profite **qu'une fois** de chaque type de lien. Un canon entre deux mortiers a un seul Barrage.
- **Barrage et l'amplificateur** *(choix de Claude)* : les +20 % de Barrage **se multiplient** avec la cadence de l'amplificateur et les autres bonus.
- **Résonance** *(choix de Claude)* :
  - Le bonus de dégâts de **cet** amplificateur passe à 0,40 (au lieu de 0,25) pour la tour liée.
  - Avec plusieurs amplificateurs, on garde le plus fort, comme avant.
  - Surrégime et Nexus ne changent pas.
- **Vapeur** *(choix de Claude)* :
  - Le nuage apparaît sur l'ennemi le plus proche du milieu des deux tours, dans un rayon de 140 px.
  - S'il n'y a pas d'ennemi, pas de nuage.
  - Chaque paire glace et lance-flammes a son nuage.
- **Supraconducteur** *(choix de Claude)* :
  - Seul le **premier ennemi** touché par chaque éclair gèle 0,3 s.
  - Ce gel court **n'arme pas** le temps d'attente avant de regeler, pour ne pas gêner le gel normal de la glace.
- **Grêle et Bombe incendiaire** *(choix de Claude)* : ils s'appliquent à l'explosion principale du mortier et aux petites explosions de la Grappe, mais pas aux cratères.
- **Mécano** *(réponse du projet)* : il réutilise l'effet « coût des améliorations ×0,7 », déjà multiplié avec Plans d'ingénieur et Ingénieur chevronné. Les objets doivent accepter ce type d'effet.
- **Mode test** *(réponse du projet)* : F3 donne déjà tous les objets, donc aussi les reliques.

## 5. Non-objectifs

- Pas de fusions ni de boost par l'ultime (T2d), pas de tours attaquables (T3).
- Les tours, branches et évolutions existantes ne changent pas hors des effets ci-dessus.

## 6. Approche

| Approche | Pour | Contre |
|---|---|---|
| **1. Les liens calculés par le placeur, lus par les comportements (choisie)** : le placeur recalcule la liste des liens à chaque pose ou reprise ; chaque comportement demande « quels liens me touchent ? » comme il demande déjà les bonus de l'amplificateur ; liens et reliques décrits en données | Même modèle que l'amplificateur et le Nexus ; un seul endroit calcule les liens ; ajouter un lien = données + un petit effet | Les comportements gagnent quelques lectures |
| 2. Chaque tour cherche elle-même ses voisines à chaque image | Rien de central | Calculs répétés et doubles ; risque d'incohérences entre deux tours d'un même lien |

## 7. Contraintes

- Règles du projet : données JSON validées (liens dans `towers.json` ou un fichier dédié, reliques dans `items.json`, clés requises), interface en code, pas d'autoload, pas de `.uid`/`.import` écrits par les agents, `##` et typage statique.
- Effets en chaîne (étincelles, nuages) via le plafond par image ; tout est effacé hors combat.
- Les dégâts des liens profitent des multiplicateurs existants et apparaissent dans les chiffres de dégâts.
- Le mode test (F1–F4) reste utilisable pour tout essayer ; F3 donne aussi les reliques.

## 8. Ce qui est laissé au constructeur

- Les effets visuels (traits de lien, nuage, étincelle), dans le style néon BD.
- L'emplacement des données des liens.
- Comment « tué par une tour » est retenu sur l'ennemi.

## 9. Questions ouvertes

Aucune (points de relecture tranchés au §4bis).
