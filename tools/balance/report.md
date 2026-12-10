# Rapport d'équilibrage (modèle C3)

Généré par `python3 tools/balance/run.py` à partir de `assets/data/*.json` et `tools/balance/targets.json`. C'est une estimation (voir les hypothèses de targets.json).

- Format de waves.json : nouveau (curve).
- Marge : une vague est tenue si dégâts possibles ≥ PV totaux × 1.25.
- « Vague atteinte » = vagues tenues d'affilée depuis la vague 1 (ce sont elles qui rapportent les cristaux).
- Effets de case ignorés par le modèle : ability_cooldown_global_mult, adrenaline, burn_duration_bonus, burn_spread_on_death, burning_vulnerability, cards_offered_bonus, cards_offered_malus, charged_shot, crystal_damage_reduction, crystal_heal_per_wave, crystal_max_hp_bonus, crystal_max_hp_mult, execute, free_tower, freeze_duration_bonus, frost_range_bonus, frost_slow_factor_mult, frozen_vulnerability_bonus, full_hp_crit, gold_interest, hero_max_hp_bonus, mark_duration_bonus, mark_transfer, marked_crit_mult, marked_slow, move_speed_bonus, pickup_radius_mult, revive_time_mult, ricochet, roll_trap, shop_price_mult, start_card_choice, tier3_fire_rate_bonus, tower_hp_mult, tower_range_bonus, treasure_choices_bonus, unlock_cards, volley, wet_duration_bonus.
- Cartes : valeur moyenne par carte (`card_bonus_per_wave` du profil), le détail de cards.json n'est pas lu.

## Objectifs

| Objectif | Mesuré | Attendu | Tenu |
|---|---|---|---|
| 1re partie de l'archer sans arbre : vague atteinte | 5 | [4, 5] | oui |
| 1re partie du Maître du feu sans arbre : vague atteinte | 4 | [4, 5] | oui |
| 1re partie du Maître de l'eau sans arbre : vague atteinte | 4 | [4, 5] | oui |
| Archer : partie où le monde 1 (8 vagues) est fini | 4 | [3, 5] | oui |
| Maître du feu : partie où le monde 1 est fini | 4 | [3, 5] | oui |
| Maître de l'eau : partie où le monde 1 est fini | 4 | [3, 5] | oui |
| Archer : partie de la 1re case clé | 2 | [5, 6] | **non** |
| Maître du feu : partie de la 1re case clé | 6 | [5, 6] | oui |
| Maître de l'eau : partie de la 1re case clé | 4 | [5, 6] | **non** |
| Partie où le Maître du feu se débloque | 1 | [2, 3] | **non** |
| Partie où le Maître de l'eau se débloque | 3 | [5, 6] | **non** |
| Archer, build assemblé (~20 parties) : vague atteinte (mondes 2–3) | 23 | [16, 24] | oui |
| Maître du feu, build assemblé (~20 parties) : vague atteinte (mondes 2–3) | 21 | [16, 24] | oui |
| Maître de l'eau, build assemblé (~20 parties) : vague atteinte (mondes 2–3) | 21 | [16, 24] | oui |
| Archer : vagues du build − vagues du même arbre sans pièces | 8 | >= 6 | oui |
| Maître du feu : vagues du build − vagues du même arbre sans pièces | 7 | >= 6 | oui |
| Maître de l'eau : vagues du build − vagues du même arbre sans pièces | 7 | >= 6 | oui |
| Cases entre le départ de l'archer et sa clé la plus lointaine (~6) | 10 | <= 7 | **non** |
| Cases entre une clé commune et le départ le plus proche, au pire (~8) | 14 | <= 9 | **non** |

**6 objectif(s) non tenu(s).**

## Distance des cases clés

Nombre de cases depuis le départ (départ exclu), sans traverser un autre départ ni une autre clé. Cible : clé d'un héros ~6 depuis son départ, clé commune ~8 depuis le départ le plus proche.

| Case clé | Propriétaire | Cases |
|---|---|---|
| ch_traqueur | archer | 8 |
| mi_tempete | archer | 10 |
| ti_un_seul_tir | archer | 10 |
| ga_bastion | commune | 14 |
| in_architecte | commune | 12 |
| ma_avarice | commune | 12 |

Héros sans case clé propre (ils visent la clé commune la plus proche, en attendant B3/B4) : maitre_feu, maitre_eau.

## Profils

### debutant

