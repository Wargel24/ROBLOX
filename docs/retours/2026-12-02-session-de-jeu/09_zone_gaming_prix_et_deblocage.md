# 09 — Zone gaming : prix comme « Buy an Upgrade », à débloquer à chaque prestige, XP seulement

**Lis d'abord `00_REGLES_COMMUNES.md` (même dossier).** Config + serveur + sauvegarde + économie.

## Ce que l'auteur a dit

> L'amélioration de la zone gaming monte en prix au fur et à mesure de mon propre argent : ça ne doit pas être indexé
> dessus. Il faut aussi qu'elle ne donne qu'une amélioration de l'XP d'entraînement ; là elle donne ça plus une
> amélioration de la chance. La chance ne doit monter qu'en s'entraînant.

## Ce qui se passe aujourd'hui (pour comprendre son ressenti)

Prix = règle commune `Config.LevelCost` × **`data.peakEver`** = meilleur revenu de **toutes** les parties : il ne
redescend jamais après un prestige, alors que le revenu, lui, retombe → l'installation devient vite inachetable.
Et chaque niveau multiplie la chance de l'entraînement (`Config.SetupLuckMult`, `setupLuck = 0.1`).

## Décisions de l'auteur

1. **Prix comme le stand « Buy an Upgrade »** : règle commune, mais sur le revenu de référence **du run en cours**
   (`data.peakIncome`, comme `Config.UpgradeCost`), plus `peakEver`.
2. **À débloquer, même après un prestige** : au prestige, l'installation **repart à zéro et redevient verrouillée** ;
   il faut **payer son déblocage**, puis ses niveaux. Les **points d'entraînement et la chance gagnée restent**.
3. **L'installation ne donne que de l'XP d'entraînement** (points/s). Plus de multiplicateur de chance :
   `SetupLuckMult` supprimé (ou = 1). La chance ne vient que des niveaux d'entraînement (`luckPerLevel`).

## Points à régler avec l'auteur (proposer, ne pas trancher seul)

- Prix du déblocage (1re fois au tutoriel « Go Practice » : aujourd'hui gratuit ? vérifier) et après chaque prestige.
- Supprimer `SetupLuckMult` **baisse la chance** des joueurs qui ont une grosse installation : compenser ?
  (ex. donner des points d'entraînement équivalents). Proposer un chiffre.
- Le tutoriel (étape 5 « Go Practice ») doit continuer à marcher sur une partie neuve : le canapé doit être utilisable
  au départ (installation niveau 1 offerte ?) — vérifier et proposer.

## Où regarder

- `Config.luau` : `Config.Practice` (≈ lignes 386-420), `SetupCost`, `SetupLuckMult`, `PracticeLuck`,
  `Config.UpgradeCost` (le modèle à suivre), `Config.LevelCost`.
- `PracticeService.luau` : achat (`Upgrade`), `peakEver`, sauvegarde `data.practice` (`sv` = 2), effets.
- `ProgressionService` : prestige (ce qui est remis à zéro), `GetEffects` (chance), `NotePeak`.
- Étiquette `UpgradePad` (« Upgrade Gaming Setup », 🍀/s, chance avant ▶ après) : la chance avant ▶ après n'a plus
  de sens → montrer points/s avant ▶ après. **Textes : demander à l'auteur.**
- `CLAUDE.md` « Règle commune des améliorations » : mettre à jour la ligne.

## À faire

1. Proposer à l'auteur un tableau : prix de déblocage, prix des niveaux 1 → 5 au début d'un run (en temps de revenu),
   chance d'un joueur type avant / après la suppression de `SetupLuckMult`.
2. Appliquer après accord : prix sur `peakIncome`, verrou + déblocage, remise à zéro au prestige, plus de chance
   par l'installation. Migration de sauvegarde (`sv` = 3) avec la compensation validée.
3. Mettre à jour la pastille / l'étiquette et la notification « GO PRACTICE! » si elle dépend de l'installation.
4. Relancer la simulation `tools/sim/economy_sim_v5.py` (le modèle du gaming doit suivre la nouvelle règle) et donner
   les chiffres avant / après.

## Skills

- `roblox-economy-balancing`, `lihfolk:roblox-datastore-safety`, `roblox-quest-progression-systems` (prestige).

## Fini quand

- FreshSave : tutoriel passe ; acheter 2 niveaux, prestige → installation verrouillée, points d'entraînement
  conservés, prix de déblocage payé, prix des niveaux recalés sur le revenu du nouveau run. `effects` : chance =
  seulement celle de l'entraînement. selftest + saveTest PASS.

**Fichiers touchés** : `Config.luau` (Practice), `PracticeService`, `ProgressionService` (prestige), `DataService`
(migration), `tools/sim/*`, `CLAUDE.md`. À faire **avant ou après `10`, pas en même temps** (même sim, même règle).
