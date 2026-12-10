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
| Archer : partie où le monde 1 (8 vagues) est fini | 13 | [3, 5] | **non** |
| Maître du feu : partie où le monde 1 est fini | jamais | [3, 5] | **non** |
| Maître de l'eau : partie où le monde 1 est fini | 7 | [3, 5] | **non** |
| Archer : partie de la 1re case clé | 2 | [5, 6] | **non** |
| Maître du feu : partie de la 1re case clé | 8 | [5, 6] | **non** |
| Maître de l'eau : partie de la 1re case clé | 6 | [5, 6] | oui |
| Partie où le Maître du feu se débloque | 2 | [2, 3] | oui |
| Partie où le Maître de l'eau se débloque | 3 | [5, 6] | **non** |
| Archer, build assemblé (~20 parties) : vague atteinte (mondes 2–3) | ≥ 60 (saturé) | [16, 24] | **non** |
| Maître du feu, build assemblé (~20 parties) : vague atteinte (mondes 2–3) | ≥ 60 (saturé) | [16, 24] | **non** |
| Maître de l'eau, build assemblé (~20 parties) : vague atteinte (mondes 2–3) | ≥ 60 (saturé) | [16, 24] | **non** |
| Archer : vagues du build − vagues du même arbre sans pièces | 5 | >= 6 | **non** |
| Maître du feu : vagues du build − vagues du même arbre sans pièces | 29 | >= 6 | oui |
| Maître de l'eau : vagues du build − vagues du même arbre sans pièces | 29 | >= 6 | oui |
| Cases entre le départ de l'archer et sa clé la plus lointaine (~6) | 10 | <= 7 | **non** |
| Cases entre une clé commune et le départ le plus proche, au pire (~8) | 14 | <= 9 | **non** |

**14 objectif(s) non tenu(s).**

**Attention, saturation** : build/archer, build/maitre_feu, build/maitre_eau tiennent toutes les vagues modélisées (max_wave = 60) ; leur vraie limite n'est pas mesurée.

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
| 6 | 28 | 2 385 | 2 981 | 3 963 | oui | 3 420 | oui | 3 727 | oui |
| 7 | 33 | 3 160 | 3 950 | 5 284 | oui | 4 608 | oui | 4 956 | oui |
| 8 (finale) | 58 | 6 039 | 7 549 | 6 963 | non | 6 194 | non | 6 589 | non |
| 9 | 43 | 4 932 | 6 165 | 8 743 | oui* | 7 877 | oui* | 8 501 | oui* |
| 10 | 48 | 5 915 | 7 394 | 10 581 | oui* | 9 612 | oui* | 10 510 | oui* |

Vague atteinte : archer **7**, maitre_feu **7**, maitre_eau **7**. (oui* : vague tenable seule, mais une vague précédente a déjà été perdue.)

### build