| Vague | Ennemis | PV totaux | PV × marge | Dégâts archer | Tenue | Dégâts maitre_feu | Tenue | Dégâts maitre_eau | Tenue |
|---|---|---|---|---|---|---|---|---|---|
| 1 | 5 | 200 | 250 | 566 | oui | 337 | oui | 340 | oui |
| 2 | 8 | 400 | 500 | 876 | oui | 561 | oui | 565 | oui |
| 3 | 11 | 636 | 795 | 1 404 | oui | 958 | oui | 964 | oui |
| 4 | 17 | 1 106 | 1 382 | 1 967 | oui | 1 416 | oui | 1 423 | oui |
| 5 | 23 | 1 832 | 2 290 | 2 453 | oui | 1 835 | non | 1 843 | non |
| 6 | 28 | 2 457 | 3 071 | 2 848 | non | 2 214 | non | 2 222 | non |
| 7 | 32 | 3 109 | 3 886 | 3 546 | non | 2 841 | non | 2 850 | non |
| 8 (finale) | 43 | 4 541 | 5 676 | 4 242 | non | 3 519 | non | 3 529 | non |

Vague atteinte : archer **5**, maitre_feu **4**, maitre_eau **4**. (oui* : vague tenable seule, mais une vague précédente a déjà été perdue.)

### habitue

| Vague | Ennemis | PV totaux | PV × marge | Dégâts archer | Tenue | Dégâts maitre_feu | Tenue | Dégâts maitre_eau | Tenue |
|---|---|---|---|---|---|---|---|---|---|
| 1 | 5 | 200 | 250 | 671 | oui | 482 | oui | 556 | oui |
| 2 | 8 | 400 | 500 | 1 132 | oui | 868 | oui | 971 | oui |
| 3 | 11 | 636 | 795 | 1 842 | oui | 1 461 | oui | 1 678 | oui |
| 4 | 17 | 1 106 | 1 382 | 2 628 | oui | 2 151 | oui | 2 740 | oui |
| 5 | 23 | 1 832 | 2 290 | 3 323 | oui | 2 779 | oui | 3 721 | oui |
| 6 | 28 | 2 457 | 3 071 | 4 152 | oui | 3 586 | oui | 4 797 | oui |
| 7 | 32 | 3 109 | 3 886 | 5 186 | oui | 4 548 | oui | 6 162 | oui |
| 8 (finale) | 43 | 4 541 | 5 676 | 6 380 | oui | 5 717 | oui | 7 269 | oui |
| 9 | 41 | 4 780 | 5 975 | 7 518 | oui | 6 831 | oui | 7 538 | oui |
| 10 | 46 | 5 837 | 7 297 | 8 587 | oui | 7 876 | oui | 7 808 | oui |
| 11 | 50 | 7 015 | 8 769 | 8 883 | oui | 8 148 | non | 8 077 | non |
| 12 | 55 | 8 418 | 10 523 | 9 180 | non | 8 419 | non | 8 346 | non |
| 13 | 59 | 9 979 | 12 474 | 9 476 | non | 8 691 | non | 8 615 | non |
| 14 | 61 | 11 247 | 14 059 | 9 772 | non | 8 962 | non | 8 884 | non |

Vague atteinte : archer **11**, maitre_feu **10**, maitre_eau **10**. (oui* : vague tenable seule, mais une vague précédente a déjà été perdue.)

### build

