# 15 — Un Legendary dans le monde 3 (répartition faite par l'auteur)

**Fait le 2026-12-03** : Curved Monitor Epic → Legendary (voir JOURNAL_V2, même date). Reste : test dans Studio.

**Lis d'abord `00_REGLES_COMMUNES.md` (même dossier).** L'auteur fait lui-même la répartition dans l'outil ;
cette conversation **applique** son export.

## Ce que l'auteur a dit

> Il faut un Legendary aussi dans le monde 3. (« Ça, je le ferai avec l'artefact qu'il m'a donné, je vais modifier
> des positions. »)

## Déroulé

1. **Demander à l'auteur de coller l'export** de l'outil de répartition (`tools/repartition_objets.html`, artifact
   https://claude.ai/artifact/T1YNtiuKMV8BbwZBHLZMSZ : export texte + Luau). Ne rien inventer avant.
2. Comparer l'export à `Config.Artifacts` (monde 3 aujourd'hui : 3 Common, 1 Rare, 2 Epic, aucun Legendary) et
   **lister les changements** (objet, ancien monde / rareté → nouveau) ; le faire confirmer.
3. Appliquer dans `Config.Artifacts` (`region`, `rarity`), puis tout ce qui en dépend :
   - `docs/REPARTITION_9_MONDES.md` ;
   - `ReplicatedFirst/Loading.client.luau` : liste `ITEMS` recopiée de `Config` (CLAUDE.md : à refaire après un changement) ;
   - places du musée (`Config.FloorCapacity` dépend du nombre d'objets par monde) ;
   - taux des caisses / foreuses du monde si une rareté y apparaît pour la 1re fois (vérifier que le monde 3 sait
     tirer un Legendary : `Config.BoxOdds`, `DrillWeights`) ;
   - sauvegardes : un objet qui change de monde ou de rareté → collections (`data.collections`) et niveaux à
     revérifier (skill `lihfolk:roblox-datastore-safety`).
4. Republier l'outil de répartition si sa liste d'origine doit suivre.

## Skills

- `lihfolk:roblox-datastore-safety`, `roblox-economy-balancing` (valeur d'un Legendary au monde 3 : cohérente avec
  les prix du monde ? relancer `tools/sim/economy_sim_v5.py`).

## Fini quand

- `region 3` + `box Legendary` → un Legendary du monde 3 sort ; Index du monde 3 le montre ; selftest PASS ;
  écran de chargement à jour.

**Fichiers touchés** : `Config.luau` (Artifacts), `Loading.client.luau`, `docs/REPARTITION_9_MONDES.md`.
**Avant `13`** (nombre de places par étage).
