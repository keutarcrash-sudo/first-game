# Rapport d'équilibrage (modèle C3)

Généré par `python3 tools/balance/run.py` à partir de `assets/data/*.json` et `tools/balance/targets.json`. C'est une estimation (voir les hypothèses de targets.json).

- Format de waves.json : ancien (liste + growth).
- Marge : une vague est tenue si dégâts possibles ≥ PV totaux × 1.25.
- « Vague atteinte » = vagues tenues d'affilée depuis la vague 1 (ce sont elles qui rapportent les cristaux).
- Effets de case ignorés par le modèle : ability_cooldown_global_mult, adrenaline, burn_duration_bonus, burn_spread_on_death, burning_vulnerability, cards_offered_bonus, cards_offered_malus, charged_shot, crystal_damage_reduction, crystal_heal_per_wave, crystal_max_hp_bonus, crystal_max_hp_mult, execute, free_tower, freeze_duration_bonus, frost_range_bonus, frost_slow_factor_mult, frozen_vulnerability_bonus, full_hp_crit, gold_interest, hero_max_hp_bonus, mark_duration_bonus, mark_transfer, marked_crit_mult, marked_slow, move_speed_bonus, pickup_radius_mult, revive_time_mult, ricochet, roll_trap, shop_price_mult, start_card_choice, tier3_fire_rate_bonus, tower_hp_mult, tower_range_bonus, treasure_choices_bonus, unlock_cards, volley, wet_duration_bonus.
- Cartes : valeur moyenne par carte (`card_bonus_per_wave` du profil), le détail de cards.json n'est pas lu.

## Objectifs

| Objectif | Mesuré | Attendu | Tenu |
|---|---|---|---|
| 1re partie de l'archer sans arbre : vague atteinte | 4 | [4, 5] | oui |
| 1re partie du Maître du feu sans arbre : vague atteinte | 2 | [4, 5] | **non** |
| 1re partie du Maître de l'eau sans arbre : vague atteinte | 2 | [4, 5] | **non** |
| Archer : partie où le monde 1 (8 vagues) est fini | 12 | [3, 5] | **non** |
| Maître du feu : partie où le monde 1 est fini | jamais | [3, 5] | **non** |
| Maître de l'eau : partie où le monde 1 est fini | 7 | [3, 5] | **non** |
| Archer : partie de la 1re case clé | 2 | [5, 6] | **non** |
| Maître du feu : partie de la 1re case clé | 8 | [5, 6] | **non** |
| Maître de l'eau : partie de la 1re case clé | 6 | [5, 6] | oui |
| Partie où le Maître du feu se débloque | 2 | [2, 3] | oui |
| Partie où le Maître de l'eau se débloque | 3 | [5, 6] | **non** |
| Archer, build assemblé : vague atteinte (mondes 2–3) | 60 | >= 20 | oui |
| Maître du feu, build assemblé : vague atteinte (mondes 2–3) | 60 | >= 20 | oui |
| Maître de l'eau, build assemblé : vague atteinte (mondes 2–3) | 60 | >= 20 | oui |

**8 objectif(s) non tenu(s).**

## Profils

### debutant

| Vague | Ennemis | PV totaux | PV × marge | Dégâts archer | Tenue | Dégâts maitre_feu | Tenue | Dégâts maitre_eau | Tenue |
|---|---|---|---|---|---|---|---|---|---|
| 1 | 6 | 240 | 300 | 566 | oui | 337 | oui | 340 | oui |
| 2 | 9 | 360 | 450 | 803 | oui | 514 | oui | 518 | oui |
| 3 | 13 | 756 | 945 | 1 217 | oui | 830 | non | 835 | non |
| 4 | 18 | 1 190 | 1 488 | 1 574 | oui | 1 115 | non | 1 121 | non |
| 5 | 23 | 1 768 | 2 210 | 2 165 | non | 1 582 | non | 1 589 | non |
| 6 | 28 | 2 385 | 2 981 | 2 745 | non | 2 076 | non | 2 084 | non |
| 7 | 33 | 3 160 | 3 950 | 3 644 | non | 2 821 | non | 2 832 | non |

Vague atteinte : archer **4**, maitre_feu **2**, maitre_eau **2**. (oui* : vague tenable seule, mais une vague précédente a déjà été perdue.)

### habitue

