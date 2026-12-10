# Changelog

## 0.7.2 : bouton de scan à l'hôtel des ventes
- Fin du scan automatique à chaque visite de l'HV : il se lançait tout seul et c'était la partie la plus fragile de l'add-on.
- À la place, un bouton « French Kiss : scanner 56 objets » apparaît au-dessus de la fenêtre de l'hôtel des ventes quand tu l'ouvres. Un clic scanne seulement les objets suivis (crafts, minerais, barres, pierres, gemmes) ; le bouton affiche la progression et disparaît à la fermeture.
- La case « Scan auto à l'HV » de l'onglet Minage et la commande `/fk autoscan` sont retirées. Le bouton « Scanner l'HV » de la fenêtre et `/fk scan` marchent toujours.

## 0.7.1 : corrections du calendrier
- Les titres et descriptions trop longs ne sont plus coupés au milieu d'une lettre accentuée.
- Le réglage `/fk officiers` du chef de guilde est maintenant transmis lors de la synchro : les membres absents ce jour-là acceptent bien les événements des nouveaux officiers.
- Seul le rang donne le droit de gérer le calendrier : un officier « par permission » hors des rangs choisis ne crée plus d'événements que le reste de la guilde ignorait.
- Les inscriptions reçues juste avant leur événement (liste de guilde lue en retard à la connexion) ne sont plus perdues.
- Deux officiers qui modifient le même événement dans la même seconde finissent avec la même version partout.
- Tests hors du jeu dans `tools/tests/` (Lua réel via lupa et fausse API WoW).

## 0.7.0 : barres et overlay de minage
- Onglet Minage : les 14 barres de la fonte (cuivre à élémentium, plus l'azérothium et le thorium lourd de Forever) sont affichées et scannées à l'HV avec le reste.
- Filtre par catégorie : minerais, barres, rares, pierres, gemmes.
- Fonte : pour chaque minerai, l'add-on compare la vente du minerai brut et celle de la barre. Une petite icône de barre signale les minerais qui rapportent plus une fois fondus, et le bloc « Fonte » donne ce que ton stock rapporterait de plus.
- Infobulle des barres : composants, leur prix et la marge.
- Nouvel overlay de minage, comme celui du BG : ce que tu ramasses dans la session, sa valeur à l'HV, le rythme par heure, le nombre de filons, la place dans tes sacs et le gain si tu fonds. Il s'affiche à la première récolte et s'efface après 10 min sans miner.
- Commandes : `/fk minage overlay on|off` et `/fk minage session`.

## 0.6.1
- Version anglaise : l'add-on passe en anglais quand le jeu n'est pas en français (textes, dates, nombres, nom des raids).
- Commandes aussi en anglais : `/fk calendar`, `/fk alerts`, `/fk list`, `/fk help`…

## 0.6.0 : Allô CD devient French Kiss
- Nouveau nom : French Kiss, avec la commande `/fk` (`/allo` marche encore). Les données d'Allô CD sont reprises si tu renommes ton fichier de sauvegarde.
- Menu réordonné : French Kiss, Économie, PvP.
- Nouveau look façon interface de WoW : cadres de Blizzard, onglets en bas, boutons rouges. L'appel et l'overlay suivent le même style.
- Calendrier des raids 10, 20 et 40 : les officiers créent les sorties, chacun s'inscrit en jeu avec sa classe, sa spé (lue dans les talents) et son rôle. Tout est synchronisé entre les membres qui ont l'add-on.
- Alertes : les membres absents depuis plus de 3 jours (seuil réglable) arrivent sur une page dédiée, et les officiers sont prévenus dans le chat.
- Bouton de minicarte : clic droit pour ouvrir le calendrier, et l'infobulle affiche la prochaine sortie et les alertes.

## 0.5.0
- La fenêtre est découpée en sections : Économie, French Kiss, PvP.
- PvP > Alterac, réputation : gain du BG en cours et du dernier, moyenne par BG et par heure, BG restants avant Exalté, et marques à rendre (barème relevé tout seul en jeu).
- PvP > Alterac, bases : un chrono de 5 min par tour, fortin et cimetière attaqué, le suivi des renforts des généraux, et une alerte 1 min avant de perdre une base.
- Overlay pendant le BG, avec un aperçu pour le placer.
- Page guilde : message du jour et membres en ligne.

## 0.4
- Nouveau logo : la médaille d'or gravée des lèvres de French Kiss.

## 0.3
- Bouton de minicarte compatible avec les add-ons qui rangent les boutons (MBB, SexyMap, ElvUI…).
- Onglet Minage : prix de tous les minerais, pierres et gemmes scannés à chaque visite de l'HV, valeur du stock et du butin récolté.

## 0.2
- Suivi de tous les persos du compte : l'appel sonne même pour ton reroll.
- Fenêtre avec les timers et les matériaux de chaque perso.
- Scan des prix de l'HV et estimation des gains par mois.

## 0.1
- Appel téléphonique quand la transmutation d'arcanite ou le tamis à sel est prêt.
