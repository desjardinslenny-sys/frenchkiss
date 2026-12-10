<p align="center"><img src="assets/frenchkiss-logo.png" alt="Logo French Kiss" width="160"></p>

# French Kiss

L'add-on de la guilde **French Kiss** pour **World of Warcraft : Forever** (interface 16001).
Anciennement *Allô CD*. En français si le jeu est en français, en anglais sinon.

> **English** — French Kiss is the guild add-on of *French Kiss* for WoW Forever: raid calendar (10, 20, 40) with in-game sign-ups using your class, spec and role, inactivity alerts, Arcanite and Salt Shaker cooldowns for every character with a phone call when ready, auction house prices, mining value (ores, bars, stones, gems, with the smelting profit), a mining overlay, and Alterac Valley reputation and base timers. The add-on switches to English automatically when your game client is not in French. Commands: `/fk`, `/fk calendar`, `/fk alerts`, `/fk help`.

## Fonctionnalités

**French Kiss (guilde)**
- **Calendrier des raids** 10, 20 et 40 : le chef de guilde et les officiers créent les sorties, chaque membre s'inscrit en jeu (Inscrit, Peut-être, Absent) avec sa classe, sa spé (lue dans ses talents) et son rôle. Synchronisé entre les membres qui ont l'add-on, sans Discord.
- **Alertes d'inactivité** : les membres absents depuis plus de 3 jours (seuil réglable) arrivent sur une page dédiée ; les officiers sont prévenus dans le chat.
- **Membres** : message du jour et membres en ligne.

**Économie**
- Recharges d'arcanite et de tamis à sel de **tous les persos du compte**, avec un **appel téléphonique** quand c'est prêt.
- Prix de l'hôtel des ventes, gains estimés par mois. À l'HV, un bouton French Kiss propose de scanner seulement les objets suivis (rien ne part sans clic).
- Valeur du minage (minerais, barres, pierres, gemmes) et du butin récolté, avec le gain si tu fonds tes minerais.
- Overlay de minage : récolte de la session, valeur à l'HV, rythme par heure, filons et place dans les sacs.

**PvP > Alterac**
- Réputation par BG (en cours, dernier, moyenne, par heure), BG restants avant Exalté, marques à rendre.
- Chronos des tours, fortins et cimetières (5 min sur Forever), renforts des généraux, alerte avant la perte d'une base, overlay pendant le BG.

## Installation