| Vague | Ennemis | PV totaux | PV × marge | Dégâts archer | Tenue | Dégâts maitre_feu | Tenue | Dégâts maitre_eau | Tenue |
|---|---|---|---|---|---|---|---|---|---|
| 1 | 6 | 240 | 300 | 1 496 | oui | 715 | oui | 976 | oui |
| 2 | 9 | 360 | 450 | 2 293 | oui | 1 271 | oui | 1 665 | oui |
| 3 | 13 | 756 | 945 | 3 391 | oui | 1 980 | oui | 2 835 | oui |
| 4 | 18 | 1 190 | 1 488 | 4 771 | oui | 3 037 | oui | 4 593 | oui |
| 5 | 23 | 1 768 | 2 210 | 6 758 | oui | 4 488 | oui | 6 845 | oui |
| 6 | 28 | 2 385 | 2 981 | 11 513 | oui | 8 749 | oui | 13 422 | oui |
| 7 | 33 | 3 160 | 3 950 | 15 906 | oui | 12 401 | oui | 17 828 | oui |
| 8 (finale) | 58 | 6 039 | 7 549 | 26 951 | oui | 21 644 | oui | 27 622 | oui |
| 9 | 43 | 4 932 | 6 165 | 33 686 | oui | 28 127 | oui | 31 292 | oui |
| 10 | 48 | 5 915 | 7 394 | 44 361 | oui | 35 008 | oui | 36 831 | oui |
| 11 | 53 | 7 084 | 8 855 | 49 504 | oui | 39 067 | oui | 41 101 | oui |
| 12 | 58 | 8 250 | 10 312 | 54 902 | oui | 43 327 | oui | 45 583 | oui |
| 13 | 63 | 9 616 | 12 020 | 60 557 | oui | 47 789 | oui | 50 278 | oui |
| 14 | 68 | 10 965 | 13 706 | 66 468 | oui | 52 454 | oui | 55 185 | oui |
| 15 | 73 | 12 528 | 15 660 | 72 634 | oui | 57 320 | oui | 60 305 | oui |
| 16 (finale) | 118 | 21 261 | 26 576 | 79 057 | oui | 62 389 | oui | 65 637 | oui |
| 17 | 83 | 15 820 | 19 775 | 85 736 | oui | 67 659 | oui | 71 182 | oui |
| 18 | 88 | 17 535 | 21 919 | 92 670 | oui | 73 132 | oui | 76 940 | oui |
| 19 | 93 | 19 492 | 24 365 | 99 861 | oui | 78 807 | oui | 82 910 | oui |
| 20 | 98 | 21 390 | 26 738 | 107 308 | oui | 84 684 | oui | 89 093 | oui |
| 21 | 103 | 23 544 | 29 430 | 115 011 | oui | 90 763 | oui | 95 488 | oui |
| 22 | 108 | 25 625 | 32 031 | 122 970 | oui | 97 044 | oui | 102 097 | oui |
| 23 | 113 | 27 976 | 34 970 | 131 185 | oui | 103 527 | oui | 108 917 | oui |
| 24 (finale) | 178 | 45 603 | 57 004 | 139 656 | oui | 110 212 | oui | 115 950 | oui |
| 25 | 123 | 32 788 | 40 985 | 148 384 | oui | 117 099 | oui | 123 196 | oui |
| 26 | 128 | 35 235 | 44 044 | 157 367 | oui | 124 188 | oui | 130 654 | oui |
| 27 | 133 | 37 980 | 47 475 | 166 606 | oui | 131 480 | oui | 138 325 | oui |
| 28 | 138 | 40 610 | 50 762 | 176 102 | oui | 138 973 | oui | 146 209 | oui |
| 29 | 143 | 43 552 | 54 440 | 185 853 | oui | 146 668 | oui | 154 305 | oui |
| 30 | 148 | 46 365 | 57 956 | 195 860 | oui | 154 566 | oui | 162 614 | oui |
| 31 | 153 | 49 504 | 61 880 | 206 124 | oui | 162 665 | oui | 171 135 | oui |
| 32 (finale) | 238 | 79 065 | 98 831 | 216 644 | oui | 170 967 | oui | 179 869 | oui |
| 33 | 163 | 55 836 | 69 795 | 227 419 | oui | 179 471 | oui | 188 816 | oui |
| 34 | 168 | 59 015 | 73 769 | 238 451 | oui | 188 177 | oui | 197 975 | oui |
| 35 | 173 | 62 548 | 78 185 | 249 739 | oui | 197 085 | oui | 207 346 | oui |
| 36 | 178 | 65 910 | 82 388 | 261 282 | oui | 206 194 | oui | 216 931 | oui |
| 37 | 183 | 69 640 | 87 050 | 273 082 | oui | 215 506 | oui | 226 728 | oui |
| 38 | 188 | 73 185 | 91 481 | 285 138 | oui | 225 021 | oui | 236 737 | oui |
| 39 | 193 | 77 112 | 96 390 | 297 450 | oui | 234 737 | oui | 246 959 | oui |
| 40 (finale) | 298 | 121 647 | 152 059 | 310 018 | oui | 244 655 | oui | 257 394 | oui |
| 41 | 203 | 84 964 | 106 205 | 322 842 | oui | 254 775 | oui | 268 041 | oui |
| 42 | 208 | 88 875 | 111 094 | 335 922 | oui | 265 098 | oui | 278 901 | oui |
| 43 | 213 | 93 196 | 116 495 | 349 259 | oui | 275 622 | oui | 289 973 | oui |
| 44 | 218 | 97 290 | 121 612 | 362 851 | oui | 286 348 | oui | 301 258 | oui |
| 45 | 223 | 101 808 | 127 260 | 376 699 | oui | 297 277 | oui | 312 756 | oui |
| 46 | 228 | 106 085 | 132 606 | 390 803 | oui | 308 408 | oui | 324 466 | oui |
| 47 | 233 | 110 800 | 138 500 | 405 164 | oui | 319 740 | oui | 336 389 | oui |
| 48 (finale) | 358 | 173 349 | 216 686 | 419 780 | oui | 331 275 | oui | 348 524 | oui |
| 49 | 243 | 120 172 | 150 215 | 434 653 | oui | 343 012 | oui | 360 872 | oui |
| 50 | 248 | 124 815 | 156 019 | 449 781 | oui | 354 951 | oui | 373 433 | oui |
| 51 | 253 | 129 924 | 162 405 | 465 166 | oui | 367 092 | oui | 386 206 | oui |
| 52 | 258 | 134 750 | 168 438 | 480 807 | oui | 379 435 | oui | 399 192 | oui |
| 53 | 263 | 140 056 | 175 070 | 496 703 | oui | 391 980 | oui | 412 390 | oui |
| 54 | 268 | 145 065 | 181 331 | 512 856 | oui | 404 727 | oui | 425 801 | oui |
| 55 | 273 | 150 568 | 188 210 | 529 265 | oui | 417 676 | oui | 439 424 | oui |
| 56 (finale) | 418 | 234 171 | 292 714 | 545 930 | oui | 430 828 | oui | 453 260 | oui |
| 57 | 283 | 161 460 | 201 825 | 562 851 | oui | 444 181 | oui | 467 309 | oui |
| 58 | 288 | 166 835 | 208 544 | 580 028 | oui | 457 737 | oui | 481 570 | oui |
| 59 | 293 | 172 732 | 215 915 | 597 461 | oui | 471 494 | oui | 496 044 | oui |
| 60 | 298 | 178 290 | 222 862 | 615 150 | oui | 485 454 | oui | 510 731 | oui |

