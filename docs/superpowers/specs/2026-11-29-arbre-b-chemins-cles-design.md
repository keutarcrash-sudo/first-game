# Arbre B — Chemins de build, cases remarquables et cases clés : Design

> **Date** : 2026-11-29
> **Statut** : en relecture par l'utilisateur
> **Suit** : Arbre A (toile de 45 cases, cristaux, niveau des héros). Volet B de la refonte ; le volet C (difficulté des vagues avancées) viendra ensuite.

---

## 1. Intention

L'utilisateur veut que la toile soit « une grande partie de la richesse du contenu » : beaucoup de possibilités, des **builds « god run »** très différents, et assez de puissance pour passer les vagues trop dures sans l'arbre (volet C). Il a validé une proposition riche (« tout me va ! ») : **12 chemins** (3 par héros + 3 communs), chacun avec des petites cases, **3 cases remarquables** et **1 case clé** au bout, plus **3 zones mixtes** entre les héros, soit environ **150 cases**.

## 2. Ce qui a été validé avec l'utilisateur

- Les 12 chemins, leurs remarquables et leurs clés (§4), et les 3 zones mixtes (§5).
- **Une seule case clé active par héros.**
- Approche 1 (§7) : chaque nouvel effet est un nouveau type d'effet du carnet de bonus, lu par le système qu'il concerne.
- Découpage **B1 → B2 → B3 → B4** (§6), chaque étape jouable.

Les valeurs chiffrées sont des **propositions de Claude**, réglables en données.

## 3. Règles générales

