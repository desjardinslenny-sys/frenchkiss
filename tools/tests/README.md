# Tests hors du jeu

Ces tests exécutent le vrai Lua de l'add-on (Lua 5.1 via `lupa`) dans une fausse
API WoW : frames, timers, hôtel des ventes (`C_AuctionHouse`), liste de guilde et
canal d'add-on GUILD partagé entre plusieurs joueurs simulés.

    pip install lupa
    TZ=Europe/Paris python3 tools/tests/test_market.py
    TZ=Europe/Paris python3 tools/tests/test_calendar.py

- `wowmock.lua` : la fausse API (un exemplaire par joueur simulé).
- `world.py` : horloge commune et canal GUILD entre les joueurs.
- `test_market.py` : prix, bouton de l'HV et scan des objets suivis, gains des
  recharges, fonte, butin de minage.
- `test_calendar.py` : création, inscriptions, synchro à la connexion, suppression,
  messages découpés, droits des officiers.

Seuls Locale, Core, Widgets, Market, AuctionButton, Comm, Guild et Calendar sont
chargés : les panneaux de la fenêtre ne sont pas testés, le bouton de l'HV l'est. Les lignes `CONNU` sont des limites connues, pas des échecs.
