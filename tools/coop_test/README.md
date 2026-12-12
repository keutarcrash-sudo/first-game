# Test coop à 3 navigateurs

Test réel du salon coop (Chromium + Playwright, vraie connexion WebRTC).

```
GODOT=/chemin/vers/godot OUT=/dossier/temporaire tools/coop_test/run.sh [scénario]
```

Scénarios : `three_browsers` (défaut, salon à 3 joueurs, `THREE_BROWSERS OK`) et `wave_together`
(hôte + 1 invité jouent une vague, `WAVE TOGETHER OK`). `SKIP_EXPORT=1` réutilise l'export déjà présent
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
simultanée. Captures : `production/qa/evidence/coop-etape2a-*.png` (échelle 2). Le clic « C'EST PARTI ! » de
la carte du monde est en (1090, 830).