1. Quitte le jeu.
2. Télécharge le zip de la dernière version dans les [Releases](https://github.com/desjardinslenny-sys/frenchkiss/releases) (ou sur CurseForge) et décompresse-le : il contient directement le dossier **`FrenchKiss`**.
   (Le bouton **Code > Download ZIP** marche aussi, en renommant le dossier en `FrenchKiss`, mais la version affichée en jeu sera alors `@project-version@`.)
3. Copie-le dans `World of Warcraft\_forever_\Interface\AddOns\`
   (le fichier doit être ici : `...\Interface\AddOns\FrenchKiss\FrenchKiss.toc`).
4. Ancien utilisateur d'Allô CD : supprime le dossier `AlloCD`, puis renomme
   `WTF\Account\<compte>\SavedVariables\AlloCD.lua` en `FrenchKiss.lua` pour garder tes données.
5. Lance le jeu et coche « French Kiss » dans la liste des add-ons.

Pour le calendrier, **chaque membre doit avoir l'add-on** : les événements et les inscriptions passent par les messages d'add-on de la guilde.

## Commandes

| Commande | Effet |
|---|---|
| `/fk` | ouvre la fenêtre |
| `/fk calendrier` · `alertes` · `membres` | section French Kiss |
| `/fk eco` · `/fk pvp` · `/fk bases` | sections Économie et PvP |
| `/fk synchro` | redemande tout le calendrier |
| `/fk officiers <rang>` | rangs qui gèrent le calendrier (chef de guilde) |
| `/fk test` | simule un appel |
| `/fk scan` | scanne les prix (hôtel des ventes ouvert) |
| `/fk aide` (`/fk help`) | toutes les commandes |

Le détail complet est dans [LISEZMOI.txt](LISEZMOI.txt) et l'historique dans [CHANGELOG.md](CHANGELOG.md).

## Fichiers

| Fichier | Rôle |
|---|---|
| `FrenchKiss.toc` | déclaration de l'add-on pour le jeu |
| `Locale.lua` | traduction anglaise (activée si le jeu n'est pas en français) |
| `Core.lua` | données du compte, recharges, matériaux, commandes |
| `Widgets.lua` | éléments d'interface au style de WoW (modèles de Blizzard) |
| `UI.lua` | fenêtre principale, onglets, pied |
| `PanelGuild.lua` · `PanelEconomy.lua` · `PanelPvP.lua` | les pages de chaque section |
| `Calendar.lua` · `Comm.lua` | calendrier et messages d'add-on entre membres |
| `Guild.lua` | liste de guilde, droits des officiers, alertes d'inactivité |
| `Market.lua` | prix de l'hôtel des ventes, gains, minage |
| `AuctionButton.lua` | bouton « scanner » posé sur la fenêtre de l'HV |
| `PvP.lua` · `Overlay.lua` | Vallée d'Alterac : réputation, bases, overlay |
| `OverlayMining.lua` | overlay de minage (récolte de la session) |
| `Call.lua` | fenêtre d'appel et sonnerie |
| `Minimap.lua` | bouton de minicarte (LibDataBroker + LibDBIcon) |
| `Textures/` · `Sounds/` | logo, icône, sonnerie |
| `assets/` | logo en grand (PNG, SVG) |
| `tools/` | outils de vérification du code Lua (Python) |
| `.pkgmeta` · `.github/workflows/release.yml` | construction du zip à chaque tag (voir plus bas) |

## Vérifier le code

Sans interpréteur Lua, `tools/luaparse51.py` analyse la syntaxe Lua 5.1 et liste les noms globaux utilisés :

```
python3 tools/luaparse51.py *.lua
```

Pour faire tourner le vrai code hors du jeu (Lua 5.1 via `lupa`, fausse API WoW, plusieurs joueurs simulés sur le canal de guilde) :

```
pip install lupa
TZ=Europe/Paris python3 tools/tests/test_market.py
TZ=Europe/Paris python3 tools/tests/test_calendar.py
```

Détails dans `tools/tests/README.md`.

## Publier une version

Le zip n'est plus fait à la main : il est construit par [BigWigsMods/packager](https://github.com/BigWigsMods/packager) à partir de `.pkgmeta`.

1. Mets à jour `CHANGELOG.md` (c'est lui qui sert de notes de version sur CurseForge), `README.md` et `LISEZMOI.txt`. Ne touche pas à `## Version` dans le `.toc` : `@project-version@` est remplacé par le nom du tag.
2. Crée un tag annoté et pousse-le :
   ```
   git tag -a v0.7.1 -m "French Kiss 0.7.1"
   git push origin v0.7.1
   ```
3. L'action GitHub « Paquet » construit `FrenchKiss-v0.7.1.zip` (sans `assets/`, `tools/`, `README.md` ni `CHANGELOG.md`) et le joint à une release GitHub. Pour CurseForge, ajoute `## X-Curse-Project-ID: <id>` dans le `.toc` et le secret `CF_API_KEY` dans les réglages du dépôt.

Pour construire le zip sans rien publier : `bash release.sh -d` (script du packager copié dans `.release/`, dossier ignoré par git).

## Bibliothèques incluses

LibStub (domaine public), CallbackHandler-1.0 (Ace3, BSD), LibDataBroker-1.1 (domaine public), LibDBIcon-1.0 v57 (GPLv2 ou plus).