| Élément | Règle |
|---|---|
| Chemin | ~8 petites cases (5 cristaux), 3 remarquables (15), 1 clé (40) au bout ; les petites cases du chemin donnent des bonus simples de sa famille |
| Case clé | change les règles **avec un prix à payer** ; **une seule clé posée par héros** : poser une 2e clé est refusé (« Tu as déjà une case clé : refais l'arbre pour en changer. ») |
| Toile | ~150 cases ; les 45 cases du volet A **gardent leurs ids** (les sauvegardes restent valides) mais peuvent être déplacées et reliées autrement ; les coins s'agrandissent, les chemins partent des coins vers l'extérieur, les communs autour du centre |
| Zones mixtes | entre deux coins ; atteignables depuis les deux |
| Écran | les cases clés sont dessinées plus grandes (forme distincte) ; l'infobulle montre le prix à payer en rouge |
| Cumul | un effet de case s'ajoute à ceux des cartes et objets comme les effets existants |

## 4. Les 12 chemins

### 4.1 Archer

| Chemin | Remarquables | Case clé |
|---|---|---|
| **Tireur d'élite** | *Tir chargé* : immobile 1 s → le prochain tir fait ×2 · *Point faible* : critiques sur ennemi marqué ×1,5 · *Exécution* : un coup du héros achève un ennemi sous 10 % de PV | **Un seul tir** : cadence −50 %, dégâts ×2,5, critique garanti sur un ennemi à pleine vie |
| **Mitrailleur** | *Ricochet* : chaque flèche rebondit 1 fois vers l'ennemi le plus proche (200 px) · *Rafale* : chaque 5e tir part en éventail de 3 flèches · *Adrénaline* : chaque ennemi tué donne +5 % de cadence pendant 3 s (cumul 5) | **Tempête de flèches** : +3 flèches par tir (éventail), chacune fait −60 % de dégâts |
| **Chasseur** | *Proie* : à la mort d'un ennemi marqué, la marque passe à l'ennemi le plus proche · *Instinct* : −15 % de recharge des compétences · *Piège* : la Roulade laisse un piège (40 dégâts, rayon 70, 1 fois) | **Traqueur** : −40 % de recharge des compétences, arme normale −25 % de dégâts |

### 4.2 Maître du feu

| Chemin | Remarquables | Case clé |
|---|---|---|
| **Pyromane** | *Brasier* : la brûlure du héros s'empile jusqu'à ×3 · *Feu grégeois* : un ennemi gelé peut brûler (la brûlure n'est plus empêchée par le gel) · *Combustion lente* : brûlure +50 % de durée | **Tout brûle** : tous les coups du héros et de ses compétences brûlent, brûlure ×2 de dégâts, coups directs −40 % |
| **Artificier** | *Détonation* : un ennemi en feu qui meurt explose (20 dégâts, rayon 60) · *Réaction en chaîne* : une explosion de Détonation peut en déclencher d'autres (plafond par image) · *Poudre* : Boule de feu +30 % de rayon | **Kamikaze** : chaque ennemi tué explose (25 dégâts, rayon 70), le héros prend 2 dégâts par explosion à moins de 100 px de lui |
| **Phénix** | *Chaleur vitale* : +1 PV au héros par ennemi mort en brûlant · *Aura ardente* : les ennemis à 90 px du héros brûlent (4/s) · *Cendres* : une fois par partie, le héros revient à 50 % de PV au lieu de mourir | **Corps de flamme** : les ennemis qui touchent le héros brûlent fort (12/s, 3 s) ; les PV max du héros −40 % |

### 4.3 Maître de l'eau

| Chemin | Remarquables | Case clé |
|---|---|---|
| **Glacier** | *Éclatement* : un ennemi gelé qui meurt projette 4 éclats (10 dégâts) · *Permafrost* : gel +50 % de durée · *Cœur de glace* : les ennemis gelés subissent +25 % de dégâts | **Zéro absolu** : chaque coup du héros a 15 % de chances de geler 0,8 s ; le héros et ses tours ne ralentissent plus |
| **Marée** | *Ressac* : chaque coup du héros repousse l'ennemi de 25 px · *Raz* : Raz-de-marée +40 % (dégâts et poussée) · *Noyade* : un ennemi à la fois trempé et ralenti subit 5 dégâts/s | **Déluge** : tous les ennemis sont trempés en permanence ; cadence du héros −20 % |
| **Courant** | *Conducteur* : la Tesla fait ×2 sur les ennemis trempés · *Brume* : les nuages de vapeur durent +50 % · *Synergie* : +5 % de dégâts des tours par état sur l'ennemi (brûlé, gelé, trempé, marqué, ralenti, étourdi) | **Maître des flots** : tous les coups des tours trempent 2 s ; l'arme du héros −30 % |

### 4.4 Communs (centre)

| Chemin | Remarquables | Case clé |
|---|---|---|
| **Ingénieur** (petites : portée, cadence, prix des tours) | *Tour bonus* : une tour de base gratuite d'un type débloqué au début de la partie · *Surchauffe* : les tours de niveau 3 tirent 15 % plus vite · *Atelier* : améliorations −15 % | **Architecte** : dégâts des tours +50 %, dégâts du héros −30 % |
| **Gardien** (petites : PV du cristal, PV des tours) | *Relève rapide* : les épaves se relèvent en 1 s · *Rempart* : le cristal subit −15 % de dégâts · *Réparation* : le cristal récupère 10 % de ses PV max à chaque vague réussie | **Bastion** : cristal +100 % de PV max, tes tours ont −30 % de PV |
| **Marchand** (petites : or par ennemi, or de départ, ramassage) | *Intérêts* : à chaque vague réussie, +1 or par tranche de 50 or gardés (max +10) · *Bon client* : −15 % sur les prix du magasin · *Fouineur* : un objet de plus proposé au trésor | **Avarice** : +60 % d'or gagné, une carte de moins proposée à chaque choix |

## 5. Zones mixtes

| Entre | Cases (≈4 chacune, dont 1 remarquable) | Remarquable |
|---|---|---|
| Archer et feu | petites : dégâts du héros, brûlure | **Flèches enflammées** : les critiques du héros brûlent (6/s, 3 s) |
| Feu et eau | petites : durée des états | **Vapeur brûlante** : un ennemi à la fois trempé et brûlé explose en vapeur (25 dégâts, rayon 60), une fois par ennemi |
| Eau et archer | petites : marque, ralentissement | **Flèches de givre** : un ennemi marqué est ralenti de 25 % |

## 6. Découpage

| Étape | Contenu | Jouable quand |
|---|---|---|
| **B1** | règle « une case clé par héros », forme et taille des clés à l'écran, toile agrandie (repositionnement des 45 cases + emplacements des chemins), les 3 chemins communs (Ingénieur, Gardien, Marchand) complets | les chemins communs se posent et marchent |
| **B2** | les 3 chemins de l'archer + zone eau et archer | l'archer a ses 3 builds |
| **B3** | les 3 chemins du feu + zone archer et feu | le feu a ses 3 builds |
| **B4** | les 3 chemins de l'eau + zone feu et eau | la toile complète (~150) |

Chaque étape a son plan ; le mode test (F1–F7) suffit pour tout essayer.

## 7. Approches

| Approche | Pour | Contre |
|---|---|---|
| **1. Un nouveau type d'effet par effet nouveau (choisie)** : réglage ou drapeau dans le carnet de bonus, lu par l'arme, l'ennemi, les tours, les compétences ou le cristal ; chiffres en données | Suit l'existant ; chaque effet se teste à part ; les cartes pourront les réutiliser | ~40 petits morceaux de code dans plusieurs fichiers |
| 2. Mini-langage de règles (déclencheur → condition → action) en données | Nouvelles idées sans code, une fois le moteur fait | Moteur à construire et dur à vérifier sans lancer le jeu ; beaucoup d'effets ne rentrent pas dans le moule |

## 8. Non-objectifs

- Pas de réglage de la difficulté des vagues (volet C).
- Pas de nouvelles cartes ni de nouveaux objets (les nouveaux effets pourront servir plus tard).
- Pas de nouvelles planches de dessin (effets visuels en code).

## 9. Contraintes

- Règles du projet : données JSON validées (cases, nouveaux types d'effets et leurs chiffres), interface en code, pas d'autoload, pas de `.uid`/`.import` écrits par les agents, `##` et typage statique.
- Les 45 ids du volet A restent valides ; une sauvegarde du volet A se charge sans perte.
- Effets en chaîne (explosions, éclats, ricochets) via le plafond par image existant ; tout est effacé hors combat ; chiffres de dégâts ; coups marqués « héros » ou « tour » comme aujourd'hui.
- Un prix à payer d'une clé s'applique vraiment (pas seulement affiché).

## 10. Ce qui est laissé au constructeur

- Les petites cases de chaque chemin (famille donnée au §4) et leurs valeurs.
- La disposition exacte de la toile agrandie.
- Les effets visuels (piège, aura, explosions, éclats, vapeur).

## 10bis. Précisions (relecture du design)

- **Chemins d'un autre héros** *(déjà validé au volet A : « on peut traverser, mais c'est loin »)* : un héros peut poser les cases des chemins d'un autre. Un effet qui vise une compétence ou une arme qu'il n'a pas (ex. « Boule de feu +30 % ») ne fait simplement rien pour lui ; les effets généraux (« tous les coups du héros brûlent ») marchent pour tous — c'est voulu, ce sont des builds croisés. Aucun effet ne doit planter avec un autre héros.
- **Bastion** *(choix de Claude, correction de la proposition)* : un chariot plus rapide n'était pas vraiment un prix. Nouveau prix : **cristal +100 % de PV max, tes tours ont −30 % de PV**.
- **Corps de flamme** *(choix de Claude)* : « ne peut plus être soigné » contredisait Chaleur vitale et Cendres. Nouveau prix : **les PV max du héros −40 %**.
- **Avarice** *(choix de Claude)* : les +60 % s'appliquent à l'or des ennemis tués (comme Bourse percée), pas à l'or de départ ni aux Intérêts.
- **Plafond et gains de cristaux** *(choix de Claude)* : inchangés au volet B ; le volet C les réglera avec la difficulté.
- **Sauvegarde du volet A** *(choix de Claude)* : si une case posée n'est plus reliée à son départ après le réaménagement, elle est retirée et son prix **entièrement rendu** au chargement (aucune perte).
- **Zéro absolu** *(choix de Claude)* : le prix est que **le héros et les tours de glace ne ralentissent plus les ennemis** (le gel reste).
- **Déluge** *(choix de Claude)* : le trempé permanent compte pour le gel des tours de glace comme un trempé normal (le temps d'attente avant de regeler s'applique).
- **Synergie** *(réponse du projet)* : étourdi et marqué existent déjà ; la marque compte quel que soit le héros joué.
- **Multiplicateurs** *(choix de Claude)* : *Point faible* multiplie tout le coup critique par 1,5 ; tous les multiplicateurs se **multiplient** entre eux (Tir chargé ×2 et Un seul tir ×2,5 = ×5).

## 11. Questions ouvertes

Aucune.