Vague atteinte : archer **≥ 60 (saturé)**, maitre_feu **≥ 60 (saturé)**, maitre_eau **≥ 60 (saturé)**. (oui* : vague tenable seule, mais une vague précédente a déjà été perdue.)

### arbre_20

| Vague | Ennemis | PV totaux | PV × marge | Dégâts archer | Tenue | Dégâts maitre_feu | Tenue | Dégâts maitre_eau | Tenue |
|---|---|---|---|---|---|---|---|---|---|
| 1 | 6 | 240 | 300 | 1 496 | oui | 715 | oui | 976 | oui |
| 2 | 9 | 360 | 450 | 2 293 | oui | 1 271 | oui | 1 665 | oui |
| 3 | 13 | 756 | 945 | 3 391 | oui | 1 980 | oui | 2 835 | oui |
| 4 | 18 | 1 190 | 1 488 | 4 771 | oui | 3 037 | oui | 4 593 | oui |
| 5 | 23 | 1 768 | 2 210 | 6 758 | oui | 4 488 | oui | 6 845 | oui |
| 6 | 28 | 2 385 | 2 981 | 9 017 | oui | 6 326 | oui | 9 533 | oui |
| 7 | 33 | 3 160 | 3 950 | 12 285 | oui | 8 885 | oui | 12 619 | oui |
| 8 (finale) | 58 | 6 039 | 7 549 | 15 743 | oui | 11 806 | oui | 15 004 | oui |
| 9 | 43 | 4 932 | 6 165 | 19 452 | oui | 15 225 | oui | 16 997 | oui |
| 10 | 48 | 5 915 | 7 394 | 23 239 | oui | 18 133 | oui | 19 101 | oui |
| 11 | 53 | 7 084 | 8 855 | 25 933 | oui | 20 235 | oui | 21 316 | oui |
| 12 | 58 | 8 250 | 10 312 | 28 761 | oui | 22 442 | oui | 23 640 | oui |
| 13 | 63 | 9 616 | 12 020 | 31 723 | oui | 24 753 | oui | 26 075 | oui |
| 14 | 68 | 10 965 | 13 706 | 34 819 | oui | 27 169 | oui | 28 620 | oui |
| 15 | 73 | 12 528 | 15 660 | 38 050 | oui | 29 689 | oui | 31 275 | oui |
| 16 (finale) | 118 | 21 261 | 26 576 | 41 414 | oui | 32 315 | oui | 34 041 | oui |
| 17 | 83 | 15 820 | 19 775 | 44 913 | oui | 35 045 | oui | 36 916 | oui |
| 18 | 88 | 17 535 | 21 919 | 48 546 | oui | 37 879 | oui | 39 903 | oui |
| 19 | 93 | 19 492 | 24 365 | 52 313 | oui | 40 819 | oui | 42 999 | oui |
| 20 | 98 | 21 390 | 26 738 | 56 214 | oui | 43 863 | oui | 46 205 | oui |
| 21 | 103 | 23 544 | 29 430 | 60 249 | oui | 47 011 | oui | 49 522 | oui |
| 22 | 108 | 25 625 | 32 031 | 64 418 | oui | 50 265 | oui | 52 949 | oui |
| 23 | 113 | 27 976 | 34 970 | 68 722 | oui | 53 622 | oui | 56 486 | oui |
| 24 (finale) | 178 | 45 603 | 57 004 | 73 159 | oui | 57 085 | oui | 60 134 | oui |
| 25 | 123 | 32 788 | 40 985 | 77 731 | oui | 60 652 | oui | 63 892 | oui |
| 26 | 128 | 35 235 | 44 044 | 82 437 | oui | 64 324 | oui | 67 760 | oui |
| 27 | 133 | 37 980 | 47 475 | 87 277 | oui | 68 101 | oui | 71 738 | oui |
| 28 | 138 | 40 610 | 50 762 | 92 251 | oui | 71 982 | oui | 75 827 | oui |
| 29 | 143 | 43 552 | 54 440 | 97 360 | oui | 75 968 | oui | 80 026 | oui |
| 30 | 148 | 46 365 | 57 956 | 102 602 | oui | 80 059 | oui | 84 335 | oui |
| 31 | 153 | 49 504 | 61 880 | 107 979 | oui | 84 254 | oui | 88 754 | oui |
| 32 (finale) | 238 | 79 065 | 98 831 | 113 489 | oui | 88 554 | non | 93 284 | non |
| 33 | 163 | 55 836 | 69 795 | 119 134 | oui | 92 958 | oui* | 97 923 | oui* |
| 34 | 168 | 59 015 | 73 769 | 124 913 | oui | 97 468 | oui* | 102 673 | oui* |
| 35 | 173 | 62 548 | 78 185 | 130 826 | oui | 102 082 | oui* | 107 534 | oui* |
| 36 | 178 | 65 910 | 82 388 | 136 873 | oui | 106 800 | oui* | 112 504 | oui* |
| 37 | 183 | 69 640 | 87 050 | 143 055 | oui | 111 623 | oui* | 117 585 | oui* |
| 38 | 188 | 73 185 | 91 481 | 149 370 | oui | 116 551 | oui* | 122 776 | oui* |
| 39 | 193 | 77 112 | 96 390 | 155 820 | oui | 121 584 | oui* | 128 078 | oui* |
| 40 (finale) | 298 | 121 647 | 152 059 | 162 404 | oui | 126 721 | non | 133 489 | non |
| 41 | 203 | 84 964 | 106 205 | 169 122 | oui | 131 963 | oui* | 139 011 | oui* |
| 42 | 208 | 88 875 | 111 094 | 175 974 | oui | 137 309 | oui* | 144 643 | oui* |
| 43 | 213 | 93 196 | 116 495 | 182 960 | oui | 142 761 | oui* | 150 386 | oui* |
| 44 | 218 | 97 290 | 121 612 | 190 080 | oui | 148 317 | oui* | 156 238 | oui* |
| 45 | 223 | 101 808 | 127 260 | 197 335 | oui | 153 977 | oui* | 162 201 | oui* |
| 46 | 228 | 106 085 | 132 606 | 204 723 | oui | 159 742 | oui* | 168 274 | oui* |
| 47 | 233 | 110 800 | 138 500 | 212 246 | oui | 165 612 | oui* | 174 458 | oui* |
| 48 (finale) | 358 | 173 349 | 216 686 | 219 903 | oui | 171 587 | non | 180 751 | non |
| 49 | 243 | 120 172 | 150 215 | 227 694 | oui | 177 666 | oui* | 187 155 | oui* |
| 50 | 248 | 124 815 | 156 019 | 235 619 | oui | 183 850 | oui* | 193 669 | oui* |
| 51 | 253 | 129 924 | 162 405 | 243 678 | oui | 190 138 | oui* | 200 294 | oui* |
| 52 | 258 | 134 750 | 168 438 | 251 872 | oui | 196 531 | oui* | 207 028 | oui* |
| 53 | 263 | 140 056 | 175 070 | 260 199 | oui | 203 029 | oui* | 213 873 | oui* |
| 54 | 268 | 145 065 | 181 331 | 268 661 | oui | 209 632 | oui* | 220 828 | oui* |
| 55 | 273 | 150 568 | 188 210 | 277 257 | oui | 216 339 | oui* | 227 894 | oui* |
| 56 (finale) | 418 | 234 171 | 292 714 | 285 987 | non | 223 151 | non | 235 069 | non |
| 57 | 283 | 161 460 | 201 825 | 294 851 | oui* | 230 067 | oui* | 242 355 | oui* |
| 58 | 288 | 166 835 | 208 544 | 303 849 | oui* | 237 088 | oui* | 249 751 | oui* |

