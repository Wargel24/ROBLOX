# 13 — Musée : rez-de-chaussée = mondes 1 à 3, on monte au monde 4, plus aucune vitre

**Lis d'abord `00_REGLES_COMMUNES.md` (même dossier).** Config + serveur + sauvegarde (places des trésors).

## Ce que l'auteur a dit

> Au passage de prestige, il faut débloquer plus de place à l'étage du bas pour les nouveaux items ; également pas de
> vitre à l'étage. En fait, on doit d'abord donner l'habitude au joueur d'aller en haut avant d'y mettre des objets au
> prochain prestige : donc jusqu'au monde 3 tout peut être au rez-de-chaussée, puis pour le monde 4 il faudra monter.

## Décisions de l'auteur

- **Rez-de-chaussée = mondes 1, 2 et 3.** Au prestige 1, le rez-de-chaussée gagne les places du monde 3.
- **Étage 1 = mondes 4 et 5**, puis on décale la suite (proposition : étage 2 = 6-7, étage 3 = 8-9) → **faire valider
  ce tableau par l'auteur**.
- **Aucune vitre** dans le musée, à aucun étage.
- Idée de l'auteur : le joueur prend l'habitude de monter **avant** d'avoir à y poser des objets. Au prestige 1,
  l'étage 1 s'ouvre (monde 4) : vérifier que le joueur est guidé jusqu'en haut la 1re fois (flèches au sol `Guide`,
  ascenseur). Proposer à l'auteur comment l'inciter à y monter (ex. quelque chose à ramasser là-haut) sans texte.

## Ce qui existe

- `Config.FloorWorlds = { { 1, 2 }, { 3, 4 }, { 5, 6 }, { 7, 8 }, { 9 } }` (≈ ligne 1061), `Config.FloorCapacity`,
  `Config.TreasureSlots(f)`, `Config.TreasureSlotGrid` (2 lignes de places, `zMax`, `maxStep`).
- `MuseumService` : étages, ascenseur, rendu ; `DataService.fixPlaced` range les anciennes poses invalides.
- Vitres : à trouver (`Material.Glass` dans `tools/BuildMap.luau` ≈ ligne 394, et dans `MuseumService` / étages).

## À faire

1. Tableau étage → mondes → nombre de places, à faire valider par l'auteur. Vérifier que les places du rez-de-chaussée
   (mondes 1-3 : compter les objets) tiennent dans la grille (`TreasureSlotGrid`) sans se chevaucher ; sinon proposer
   3 lignes ou un pas plus serré. Les places du monde 3 n'apparaissent qu'à partir du prestige 1 (ou toujours ? demander).
2. Appliquer `FloorWorlds` ; s'assurer que le nombre d'étages construits suit le nouveau découpage.
3. Sauvegardes : trésors du monde 3 déjà posés à l'étage 1 → `fixPlaced` les range dans l'inventaire (ou les déplace
   au rez-de-chaussée s'il y a une place libre : mieux). Monter la version si besoin, `saveTest` PASS.
4. Retirer **toutes** les vitres (BuildMap + création des étages au lancement) ; remplacer par rien ou par un muret
   si un garde-corps est nécessaire pour ne pas tomber (proposer à l'auteur, capture).
5. Mettre à jour `CLAUDE.md` (règle « places fixes » : rez-de-chaussée = mondes 1-3…).

## Skills

- `roblox-world-level-design` (guider vers l'étage), `lihfolk:lihfolk-worldbuilding`, `lihfolk:roblox-datastore-safety`.

## Fini quand

- FreshSave : rez-de-chaussée accepte les trésors des mondes 1-3 (`item` d'un objet du monde 3 après `region 3`),
  un objet du monde 4 ne se pose qu'à l'étage 1. Captures sans aucune vitre. selftest + saveTest PASS.

**Fichiers touchés** : `Config.luau` (FloorWorlds, grille), `MuseumService`, `DataService` (`fixPlaced`),
`tools/BuildMap.luau` (vitres), `CLAUDE.md`. **Après `15`** (la répartition des objets change le nombre de places).
