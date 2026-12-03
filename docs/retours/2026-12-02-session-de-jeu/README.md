# Retours de la grosse session de jeu (2026-12-02) — scripts à dispatcher

Un script = une conversation. Pour lancer une tâche, ouvrir une nouvelle conversation dans
`RobloxMuseumGAME/` et écrire :

> Exécute le script `docs/retours/2026-12-02-session-de-jeu/NN_nom.md`.

Chaque script renvoie à `00_REGLES_COMMUNES.md` (lecture du CLAUDE.md, Studio partagé, textes dictés par l'auteur,
tests, journal, commit après validation).

## Les scripts

| # | Tâche | Taille | Fichiers principaux |
|---|---|---|---|
| 01 | Roulette 4 s, départ très rapide | petite | `BoxUI` |
| 02 | Index : bonus +10 % / +25 % par monde complété / maxé | moyenne | `Config`, `ProgressionService`, `Panels` |
| 03 | Textes qui frétillent (stats du musée, DIG + emojis) | petite-moyenne | `UIKit`, `MuseumService` |
| 04 | Fin de fouille regroupée (x1 x2 x3) + TP cliquables | moyenne | `DigUI` |
| 05 | Niveaux des trésors : 2/2, 3/3, max niveau 3 | moyenne | `Config`, `BoxService`, `DataService` |
| 06 | Piles des foreuses fixées sur une plaque en fer | petite | `DrillService` |
| 07 | Bulles des visiteurs plus grosses quand on est assis | petite | `Gamer` / client |
| 08 | Recherche : 2 points max par nœud, nouvel Epic = 2 points | moyenne | `Config`, `BoxService`, `DataService` |
| 09 | Zone gaming : prix du run, à débloquer à chaque prestige, XP seulement | grosse | `Config`, `PracticeService`, `DataService`, sim |
| 10 | Foreuses : achat obligatoire, prix fixes | grosse | `Config`, `DrillService`, `DataService`, sim |
| 11 | Buy an Upgrade : % et $/s gagnés à chaque clic | moyenne | `Panels`, `ProgressionService` |
| 12 | Treasure Sense : 1 carré par caisse, III = 1 couche plus tôt | moyenne | `DigService`, `DigUI` |
| 13 | Rez-de-chaussée = mondes 1-3, étage au monde 4, aucune vitre | grosse | `Config`, `MuseumService`, `BuildMap` |
| 14 | Ouvriers animés dans la fouille | grosse | `DigUI`, `DigService` |
| 15 | Legendary dans le monde 3 (export de l'outil de répartition) | petite | `Config.Artifacts` |
| 16 | Crate Shop : prix qui monte (bug) + ouverture au comptoir | moyenne | `ProgressionService`, `Panels` |
| 17 | Boss de la zone gaming : compteur 🎮, 4 boss à seuils, bonus permanents (ajouté le 2026-12-03) | grosse | `Config`, `PracticeService`, `BossService`, `DataService`, `BuildMap`, HUD, sim |

## Ordre conseillé

Il n'y a **qu'une place Studio** pour tous les tests : ne pas lancer plus de 3 conversations à la fois, sinon elles
se marchent dessus pendant les Play.

| Vague | En parallèle (fichiers séparés) |
|---|---|
| 1 | **01** roulette · **06** piles · **07** bulles · **03** textes |
| 2 | **05** niveaux · **15** Legendary M3 (tu prépares l'export) · **11** Buy an Upgrade |
| 3 | **08** recherche · **04** fin de fouille + TP · **16** Crate Shop |
| 4 | **02** bonus Index (après 05) · **12** Treasure Sense (après 08) · **13** étages (après 15) |
| 5 | **09** gaming, puis **10** foreuses (l'une après l'autre : même simulation) · **14** ouvriers (après 04 et 12) |
| 6 | **17** boss (après 09, 10 et 14 : `PracticeService`, `DrillService`, `DigService`, sim) |

À ne **jamais** faire en même temps : 06 + 10 (`DrillService`), 09 + 10 (simulation d'économie),
04 + 12 + 14 (`DigUI` / `DigService`), 08 + 12 (arbre de recherche), 05 + 02.

## Décisions prises avec l'auteur (2026-12-02)

- Roulette : 4 s. Bonus Index : argent des trésors **du monde**, +10 % (tous trouvés) puis +25 % (tous au max).
- Niveaux : Lv 1 → 2 = 2/2 (1 double), Lv 2 → 3 = 3 nouveaux doubles (0/3 → 3/3), **max niveau 3**, montée automatique
  quand la copie sort d'une caisse.
- Recherche : nouvel Epic = 2 points ; aucun nœud au-dessus de 2 points.
- Gaming : prix comme Buy an Upgrade (revenu du run), installation remise à zéro et à redébloquer à chaque prestige
  (points d'entraînement et chance gardés), plus de chance donnée par l'installation.
- Foreuses : plus aucune offerte, chacune s'achète (même après prestige), prix fixes, 1-2 améliorations possibles dans
  les 10 min après le déblocage.
- Fin de fouille : une carte par type de caisse avec compteur ; TP cliquables, l'animation continue par-dessus.
- Treasure Sense : 1 carré, jamais la couleur ; III = brille 1 couche plus tôt.
- Musée : rez-de-chaussée = mondes 1-3, étage 1 = mondes 4-5 (suite décalée, à valider) ; aucune vitre nulle part.
- Crate Shop : le prix doit monter (l'auteur ne l'a pas vu monter) ; caisse ouverte tout de suite au comptoir.
- Ouvriers : un ouvrier visible par ouvrier possédé, qui marche jusqu'à son bloc et tape.
- Legendary du monde 3 : l'auteur fait la répartition dans `tools/repartition_objets.html`, la conversation applique.
