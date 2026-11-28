# Tours T2d — Fusions légendaires et boost par l'ultime : Design

> **Date** : 2026-11-28
> **Statut** : en relecture par l'utilisateur
> **Suit** : T2c (liens, reliques). Contenu validé dans la proposition « plus riche » (« tout me va ! ») : 6 fusions + boost des tours par l'ultime du héros. Les valeurs et règles fines ci-dessous sont des **propositions de Claude**, réglables en données.

---

## 1. Intention

Dernière couche du chantier des tours : comme les « unions » de Vampire Survivors, deux tours **évoluées** de types différents posées côte à côte peuvent **fusionner** en une **tour légendaire** qui prend une seule place. Et le héros participe au build des tours : son **ultime (R)** booste les tours proches pendant quelques secondes.

## 2. Les fusions

### 2.1 Règle

| Élément | Règle |
|---|---|
| Condition | deux tours **évoluées** de la bonne paire, **posées** à 120 px ou moins (la distance des liens) |
| Où | en construction, dans le panneau de l'une des deux : « FUSIONNER avec <tour> → <légendaire> » |
| Prix | gratuit |
| Résultat | les deux tours disparaissent de la réserve ; une **tour légendaire** apparaît dans la réserve (une seule fiche, à vie), posée à la place de la première tour |
| Légendaire | ne s'améliore plus, n'évolue plus, ne fusionne plus ; garde les liens (comme n'importe quelle tour) ; profite des cartes, objets, reliques et amplificateurs ; halo arc-en-ciel et étoile multicolore |
| Prix d'achat | les tours fusionnées ne font pas baisser le prix des tours suivantes (le compteur d'achats ne descend pas) |

### 2.2 Les 6 tours légendaires

