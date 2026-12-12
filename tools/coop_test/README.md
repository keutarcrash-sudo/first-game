# Test coop à 3 navigateurs

Test réel du salon coop (Chromium + Playwright, vraie connexion WebRTC).

```
GODOT=/chemin/vers/godot OUT=/dossier/temporaire tools/coop_test/run.sh
```

`run.sh` copie `export_presets.cfg` (préréglage Web, threads décochés) à la racine le temps
de l'export, puis le retire. S'il existe déjà un `export_presets.cfg` à la racine (le tien),
le test s'arrête sans y toucher. L'export va dans `$OUT` (jamais dans le dépôt). Il lance ensuite
le serveur de signalisation (port 8787, `assets/data/net.json` doit pointer dessus) et un
serveur HTTP (port 8080), puis `three_browsers.js`.

Prérequis : modèles d'export Godot 4.7.2 (gabarit web sans threads), Node, `playwright`.

Le jeu dessine dans un canvas : le script clique par coordonnées (fenêtre 1280x900, mise en
page mesurée à 3 joueurs) et lit l'état dans la console (`[coop] view=... code=... players=N`,
`[coop] error=...`). Si la mise en page du salon change, ajuster les coordonnées en tête du
script. Captures conservées : `production/qa/evidence/coop-etape1-*.png` (échelle 2).
