# Page du jeu : brouillons (2026-12-01)

Tout est à valider par l'auteur avant d'être mis en ligne sur le Creator Hub. Les textes **dans le jeu
et sur la page** sont en anglais (public mondial).

## Fichiers

| Fichier | Taille | Contenu |
|---|---|---|
| `icon_512.png` | 512 × 512 | Caisse Legendary d'où sortent une console, une manette et des billets, « DIG IT! » en bas |
| `icon_preview_150.png` | 150 × 150 | La même à la taille d'une tuile sur téléphone (vérifier qu'elle se lit) |
| `thumb_1_museum.png` | 1920 × 1080 | Le musée plein (16 trésors, visiteurs, « $ » au-dessus des trésors) : « BUILD YOUR TREASURE MUSEUM! » |
| `thumb_2_crates.png` | 1920 × 1080 | La roue d'ouverture d'une caisse : « OPEN CRATES! FIND RARE TREASURE! » |
| `thumb_3_dig.png` | 1920 × 1080 | La place et le bac de fouille : « DIG FOR TREASURE! » (la plus faible : on y voit le HUD) |
| `raw/` | | Captures d'origine prises dans Studio |

Refaire les images : `python -I tools/make_page.py` (captures dans `docs/page/raw/`, icônes de
`assets/blender/out/icons/`). Police : Segoe UI Black (Windows) ; Fredoka n'est pas installée sur ce PC.

À améliorer (avis de l'évaluation) : une capture de la fouille au moment où une caisse sort (la plus
« action ») et une roue qui s'arrête sur une Legendary ; ces deux moments n'ont pas pu être capturés
(la fouille de 13 s finit avant que l'outil prenne l'image). Les prendre à la main dans Studio
(F12 ou outil Capture) et les poser dans `raw/`.

## Nom et description proposés

- **Nom** : `Dig It! Treasure Museum` (la place s'appelle encore « Creusez-le ! Collection de jeux »).
- **Description** (à coller dans le Creator Hub) :

```
🏛️ Welcome to Dig It! Treasure Museum!

How to play:
⛏️ Dig for buried crates in 9 worlds
📦 Open crates to find rare treasures
🏛️ Place your treasures in your museum
💰 Visitors pay to see them: collect your money!
⚙️ Unlock drills that dig for you, even offline
⬆️ Upgrade your museum and build new floors
🎁 Daily gift, research tree and prestige
✨ Find Common, Rare, Epic and Legendary treasures!

👥 +10% money for each friend on your server!
🎮 Supports PC, mobile and tablet

All crate odds are shown in the game. Crates can only be earned by playing.
```

## Réglages du Creator Hub à faire par l'auteur

- **Max Players = 6** (le serveur expulse le 7e joueur : 6 musées).
- Gamepasses du Store à créer si l'auteur les veut (2x Money, Golden Shovel, VIP Worker), puis mettre leurs ids
  dans `Config.Store` ; aimant géant (`Config.Collect.giantGamepassId`) ; produit x2 hors ligne
  (`Config.Offline.doubleProductId`). Tant qu'un id vaut 0, le bouton affiche « Soon ».
- Après la mise en ligne : Creator Hub > Analytics > Funnels / Economy / Custom events (premières données
  sous 24 h).