| Fusion | Légendaire | Effet |
|---|---|---|
| Volcan + Cœur de l'hiver | **Choc thermique** | aura (rayon 180) : chaque seconde, brûle (8/s, 3 s) et gèle 0,5 s (sans armer le temps d'attente) ; un ennemi **à la fois brûlé et gelé** explose (40 dégâts, rayon 70) |
| Orage + Avalanche | **Tempête électrique** | toutes les 1 s, un éclair de 20 dégâts qui rebondit sur 6 ennemis ; chaque ennemi touché gèle 0,4 s ; un ennemi tué par l'éclair projette des éclats qui rebondissent sur 3 ennemis (12 dégâts) |
| Dragon + Champ magnétique | **Vortex de feu** | aura (rayon 200) : aspire les ennemis vers la tour (60 px/s, arrêt à 40 px) et les brûle (12/s tant qu'ils sont dedans) |
| Bombardement + Canon de siège | **Artillerie céleste** | toutes les 2,5 s, 6 obus tombent sur les ennemis les plus proches du **cristal** (n'importe où sur le terrain) : 40 dégâts, rayon 90, avec annonce cyan |
| Fournaise + Tremblement | **Éruption** | toutes les 3 s, une fissure de 300 px part vers l'ennemi le plus proche, puis 5 geysers de feu jaillissent le long : 30 dégâts, brûlure 6/s 3 s, étourdissement 0,4 s |
| Nexus ou Surrégime + n'importe quelle tour évoluée (hors amplificateur) | **Cœur du réseau** | toutes tes tours posées, **où qu'elles soient**, reçoivent le bonus d'un amplificateur (+25 % dégâts) plus celui de son évolution (Surrégime : cadence doublée ; Nexus : partage des états) ; il tire aussi comme la tour fusionnée avec lui |

### 2.3 Apparence

- Chaque légendaire reprend l'image de la tour la plus « massive » de sa paire, agrandie de 20 %, avec un halo arc-en-ciel pulsé et une couronne d'étincelles ; pas de nouvelle planche obligatoire.
- Effets visuels dessinés en code (aura, fissure, geysers, obus célestes), dans le style néon BD.

### 2.4 Précisions (relecture du design)

- **Paires exactes** *(réponse du projet)*. Chaque évolution vient d'une branche précise :

  | Légendaire | Tour 1 | Tour 2 |
  |---|---|---|
  | Choc thermique | canon Incendiaire évolué (Volcan) | glace Blizzard évoluée (Cœur de l'hiver) |
  | Tempête électrique | Tesla Surtension (Orage) | glace Éclats (Avalanche) |
  | Vortex de feu | lance-flammes Napalm (Dragon) | Tesla Arc (Champ magnétique) |
  | Artillerie céleste | mortier Grappe (Bombardement) | canon Perforant (Canon de siège) |
  | Éruption | lance-flammes Souffle (Fournaise) | mortier Sismique (Tremblement) |
  | Cœur du réseau | amplificateur évolué (Surrégime ou Nexus) | n'importe quelle autre tour évoluée |

  Le panneau peut donc proposer **plusieurs fusions** ; il les liste toutes.
- **Choc thermique** *(choix de Claude)* :
  - C'est à sa **mort** qu'un ennemi à la fois brûlé et gelé explose, dans l'aura. Sinon, l'aura ferait exploser chaque ennemi chaque seconde.
  - Les explosions passent par le plafond par image et peuvent s'enchaîner.
  - Le gel de l'aura est un gel court qui n'arme pas le temps d'attente.
- **Cœur du réseau** *(choix de Claude, pour rester lisible)* :
  - Il **ne tire pas**.
  - C'est un amplificateur **global** : toutes tes tours posées reçoivent ses bonus, où qu'elles soient. Ces bonus sont ceux de l'amplificateur fusionné : +25 % de dégâts, plus sa cadence s'il était Surrégime, ou le partage d'états s'il était Nexus.
  - Il se combine avec les autres amplificateurs comme d'habitude : le plus fort l'emporte, bonus par bonus.
  - La tour sacrifiée avec lui sert de « prix » de la fusion.
- **Position et image** *(choix de Claude)* :
  - La légendaire apparaît à la place de la tour dont le panneau est ouvert.
  - Chaque légendaire a sa planche dans les données, avec un rayon de 18 et une taille ×1,2 :

    | Légendaire | Planche |
    |---|---|
    | Choc thermique | glace |
    | Tempête électrique | Tesla |
    | Vortex de feu | lance-flammes |
    | Artillerie céleste | mortier |
    | Éruption | mortier |
    | Cœur du réseau | amplificateur |
- **Liens** *(choix de Claude)* : une légendaire compte comme **ses deux tours d'origine** pour former des liens. Par exemple, le Vortex de feu fait les liens d'un lance-flammes et d'une Tesla.
- **Portées manquantes** *(choix de Claude)* :
  - **Tempête électrique** : portée 260, sauts de 120 px.
  - **Éruption** : fissure vers l'ennemi le plus proche dans 300 px.
  - **Vortex de feu** : ses 12/s sont des dégâts continus directs, qui s'arrêtent quand l'ennemi sort de l'aura.
- **Les légendaires et les autres systèmes** *(choix de Claude)* :
  - Les autres amplificateurs boostent les légendaires, sauf le Cœur du réseau lui-même.
  - Les légendaires ne s'achètent pas et ne comptent pas comme « type débloqué ». Le Kit de terrain, la Tour de renfort, les boutons d'achat et le mode test F2 les ignorent.
  - Les effets de mort liés à une branche (Volcan, Fournaise, Avalanche) s'arrêtent une fois la tour fusionnée : la légendaire a ses propres effets.
- **Mode test** *(choix de Claude)* : nouvelle touche **F5**, qui passe toutes les tours posées au niveau 3 et les fait évoluer. Les fusions deviennent testables en quelques secondes.

## 3. Boost des tours par l'ultime (R)

Quand le héros lance son **ultime**, les tours posées à **300 px** ou moins de lui sont boostées **5 s** (contour lumineux à la couleur du héros) :

| Héros | Ultime | Boost des tours |
|---|---|---|
| Archer | Œil du chasseur | les coups des tours ont **25 % de chances de critique** (×2) |
| Maître du feu | Météore | les coups des tours **brûlent** (6/s, 3 s) |
| Maître de l'eau | Raz-de-marée | les coups des tours **trempent** 2 s et ralentissent de 30 % pendant 1 s |

Les critiques des tours s'affichent en jaune avec « ! » comme ceux du héros.

*Précisions (choix de Claude)* :
- **Moment du boost** : il est décidé au moment où l'ultime est lancé, pour les tours alors à 300 px ou moins du héros. Il dure 5 s et s'efface à la fin du combat.
- **Coups concernés** : tous les coups qui font des dégâts (obus, éclairs, explosions, cône de feu), mais pas les tics de brûlure ni de lave.
- **Critique** : il est tiré par la tour elle-même, en ×2, et ne s'applique que sur un coup direct.
- **Valeurs** : rangées dans les données, par héros.

## 4. Non-objectifs

- Pas de tours attaquables (T3), pas de refonte de l'arbre de compétences.
- Pas de fusion à plus de deux tours ; une légendaire ne se défait pas.

## 5. Approche

Une seule façon s'impose : prolonger le système générique. Les 6 légendaires sont **six nouvelles définitions de tour** dans les données (avec leur comportement), non achetables, créées par la fusion. La réserve sait retirer deux fiches et en ajouter une légendaire. Le boost de l'ultime passe par le même chemin que les bonus d'amplificateur (lu par les comportements à chaque coup). Une autre façon (cumuler les deux comportements fusionnés dans une même tour) rendrait les légendaires peu lisibles et ingérables à équilibrer.

## 6. Contraintes

- Règles du projet : données JSON validées (légendaires, paires de fusion, valeurs, boosts d'ultime), interface en code, pas d'autoload, pas de `.uid`/`.import` écrits par les agents, `##` et typage statique.
- Effets en chaîne (explosions du Choc thermique, éclats de la Tempête, obus célestes, geysers) via le plafond par image ; tout effacé hors combat ; coups marqués « tour » (Batterie, Recyclage) ; chiffres de dégâts.
- Le mode test (F1–F4) doit permettre de tout essayer.

## 7. Ce qui est laissé au constructeur

- Les effets visuels et l'apparence exacte des légendaires.
- L'organisation des données de fusion.

## 8. Questions ouvertes

Aucune (points de relecture tranchés au §2.4 et au §3).
