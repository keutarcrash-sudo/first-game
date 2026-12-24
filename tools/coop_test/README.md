# Test coop à 3 navigateurs

Test réel du salon coop (Chromium + Playwright, vraie connexion WebRTC).

```
GODOT=/chemin/vers/godot OUT=/dossier/temporaire tools/coop_test/run.sh [scénario]
```

Scénarios : `three_browsers` (défaut, salon à 3 joueurs, `THREE_BROWSERS OK`), `wave_together`
(hôte + 1 invité jouent une vague, `WAVE TOGETHER OK`) et `between_waves` (cagnotte, cartes par joueur, trésor, mort qui coûte, fin de partie (F9, export debug) et écran de fin de l'invité avec « Arbre » / retour, `BETWEEN WAVES OK`) `dictat` (coop 4a, export debug, `DICTAT OK`) et `democrachie` (coop 4b, export debug, `DEMOCRACHIE OK`). `SKIP_EXPORT=1` réutilise l'export déjà présent
dans `$OUT`.

Pour l'export seulement, `run.sh` remplace `signaling_url` de `assets/data/net.json` par
`ws://localhost:8787` et remet le fichier d'origine à la sortie (même en cas d'échec).

`run.sh` copie `export_presets.cfg` (préréglage Web, threads décochés) à la racine le temps
de l'export, puis le retire. S'il existe déjà un `export_presets.cfg` à la racine (le tien),
le test s'arrête sans y toucher. L'export va dans `$OUT` (jamais dans le dépôt). Il lance ensuite
le serveur de signalisation (port 8787) et un
serveur HTTP (port 8080), puis `three_browsers.js`.

Prérequis : modèles d'export Godot 4.7.2 (gabarit web sans threads), Node, `playwright`.

Le jeu dessine dans un canvas : le script clique par coordonnées (fenêtre 1280x900, mise en
page mesurée à 3 joueurs) et lit l'état dans la console (`[coop] view=... code=... players=N`,
`[coop] error=...`). Si la mise en page du salon change, ajuster les coordonnées en tête du
script. Captures conservées : `production/qa/evidence/coop-etape1-*.png` (échelle 2).

## Scénario `wave_together`

Lit `[coop] tick heroes= enemies= coins= towers= phase= wave=` (toutes les 2 s, hôte et invité ; la ligne
de l'hôte ajoute `guests=<pair>:<x>,<y>` : la position que l'hôte voit pour le héros de chaque invité).
Phases : 0 combat, 1 construction, 2 choix de carte, 4 carte du monde. Vérifie : même passage de phase des
deux côtés, héros invité qui avance quand l'invité maintient D, nombre d'ennemis identique à ±2, fin de vague
simultanée. Captures 2a : écrites dans `$OUT` (`coop-etape2a-*.png`), celles de `production/qa/evidence/` ne sont plus touchées par un relancement. Le clic « C'EST PARTI ! » de
la carte du monde est en (1090, 830).

### Étape 2b : compétences et effets (même scénario)

La ligne `[coop] tick …` gagne en fin de ligne, hôte et invité, trois compteurs cumulés depuis le début :
`fx=<n> hits=<n> casts=<n>`. Sens :

| champ | hôte | invité |
|---|---|---|
| `fx` | entrées d'effets envoyées dans le canal `_fx` (hors coups) | entrées d'effets reçues et appliquées (hors coups) |
| `hits` | entrées de coups envoyées (cumulées par ennemi et source dans un lot) | entrées de coups appliquées à un ennemi affiché |
| `casts` | lancers de l'invité acceptés (`cast ... ok=true`) | lancers envoyés à l'hôte |

La ligne de l'hôte porte aussi `designated=<id>` : l'identifiant réseau de l'ennemi actuellement désigné
(le dernier désigné l'emporte, hôte compris), ou `-1` s'il n'y en a pas.
L'hôte écrit en plus `[coop] cast peer=<n> slot=<emplacement> ok=<true|false>` à chaque lancer d'un invité, et
l'invité écrit `[coop] got fx` / `[coop] got hit` (au plus deux fois par seconde par sorte) quand un effet ou un coup
vient d'être appliqué : le script déclenche la capture sur cette ligne (la ligne `tick` n'arrive que toutes les 2 s).