| Vague | Ennemis | PV totaux | PV × marge | Dégâts archer | Tenue | Dégâts maitre_feu | Tenue | Dégâts maitre_eau | Tenue |
|---|---|---|---|---|---|---|---|---|---|
| 1 | 6 | 240 | 300 | 745 | oui | 574 | oui | 556 | oui |
| 2 | 9 | 360 | 450 | 1 075 | oui | 855 | oui | 831 | oui |
| 3 | 13 | 756 | 945 | 1 566 | oui | 1 266 | oui | 1 308 | oui |
| 4 | 18 | 1 190 | 1 488 | 2 153 | oui | 1 792 | oui | 1 842 | oui |
| 5 | 23 | 1 768 | 2 210 | 2 987 | oui | 2 521 | oui | 2 576 | oui |
| 6 | 28 | 2 385 | 2 981 | 3 963 | oui | 3 420 | oui | 3 606 | oui |
| 7 | 33 | 3 160 | 3 950 | 5 284 | oui | 4 608 | oui | 4 956 | oui |
| 8 (finale) | 56 | 5 841 | 7 301 | 6 963 | non | 6 194 | non | 6 589 | non |
| 9 | 43 | 4 932 | 6 165 | 8 743 | oui* | 7 877 | oui* | 8 322 | oui* |
| 10 | 48 | 5 915 | 7 394 | 10 581 | oui* | 9 612 | oui* | 10 310 | oui* |

Vague atteinte : archer **7**, maitre_feu **7**, maitre_eau **7**. (oui* : vague tenable seule, mais une vague précédente a déjà été perdue.)

### build