Vague atteinte : archer **55**, maitre_feu **31**, maitre_eau **31**. (oui* : vague tenable seule, mais une vague précédente a déjà été perdue.)

## Progression

Déblocages : maitre_feu partie **2**, maitre_eau partie **3**. Ils suivent uniquement les parties du héros de départ (archer), comme si le joueur ne jouait que lui jusque-là.

#### archer

Case clé visée : ch_traqueur (sa propre clé). Chemin : ar_critique_1 → ar_marque_1 → ch_piste_1 → ch_reflexe_1 → ch_piste_2 → ch_reflexe_2 → ch_piste_3 → ch_traqueur (8 cases).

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
| 12 | 7 | 68 | 784 | 15 | 19 | 19 | oui |
| 13 | 15 | 176 | 960 | 17 | 21 | 21 | oui |
| 14 | 15 | 176 | 1136 | 19 | 23 | 23 | oui |
| 15 | 15 | 176 | 1312 | 20 | 24 | 24 | oui |
| 16 | 15 | 176 | 1488 | 22 | 26 | 26 | oui |
| 17 | 15 | 176 | 1664 | 23 | 27 | 27 | oui |
| 18 | 15 | 176 | 1840 | 24 | 28 | 28 | oui |
| 19 | 15 | 176 | 2016 | 26 | 30 | 30 | oui |
| 20 | 23 | 316 | 2332 | 28 | 32 | 32 | oui |
| 21 | 23 | 316 | 2648 | 30 | 34 | 34 | oui |
| 22 | 23 | 316 | 2964 | 32 | 36 | 36 | oui |
| 23 | 23 | 316 | 3280 | 33 | 37 | 37 | oui |
| 24 | 31 | 488 | 3768 | 36 | 40 | 40 | oui |
| 25 | 31 | 488 | 4256 | 38 | 42 | 42 | oui |

1re case clé : partie **2** ; monde 1 fini : partie **13**.

#### maitre_feu

Case clé visée : ga_bastion (clé commune, en attendant B3/B4). Chemin : fe_braise_1 → fe_braise_2 → fe_cadence → fe_puissance_2 → ce_peau_dure → ce_cristal_1 → ce_portee → ce_cristal_2 → ga_cristal_1 → ga_tours_1 → ga_cristal_2 → ga_tours_2 → ga_cristal_3 → ga_bastion (14 cases).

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

Case clé visée : ma_avarice (clé commune, en attendant B3/B4). Chemin : ea_trempe_1 → ea_gel_1 → ea_froid → ea_cadence → ce_pillage → ce_aimant → ma_or_1 → ma_depart_1 → ma_ramassage_1 → ma_or_2 → ma_depart_2 → ma_avarice (12 cases).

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

