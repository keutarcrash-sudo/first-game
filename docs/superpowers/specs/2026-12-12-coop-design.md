# Coop en ligne : Design

> **Date** : 2026-12-12
> **Statut** : en relecture par l'utilisateur (questions du relecteur tranchées le 2026-12-12)
> **Remplace** la règle « Pas de multijoueur » de `design/game-brief.md`.
> **Met en pause** : volet C3 (équilibrage), voir `production/reprise.md`.

---

## 1. Intention (mots de l'utilisateur)

- « Ce qui me fait vibrer, c'est de jouer avec des potes » ; « j'ai pensé ce jeu pour jouer à plusieurs » ; un ami a testé et veut jouer ensemble. « Le projet va se décider beaucoup autour de ça. »
- Les potes jouent **chacun chez soi, en ligne**.
- Pendant les vagues : « on accompagne le cristal tous ensemble dans le même objectif, on défonce tout le monde, on se fait plaisir », et chacun construit son build.
- Entre les vagues, deux façons de décider, **dès la première version**, choisies avant la partie : **Dictat pur** et **Démocrachie**. La Démocrachie est volontairement chaotique : « ça peut vite devenir à chier si on se met pas d'accord », ce qui donne de l'importance au vocal et à la coordination (« on place notre gel en G3 »).
- Le hasard tranche les désaccords : « s'ils n'arrivent pas à se mettre d'accord, tant pis pour eux, c'est le random ». C'est ce hasard qui pousse à discuter.
- Mourir doit avoir « un impact sur l'équipe », mais sans attendre la vague suivante.

## 2. Objectifs, non-objectifs, anti-objectifs

**Objectifs**
- Une partie de **2 ou 3 joueurs** en ligne, dans le navigateur (version itch.io), qui rejoignent avec un **code**.
- Les deux modes de décision, Dictat pur et Démocrachie, avec le **quadrillage** de la carte.
- Une **cagnotte d'or d'équipe** et une **mort qui coûte** à l'équipe.
- La **progression reste personnelle** et compte en solo comme en coop (cristaux, niveaux, toile, déblocages).
- Le **solo reste intact** : mêmes règles, même ressenti, aucune régression.

**Non-objectifs (plus tard, autres chantiers)**
- Un 4ᵉ joueur et de nouveaux héros pensés pour l'équipe (soigneur, tank, bouclier, maître du temps, maître des monstres…).
- Cartes, toile et combos d'**équipe** (un « crew » qui développe des procs entre ses héros).
- Une partie qui continue quand le créateur part.
- La version PC téléchargeable en coop, un classement, des comptes en ligne, du matchmaking avec des inconnus.
- Le chat vocal dans le jeu : les joueurs utilisent Discord ou autre.

**Anti-objectifs (raté même si ça marche)**
- Un héros qui saccade, se téléporte, ou des tirs qui ne partent pas au clic : le jeu est un jeu d'esquive et de visée, la réactivité de **son propre héros** prime.
- Des écrans différents d'un joueur à l'autre : le même ennemi mort pour l'un et vivant pour l'autre, une cagnotte différente.
- Un joueur qui bloque l'équipe indéfiniment entre deux vagues.
- Un solo devenu plus lent, plus compliqué ou cassé à cause de la coop.

## 3. Contraintes

- Godot 4.7.2, GDScript, export web (threads décochés, sans débogage, fichiers `index.*`), publié sur itch.io.
- Le code existant (~21 000 lignes) est écrit pour **un seul héros** : `main.gd` tient une seule référence `_hero`, un seul `PlayerModifiers`, un seul `TowerReserve`, une seule sauvegarde.
- Le hasard est utilisé à beaucoup d'endroits (cartes, objets, carte du monde, tours, ennemis, effets visuels) : en ligne, **seul l'hôte tire au sort ce qui compte** (voir §5.2).
- Règles du projet : données en JSON validées, interface en code, pas d'autoload, `##` et typage statique, textes en français, pas de `.uid`/`.import` écrits à la main.
- Rien d'autre à installer pour les joueurs : un lien itch.io et un code.

## 4. Les règles de la coop

### 4.1 Salon