| Vague | Ennemis | PV totaux | PV × marge | Dégâts archer | Tenue | Dégâts maitre_feu | Tenue | Dégâts maitre_eau | Tenue |
|---|---|---|---|---|---|---|---|---|---|
| 1 | 6 | 240 | 300 | 1 689 | oui | 715 | oui | 976 | oui |
| 2 | 9 | 360 | 450 | 2 543 | oui | 1 271 | oui | 1 665 | oui |
| 3 | 13 | 756 | 945 | 3 734 | oui | 1 980 | oui | 2 835 | oui |
| 4 | 18 | 1 190 | 1 488 | 5 189 | oui | 3 037 | oui | 4 427 | oui |
| 5 | 23 | 1 768 | 2 210 | 7 284 | oui | 4 425 | oui | 6 845 | oui |
| 6 | 28 | 2 385 | 2 981 | 12 149 | oui | 8 749 | oui | 13 075 | oui |
| 7 | 33 | 3 160 | 3 950 | 16 368 | oui | 12 401 | oui | 17 494 | oui |
| 8 (finale) | 56 | 5 841 | 7 301 | 27 539 | oui | 21 644 | oui | 27 622 | oui |
| 9 | 43 | 4 932 | 6 165 | 34 463 | oui | 27 581 | oui | 31 292 | oui |
| 10 | 48 | 5 915 | 7 394 | 45 522 | oui | 35 008 | oui | 36 831 | oui |
| 11 | 53 | 7 084 | 8 855 | 51 858 | oui | 39 067 | oui | 41 101 | oui |
| 12 | 58 | 8 250 | 10 312 | 57 513 | oui | 43 327 | oui | 45 583 | oui |
| 13 | 63 | 9 616 | 12 020 | 63 437 | oui | 47 789 | oui | 50 278 | oui |
| 14 | 68 | 10 965 | 13 706 | 69 628 | oui | 52 454 | oui | 55 185 | oui |
| 15 | 73 | 12 528 | 15 660 | 76 088 | oui | 57 320 | oui | 60 305 | oui |
| 16 (finale) | 116 | 20 919 | 26 149 | 82 816 | oui | 62 389 | oui | 65 637 | oui |
| 17 | 83 | 15 820 | 19 775 | 89 813 | oui | 67 659 | oui | 71 182 | oui |
| 18 | 88 | 17 535 | 21 919 | 97 077 | oui | 73 132 | oui | 76 940 | oui |
| 19 | 93 | 19 492 | 24 365 | 104 610 | oui | 78 807 | oui | 82 910 | oui |
| 20 | 98 | 21 390 | 26 738 | 112 411 | oui | 84 684 | oui | 89 093 | oui |
| 21 | 103 | 23 544 | 29 430 | 120 480 | oui | 90 763 | oui | 95 488 | oui |
| 22 | 108 | 25 625 | 32 031 | 128 818 | oui | 97 044 | oui | 102 097 | oui |
| 23 | 113 | 27 976 | 34 970 | 137 424 | oui | 103 527 | oui | 108 917 | oui |
| 24 (finale) | 176 | 45 117 | 56 396 | 146 298 | oui | 110 212 | oui | 115 950 | oui |
| 25 | 123 | 32 788 | 40 985 | 155 440 | oui | 117 099 | oui | 123 196 | oui |
| 26 | 128 | 35 235 | 44 044 | 164 850 | oui | 124 188 | oui | 130 654 | oui |
| 27 | 133 | 37 980 | 47 475 | 174 529 | oui | 131 480 | oui | 138 325 | oui |
| 28 | 138 | 40 610 | 50 762 | 184 476 | oui | 138 973 | oui | 146 209 | oui |
| 29 | 143 | 43 552 | 54 440 | 194 691 | oui | 146 668 | oui | 154 305 | oui |
| 30 | 148 | 46 365 | 57 956 | 205 174 | oui | 154 566 | oui | 162 614 | oui |
| 31 | 153 | 49 504 | 61 880 | 215 926 | oui | 162 665 | oui | 171 135 | oui |
| 32 (finale) | 236 | 78 435 | 98 044 | 226 946 | oui | 170 967 | oui | 179 869 | oui |
| 33 | 163 | 55 836 | 69 795 | 238 234 | oui | 179 471 | oui | 188 816 | oui |
| 34 | 168 | 59 015 | 73 769 | 249 790 | oui | 188 177 | oui | 197 975 | oui |
| 35 | 173 | 62 548 | 78 185 | 261 614 | oui | 197 085 | oui | 207 346 | oui |
| 36 | 178 | 65 910 | 82 388 | 273 707 | oui | 206 194 | oui | 216 931 | oui |
| 37 | 183 | 69 640 | 87 050 | 286 068 | oui | 215 506 | oui | 226 728 | oui |
| 38 | 188 | 73 185 | 91 481 | 298 697 | oui | 225 021 | oui | 236 737 | oui |
| 39 | 193 | 77 112 | 96 390 | 311 595 | oui | 234 737 | oui | 246 959 | oui |
| 40 (finale) | 296 | 120 873 | 151 091 | 324 760 | oui | 244 655 | oui | 257 394 | oui |
| 41 | 203 | 84 964 | 106 205 | 338 194 | oui | 254 775 | oui | 268 041 | oui |
| 42 | 208 | 88 875 | 111 094 | 351 896 | oui | 265 098 | oui | 278 901 | oui |
| 43 | 213 | 93 196 | 116 495 | 365 867 | oui | 275 622 | oui | 289 973 | oui |
| 44 | 218 | 97 290 | 121 612 | 380 105 | oui | 286 348 | oui | 301 258 | oui |
| 45 | 223 | 101 808 | 127 260 | 394 612 | oui | 297 277 | oui | 312 756 | oui |
| 46 | 228 | 106 085 | 132 606 | 409 387 | oui | 308 408 | oui | 324 466 | oui |
| 47 | 233 | 110 800 | 138 500 | 424 431 | oui | 319 740 | oui | 336 389 | oui |
| 48 (finale) | 356 | 172 431 | 215 539 | 439 742 | oui | 331 275 | oui | 348 524 | oui |
| 49 | 243 | 120 172 | 150 215 | 455 322 | oui | 343 012 | oui | 360 872 | oui |
| 50 | 248 | 124 815 | 156 019 | 471 170 | oui | 354 951 | oui | 373 433 | oui |
| 51 | 253 | 129 924 | 162 405 | 487 286 | oui | 367 092 | oui | 386 206 | oui |
| 52 | 258 | 134 750 | 168 438 | 503 670 | oui | 379 435 | oui | 399 192 | oui |
| 53 | 263 | 140 056 | 175 070 | 520 323 | oui | 391 980 | oui | 412 390 | oui |
| 54 | 268 | 145 065 | 181 331 | 537 244 | oui | 404 727 | oui | 425 801 | oui |
| 55 | 273 | 150 568 | 188 210 | 554 433 | oui | 417 676 | oui | 439 424 | oui |
| 56 (finale) | 416 | 233 109 | 291 386 | 571 890 | oui | 430 828 | oui | 453 260 | oui |
| 57 | 283 | 161 460 | 201 825 | 589 616 | oui | 444 181 | oui | 467 309 | oui |
| 58 | 288 | 166 835 | 208 544 | 607 610 | oui | 457 737 | oui | 481 570 | oui |
| 59 | 293 | 172 732 | 215 915 | 625 872 | oui | 471 494 | oui | 496 044 | oui |
| 60 | 298 | 178 290 | 222 862 | 644 402 | oui | 485 454 | oui | 510 731 | oui |

