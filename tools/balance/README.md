Modèle d'équilibrage hors jeu (volet C3) : il estime, vague par vague, la vie des ennemis face aux dégâts possibles de profils de joueur, et la progression (cristaux, niveaux, 1re case clé, déblocages), puis vérifie les objectifs de rythme de `targets.json` (où sont aussi toutes les hypothèses).
Lancer : `python3 tools/balance/run.py` (écrit `tools/balance/report.md`, code de sortie 1 si un objectif n'est pas tenu) ; tests : `python3 -m unittest tools/balance/test_model.py`.
Python 3 sans dépendance ; lit l'ancien et le nouveau format de `assets/data/waves.json`.
