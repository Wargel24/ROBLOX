# 04 — Animation de fin de fouille regroupée + boutons TP toujours actifs

**Lis d'abord `00_REGLES_COMMUNES.md` (même dossier).** Client seulement. Deux retours de l'auteur sur la même
animation : on les traite ensemble.

## Ce que l'auteur a dit

> L'animation à la fin des sessions de dig fait défiler une par une les box ; mettons plutôt : la crate qu'on a dig
> et x1 x2 x3 etc.
>
> Les boutons de TP ne sont plus cliquables pendant l'animation des crates post-session de dig ; il faut qu'ils le soient.

## Décisions de l'auteur

- **Une carte par type de caisse** trouvée (ex. 2 Basic + 1 Rare → carte Basic qui compte x1 → x2, et carte Rare x1
  à côté), toutes ensemble, rapide. Plus de défilé une par une.
- **Boutons TP cliquables pendant l'animation** : le joueur est téléporté et **l'animation continue** par-dessus
  jusqu'à sa fin (elle ne se coupe pas). Les caisses sont déjà données par le serveur : rien ne dépend de l'animation.

## Où regarder

- `src/StarterPlayer/StarterPlayerScripts/ClientMain/DigUI.luau` : `Remotes.DigEnded.OnClientEvent` (≈ ligne 448)
  et l'animation de fin.
- `init.client.luau` : boutons de téléport du HUD (qui les bloque ? voile plein écran `Active = true`, `Modal`,
  drapeau « animation en cours », `Guide` qui interdit pendant une fouille…).

## À faire

1. Trouver ce qui rend les boutons TP non cliquables (souvent un cadre plein écran avec `Active`/`ZIndex` au-dessus,
   ou un drapeau). Le corriger sans rendre cliquable ce qui ne doit pas l'être pendant la fouille elle-même.
2. Regrouper les caisses par type (et par monde si la fouille peut en donner de plusieurs mondes ; sinon par type) :
   une carte = icône de la caisse (`box_<Type>`) + compteur « x1 » qui monte jusqu'au total avec un petit rebond et un
   son à chaque +1 (pas de nouveau texte : « x2 » suffit).
3. Durée totale courte (< 2 s quel que soit le nombre de caisses), ordre du plus commun au plus rare, la plus rare
   un peu plus mise en valeur.
4. Vérifier que l'animation ne gêne pas le jeu après un TP (pas de clic bloqué, se range proprement).

## Skills

- `roblox-animation-audio-feedback`, `lihfolk:roblox-ui-builder`, `roblox-mobile-playtest` (boutons au pouce).

## Fini quand

- Fouille avec 3 caisses de 2 types (outil `region` + vraie fouille) : capture vidéo de la fin ; toucher TP Museum
  pendant l'animation → téléporté, animation finie par-dessus, aucune erreur.

**Fichiers touchés** : `DigUI.luau`, peut-être `init.client.luau` (boutons TP).
