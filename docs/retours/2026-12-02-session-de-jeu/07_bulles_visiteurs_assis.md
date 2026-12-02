# 07 — Bulles des visiteurs plus grosses quand le joueur est assis à la zone gaming

**Lis d'abord `00_REGLES_COMMUNES.md` (même dossier).** Petite tâche.

## Ce que l'auteur a dit

> Les bulles des visiteurs doivent apparaître un peu plus grosses quand le joueur s'assoit pour s'entraîner à jouer.

## Où regarder

- `MuseumService.luau` : fonction `bubble(name, pos, size, text, z)` (≈ ligne 949), bulle d'envie (icône 3D de l'objet,
  « ? »). Taille du BillboardGui.
- `Config` : `wishIntervalPractice = 6` (≈ ligne 236) : il existe déjà un réglage « assis ». Savoir si le joueur est
  assis : `PracticeService` / `Gamer.luau` (client).

## À faire

1. Le BillboardGui est sans doute créé côté serveur et vu par tous : l'agrandissement doit être **pour le joueur
   assis seulement** → faire l'agrandissement côté client (le client sait qu'il est assis : `Gamer`), sur les bulles
   de **son** musée.
2. Agrandir d'environ **× 1,4** avec une petite transition (0,2 s) à l'assise, retour à la taille normale en se
   levant. Proposer × 1,4 à l'auteur avec une capture avant / après ; il ajuste.
3. Vérifier que les bulles restent cliquables et lisibles depuis le canapé (distance, `MaxDistance`).

## Skills

- `roblox-game-ux`, `roblox-mobile-playtest` (lisible sur téléphone depuis le canapé).

## Fini quand

- Capture depuis le canapé, debout puis assis : bulles plus grosses assis, normales debout. Toucher une bulle
  depuis le canapé marche.

**Fichiers touchés** : `Gamer.luau` ou `init.client.luau` (client), peut-être `MuseumService` (nom/attribut de la bulle).