Le scénario vérifie : désignation (clic gauche de l'invité sur un ennemi, `designated` > 0 chez l'hôte),
clic droit de l'invité (`cast ... slot=primary ok=true`, `casts` et `hits` de l'invité augmentent), clic droit de
l'hôte (`fx` de l'invité augmente), compteurs d'ennemis à ±2 (comparés au relevé de l'invité le plus proche
dans le temps, les deux lignes `tick` ayant des minuteurs indépendants).

Les ennemis n'ont pas de position dans la console et le chemin change à chaque partie : `find_enemy.py` (Pillow + numpy)
repère un gobelin vert sur une capture, le script clique dessus. Les effets durent moins d'une seconde alors qu'une
capture Playwright en prend plusieurs avec le rendu logiciel : les captures 2b sont donc lues directement sur le canvas
WebGL à l'image suivante du jeu (`requestAnimationFrame` enveloppé, `toDataURL`), pleine résolution (2560x1800, échelle 2).
Captures : `production/qa/evidence/coop-etape2b-*.png` (lancer de l'invité, compétence de l'hôte vue par l'invité, chiffres
de dégâts, pseudo et couleur des deux côtés, ennemi désigné vu des deux côtés).

## Étape 3 : cagnotte, cartes par joueur, mort qui coûte (scénario `between_waves`)