| Vague | Ennemis | PV totaux | PV × marge | Dégâts archer | Tenue | Dégâts maitre_feu | Tenue | Dégâts maitre_eau | Tenue |
|---|---|---|---|---|---|---|---|---|---|
| 1 | 5 | 200 | 250 | 1 455 | oui | 765 | oui | 917 | oui |
| 2 | 8 | 400 | 500 | 2 295 | oui | 1 320 | oui | 1 732 | oui |
| 3 | 11 | 636 | 795 | 3 829 | oui | 2 412 | oui | 3 150 | oui |
| 4 | 17 | 1 106 | 1 382 | 5 620 | oui | 4 027 | oui | 5 358 | oui |
| 5 | 23 | 1 832 | 2 290 | 7 505 | oui | 5 538 | oui | 7 681 | oui |
| 6 | 28 | 2 457 | 3 071 | 12 040 | oui | 10 161 | oui | 13 736 | oui |
| 7 | 32 | 3 109 | 3 886 | 15 052 | oui | 12 956 | oui | 15 716 | oui |
| 8 (finale) | 43 | 4 541 | 5 676 | 23 464 | oui | 20 833 | oui | 21 333 | oui |
| 9 | 41 | 4 780 | 5 975 | 25 773 | oui | 22 321 | oui | 22 234 | oui |
| 10 | 46 | 5 837 | 7 297 | 29 277 | oui | 24 250 | oui | 24 123 | oui |
| 11 | 50 | 7 015 | 8 769 | 30 418 | oui | 25 195 | oui | 25 063 | oui |
| 12 | 55 | 8 418 | 10 523 | 31 559 | oui | 26 140 | oui | 26 003 | oui |
| 13 | 59 | 9 979 | 12 474 | 32 699 | oui | 27 084 | oui | 26 942 | oui |
| 14 | 61 | 11 247 | 14 059 | 33 840 | oui | 28 029 | oui | 27 882 | oui |
| 15 | 63 | 12 818 | 16 022 | 34 981 | oui | 28 974 | oui | 28 822 | oui |
| 16 (finale) | 74 | 16 411 | 20 513 | 36 121 | oui | 29 919 | oui | 29 762 | oui |
| 17 | 67 | 16 408 | 20 510 | 37 262 | oui | 30 864 | oui | 30 702 | oui |
| 18 | 69 | 18 445 | 23 056 | 38 403 | oui | 31 808 | oui | 31 642 | oui |
| 19 | 71 | 20 941 | 26 177 | 39 544 | oui | 32 753 | oui | 32 582 | oui |
| 20 | 73 | 23 514 | 29 393 | 40 684 | oui | 33 698 | oui | 33 521 | oui |
| 21 | 75 | 26 655 | 33 319 | 41 825 | oui | 34 643 | oui | 34 461 | oui |
| 22 | 77 | 29 899 | 37 374 | 42 966 | oui | 35 588 | non | 35 401 | non |
| 23 | 79 | 33 845 | 42 306 | 44 106 | oui | 36 532 | non | 36 341 | non |
| 24 (finale) | 93 | 43 634 | 54 543 | 45 247 | non | 37 477 | non | 37 281 | non |
| 25 | 83 | 42 879 | 53 598 | 46 388 | non | 38 422 | non | 38 221 | non |
| 26 | 85 | 48 014 | 60 018 | 47 528 | non | 39 367 | non | 39 160 | non |

Vague atteinte : archer **23**, maitre_feu **21**, maitre_eau **21**. (oui* : vague tenable seule, mais une vague précédente a déjà été perdue.)

### arbre_20

| Vague | Ennemis | PV totaux | PV × marge | Dégâts archer | Tenue | Dégâts maitre_feu | Tenue | Dégâts maitre_eau | Tenue |
|---|---|---|---|---|---|---|---|---|---|
| 1 | 5 | 200 | 250 | 1 455 | oui | 765 | oui | 917 | oui |
| 2 | 8 | 400 | 500 | 2 295 | oui | 1 320 | oui | 1 732 | oui |
| 3 | 11 | 636 | 795 | 3 829 | oui | 2 412 | oui | 3 150 | oui |
| 4 | 17 | 1 106 | 1 382 | 5 620 | oui | 4 027 | oui | 5 358 | oui |
| 5 | 23 | 1 832 | 2 290 | 7 505 | oui | 5 538 | oui | 7 681 | oui |
| 6 | 28 | 2 457 | 3 071 | 9 255 | oui | 7 285 | oui | 9 650 | oui |
| 7 | 32 | 3 109 | 3 886 | 11 427 | oui | 9 217 | oui | 11 037 | oui |
| 8 (finale) | 43 | 4 541 | 5 676 | 13 487 | oui | 11 289 | oui | 11 523 | oui |
| 9 | 41 | 4 780 | 5 975 | 14 732 | oui | 12 077 | oui | 12 010 | oui |
| 10 | 46 | 5 837 | 7 297 | 15 329 | oui | 12 567 | oui | 12 497 | oui |
| 11 | 50 | 7 015 | 8 769 | 15 927 | oui | 13 057 | oui | 12 984 | oui |
| 12 | 55 | 8 418 | 10 523 | 16 524 | oui | 13 546 | oui | 13 471 | oui |
| 13 | 59 | 9 979 | 12 474 | 17 121 | oui | 14 036 | oui | 13 958 | oui |
| 14 | 61 | 11 247 | 14 059 | 17 718 | oui | 14 526 | oui | 14 445 | oui |
| 15 | 63 | 12 818 | 16 022 | 18 316 | oui | 15 015 | non | 14 932 | non |
| 16 (finale) | 74 | 16 411 | 20 513 | 18 913 | non | 15 505 | non | 15 419 | non |
| 17 | 67 | 16 408 | 20 510 | 19 510 | non | 15 995 | non | 15 906 | non |
| 18 | 69 | 18 445 | 23 056 | 20 107 | non | 16 484 | non | 16 393 | non |

