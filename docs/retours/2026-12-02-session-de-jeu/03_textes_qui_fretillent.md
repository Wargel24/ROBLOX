# 03 — Textes qui frétillent (stats du musée, « DIG » avec emojis)

**Lis d'abord `00_REGLES_COMMUNES.md` (même dossier).** Bug visuel : skill `lihfolk:roblox-debugging` d'abord.

## Ce que l'auteur a dit

> Dans la gestion du musée, les lettres qui indiquent les stats du musée buggent, elles bougent constamment. C'est
> pareil pour le texte DIG avec les emojis qui bougent : de loin, ils frétillent.

## Où regarder (à confirmer : trouve d'abord **quels** textes exactement)

- Stats du musée : écran du totem « 🏛️ MY MUSEUM » (`Plot.Totem.Screen`) et/ou panneau du calcul derrière la file
  (`MuseumService.updateQueueSign`, ≈ ligne 1105, réécrit souvent). Fais une capture de chacun et, en cas de doute,
  **montre-les à l'auteur** pour qu'il désigne le bon.
- « DIG » avec emojis vu de loin : panneau du monde au-dessus du bac (`Map.DigSite`, `tools/BuildMap.luau`) ou
  icônes du HUD. Les emojis du monde sont remplacés par des images par `UIKit.glyphs` (branché par `ClientMain` sur
  tout `TextLabel` d'un BillboardGui / SurfaceGui de `workspace`) : suspect n° 1.

## Pistes de cause (à vérifier, pas à supposer)

1. Texte recréé ou `Text` réécrit à chaque tick (même valeur) → `UIKit.glyphs` refait sa mise en page à chaque fois.
   Correctif : n'écrire que si le texte change ; la mise en page des glyphes seulement quand le texte change.
2. `TextScaled` + taille qui varie avec la distance (`BillboardGui` en `Size` en échelle, `DistanceLowerLimit`…) :
   la police change de pas en reculant → impression de frétillement. Correctif : taille en offset fixe / `MaxDistance`,
   `LightInfluence`, ou `SurfaceGui` avec `PixelsPerStud` fixe.
3. Image du glyphe placée au pixel près recalculée à partir de `TextBounds` qui oscille d'un pixel.
4. Z-fighting d'un SurfaceGui posé contre une autre pièce (décaler de 0,05 stud).

## À faire

1. Reproduire (capture vidéo de près et de loin, `video_capture`).
2. Trouver la cause réelle de **chaque** texte, corriger à la source (de préférence dans `UIKit.glyphs`, qui servira
   à tous les panneaux), sans changer les textes.
3. Passer en revue les autres panneaux du monde qui utilisent `UIKit.glyphs` (pupitres de foreuses, `UpgradePad`,
   minuteurs des caisses) : même défaut ? Les corriger avec la même méthode.

## Skills

- `lihfolk:roblox-debugging`, `lihfolk:roblox-performance-audit` si la cause est une réécriture trop fréquente.

## Fini quand

- Vidéo avant / après, de près et de loin : plus aucun mouvement. Console propre.

**Fichiers touchés** : probablement `UIKit.luau` (glyphs), `init.client.luau` (branchement), `MuseumService` (panneau)
— **attention : `UIKit` est partagé**, ne pas changer son API.
