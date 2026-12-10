# Volet C3 — Équilibrage : Design

> **Date** : 2026-12-10
> **Statut** : en relecture par l'utilisateur
> **Suit** : C1 (confort), C2 (comprendre). Retours : « le jeu est dur », « pas assez l'impression d'évolution quand j'avance dans l'arbre », « incohérence dans les bonus et la rareté de certaines cartes (ex : +30 % de dégâts héros et tours en commune) ».

---

## 1. Intention (mots de l'utilisateur)

- « Une montée en difficulté **progressive** en mode Zombie Call of Duty » : chaque vague un peu plus dure que la précédente, sans fin.
- **Pas** un équilibrage aléatoire, **pas** un début facile qui se durcit d'un coup.
- « Quand tu connais bien le jeu ou que tu **OTP un build** que tu connais et que tu sais que c'est trop fort, c'est ton build avec ton perso » : la maîtrise et la spécialisation d'un héros paient.
- Ce build est « un peu galère à avoir, il faut un peu de chance dans les cartes, **mais c'est trop fort** ».

## 2. Objectifs de rythme (validés)

| Moment | Cible |
|---|---|
| 1ʳᵉ partie, sans arbre, jeu correct | atteindre la vague **4–5** |
| après **3–5 parties** | finir le **monde 1** (8 vagues) |
| **5ᵉ–6ᵉ partie** avec le même héros | poser sa **première case clé** |
| **~20 parties** | atteindre les mondes **2–3** ; un build « god run » assemblé fait la différence |

## 3. Les règles d'équilibrage

### 3.1 Difficulté : une courbe lisse, sans plafond