- Le menu de départ propose **Solo** ou **Coop**.
- **Créer une partie** : le créateur (l'**hôte**) reçoit un **code court** (4 caractères, sans lettres ambiguës, ex. `KX7Q`) à donner à ses potes.
- **Rejoindre** : taper le code. 3 joueurs maximum, hôte compris.
- Dans le salon, chacun voit les autres, **choisit son héros** parmi ceux qu'il a débloqués. **Deux joueurs peuvent prendre le même héros.**
- L'hôte choisit le **mode** (Dictat pur ou Démocrachie) et peut **désactiver le compte à rebours** (§4.4). Il lance la partie quand tout le monde est prêt.
- Chacun arrive avec **sa propre toile** et ses déblocages, lus dans **son** navigateur.

### 4.2 Pendant une vague

- Chaque joueur dirige **son héros** comme en solo (ZQSD, tir vers la souris, clic droit, A, E, R). Les objets sont passifs (magasin, trésor) : objets passifs par joueur à l'étape 3.
- **Désignation de cible des tours (clic gauche)** : chacun peut désigner ; la **dernière désignation** l'emporte (choix du constructeur, à revoir aux tests).
- **Or au sol** : tout héros peut le ramasser ; il va dans la **cagnotte d'équipe**.
- Les ennemis, les tours, le cristal, les zones annoncées sont **les mêmes pour tous**.
- **Caméra** : chacune suit son propre héros ; le pointeur vers le cristal et les alertes de tours restent.
- Les autres héros sont reconnaissables (pseudo au-dessus et couleur d'équipe ; leurs barres de PV sont visibles).

### 4.3 Cagnotte et mort

- **Une seule cagnotte d'or**, partagée par l'équipe. Elle paie les tours, les améliorations de tours et les achats au magasin.
- **Mort d'un héros** : il **revient tout de suite**, au cristal, avec **50 % de ses PV** et **ses compétences en recharge**.
- **Le prix du retour** monte à chaque mort de la partie (ex. 20 %, puis 35 %, puis 50 % de la cagnotte, avec un minimum en or). **La cagnotte paie d'abord ; ce qui manque, le cristal le paie en PV** (« la cagnotte paie, puis le cristal saigne »). La conversion or → PV du cristal et la courbe sont réglées avec l'outil d'équilibrage (`tools/balance/`).
- **Défaite** : le cristal tombe à 0 PV. (Un héros ne fait plus perdre la partie en coop.) Un retour payé par le cristal qui le fait tomber à 0 fait perdre la partie.
- En **solo**, rien ne change : la mort du héros fait perdre la partie.

### 4.4 Entre les vagues : les deux modes

**Commun aux deux modes**
- **Quadrillage façon bataille navale** sur la carte pendant la préparation : colonnes A, B, C…, lignes 1, 2, 3…, assez gros pour viser une zone (taille de case réglable en données). Il sert à s'annoncer les positions à la voix.
- **Entre les vagues, la partie est figée pour tout le monde**, comme en solo (pas de déplacement, pas d'or à ramasser). Le ralenti des gros impacts devient un effet visuel local, il ne fige plus la partie.
- **Un compte à rebours par écran de décision** : carte du monde, magasin, préparation des tours (ex. 45 s chacun, réglables en données). À zéro, ce qui est décidé est appliqué et on passe à la suite. **Sans compte à rebours** (coupé par l'hôte dans le salon) : chaque joueur clique « Prêt » ; quand tous sont prêts on passe à la suite, et l'hôte peut forcer la suite à tout moment. *(Choix de Claude, validé.)*
- **Cartes** : chacun choisit **sa** carte parmi 3, sur son écran, en même temps. Les cartes vont dans **son** build (§4.6). **Relancer ses cartes** est payé par la cagnotte, et tout joueur peut le faire dans les deux modes. *(Choix de Claude, validé.)*
- **Repos** : soigne **tous les héros**. Le choix « soigner les héros ou réparer le cristal » suit le mode (le dictateur décide, ou vote). **Trésor** : chacun reçoit son objet ; une carte qui donne des tours (« Plans ») les met dans la réserve commune. *(Choix de Claude, validé.)*

**Dictat pur**
- **Le créateur de la partie décide de tout pour l'équipe** : achats, améliorations et placement des tours, suite sur la carte du monde, achats au magasin. Au magasin, il choisit **à qui va chaque objet** acheté. Les autres le conseillent à la voix.
- Les autres voient en direct ce qu'il fait (tours posées, lieu survolé).

**Démocrachie**
- **Achats** : chacun prépare sa liste d'achats (tours, améliorations, évolutions, fusions) dans la limite de la cagnotte. **Règle de majorité par exemplaire** : le k-ième exemplaire d'un article est acheté si une **majorité** de joueurs (plus de la moitié de ceux qui ont voté) en a demandé au moins k. Exemple : toi 2 canons + 1 glace, ton pote 1 canon + 1 glace, le 3ᵉ 1 mortier → **1 canon et 1 glace** (le 2ᵉ canon et le mortier n'ont qu'1 voix sur 3). Si la cagnotte ne suffit pas pour tout, on achète d'abord les exemplaires les plus votés ; égalité → tirage au sort. Les choix de branche d'une amélioration se votent de la même façon (ce sont des articles distincts).
- **Placement** : à **chaque** vague, **toutes** les tours de la réserve (anciennes comprises, puisqu'elles reviennent dans la réserve à la fin de chaque vague) sont replacées à la moyenne. Chacun place toutes les tours où il veut. Chaque tour est posée à la **position moyenne** de ses placements. Les tours d'un même type sont repérées par un numéro (« canon 1 », « canon 2 », « glace 1 ») pour que tout le monde parle de la même. Si la position moyenne n'est pas valable (hors terrain, sur le chemin, sur une autre tour), la tour est posée à l'emplacement valable le plus proche.
- **Carte du monde** : chacun vote pour un lieu ; la **majorité** l'emporte.
- **Magasin** : chacun propose des achats de la forme « tel objet pour tel joueur » (ou la réparation du cristal) ; la même règle de majorité par exemplaire s'applique, dans la limite de la cagnotte.
- **Égalité** (aucune majorité, par ex. 3 votes pour 3 choix, ou 1 contre 1 à deux) : **tirage au sort immédiat** entre les choix à égalité. Pas de second vote.
- Un joueur qui n'a rien voté ou rien placé à la fin du compte à rebours ne compte pas pour ce choix. Si personne n'a voté, tirage au sort parmi toutes les options.

### 4.5 Difficulté selon le nombre de joueurs

- Les vagues suivent la courbe de C3, multipliée par un facteur selon le nombre de joueurs (plus d'ennemis, plus de PV). Les facteurs viennent de l'outil d'équilibrage ; ils sont en données.
- Si un joueur part, le facteur se réadapte à la vague suivante.

### 4.6 Progression personnelle

- Chaque joueur **gagne ses cristaux, ses niveaux et ses déblocages** pour **son** héros, enregistrés dans **son** navigateur, comme en solo.
- Ses cartes, ses objets, ses compétences et sa toile ne s'appliquent qu'à **son** héros. Les effets qui touchent les tours ou le cristal (cartes de tours, cases communes de la toile) **s'additionnent** entre joueurs selon les règles existantes (choix du constructeur ; à surveiller aux tests).

### 4.7 Déconnexion

- Un joueur qui part : son héros disparaît, la difficulté se réadapte à la vague suivante. Il peut **revenir avec le code** et reprend son héros (PV pleins, build conservé par l'hôte).
- L'**hôte** qui part : la partie s'arrête pour tout le monde (écran « L'hôte a quitté la partie »). Les cristaux déjà gagnés restent acquis.

## 5. Comment on le construit

### 5.1 Approches considérées

| | 1. **Liaison directe entre navigateurs (choisie)** | 2. Tout passe par un serveur relais | 3. La partie tourne sur un serveur |
|---|---|---|---|
| Principe | Un petit serveur sert seulement à se trouver grâce au code ; ensuite les navigateurs se parlent directement (WebRTC) | Tous les messages transitent par un serveur | Un serveur Godot fait tourner la partie, tous les joueurs sont invités |
| Réactivité | Meilleure | Un détour | Bonne |
| Fiabilité | Certaines box bloquent la liaison directe : relais de secours (TURN) nécessaire | Se connecte toujours | Se connecte toujours ; survit au départ du créateur |
| Coût | Petit serveur gratuit + relais de secours | Serveur qui supporte tout le trafic | Vrai serveur de jeu permanent |
| Godot | Prévu pour le web : `WebRTCMultiplayerPeer` + outils multijoueur intégrés | Un navigateur ne peut pas être serveur : relais à écrire nous-mêmes | Grosse réorganisation |

**Choisie par l'utilisateur : la 1**, parce que c'est la façon prévue par Godot pour un jeu web, la plus réactive pour l'esquive et la visée, et presque gratuite. La 3 est trop lourde pour un projet indé ; la 2 demande d'écrire un relais que la 1 évite.

### 5.2 Architecture décidée

- **L'hôte fait tourner la vraie partie** (ennemis, tours, cristal, or, cagnotte, vagues, votes, tirages au sort). Les autres envoient **leurs actions** (déplacement, visée, tirs, compétences, objets, votes, placements, choix de carte) et **affichent l'état** renvoyé par l'hôte.
- **Son propre héros répond tout de suite** sur son écran (déplacement prédit localement, puis corrigé en douceur par l'hôte) ; les autres héros et les ennemis sont lissés entre deux mises à jour.
- **Seul l'hôte tire au sort** ce qui change la partie (offres de cartes de chacun, objets, carte du monde, égalités, ennemis, tours). Les effets purement visuels peuvent rester tirés au sort sur chaque écran.
- Godot : `WebRTCMultiplayerPeer` (natif dans l'export web) et l'API multijoueur haut niveau (RPC, et `MultiplayerSpawner` / `MultiplayerSynchronizer` là où ils conviennent).
- **Serveur pour se trouver** (signalisation) : un petit service qui associe un code à une partie et transmet les messages de connexion. Hébergé gratuitement ; l'utilisateur crée le compte, guidé pas à pas. **Relais de secours (TURN)** pour les box qui bloquent : une offre gratuite à vérifier au moment de l'étape 1.
- **Le solo garde son chemin actuel.** La coop passe par une couche « session » : en solo, elle est locale et transparente.
- Le code doit passer d'**un** héros à **une liste de joueurs** (héros, modificateurs, sauvegarde, réserve) : c'est le plus gros du travail de réorganisation.

### 5.3 Étapes du chantier (un plan par étape)

1. **Salon et connexion** : menu Solo/Coop, serveur pour se trouver, code, rejoindre, choix des héros, choix du mode, lancement. Fin d'étape : 3 navigateurs se retrouvent dans le même salon.
2. **Plusieurs héros pendant une vague** : la partie de l'hôte vue et jouée par tous, héros synchronisés et réactifs, ennemis, tours, cristal, or.
3. **Cagnotte, mort qui coûte, cartes** : cagnotte d'équipe, retour instantané payé par la cagnotte puis le cristal, choix de cartes par joueur, trésor et repos, progression personnelle.
4. **Dictat pur et Démocrachie** : quadrillage, compte à rebours, votes, moyenne des positions, tirages au sort, magasin et carte du monde dans les deux modes.
5. **Difficulté selon le nombre de joueurs et déconnexions** : facteurs réglés avec l'outil d'équilibrage, départ et retour d'un joueur, départ de l'hôte.

Chaque étape se termine par une partie testée et des captures d'écran gardées dans `production/qa/evidence/`.

## 6. Laissé au constructeur

- Les chiffres : prix du retour et conversion en PV du cristal, facteurs de difficulté, durée du compte à rebours, taille des cases du quadrillage. Réglés avec `tools/balance/`, en données.
- Le format des messages réseau, la fréquence des mises à jour, la façon de lisser et de corriger.
- Le choix de l'hébergeur du serveur pour se trouver et du relais de secours, à condition qu'ils soient gratuits pour quelques parties entre amis.
- L'apparence du salon, des votes, du quadrillage, des pseudos et couleurs d'équipe, dans le style néon BD.
- Comment tester à plusieurs dans le cloud (plusieurs navigateurs sur une même machine).
