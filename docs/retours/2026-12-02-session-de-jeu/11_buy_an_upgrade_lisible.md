# 11 — Stand « Buy an Upgrade » : montrer ce qu'apporte chaque clic

**Lis d'abord `00_REGLES_COMMUNES.md` (même dossier).** Client (menu) ; aucune règle ne change.

## Ce que l'auteur a dit

> Revoir « Buy Upgrade » pour qu'on comprenne bien ce que ça apporte, avec le pourcentage en plus et l'argent en plus
> à chaque clic.

## Où regarder

- `Config.Upgrades` (≈ ligne 623 : `ticket` = « Money per Visitor » +0,25 % / niveau, `flow` = « More Visitors »
  +0,25 % / niveau, prix `Config.UpgradeCost`).
- `Panels.luau` : menu `upgrades` (stand Upgrades, `Config.City.stallPanels.Upgrades`).
- `ProgressionService` : revenu/s actuel ; calcul de ce que +0,25 % de valeur ou de visiteurs rapporte en $/s.

## À faire

1. Pour chaque amélioration, afficher sur la carte :
   - **total actuel** (ex. +12,5 %) → **après le clic** (+12,75 %) ;
   - **argent en plus par seconde** que rapporte ce clic (ex. « +$3/s »), calculé à partir du revenu réel du joueur ;
   - le prix (déjà là).
   Le calcul du $/s gagné doit être fait côté serveur (ou avec les mêmes formules que le serveur), envoyé dans l'état
   (`state`), jamais inventé côté client.
2. Petit retour à chaque clic : le chiffre « +$3/s » qui saute, le total qui monte (animation + son), pour sentir le gain.
3. Forme courte, icônes 💵 / 🚶 + chiffres. **Textes : proposer à l'auteur, attendre son accord** (ex. libellés
   « Now » / « Next » ou flèche ▶ sans mot).

## Skills

- `lihfolk:roblox-ui-builder`, `roblox-game-ux`, `roblox-animation-audio-feedback`, `roblox-mobile-playtest`.

## Fini quand

- Capture du menu (taille téléphone) ; 3 achats d'affilée : le % et le $/s affichés correspondent à ce que montre
  `StudioDebug effects` / le revenu réel.

**Fichiers touchés** : `Panels.luau` (menu Upgrades), `ProgressionService` (état envoyé : gain du prochain clic).
