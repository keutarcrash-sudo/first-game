# Serveur pour se trouver (coop en ligne)

Ce petit serveur sert uniquement à **mettre les joueurs en relation** : il associe un
code de 4 caractères (ex. `KX7Q`) à une partie, puis fait passer les messages de
connexion entre l'hôte et ses invités. Une fois reliés, les joueurs communiquent
**directement** (WebRTC) : le serveur ne voit aucun message de jeu.

## Lancer chez soi (pour tester)

Il faut Node.js (version 20 ou plus récente).

```
cd tools/signaling
npm install
npm start
```

Le serveur écoute sur `ws://localhost:8787`. Pour changer de port : variable
d'environnement `PORT` (ex. `PORT=9000 npm start`).

Lancer les tests : `npm test`.

## Mettre en ligne sur Render, pas à pas (gratuit)

Render héberge le serveur gratuitement, sans carte bancaire. Le fichier
`render.yaml` à la racine du dépôt contient déjà tous les réglages.

1. Va sur https://render.com et clique sur **Get Started**, puis connecte-toi avec
   ton compte **GitHub** (le même que celui du dépôt `keutarcrash-sudo/first-game`).
2. Autorise Render à lire le dépôt `first-game` quand il le demande.
3. Dans le tableau de bord, clique sur **New +**, puis **Blueprint**.
4. Choisis le dépôt `keutarcrash-sudo/first-game`. Render lit `render.yaml` et
   propose un service nommé **serveur-coop** (type Web Service, offre **Free**).
5. Clique sur **Apply** (ou **Deploy Blueprint**). Attends quelques minutes que le
   statut passe à **Live**.
6. Ouvre le service **serveur-coop** : en haut, tu vois son adresse, du genre
   `https://serveur-coop-xxxx.onrender.com`.
7. Remplace `https://` par `wss://` : ça donne `wss://serveur-coop-xxxx.onrender.com`.
8. Colle cette adresse `wss://…` dans le fichier `assets/data/net.json` (champ de
   l'URL du serveur), puis enregistre et commite.

Bon à savoir :

- L'offre gratuite **s'endort après environ 15 minutes sans visite**. Le premier
  joueur qui se connecte après une pause attend jusqu'à environ une minute que le
  serveur se réveille ; le jeu affiche « Connexion au serveur… ». Ensuite, c'est
  rapide.
- À chaque nouveau commit poussé sur GitHub, Render redéploie automatiquement.
- Si ça ne marche pas, regarde l'onglet **Logs** du service sur Render.

## Protocole (JSON sur WebSocket)

Client vers serveur :

- `{"type":"create"}` : crée une partie (le client devient l'hôte, id 1).
- `{"type":"join","code":"KX7Q"}` : rejoint une partie (majuscules/minuscules et
  espaces autour acceptés).
- `{"type":"signal","to":<id>,"data":{…}}` : relaie `data` tel quel au pair `<id>`.
- `{"type":"lock"}` : l'hôte annonce que la partie est lancée (plus personne ne rejoint).

Serveur vers client :

- `{"type":"created","code":"KX7Q","id":1}`
- `{"type":"joined","code":"KX7Q","id":<n>}`
- `{"type":"peer_joined","id":<n>}` et `{"type":"peer_left","id":<n>}` (à l'hôte)
- `{"type":"signal","from":<id>,"data":{…}}`
- `{"type":"host_left"}` (aux invités ; la partie disparaît)
- `{"type":"error","reason":"not_found"|"full"|"started"|"bad_request"|"busy"}`

Règles : 3 joueurs au maximum (hôte compris) ; ids : hôte 1, invités 2, 3, 4…
(jamais réutilisés dans une partie) ; le code utilise l'alphabet
`ABCDEFGHJKMNPQRSTUVWXYZ23456789` (sans O, 0, I, 1, L) ; un signal vers un id absent
est ignoré ; un ping est envoyé toutes les 25 s.