Vague atteinte : archer **60**, maitre_feu **60**, maitre_eau **60**. (oui* : vague tenable seule, mais une vague précédente a déjà été perdue.)

## Progression

Déblocages (parties du héros de départ, archer) : maitre_feu partie **2**, maitre_eau partie **3**.

#### archer

Chemin vers la case clé : ar_critique_1 → ar_marque_1 → ch_piste_1 → ch_reflexe_1 → ch_piste_2 → ch_reflexe_2 → ch_piste_3 → ch_traqueur (8 cases).

| Partie | Vague atteinte | Cristaux gagnés | Total gagné | Niveau | Plafond | Cases posées | Case clé |
|---|---|---|---|---|---|---|---|
| 1 | 4 | 36 | 36 | 2 | 6 | 6 | non |
| 2 | 7 | 68 | 104 | 4 | 8 | 8 | oui |
| 3 | 7 | 68 | 172 | 6 | 10 | 10 | oui |
| 4 | 7 | 68 | 240 | 7 | 11 | 11 | oui |
| 5 | 7 | 68 | 308 | 9 | 13 | 13 | oui |
| 6 | 7 | 68 | 376 | 10 | 14 | 14 | oui |
| 7 | 7 | 68 | 444 | 11 | 15 | 15 | oui |
| 8 | 7 | 68 | 512 | 12 | 16 | 16 | oui |
| 9 | 7 | 68 | 580 | 13 | 17 | 17 | oui |
| 10 | 7 | 68 | 648 | 13 | 17 | 17 | oui |
| 11 | 7 | 68 | 716 | 14 | 18 | 18 | oui |
| 12 | 15 | 176 | 892 | 16 | 20 | 20 | oui |
| 13 | 15 | 176 | 1068 | 18 | 22 | 22 | oui |
| 14 | 15 | 176 | 1244 | 20 | 24 | 24 | oui |
| 15 | 15 | 176 | 1420 | 21 | 25 | 25 | oui |
| 16 | 15 | 176 | 1596 | 23 | 27 | 27 | oui |
| 17 | 15 | 176 | 1772 | 24 | 28 | 28 | oui |
| 18 | 15 | 176 | 1948 | 25 | 29 | 29 | oui |
| 19 | 23 | 316 | 2264 | 27 | 31 | 31 | oui |
| 20 | 23 | 316 | 2580 | 29 | 33 | 33 | oui |
| 21 | 23 | 316 | 2896 | 31 | 35 | 35 | oui |
| 22 | 23 | 316 | 3212 | 33 | 37 | 37 | oui |
| 23 | 31 | 488 | 3700 | 36 | 40 | 40 | oui |
| 24 | 31 | 488 | 4188 | 38 | 42 | 42 | oui |
| 25 | 31 | 488 | 4676 | 40 | 44 | 44 | oui |

1re case clé : partie **2** ; monde 1 fini : partie **12**.

#### maitre_feu

Chemin vers la case clé : fe_braise_1 → fe_braise_2 → fe_cadence → fe_puissance_2 → ce_peau_dure → ce_cristal_1 → ce_portee → ce_cristal_2 → ga_cristal_1 → ga_tours_1 → ga_cristal_2 → ga_tours_2 → ga_cristal_3 → ga_bastion (14 cases).

