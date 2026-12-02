# 06 — Caisses des foreuses : fixées au sol, sur une plaque en fer

**Lis d'abord `00_REGLES_COMMUNES.md` (même dossier).** Serveur (rendu de la pile).

## Ce que l'auteur a dit

> Les blocs à côté de la foreuse, à force de gigoter, montent de plus en plus haut. Fixe-les au sol et même mets-les
> sur une plaque en fer, tous bien empilés.

## Où regarder

- `src/ServerScriptService/Services/DrillService.luau` : `PILE_X`, `PILE_Z`, `PILE_CRATE`, `PILE_SPOTS`
  (≈ lignes 40-55), `Rig.Pile`, `part()` (`Anchored = true` ligne ≈ 52), et les pièces passées en `Anchored = false`
  (≈ ligne 158 : tout ce qui est soudé au moteur ?). Les caisses de la pile viennent sans doute de
  `Visuals` (modèle de box, `opts.solid`) : regarder si elles sont soudées / non ancrées / recréées à chaque tick.

## Cause à confirmer

Pistes : caisses non ancrées (physique qui les pousse), ou repositionnées à chaque mise à jour **par-dessus**
l'ancienne position (hauteur qui s'additionne), ou soudées à la foreuse qui tourne (HingeConstraint).

## À faire

1. Trouver la vraie cause (skill `lihfolk:roblox-debugging`) et la corriger : chaque caisse **ancrée**, position
   **calculée depuis la plaque** (jamais depuis sa position actuelle), `CanCollide` comme aujourd'hui pour ne pas
   gêner le joueur.
2. Poser une **plaque en fer** sous la pile : pièce fine (ex. 0,4 stud), matériau `DiamondPlate` ou `Metal`, gris
   foncé, un peu plus grande que la pile 2 × 2, bords légèrement relevés ou rivets si c'est simple. Regarder d'abord
   s'il y a une palette / plaque métal dans le LihFolk Asset Pack (skill `lihfolk:lihfolk-assets`) ; sinon pièces simples.
3. Empilement net : 2 × 2 au sol + 2 par-dessus (comme `PILE_SPOTS`), bien alignées, même orientation.
4. Vérifier avec `readyDrills` plusieurs fois et en laissant tourner 5 min (rattrapage hors ligne compris) que rien
   ne monte.

## Skills

- `lihfolk:roblox-debugging`, `lihfolk:lihfolk-assets` (plaque), `lihfolk:roblox-performance-audit` si des pièces
  étaient recréées en boucle.

## Fini quand

- Capture : pile sur la plaque, 6 caisses bien rangées ; après 5 min de jeu et 10 `readyDrills`, positions identiques
  (comparer les `Position` par `execute_luau`).

**Fichiers touchés** : `DrillService.luau` (rendu de la pile seulement). Conflit possible avec `10` (même fichier,
autre partie) : ne pas les lancer en même temps.
