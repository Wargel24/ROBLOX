# 12 — Treasure Sense : un seul carré par caisse, sans révéler la rareté

**Lis d'abord `00_REGLES_COMMUNES.md` (même dossier).** Serveur (fouille) + client (affichage) + arbre.

## Ce que l'auteur a dit

> Avec la recherche, l'augmentation de vision pour les caisses dans les sessions où l'on creuse doit indiquer un seul
> carré par crate, quelle que soit la taille de la crate, pour ne pas forcément dire si c'est une Legendary ou une normale.

## Ce qui se passe aujourd'hui

`Config.TreeSeries` « Treasure Sense » (3 niveaux) ; `DigService` (≈ lignes 239-296) : une caisse brille quand il ne
reste qu'une couche au-dessus : **I** = le bloc touché, **II** = toute la caisse (sa taille trahit sa rareté),
**III** = + la couleur de sa rareté.

## Décisions de l'auteur

| Niveau | Nouveau |
|---|---|
| I | 1 carré (une seule case) sur la caisse quand il reste 1 couche au-dessus |
| II | **à proposer à l'auteur** (ex. le carré apparaît sur toute caisse de l'écran, pas seulement près du coup) |
| III | **brille 1 couche plus tôt** (quand il reste 2 couches) |

- **Toujours 1 seul carré par caisse**, quelle que soit sa taille. **Jamais la couleur de la rareté.**

## Où regarder

- `DigService.luau` : `near`, `s.sense`, `box.sensed`, `upd.sense = { cells, kind }` (enlever `kind`).
- `DigUI.luau` : dessin des cases qui brillent.
- `Config.TreeSeries` (`hint`, desc « Crates glow when you're close ») : la description change → **texte à faire
  valider par l'auteur** ; l'outil `tools/arbre_recherche.html` aussi.

## À faire

1. Proposer à l'auteur l'effet du niveau II (tableau ci-dessus) et la description des 3 niveaux. Attendre son accord.
2. Serveur : envoyer une seule case par caisse (case centrale, ou case choisie au hasard une fois pour toutes dans la
   caisse — le serveur la choisit pour que le client ne puisse pas déduire la taille) ; plus jamais `kind` ni la liste
   complète des cases (un tricheur lit les remotes : **rien dans le message ne doit trahir taille ni rareté**).
3. Niveau III : seuil à 2 couches au lieu de 1.
4. Client : un seul carré qui brille, même couleur pour tous.

## Skills

- `lihfolk:roblox-anti-exploit-review` (ne rien envoyer qui trahit la rareté), `roblox-animation-audio-feedback`.

## Fini quand

- `digTest` PASS ; fouille avec Sense I / II / III (outil `research` + achat des nœuds) : 1 carré par caisse, même
  couleur, plus tôt au III. Capture d'une fouille avec une Legendary et une Basic côte à côte : impossible de les
  distinguer. Message `DigUpdate` inspecté : pas de `kind`, une case par caisse.

**Fichiers touchés** : `DigService.luau`, `DigUI.luau`, `Config.luau` (desc de `hint`), `tools/arbre_recherche.html`.
Après `08` (mêmes lignes de l'arbre) ; pas en même temps que `14` (même `DigService`).
