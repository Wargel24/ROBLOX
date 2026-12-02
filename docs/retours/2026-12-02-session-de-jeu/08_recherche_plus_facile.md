# 08 — Recherche plus facile : 2 points max par nœud, nouvel Epic = 2 points

**Lis d'abord `00_REGLES_COMMUNES.md` (même dossier).** Config + sauvegarde (remboursement) + outil de l'arbre.

## Ce que l'auteur a dit

> Peut-être que découvrir un Epic donne 2 points de recherche.
> La recherche devient trop dure : il ne faut aucun à 3 points de recherche, et on va en baisser d'autres.

## Décisions de l'auteur

- **Prix maximum d'un nœud : 2 points.** Plus aucun nœud à 3, 4 ou 5 ; « on va en baisser d'autres » → la plupart
  des 2 passent aussi à 1 là où c'est logique.
- **Nouvel Epic** (1re fois qu'on trouve cet objet Epic) : **2 points** au lieu de 1. Les doubles ne changent pas.

## Où regarder

- `Config.luau` : `Config.Research` (≈ ligne 818 : `perNewItem = 1`, `perLevelUp`, `perCollection = 3`,
  `firstLegendary = 3`), `Config.TreeSeries` (≈ lignes 825-890, colonnes `costs`).
- `BoxService` : où `perNewItem` est donné (ajouter le cas Epic). Un nouveau Legendary : **demander à l'auteur** s'il
  veut aussi plus (ex. 3) — ne pas décider.
- `DataService` : `migrateTreeV4` (rembourse les points retirés de l'arbre) = modèle pour rembourser la différence
  des nœuds déjà achetés.
- `tools/arbre_recherche.html` (artifact https://claude.ai/artifact/DDpoUo3g4aKwxwJwhuxbi8) : à remettre à jour
  (`ORIGINAL`, `DATA_VERSION`, republier) — voir CLAUDE.md.

## À faire

1. Faire un **tableau proposé** de tous les nœuds : coûts actuels → nouveaux (max 2, beaucoup à 1), total de points
   de l'arbre avant / après, et combien de points un joueur gagne d'ici le prestige 1 / 2 (simulation
   `tools/sim/economy_sim_v5.py` ou estimation par les sources de points). **Le montrer à l'auteur et attendre son
   accord** avant de toucher `Config`.
2. Appliquer les coûts validés dans `Config.TreeSeries`.
3. Remboursement : un joueur qui a payé un nœud 4 points récupère la différence (4 − nouveau prix). Migration dans
   `DataService` (version +1), `saveTest` PASS.
4. `Config.Research.perNewEpic = 2` (nom à ton choix) et son usage dans `BoxService` ; vérifier que la carte de
   découverte (`BoxUI`) montre +2 🧪 si elle montre les points.
5. Mettre à jour `tools/arbre_recherche.html` et republier l'artifact (même URL).

## Skills

- `roblox-economy-balancing`, `roblox-quest-progression-systems`, `lihfolk:roblox-datastore-safety`.

## Fini quand

- Tableau validé par l'auteur, appliqué ; FreshSave : 1er Epic → +2 🧪, 2e exemplaire → rien de plus ; sauvegarde
  avec un nœud payé 4 → remboursée. selftest + saveTest PASS ; artifact de l'arbre à jour.

**Fichiers touchés** : `Config.luau` (Research, TreeSeries), `BoxService`, `DataService`, `tools/arbre_recherche.html`.
Conflit avec `12` (Treasure Sense est dans l'arbre) : faire `08` puis `12`, ou se partager clairement les lignes.
