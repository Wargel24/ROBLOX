# 14 — Ouvriers animés dans la fouille

**Lis d'abord `00_REGLES_COMMUNES.md` (même dossier).** Tâche plus longue : client surtout (le serveur fait déjà
creuser les ouvriers).

## Ce que l'auteur a dit

> Il faut une animation d'un ouvrier qui apparaît et qui se déplace pour creuser dans les sessions de dig.

## Décision de l'auteur

- **Un ouvrier visible par ouvrier possédé** (ouvriers débloqués au monde 3, `Config.Workers`, + VIP Worker du Store).
  Chacun **apparaît**, **marche jusqu'au bloc** qu'il va creuser et **tape**. Pas d'ouvrier décoratif sans achat.

## Ce qui existe

- `DigService.luau` : `workers` (≈ ligne 493), boucle qui frappe toutes les `Config.Workers.hitInterval / workers` s
  via `Dig.Hit(player, s, g, byWorker)`. La fouille est une **grille 2D** affichée par `DigUI.luau`.
- Le client doit savoir **quelle case** chaque ouvrier frappe : vérifier ce que `DigUpdate` envoie pour un coup
  d'ouvrier (ajouter l'indice de l'ouvrier et la case si besoin — rien qui révèle les caisses).

## À faire

1. D'abord comprendre si la fouille est en 2D (interface) ou en 3D dans le bac : l'ouvrier doit vivre **là où le
   joueur regarde**. En 2D : petit personnage (image / sprite animé ou ViewportFrame avec un mini-avatar). En 3D :
   personnage R15 dans le bac. **Montrer 2 propositions à l'auteur** (capture / croquis) avant de tout construire.
2. Animation : apparition (petit saut / poussière), marche jusqu'à la case suivante (le serveur choisit la case),
   coup de pioche synchronisé avec le coup réel (éclats, son `dig` plus doux), attente, case suivante.
   Chercher d'abord une animation de pioche / marche dans le LihFolk Asset Pack (skill `lihfolk:lihfolk-assets`,
   licence : assets privés OK, pas de redistribution → hors git).
3. Performance : 3 ouvriers + VIP sur téléphone, aucun pic (skill `lihfolk:roblox-performance-audit`).
4. Lisibilité : l'ouvrier ne doit pas cacher les cases ni les caisses ; le joueur doit pouvoir taper à côté.

## Skills

- `lihfolk:lihfolk-assets` (animations, personnage), `roblox-animation-audio-feedback`, `lihfolk:lihfolk-vfx`
  (poussière), `lihfolk:roblox-performance-audit`, `roblox-mobile-playtest`.

## Fini quand

- `region 3` + achat de 2 ouvriers (+ `pass vipWorker`) : 3 ouvriers visibles, chacun marche et tape la case que le
  serveur frappe vraiment. Vidéo d'une fouille. `digTest` PASS, pas d'erreur, fluide en vue téléphone.

**Fichiers touchés** : `DigUI.luau` (gros), `DigService.luau` (message des coups d'ouvrier, petit). Pas en même
temps que `12` (mêmes fichiers) ni `04` (`DigUI`).