| Partie | Vague atteinte | Cristaux gagnés | Total gagné | Niveau | Plafond | Cases posées | Case clé |
|---|---|---|---|---|---|---|---|
| 1 | 2 | 17 | 17 | 1 | 5 | 3 | non |
| 2 | 3 | 26 | 43 | 2 | 6 | 6 | non |
| 3 | 4 | 36 | 79 | 4 | 8 | 8 | non |
| 4 | 7 | 68 | 147 | 5 | 9 | 9 | non |
| 5 | 7 | 68 | 215 | 7 | 11 | 11 | non |
| 6 | 7 | 68 | 283 | 8 | 12 | 12 | non |
| 7 | 7 | 68 | 351 | 9 | 13 | 13 | non |
| 8 | 7 | 68 | 419 | 10 | 14 | 14 | oui |
| 9 | 7 | 68 | 487 | 11 | 15 | 15 | oui |
| 10 | 7 | 68 | 555 | 12 | 16 | 16 | oui |
| 11 | 7 | 68 | 623 | 13 | 17 | 17 | oui |
| 12 | 7 | 68 | 691 | 14 | 18 | 18 | oui |
| 13 | 7 | 68 | 759 | 15 | 19 | 19 | oui |
| 14 | 7 | 68 | 827 | 16 | 20 | 20 | oui |
| 15 | 7 | 68 | 895 | 16 | 20 | 20 | oui |
| 16 | 7 | 68 | 963 | 17 | 21 | 21 | oui |
| 17 | 7 | 68 | 1031 | 18 | 22 | 22 | oui |
| 18 | 7 | 68 | 1099 | 18 | 22 | 22 | oui |
| 19 | 7 | 68 | 1167 | 19 | 23 | 23 | oui |
| 20 | 7 | 68 | 1235 | 20 | 24 | 24 | oui |
| 21 | 7 | 68 | 1303 | 20 | 24 | 24 | oui |
| 22 | 7 | 68 | 1371 | 21 | 25 | 25 | oui |
| 23 | 7 | 68 | 1439 | 21 | 25 | 25 | oui |
| 24 | 7 | 68 | 1507 | 22 | 26 | 26 | oui |
| 25 | 7 | 68 | 1575 | 22 | 26 | 26 | oui |

1re case clé : partie **8** ; monde 1 fini : partie **jamais**.

#### maitre_eau

Chemin vers la case clé : ea_trempe_1 → ea_gel_1 → ea_froid → ea_cadence → ce_pillage → ce_aimant → ma_or_1 → ma_depart_1 → ma_ramassage_1 → ma_or_2 → ma_depart_2 → ma_avarice (12 cases).

| Partie | Vague atteinte | Cristaux gagnés | Total gagné | Niveau | Plafond | Cases posées | Case clé |
|---|---|---|---|---|---|---|---|
| 1 | 2 | 17 | 17 | 1 | 5 | 3 | non |
| 2 | 2 | 17 | 34 | 2 | 6 | 6 | non |
| 3 | 7 | 68 | 102 | 4 | 8 | 8 | non |
| 4 | 7 | 68 | 170 | 6 | 10 | 10 | non |
| 5 | 7 | 68 | 238 | 7 | 11 | 11 | non |
| 6 | 7 | 68 | 306 | 9 | 13 | 13 | oui |
| 7 | 15 | 176 | 482 | 11 | 15 | 15 | oui |
| 8 | 15 | 176 | 658 | 14 | 18 | 18 | oui |
| 9 | 15 | 176 | 834 | 16 | 20 | 20 | oui |
| 10 | 15 | 176 | 1010 | 17 | 21 | 21 | oui |
| 11 | 15 | 176 | 1186 | 19 | 23 | 23 | oui |
| 12 | 15 | 176 | 1362 | 21 | 25 | 25 | oui |
| 13 | 15 | 176 | 1538 | 22 | 26 | 26 | oui |
| 14 | 15 | 176 | 1714 | 23 | 27 | 27 | oui |
| 15 | 15 | 176 | 1890 | 25 | 29 | 29 | oui |
| 16 | 15 | 176 | 2066 | 26 | 30 | 30 | oui |
| 17 | 15 | 176 | 2242 | 27 | 31 | 31 | oui |
| 18 | 15 | 176 | 2418 | 28 | 32 | 32 | oui |
| 19 | 15 | 176 | 2594 | 29 | 33 | 33 | oui |
| 20 | 15 | 176 | 2770 | 30 | 34 | 34 | oui |
| 21 | 15 | 176 | 2946 | 32 | 36 | 36 | oui |
| 22 | 15 | 176 | 3122 | 33 | 37 | 37 | oui |
| 23 | 15 | 176 | 3298 | 33 | 37 | 37 | oui |
| 24 | 15 | 176 | 3474 | 34 | 38 | 38 | oui |
| 25 | 15 | 176 | 3650 | 35 | 39 | 39 | oui |

1re case clé : partie **6** ; monde 1 fini : partie **7**.

