# Arbre A — Toile de compétences, cristaux et niveau des héros : Design

> **Date** : 2026-11-29
> **Statut** : en relecture par l'utilisateur
> **Suit** : les tours T1→T3. Premier des trois volets de la refonte de l'arbre de compétences (A : mécanique et première toile ; B : contenu jusqu'à ~150 cases, cases remarquables et clés ; C : difficulté des vagues avancées).

---

## 1. Intention

Aujourd'hui l'arbre (8 cases, 4 branches, sur l'écran de mort) se termine en quelques parties et n'aide pas à se spécialiser. L'utilisateur veut :

- un arbre où l'on est **obligé de choisir**, « comme dans Path of Exile » ;
- **se spécialiser dans certains héros plus que d'autres** et créer des **builds « god run »** ;
- que l'arbre soit le **cœur de la progression** : « beaucoup plus de compétences qui permettent de dépasser de plus en plus de vagues trop dures à passer sans cet arbre » ; « plein de possibilités, c'est une grande partie de la richesse du contenu » ;
- une monnaie propre à l'arbre : des **cristaux** gagnés à chaque manche en **ramenant correctement le chariot** (l'or reste pour les cartes et les tours en partie).

Ce volet A pose toute la mécanique et une première toile jouable ; B la remplit, C rend les vagues avancées dépendantes de l'arbre.

## 2. Ce qui a été validé avec l'utilisateur

- Obligé de choisir (Path of Exile).
- Grande toile commune ; chaque héros part de **son coin** ; centre commun ; on peut traverser.
- Points **par héros**, gagnés en jouant ce héros ; **plafond** de cases qui monte avec le **niveau** du héros ; on n'a jamais tout.
- Monnaie : **cristaux** par manche réussie, base + bonus selon la vie restante du cristal à l'arrivée ; ils vont au héros joué ; chaque case coûte des cristaux ; le niveau monte avec les cristaux gagnés.
- Les anciens points (2 par vague, 1 tous les 10 ennemis) disparaissent.
- **Remise à zéro payante** : on récupère 50 % des cristaux dépensés.
- Migration : les points actuels deviennent des cristaux de l'archer, les 8 cases achetées sont remboursées.
- Approche 1 (§8) : les cases réutilisent les effets des cartes et des objets.
- Découpage A → B → C.

Les valeurs chiffrées ci-dessous sont des **propositions de Claude**, réglables en données.

## 3. Les cristaux

| Élément | Règle *(proposition)* |
|---|---|
| Gain par manche réussie | `5 + floor(n° de manche / 2)` cristaux, plus un bonus de **0 à 5** proportionnel à la vie restante du cristal à l'arrivée (arrondi à l'inférieur ; 100 % = +5) |
| Qui les reçoit | le héros joué pendant la partie |
| Quand | à la fin de chaque manche réussie, sauvegardés tout de suite (une mort ne fait rien perdre de ce qui est déjà gagné) |
| Affichage | « +N cristaux » dans le bilan de fin de manche ; total de la partie sur l'écran de mort |

Les lieux bonus de la carte (trésor, repos…) ne donnent pas de cristaux dans ce volet.

## 4. Niveau des héros

- Chaque héros a ses **cristaux disponibles** et son **total gagné** (qui ne baisse jamais, même en dépensant).
- Le **niveau** dépend du total gagné : il faut `20 + 5 × niveau actuel` cristaux gagnés pour passer au suivant (niveau 1 au départ ; 0→… : 20, 25, 30…).
- **Plafond de cases** posées pour ce héros = `4 + niveau`.
- Le niveau s'affiche sur l'écran de choix du héros et sur la toile.

## 5. La toile

### 5.1 Forme

- Une seule toile pour tous les héros ; **chaque héros a ses propres cases posées** dessus.
- Trois **départs** (archer, feu, eau) sur les bords ; un **centre commun** ; des chemins qui relient tout.
- Une case se pose seulement si elle est **reliée** à une case déjà posée de ce héros, ou si c'est son départ (posé gratuitement, ne compte pas dans le plafond).
- Trois tailles de case, qui serviront surtout en B :
  - **petite** — 5 cristaux, un bonus simple ;
  - **remarquable** — 15 cristaux, un vrai effet ;
  - **clé** — 40 cristaux, change les règles avec un prix à payer (aucune en A).

### 5.2 Première toile (volet A)

Environ **45 cases**, uniquement avec des effets qui existent déjà (cartes, objets, ancien arbre) :

- **Centre commun (~15)** : PV du cristal, or de départ, choix de carte avant la vague 1, cartes proposées, portée des tours, prix des tours, prix des améliorations, or par ennemi, rayon de ramassage, vitesse de déplacement, PV du héros…
- **Coin de l'archer (~10)** : chances et dégâts de critique, flèches qui traversent, durée de marque, cadence…
- **Coin du feu (~10)** : dégâts et durée de brûlure, propagation à la mort, vulnérabilité des ennemis en feu…
- **Coin de l'eau (~10)** : durée du trempé, ralentissement, durée du gel, vulnérabilité des ennemis gelés…