Vague atteinte : archer **15**, maitre_feu **14**, maitre_eau **14**. (oui* : vague tenable seule, mais une vague précédente a déjà été perdue.)

## Progression

Déblocages : maitre_feu partie **1**, maitre_eau partie **3**. Ils suivent uniquement les parties du héros de départ (archer), comme si le joueur ne jouait que lui jusque-là.

#### archer

Case clé visée : ch_traqueur (sa propre clé). Chemin : ar_critique_1 → ar_marque_1 → ch_piste_1 → ch_reflexe_1 → ch_piste_2 → ch_reflexe_2 → ch_piste_3 → ch_traqueur (8 cases).

| Partie | Vague atteinte | Cristaux gagnés | Total gagné | Niveau | Plafond | Cases posées | Case clé |
|---|---|---|---|---|---|---|---|
| 1 | 5 | 46 | 46 | 3 | 7 | 7 | non |
| 2 | 7 | 68 | 114 | 5 | 9 | 9 | oui |
| 3 | 7 | 68 | 182 | 6 | 10 | 10 | oui |
| 4 | 10 | 105 | 287 | 8 | 12 | 12 | oui |
| 5 | 11 | 118 | 405 | 10 | 14 | 14 | oui |
| 6 | 11 | 118 | 523 | 12 | 16 | 16 | oui |
| 7 | 11 | 118 | 641 | 13 | 17 | 17 | oui |
| 8 | 11 | 118 | 759 | 15 | 19 | 19 | oui |
| 9 | 11 | 118 | 877 | 16 | 20 | 20 | oui |
| 10 | 11 | 118 | 995 | 17 | 21 | 21 | oui |
| 11 | 11 | 118 | 1113 | 18 | 22 | 22 | oui |
| 12 | 11 | 118 | 1231 | 19 | 23 | 23 | oui |
| 13 | 11 | 118 | 1349 | 20 | 24 | 24 | oui |
| 14 | 11 | 118 | 1467 | 21 | 25 | 25 | oui |
| 15 | 11 | 118 | 1585 | 22 | 26 | 26 | oui |
| 16 | 11 | 118 | 1703 | 23 | 27 | 27 | oui |
| 17 | 11 | 118 | 1821 | 24 | 28 | 28 | oui |
| 18 | 11 | 118 | 1939 | 25 | 29 | 29 | oui |
| 19 | 12 | 132 | 2071 | 26 | 30 | 30 | oui |
| 20 | 12 | 132 | 2203 | 27 | 31 | 31 | oui |
| 21 | 12 | 132 | 2335 | 28 | 32 | 32 | oui |
| 22 | 12 | 132 | 2467 | 29 | 33 | 33 | oui |
| 23 | 13 | 146 | 2613 | 30 | 34 | 34 | oui |
| 24 | 13 | 146 | 2759 | 30 | 34 | 34 | oui |
| 25 | 13 | 146 | 2905 | 31 | 35 | 35 | oui |

1re case clé : partie **2** ; monde 1 fini : partie **4**.

#### maitre_feu

Case clé visée : ga_bastion (clé commune, en attendant B3/B4). Chemin : fe_braise_1 → fe_braise_2 → fe_cadence → fe_puissance_2 → ce_peau_dure → ce_cristal_1 → ce_portee → ce_cristal_2 → ga_cristal_1 → ga_tours_1 → ga_cristal_2 → ga_tours_2 → ga_cristal_3 → ga_bastion (14 cases).