- Les vagues suivent **une seule formule** continue sur toute la partie (plus de table de 3 vagues puis une croissance linéaire, plus de saut de difficulté en fin de monde).
- **PV des ennemis** : croissance douce au début puis **+10 % par vague** (multiplicatif) comme les manches des Zombies ; **nombre d'ennemis** : croissance régulière, plafonnée pour garder le jeu fluide (au-delà, ce sont les PV qui montent).
- La **dernière vague d'un monde** reste un peu plus dense, mais l'écart est réduit (pas de mur).
- Les types d'ennemis (kamikaze, artilleur, saboteur) gardent leurs vagues d'apparition ; leur nombre suit la même douceur.
- **Aucun hasard ajouté** : à vague égale, la difficulté est la même d'une partie à l'autre (le tirage des cartes reste aléatoire, c'est voulu).

### 3.2 Puissance : les builds se **multiplient**

- La puissance d'un build vient de **pièces qui se multiplient** : case clé × évolutions de tours × combos × cartes rares de l'héros. Une pièce seule aide ; les pièces ensemble rendent « trop fort ». Le modèle (§4) vérifie qu'un build assemblé suit la courbe +10 %/vague bien plus loin qu'un build quelconque.
- **Raretés réalignées sur la puissance** :
  - **commune** : petit bonus général (+8 à +15 % sur une chose) ;
  - **peu commune** : pièce de rôle (déblocage de tour, bonus d'une famille) ;
  - **rare** : pièce qui **ouvre** un build (combo, bonus fort d'une compétence, évolution) ;
  - **épique** : pièce qui **définit** un build ;
  - **légendaire** : pièce « god run ».
  Les cartes qui ne collent pas changent de rareté ou de valeur (ex. « +30 % héros et tours » → rare à +30 %, ou commune à +12 %).
- **La chance, mais pas que** : des cases de la toile (remarquables) augmentent un peu la chance de voir des cartes rares et plus — c'est le levier du joueur qui « OTP » : plus il investit dans son héros, plus il a de chances d'assembler son build.

### 3.3 Toile : une progression qu'on sent

- **Petites cases** : de ~+3 % à **~+6–8 %** (ou équivalent), pour qu'on sente chaque case.
- **Remarquables** : plus fortes, chacune un vrai changement.
- **Cases clés du héros** à **~6 cases** de son départ (aujourd'hui 8 à 18) ; clés communes à **~8 cases** du départ le plus proche. Les chemins sont raccourcis (moins de petites cases entre départ et remarquables), le total de cases reste proche de l'actuel.
- **Plafond et cristaux** réglés pour la 1ʳᵉ clé à la **5ᵉ–6ᵉ partie** du même héros (§2).
- Les ids des cases existantes restent valides (sauvegardes conservées ; une case retirée est remboursée, règle de B1).

## 4. Approche (validée : modèle + réglages en données)

| Approche | Pour | Contre |
|---|---|---|
| **1. Petit modèle de calcul + réglages dans les données (choisie)** : un script hors jeu estime vague par vague la vie totale des ennemis face aux dégâts du héros et des tours (sans rien, avec cartes, avec arbre, avec un build assemblé) et la progression (cristaux, niveaux, case clé) ; on y fixe les objectifs du §2 et on en tire les chiffres | Chiffres cohérents et justifiés ; facile à réajuster après les tests ; le script reste pour les réglages futurs | C'est une estimation : les parties de test confirment |
| 2. Réglages à la main, partie après partie | Simple | Chaque essai coûte une partie ; réglages contradictoires |
| (écartée) Difficulté qui s'adapte au joueur | — | Efface la sensation de devenir surpuissant avec son build |

## 5. Ce que touche le volet

- `assets/data/waves.json` (+ lecture de la nouvelle formule), `enemy_types.json` (comptes), `cards.json` (raretés, valeurs), `card_rarities.json` si besoin, `skill_web.json` (valeurs, chemins, positions), réglages des cristaux et niveaux.
- Un nouvel effet de case : **chance de rareté** (plus de cartes rares et au-delà).
- Un script `tools/balance/` (Python, hors jeu) avec ses objectifs et un rapport lisible.
- Les textes générés et les descriptions suivent les nouvelles valeurs (C2 a rendu les combos générés ; les descriptions touchées sont réécrites).

## 6. Non-objectifs

- Pas de nouveaux ennemis, cartes ou mécaniques (C4 : protection du cristal, ennemis accrochés au chariot, chemins et décors).
- Pas de mondes 2–4 ni de boss.
- Pas de difficulté adaptative.

## 7. Contraintes

- Données JSON validées, pas d'autoload, pas de `.uid`/`.import` écrits par les agents, `##` et typage statique.
- Sauvegardes conservées.
- Le modèle est un outil de conception, pas une partie du jeu.

## 8. Laissé au constructeur

- La forme exacte de la formule des vagues tant qu'elle respecte §3.1 et les objectifs du §2.
- Les valeurs précises des cartes et des cases, issues du modèle.
- Le détail du modèle (niveau de simplification raisonnable).

## 8bis. Précisions (relecture du design, choix de Claude)

- **Or** : l'économie est **dans** le volet. L'or par ennemi grandit avec la vague (le nombre d'ennemis étant plafonné, sinon l'or par vague stagnerait alors que tout coûte plus cher à défendre) ; le modèle en tient compte pour les tours et évolutions qu'un joueur peut se payer. Prix des tours, améliorations et magasin réglés en conséquence si le modèle le demande.
- **Sauvegardes** : comme les prix des cases, les chemins et le plafond changent, **toutes les cases posées sont rendues une fois** au premier lancement après C3 (remboursement complet de ce qui a été payé, cristaux gagnés et niveaux conservés), avec un message « L'arbre a été rééquilibré : tes cristaux t'ont été rendus ». Le joueur repose ses cases sur la nouvelle toile.
- **Déblocage des héros** : il garde le même moment en nombre de parties qu'aujourd'hui (Maître du feu vers la 2ᵉ–3ᵉ partie, Maître de l'eau vers la 5ᵉ–6ᵉ) ; les niveaux de déblocage sont réglés pour ça.
- **Tous les héros** : la difficulté ne dépend pas du héros ; les objectifs du §2 valent pour les trois héros (le modèle a un profil de dégâts par héros, et la 1ʳᵉ case clé de chaque héros est à ~6 cases de son départ).

## 9. Questions ouvertes

Aucune.