Les anciens effets propres à l'arbre (« ajoute telle carte aux cartes possibles ») restent possibles comme effet de case.

### 5.3 Déblocage des héros

Les cases « Maître du feu » / « Maître de l'eau » disparaissent *(proposition)* :
- le **Maître du feu** se débloque quand n'importe quel héros atteint le **niveau 3** ;
- le **Maître de l'eau** au **niveau 6**.

## 6. Écran de la toile

- Ouvert depuis l'**écran de mort** (comme aujourd'hui) et depuis l'**écran de choix du héros** (bouton « Arbre »).
- Un **onglet par héros débloqué** ; en haut : cristaux disponibles, niveau, cases posées / plafond.
- La toile se **fait glisser** (clic maintenu) et **zoome** (molette), dessinée en code dans le style néon BD.
- Survol d'une case : nom, effet, prix. Clic : la pose si elle est reliée, payable et sous le plafond ; sinon un message dit pourquoi.
- Bouton **« Refaire l'arbre »** avec confirmation : retire toutes les cases de ce héros, rend 50 % des cristaux dépensés (arrondi à l'inférieur).

```
┌───────────────────────────────────────────────┐
│ [Archer niv 4] [Feu niv 2] [Eau 🔒]           │
│ Cristaux : 37   Cases : 6 / 8   [Refaire]     │
│                                               │
│      ◇──○──○            ○──○                  │
│     ARCHER   ╲        ╱     ╲                 │
│               ○──●──●──○     ◇ FEU            │
│                  centre                       │
│               ○──○──○                         │
│                    ╲                          │
│                     ◇ EAU      [Rejouer]      │
└───────────────────────────────────────────────┘
```

## 7. Application en partie

- Au moment où le héros est **choisi**, les effets des cases posées **pour ce héros** sont appliqués au carnet de bonus de la partie (comme des cartes prises), avant la première vague.
- Les effets qui jouaient avant le choix du héros (PV du cristal, or de départ) sont appliqués à ce moment-là aussi.
- Les bonus de l'arbre s'additionnent avec ceux des cartes et des objets, exactement comme deux cartes.

## 8. Approches

| Approche | Pour | Contre |
|---|---|---|
| **1. Les cases réutilisent les effets des cartes et des objets (choisie)** : au début de la partie, les cases du héros s'ajoutent au carnet de bonus comme des cartes permanentes ; la toile est décrite en données | Des dizaines de cases sans code par case ; tout ce que les cartes savent faire, l'arbre le sait ; les bonus s'empilent naturellement avec les cartes | Les bonus de l'arbre et des cartes vivent au même endroit : pour afficher « ce qui vient de l'arbre » il faudra le noter |
| 2. Un carnet de bonus à part pour l'arbre | Séparation nette | Chaque effet réécrit et rebranché partout ; beaucoup plus de travail et d'oublis pour 150 cases |
| (écartée) Garder l'arbre en colonnes | Peu de travail | Pas de toile à la Path of Exile |

## 9. Non-objectifs (volet A)

- Pas de cases clés ni de nouveaux effets (volet B).
- Pas de réglage de difficulté des vagues (volet C).
- Pas de cristaux venant des lieux bonus de la carte.

## 10. Contraintes

- Règles du projet : données JSON validées (toile : cases, positions, liens, tailles, coûts, effets ; réglages des cristaux et du niveau), interface en code, pas d'autoload, pas de `.uid`/`.import` écrits par les agents, `##` et typage statique.
- Sauvegarde : nouveau format versionné ; un ancien fichier est **converti** (points → cristaux de l'archer, cases remboursées à leur prix), jamais effacé sans conversion.
- Mode test : une touche pour donner des cristaux au héros joué.

## 11. Ce qui est laissé au constructeur

- Le dessin exact de la toile, les positions des cases et le choix précis des ~45 effets dans les familles du §5.2.
- Le format du fichier de toile et de la sauvegarde.

## 11bis. Précisions (relecture du design, choix de Claude)

- **Niveau** : on commence au niveau 1 ; passer du niveau L au niveau L+1 demande `20 + 5 × (L − 1)` cristaux **gagnés en plus** (1→2 : 20, 2→3 : 25, 3→4 : 30…). Le §4 est à lire ainsi.
- **Manche** : une vague où le chariot arrive ; le n° utilisé est le n° de vague **global** de la partie (pas celui dans le monde).
- **Application** : les cases ne passent **que leurs effets** au carnet de bonus. Elles ne comptent pas comme des cartes prises : pas de limite de cumul des cartes touchée, pas de drapeau « légendaire », absentes de la liste des cartes prises.
- **Migration** : 1 ancien point = 1 cristal. Tous les anciens points (non dépensés + prix des cases achetées) deviennent des cristaux de l'archer, **comptés aussi comme gagnés** (donc son niveau monte). Un joueur qui avait débloqué le Maître du feu ou de l'eau **le garde**, quel que soit le niveau.

## 12. Questions ouvertes

Aucune.