| Partie | Vague atteinte | Cristaux gagnés | Total gagné | Niveau | Plafond | Cases posées | Case clé |
|---|---|---|---|---|---|---|---|
| 1 | 4 | 36 | 36 | 2 | 6 | 6 | non |
| 2 | 4 | 36 | 72 | 3 | 7 | 7 | non |
| 3 | 7 | 68 | 140 | 5 | 9 | 9 | non |
| 4 | 10 | 105 | 245 | 8 | 12 | 12 | non |
| 5 | 10 | 105 | 350 | 9 | 13 | 13 | non |
| 6 | 10 | 105 | 455 | 11 | 15 | 15 | oui |
| 7 | 7 | 68 | 523 | 12 | 16 | 16 | oui |
| 8 | 10 | 105 | 628 | 13 | 17 | 17 | oui |
| 9 | 10 | 105 | 733 | 14 | 18 | 18 | oui |
| 10 | 10 | 105 | 838 | 16 | 20 | 20 | oui |
| 11 | 10 | 105 | 943 | 17 | 21 | 21 | oui |
| 12 | 10 | 105 | 1048 | 18 | 22 | 22 | oui |
| 13 | 10 | 105 | 1153 | 19 | 23 | 23 | oui |
| 14 | 10 | 105 | 1258 | 20 | 24 | 24 | oui |
| 15 | 10 | 105 | 1363 | 21 | 25 | 25 | oui |
| 16 | 10 | 105 | 1468 | 21 | 25 | 25 | oui |
| 17 | 10 | 105 | 1573 | 22 | 26 | 26 | oui |
| 18 | 10 | 105 | 1678 | 23 | 27 | 27 | oui |
| 19 | 10 | 105 | 1783 | 24 | 28 | 28 | oui |
| 20 | 10 | 105 | 1888 | 25 | 29 | 29 | oui |
| 21 | 10 | 105 | 1993 | 25 | 29 | 29 | oui |
| 22 | 10 | 105 | 2098 | 26 | 30 | 30 | oui |
| 23 | 10 | 105 | 2203 | 27 | 31 | 31 | oui |
| 24 | 10 | 105 | 2308 | 28 | 32 | 32 | oui |
| 25 | 10 | 105 | 2413 | 28 | 32 | 32 | oui |

1re case clé : partie **6** ; monde 1 fini : partie **4**.

#### maitre_eau

Case clé visée : ma_avarice (clé commune, en attendant B3/B4). Chemin : ea_trempe_1 → ea_gel_1 → ea_froid → ea_cadence → ce_pillage → ce_aimant → ma_or_1 → ma_depart_1 → ma_ramassage_1 → ma_or_2 → ma_depart_2 → ma_avarice (12 cases).

| Partie | Vague atteinte | Cristaux gagnés | Total gagné | Niveau | Plafond | Cases posées | Case clé |
|---|---|---|---|---|---|---|---|
| 1 | 4 | 36 | 36 | 2 | 6 | 6 | non |
| 2 | 4 | 36 | 72 | 3 | 7 | 7 | non |
| 3 | 7 | 68 | 140 | 5 | 9 | 9 | non |
| 4 | 10 | 105 | 245 | 8 | 12 | 12 | oui |
| 5 | 10 | 105 | 350 | 9 | 13 | 13 | oui |
| 6 | 10 | 105 | 455 | 11 | 15 | 15 | oui |
| 7 | 10 | 105 | 560 | 12 | 16 | 16 | oui |
| 8 | 10 | 105 | 665 | 14 | 18 | 18 | oui |
| 9 | 10 | 105 | 770 | 15 | 19 | 19 | oui |
| 10 | 10 | 105 | 875 | 16 | 20 | 20 | oui |
| 11 | 10 | 105 | 980 | 17 | 21 | 21 | oui |
| 12 | 10 | 105 | 1085 | 18 | 22 | 22 | oui |
| 13 | 10 | 105 | 1190 | 19 | 23 | 23 | oui |
| 14 | 10 | 105 | 1295 | 20 | 24 | 24 | oui |
| 15 | 10 | 105 | 1400 | 21 | 25 | 25 | oui |
| 16 | 10 | 105 | 1505 | 22 | 26 | 26 | oui |
| 17 | 10 | 105 | 1610 | 23 | 27 | 27 | oui |
| 18 | 10 | 105 | 1715 | 23 | 27 | 27 | oui |
| 19 | 10 | 105 | 1820 | 24 | 28 | 28 | oui |
| 20 | 10 | 105 | 1925 | 25 | 29 | 29 | oui |
| 21 | 10 | 105 | 2030 | 26 | 30 | 30 | oui |
| 22 | 10 | 105 | 2135 | 26 | 30 | 30 | oui |
| 23 | 10 | 105 | 2240 | 27 | 31 | 31 | oui |
| 24 | 10 | 105 | 2345 | 28 | 32 | 32 | oui |
| 25 | 10 | 105 | 2450 | 29 | 33 | 33 | oui |

1re case clé : partie **4** ; monde 1 fini : partie **4**.