Les lignes `[coop] tick …` de l'hôte et de l'invité finissent par `gold=<n>` : la cagnotte vue de chaque côté
(elle doit être la même). Le scénario joue : la vague 1 (l'invité écrit `[coop] crystals +N`, capture « +N cristaux »),
puis la manche de cartes (chacun a **sa** offre ; l'hôte choisit d'abord et voit « En attente de : Joueur », l'invité
relance une fois : la cagnotte baisse de la même valeur des deux côtés, puis prend une carte :
`[coop] choice peer=2 kind=reroll ok=true` puis `kind=card ok=true`), puis la carte du monde.

Chaque nœud de la carte est un lieu (trésor, magasin, repos) et la carte est tirée au hasard à chaque partie. Le
scénario veut un **trésor** à côté du départ (`find_node.py` le repère sur une capture du canvas) : chacun reçoit sa
propre offre de trois, l'hôte prend le premier objet puis l'invité (`kind=treasure_item ok=true`). Sans trésor à côté du
départ, le scénario s'arrête avec le code 3 (`NO TREASURE NODE NEXT TO THE START`) : relancer (`SKIP_EXPORT=1`). Le
magasin et le repos ne sont pas joués ici (contrôles unitaires).

Pendant la vague 2, la mort du héros invité vient du raccourci de test **F8** de l'hôte (`DebugCheats`, tue tous les
héros sauf celui de l'hôte) : aucun ennemi ne blesse un héros avant la vague 3 (kamikazes) et le raccourci n'existe pas
dans l'export de publication. Ce scénario exporte donc en **debug** (`--export-debug`, dans `$OUT/debug`, à côté de
l'export de publication des autres scénarios ; le texte « MODE TEST » est visible en bas à droite des captures de
l'hôte). Attendu : `[coop] respawn peer=2 gold=16 crystal_hp=0.0` (20 % de la cagnotte), bandeau « Joueur revient : −16 or »
sur les deux écrans et la cagnotte qui baisse du même montant des deux côtés.

Captures conservées (`production/qa/evidence/coop-etape3-*.png`, échelle 2) : `*-cagnotte` (ligne « CAGNOTTE » des deux
HUD), `invite-cristaux`, `invite-offre-cartes`, `hote-offre-cartes`, `hote-attente`, `invite-offre-relancee`,
`invite-attente-apres-choix`, `hote-carte-du-monde`, `hote-tresor`, `invite-tresor`, `hote-tresor-attente`,
`*-retour-paye`, `*-apres-cartes`.

## Étape 4a : Dictat pur et ce qui est commun aux deux modes (scénario `dictat`)

Hôte + 1 invité (pseudos « Alice » et « Bruno »), deux parties à la suite. Export **debug** (`$OUT/debug`) pour le
raccourci **F7** : sur la carte en mode choix, il entre dans un magasin atteignable.

1. **Compte à rebours activé** : vague 1, cartes, carte en mode choix (`[coop] countdown kind=map left=45` chez l'hôte,
   `map_shown choosing=true` et `got countdown=` chez l'invité), survol d'un magasin (entouré chez l'invité), F7,
   achat d'un objet pour l'invité (`shop_give peer=2 item=…`), « Partir », quadrillage en préparation, puis personne ne
   touche à rien jusqu'à `countdown_expired kind=build` : la vague 2 démarre seule.
2. **Compte à rebours désactivé** (case du salon décochée) : « Prêt » sur la carte, puis en préparation l'invité clique
   (« Prêts : 1/2 »), l'hôte clique (`all_ready kind=build`) et la vague démarre. « Prêts : 2/2 » n'est pas capturable :
   l'hôte l'envoie dans la même image que le masquage du bouton, aucun des deux écrans ne le dessine.

Sortie : `DICTAT OK` (code 0), `DICTAT FAIL: <étape>` (code 1, les deux écrans sont gardés dans `$DEBUG_DIR`, par défaut
`/tmp/coop-dictat-debug`), code 3 si la carte tirée n'a pas de magasin à côté du départ (`NO SHOP NEXT TO THE START` :
relancer avec `SKIP_EXPORT=1`). Les positions des cartes d'objets, de « Pour qui ? » et de « Partir » sont en tête du
script. Captures conservées : `production/qa/evidence/coop-etape4a-{hote,invite}-*.png` (échelle 2).

## Étape 4b : Démocrachie (scénario `democrachie`)

Hôte + 1 invité (« Alice » et « Bruno »), mode **Démocrachie** (choisi par l'hôte dans le salon), compte à rebours activé,
export **debug** (comme `dictat`). Compter une dizaine de minutes.

1. Première préparation : personne ne prévoit rien (`plan_resolved bought=0 placed=0`) ; vague 1 jouée, une carte chacun.
2. Carte du monde : l'hôte et l'invité votent pour **deux lieux différents** (pastilles aux couleurs des joueurs) ;
   à zéro, `vote_resolved kind=map result=<un des deux> tie=true`, même résultat chez l'invité.
3. Préparation : chacun prévoit « Canon 1 » à son propre endroit ; à zéro, `bought=1 placed=1` et la tour est posée au
   milieu des deux (positions monde lues dans la console).
4. Vague 2 (terminée par le raccourci **F4** : des héros immobiles peuvent la perdre selon la carte), lieu tiré sans vote, puis préparation avec une tour possédée : barre de réserve étiquetée, « Canon 1 » posé
   en fantôme, panneau d'amélioration en mode plan.

Lignes de console ajoutées pour ce scénario : `[coop] plan peer=<n> buys=<n> spots=<n> at=<étiquette>:<x>,<y>;…` et
`[coop] tower_placed label=<étiquette> at=<x>,<y>` (hôte, coordonnées monde).

Sortie : `DEMOCRACHIE OK` (code 0), `DEMOCRACHIE FAIL: <étape>` (code 1, écrans dans `/tmp/coop-democrachie-debug`),
code 3 s'il n'y a qu'un lieu à côté du départ (`ONLY ONE PLACE NEXT TO THE START` : relancer avec `SKIP_EXPORT=1`).
Les points cliqués sur le terrain sont en tête du script. Captures conservées :
`production/qa/evidence/coop-etape4b-{hote,invite}-*.png` (échelle 2).

`between_waves` sort aussi avec le code 3 quand il n'y a pas de trésor à côté du départ : relancer. Lancer les scénarios
réécrit les captures des étapes précédentes dans `production/qa/evidence/` : `git checkout` celles qu'on ne veut pas changer.
