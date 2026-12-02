# 10 — Foreuses : chaque foreuse s'achète, prix fixes qui ne suivent pas la progression

**Lis d'abord `00_REGLES_COMMUNES.md` (même dossier).** Config + serveur + sauvegarde + économie.

## Ce que l'auteur a dit

> Les drills sont indexées comme ça [sur ma progression], ce qui fait que c'est presque impossible de les acheter.
>
> Il faut les acheter pour les débloquer, même après un prestige, et il faut qu'un joueur puisse faire une à deux
> améliorations dans les 10 minutes qui suivent ; mais leur prix ne doit pas augmenter au fur et à mesure de la partie.

## Ce qui se passe aujourd'hui

- 1re foreuse achetée au tutoriel ($1 200), puis **une offerte par prestige** (`Config.DrillsOwned`, `Drill.Ensure`).
- Améliorations : `Config.DrillCost` = règle commune `LevelCost` × revenu de référence × `costPerDrill ^ (n − 1)`
  (foreuse 2 × 10, 3 × 100, 4 × 1 000) → 3 min → 80 min de revenu par niveau, et le revenu monte sans cesse.

## Décisions de l'auteur

1. **Plus de foreuse offerte** : chaque foreuse se **débloque en l'achetant**, y compris après un prestige
   (le prestige rend la foreuse suivante *achetable*, il ne la donne pas). Le prestige remet toujours niveaux et piles
   à zéro (décision du 2026-12-02 gardée) → **à vérifier avec l'auteur** : après un prestige, faut-il racheter aussi
   les foreuses déjà débloquées ? (Probable « oui », comme la zone gaming en `09` ; lui demander.)
2. **Prix fixes en dollars** (déblocage + chaque niveau de chaque foreuse), **pas indexés sur le revenu**.
3. Calage : juste après avoir débloqué une foreuse, un joueur moyen peut faire **1 à 2 améliorations dans les
   10 minutes** qui suivent.
4. Les foreuses **sortent de la « règle commune des améliorations »** du CLAUDE.md : mettre la règle à jour.

## Où regarder

- `Config.luau` : `Config.Drills` (≈ ligne 515), `Config.DrillsOwned`, `Config.DrillCost`, `Config.DrillWorlds`.
- `DrillService.luau` : achat (`Drill.Buy`), `Drill.Ensure`, pupitre (prix, invite Unlock / Upgrade), prestige.
- `Guide` : notifications « NEW DRILL! » / « DRILL UPGRADE! », Teleport `drill` (prochaine à débloquer).
- Simulation `tools/sim/economy_sim_v5.py` (revenu d'un joueur moyen au moment où chaque foreuse devient achetable) ;
  ancien tableau du JOURNAL (« Refonte des foreuses », ≈ ligne 1403 : 30 s → 21 min de revenu) pour mémoire.

## À faire

1. Avec la simulation : revenu/s moyen au moment où chaque foreuse devient achetable (P0 pour la 1, P1 pour la 2…)
   et 10 min plus tard. En déduire une **grille de prix fixes** : déblocage + niveaux 2 à 10 pour les 4 foreuses,
   telle que 1-2 niveaux tiennent dans 10 min de revenu après le déblocage, puis montée progressive.
2. **Montrer la grille à l'auteur** (tableau foreuse × niveau, prix en $ et en minutes de revenu au moment
   attendu) et attendre son accord.
3. Appliquer : `Config.Drills.prices` (tableau fixe), `DrillCost` le lit ; `DrillsOwned` / `Ensure` ne donnent plus
   rien ; invite « Unlock » pour chaque foreuse achetable ; 🔒 « Prestige n » pour les autres.
4. Migration : joueurs qui ont reçu des foreuses gratuites → décider avec l'auteur (les garder débloquées pour ce run
   est le plus juste). `saveTest` PASS.
5. Mettre à jour `CLAUDE.md` (ligne DrillService + règle commune) et la simulation.

## Skills

- `roblox-economy-balancing`, `lihfolk:roblox-datastore-safety`, `roblox-quest-progression-systems`.

## Fini quand

- FreshSave : tutoriel « Buy a Drill » OK ; `money` → 2 améliorations possibles avec 10 min de revenu attendu ;
  prestige 1 → foreuse 2 verrouillée mais achetable, prix identiques quel que soit l'argent du joueur.
  selftest + saveTest PASS, `drillOdds` inchangé.

**Fichiers touchés** : `Config.luau` (Drills), `DrillService` (achat, pupitre), `DataService`, `Guide.luau` (si la
notification change), `tools/sim/*`, `CLAUDE.md`. Pas en même temps que `06` (même service) ni `09` (même sim).
