# 05 — Niveaux des trésors : 2/2 puis 3/3, maximum niveau 3

**Lis d'abord `00_REGLES_COMMUNES.md` (même dossier).** Serveur + client + **sauvegarde** (migration).

## Ce que l'auteur a dit

> Monter niveau des trésors 1 → 2 : il faut 1 copie, donc 2/2. 3 copies pour le niveau 3.
> Le niveau se débloque en la découvrant dans une crate.

## Décisions de l'auteur

| Passage | Aujourd'hui (`Config.LevelCopies = { 3, 4, 5 }`) | Nouveau |
|---|---|---|
| Lv 1 → Lv 2 | 3 doubles | **1 double** : affiché **2/2** (exemplaires possédés / nécessaires) |
| Lv 2 → Lv 3 | 4 doubles | **3 nouveaux doubles** : le compteur repart de zéro, affiché **0/3 → 3/3** |
| Lv 3 → Lv 4 | 5 doubles | **supprimé : le niveau 3 est le maximum** (`Config.MaxLevel = 3`) |

- Le niveau monte **tout seul au moment où la copie sort d'une caisse** (pas de bouton).
- Au max, un double est vendu comme aujourd'hui (vérifier le prix de vente).

## Où regarder

- `Config.luau` : `Config.MaxLevel`, `Config.LevelCopies` (≈ ligne 93) et tout ce qui calcule la valeur par niveau.
- `BoxService` : doublons → niveaux ; `BoxUI.luau` : carte « Lv 1 · 2/3 before Lv 2 » (JOURNAL ligne ≈ 1098) ;
  Index / My Collection (`Panels.luau`) ; `Loading.client.luau` si des niveaux y apparaissent.
- `DataService` : version de sauvegarde, migrations existantes (`migrateTreeV4`, v6) pour le modèle.
- Tout ce qui écrit « 4 » ou compare à `MaxLevel` (Grep `MaxLevel`, `LevelCopies`, `level >= 4`, `Lv 4`).

## À faire

1. Trouver comment la sauvegarde retient les copies (total d'exemplaires ? doubles depuis le dernier niveau ?) et
   l'affichage « x/y ». Adapter la règle : Lv1→2 = 1 double, Lv2→3 = 3 doubles, max 3. L'affichage montre
   **exemplaires 2/2** pour le 1er palier (comme l'a écrit l'auteur) puis **0/3 → 3/3** pour le 2e : si ces deux
   façons de compter te semblent incohérentes à l'écran, montre une capture à l'auteur et propose, ne tranche pas seul.
2. **Migration** (skill `lihfolk:roblox-datastore-safety`) : les trésors au niveau 4 passent niveau 3 ; leur valeur
   baisse → décider avec l'auteur d'une compensation (ex. argent ou points de recherche égaux à l'écart). Les doubles
   en cours sont recalculés avec la nouvelle règle (un joueur ne doit jamais perdre un niveau qu'il aurait avec la
   nouvelle règle). Monter la version de sauvegarde. `saveTest` PASS.
3. Valeur par niveau : revoir le bonus du niveau (s'il y avait 4 marches, les répartir sur 3 ?) → **proposer un
   tableau à l'auteur** avant de changer, avec l'effet sur la simulation (`tools/sim/economy_sim_v5.py`).
4. Points de recherche par montée de niveau (`Config.Research.perLevelUp`) : un niveau en moins = moins de points ;
   le signaler à l'auteur (la tâche `08` baisse aussi les prix de l'arbre).
5. `selftest` : un contrôle des seuils (1 double → Lv 2, 3 de plus → Lv 3, un de plus → vendu).

## Skills

- `lihfolk:roblox-datastore-safety`, `roblox-economy-balancing`, `roblox-quest-progression-systems`.

## Fini quand

- FreshSave : `item` du même objet 2 fois → Lv 2 affiché « 2/2 » ; 3 fois de plus → Lv 3 ; encore → vendu.
- Partie de test avec un trésor Lv 4 simulé → migré Lv 3 + compensation. selftest + saveTest PASS.

**Fichiers touchés** : `Config.luau` (niveaux), `BoxService`, `DataService` (migration), `BoxUI.luau`, `Panels.luau`,
`StudioDebug`. **À faire avant `02`** (le bonus « maxé » dépend du niveau max).
