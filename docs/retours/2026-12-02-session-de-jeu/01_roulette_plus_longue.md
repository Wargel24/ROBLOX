# 01 — Roulette des caisses : plus longue, très rapide au début

**Lis d'abord `00_REGLES_COMMUNES.md` (même dossier).** Petite tâche, client seulement.

## Ce que l'auteur a dit

> La roulette des caisses doit durer un peu plus longtemps et aller plus vite au début avant de ralentir.

## Décision de l'auteur

- Durée totale **4 s** (aujourd'hui ≈ 2 s, raccourcie le 2026-12-01).
- Départ **très rapide** (les cartes défilent presque floues), puis long ralentissement, arrêt net sur le résultat
  tiré par le serveur (rien ne change côté serveur).

## Où regarder

- `src/StarterPlayer/StarterPlayerScripts/ClientMain/BoxUI.luau` : `BoxUI.roulette(C, res)` (vers la ligne 41),
  son qui monte (`UIKit.sound`).
- Vérifier ce qui attend la fin de la roulette (minuteries, notifications `Guide`, fin de fouille) : rien ne doit
  supposer « 2 s ».

## À faire

1. Remplacer la courbe actuelle par une courbe à forte décélération (ex. vitesse initiale × 2 à × 3, puis
   `Quint`/`Expo` Out sur 4 s). Garder le résultat serveur au centre à l'arrêt.
2. Le son (tic à chaque carte) suit la vitesse : rapide au début, espacé à la fin, sans saturer
   (anti-empilement de `UIKit.sound`).
3. Si plusieurs caisses s'ouvrent à la suite (« Open All Crates », Double Find), vérifier que 4 s par caisse
   n'est pas pénible : **demander à l'auteur** s'il veut une roulette raccourcie à partir de la 2e (ne pas décider seul).

## Skills

- `roblox-animation-audio-feedback` (sensation, son qui accompagne la vitesse).

## Fini quand

- Capture vidéo (`video_capture`) d'une ouverture : 4 s, départ rapide, ralentissement visible.
- Pas d'erreur console ; une fouille → ouverture → pose marche comme avant.

**Fichiers touchés** : `BoxUI.luau` seulement.
