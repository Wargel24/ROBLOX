# 16 — Crate Shop : le prix doit monter à chaque achat, et la caisse s'ouvre au comptoir

**Lis d'abord `00_REGLES_COMMUNES.md` (même dossier).** Serveur + client.

## Ce que l'auteur a dit

> Les cartes achetables au shop doivent augmenter une fois qu'une première a été achetée, et ce sont des crates
> ouvrables tout de suite.
>
> (Précision : « Aujourd'hui, je n'ai pas vu le prix monter, il me semble. »)

## Décisions de l'auteur

1. **Le prix d'une caisse monte après chaque achat.** C'est censé exister déjà
   (`Config.CrateShop.growth = 1.15`, `data.crateBuys["Type:monde"]`, `ProgressionService` ≈ lignes 310 et 890) mais
   l'auteur ne l'a pas vu : **trouver pourquoi** (skill `lihfolk:roblox-debugging`).
2. **Caisse achetée = ouverte tout de suite, au comptoir** : roulette immédiate, pas de passage par le sac, ni de pose,
   ni de minuteur.

## Pistes pour le prix (à vérifier)

- L'état `crateShop` n'est pas renvoyé au client après l'achat (le menu garde l'ancien prix).
- La clé de `crateBuys` ne correspond pas à celle du calcul du prix (`"Basic:1"` contre autre chose).
- +15 % est trop discret : après correction, **demander à l'auteur** s'il veut une montée plus forte (ex. × 1,5) et
  quand le compteur se remet à zéro (aujourd'hui : au prestige ; le jour ? le temps ?).

## Où regarder

- `Config.CrateShop` (≈ ligne 202), `ProgressionService` (`BuyCrate`, prix, état `crateShop`), menu « 📦 Crate Shop »
  dans `Panels.luau`, `BoxUI.roulette` / ouverture (`BoxService.Grant`, `OpenDeposit`).

## À faire

1. Corriger l'affichage / le calcul du prix ; le prix affiché doit changer **sous les yeux du joueur** juste après
   l'achat (petite animation du nouveau prix).
2. `BuyCrate` : au lieu de mettre la caisse dans le sac, le serveur la tire et l'ouvre (même tirage, pity, chance,
   doublons que pour une caisse posée : réutiliser le code de `BoxService`, ne pas le recopier) et renvoie le résultat ;
   le client joue la roulette puis la carte d'objet. Le trésor va dans la barre / l'inventaire comme d'habitude.
3. Anti-spam (`BuyCrate` limité à 5/s aujourd'hui) : pas de 2e achat tant que la roulette tourne (côté client) ; le
   serveur reste juge (argent, caisse connue, monde débloqué, inventaire plein ?).
4. Garde-fous : taux affichés sur chaque carte (déjà là) ; argent du jeu seulement, **jamais de Robux** (règle du jeu).

## Skills

- `lihfolk:roblox-debugging`, `lihfolk:roblox-secure-remotes` (BuyCrate modifié),
  `lihfolk:roblox-monetization-compliance` (caisse à tirage achetée avec la monnaie du jeu : taux affichés),
  `roblox-economy-balancing`.

## Fini quand

- FreshSave, tutoriel passé, `money` : 3 achats de la même caisse → prix affiché × 1,15 à chaque fois (ou la valeur
  validée), roulette tout de suite au comptoir, trésor obtenu. selftest PASS, pas d'erreur.

**Fichiers touchés** : `Config.luau` (CrateShop), `ProgressionService` (`BuyCrate`), `BoxService` (fonction
d'ouverture réutilisée), `Panels.luau` (menu), peut-être `BoxUI.luau` (après `01`).
