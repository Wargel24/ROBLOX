# 02 — Index : onglet des bonus de mondes complétés

**Lis d'abord `00_REGLES_COMMUNES.md` (même dossier).** Serveur + client + sauvegarde.

## Ce que l'auteur a dit

> Dans l'index mettre un petit onglet avec plus +10 % sur les mondes qui ont été complétés. Il faut un premier
> bonus une fois tous les trésors trouvés et un second plus important une fois les trésors maxés.

## Décisions de l'auteur

| Palier d'un monde | Bonus |
|---|---|
| Tous les trésors du monde **trouvés** | **+10 %** d'argent rapporté par les trésors **de ce monde** |
| Tous les trésors du monde **au niveau max** | **+25 %** de plus (donc +35 % au total pour ce monde) |

- Le bonus ne touche **que les trésors de ce monde** (pas le revenu global, pas la chance).
- « Niveau max » : attention, la tâche `05` change les niveaux (max = **niveau 3**). Lis `Config.MaxLevel`, ne
  code jamais « 4 » en dur.

## Où regarder

- `src/StarterPlayer/StarterPlayerScripts/ClientMain/Panels.luau` : `renderIndex` (≈ ligne 1351), `keyIndex`.
- `src/ServerScriptService/Services/BoxService.luau` : collections (`data.collections[key]`, ≈ lignes 95-110 :
  aujourd'hui « collection finie » = +3 points de recherche ; **garder ce cadeau**).
- `ProgressionService` : calcul de la valeur d'un trésor / revenu (`GetEffects`, `BaseIncomePerSecond`) — le
  bonus doit passer dans la valeur de chaque trésor posé du monde, et apparaître dans le « poids des bonus » de
  `PlaylogService` / `AnalyzePlaylog` (nouvelle famille « index »).
- `MuseumService.updateQueueSign` : le panneau du calcul (💎 trésors sans amélioration) doit rester juste.

## À faire

1. `Config` : `Config.IndexBonus = { found = 0.10, maxed = 0.25 }` + une fonction `Config.WorldBonus(data, region)`
   (ou côté serveur) qui renvoie le multiplicateur du monde.
2. Serveur : appliquer le multiplicateur à la valeur des trésors du monde (revenu des visiteurs, hors ligne compris).
   Pas de nouvelle donnée sauvegardée si on peut le recalculer depuis `artifacts` (trouvé / niveau) : préférer le
   calcul. Si un état « déjà annoncé » est nécessaire, clés texte (`data.worldBonus["3"]`).
3. Client, Index : un **petit onglet** (ou bandeau par monde) qui montre pour chaque monde les 2 paliers :
   progression (ex. 5/7 trouvés, 2/7 max), bonus gagné en vert, palier suivant grisé. Icône + chiffres, très peu de
   mots. **Textes : proposer une forme courte à l'auteur et attendre son accord.**
4. Moment de joie quand un palier est atteint (carte / son), sans bandeau de texte (`C.toast` ne s'affiche plus).
   Proposer à l'auteur ce qu'on montre.
5. `StudioDebug` : ajouter au `selftest` un contrôle « monde complété → valeur × 1,10 ; maxé → × 1,35 ».

## Skills

- `lihfolk:roblox-ui-builder` (onglet), `roblox-quest-progression-systems` (paliers de collection),
  `roblox-economy-balancing` (vérifier que +35 % ne casse pas le rythme : relancer `tools/sim/economy_sim_v5.py`).

## Fini quand

- FreshSave : `item` de tous les objets du monde 1 → bonus +10 % visible dans l'Index et dans `effects` ;
  monter tous au max → +35 %. selftest PASS. Capture de l'onglet en taille téléphone.

**Fichiers touchés** : `Config.luau` (nouvelle section), `ProgressionService`, `BoxService` (lecture), `Panels.luau`
(Index), `StudioDebug`, `PlaylogService`/`AnalyzePlaylog` (famille du bonus). **Après `05`** si possible (niveau max).
