# 17 — Boss de la zone gaming : compteur 🎮 en bas à droite, 4 boss à seuils, récompenses permanentes

**FAIT le 2026-12-03** (même conversation, demande de l'auteur « fais tout ici ») : voir `docs/JOURNAL_V2.md`.
Seuils retenus après la sim : BOWSBLOX 20K, THARNOS 250K, JOKKER 1M, CUBEMAN 5M (`Config.Bosses`). Reste à voir par
l'auteur : avatars des boss, seuils, téléphone.

**Lis d'abord `00_REGLES_COMMUNES.md` (même dossier).** Nouveau système : Config + serveur + sauvegarde + carte + HUD.
**À faire après `09`** (même service `PracticeService`, même `data.practice`).

## Ce que l'auteur a dit (2026-12-03)

> On pourrait rajouter le score total d'entraînement de la zone gaming comme une stat en bas à droite, qui permettrait
> d'aller se battre contre des boss et d'avoir des récompenses. [Le compteur] : nous on mettrait la manette. Pour les
> boss, quelque chose comme ça, avec chacun un écran, et ils ont des degrés de difficulté et des seuils pour pouvoir
> les affronter.

Références montrées : un compteur doré + icône (bras / jambe) en bas à droite ; des boss debout derrière une table,
au-dessus « Facile / Moyen / Difficile », « Recommandé : +150K », « x25 Chance ».

## Décisions de l'auteur

1. **Boss** (noms finaux validés 2026-12-03) : `BOWSBLOX` (Easy), `THARNOS` (Medium), `JOKKER` (Hard), `CUBEMAN` (Boss).
2. **Combat automatique, avec la stat seule** (pas de taps).
3. **Le compteur 🎮 et les boss battus ne se remettent jamais à zéro**, même au prestige.
4. **Le compteur est un nombre à part** : l'entraînement de la zone gaming ne se calcule pas dessus. S'asseoir sur le
   canapé donne, avec la courbe actuelle (`Config.SetupGain`), des points qui font monter **à la fois** la chance
   (niveau d'entraînement, `data.practice.points`, comme aujourd'hui) **et** ce nouveau compteur.
5. **Récompenses permanentes, gardées au prestige** : un bonus de visiteurs, un bonus de chance (« genre × 1,25 »),
   un **boost des stats des foreuses** (leurs taux de rareté, pas leur vitesse), + 1 ouvrier.
6. (2026-12-03, suite) **Arène sur la place de la ville**, en **faisant de la place** (déplacer / resserrer ce qui
   gêne dans `BuildMap`, ne rien poser par-dessus).
7. **Pas de hasard : seuil atteint = boss battu.** Un seul seuil par boss (pas de minimum / conseillé).
8. **Écrans des boss validés par l'auteur (2026-12-03)**, textes exacts (anglais) :
   - ligne 1 = difficulté en couleur : `EASY` (vert), `MEDIUM` (orange), `HARD` (rouge), `BOSS` (violet) ;
   - ligne 2 = nom en gros ;
   - ligne 3 = `🎮 20K` (seuil) ; sous le seuil : `🎮 1.2M / 5M` en rouge (compteur du joueur / seuil) ;
   - ligne 4 = récompense, en vert : `🚶 Visitors x1.25`, `🍀 Luck x1.25`, `⚙️ Drill stats x1.25`, `👷 +1 Worker` ;
   - bandeau du bas = état : `✅ BEATEN` (vert), `⚔️ FIGHT!` (orange, seuil atteint), `🔒 LOCKED` (gris).
   Fond bleu nuit, cadre sombre, style cartoon du jeu ; icônes = images du jeu (`UIKit.glyphs`, emoji en tête).
   Seul l'écran du joueur compte : chaque client affiche SON compteur et SON état (SurfaceGui côté client).
9. **Noms parodiques** à la place de JOKER (nom déposé) et NOTCH (vraie personne) : `JOKKER` et `CUBEMAN`, choisis par
   l'auteur.

## Proposition (à valider avec l'auteur avant de coder)

| Boss | Difficulté | Seuil | Récompense (1re victoire, pour toujours) |
|---|---|---|---|
| BOWSBLOX | Easy | 🎮 20K | 🚶 visiteurs × 1,25 |
| THARNOS | Medium | 🎮 500K | 🍀 chance × 1,25 |
| JOKKER | Hard | 🎮 5M | ⚙️ stats des foreuses × 1,25 |
| CUBEMAN | Boss | 🎮 50M | 👷 + 1 ouvrier (même avant le monde 3, comme le pass VIP Worker) |

- Repères : 20 points/s au niveau 1 de l'installation, ~4 200/s au niveau 25 → 1 h assis au max ≈ 15M. Seuils à
  **recaler avec la simulation** (`tools/sim/economy_sim_v5.py`) : 1er boss pendant la 1re partie, dernier vers la fin
  du jeu (P3-P4).
- **Combat** : le joueur entre dans l'anneau du boss → il s'assoit face à l'écran du boss (réutiliser la pose manette de
  `Gamer`) → ~6 s de combat animé (deux barres) → compteur ≥ seuil : victoire, sinon défaite (jouée pour l'effet, sans
  hasard). Sous le seuil, l'écran le montre déjà (🔒, seuil en rouge, ce qui manque).
- Un boss battu reste battu : écran « ✅ », récompense déjà active ; on peut le rejouer pour le plaisir, sans gain.
- **Chance × 1,25** : multiplie le multiplicateur de chance, comme le boost x5 du Store : chance = (1 + chance) × 1,25 − 1.
- **Visiteurs × 1,25** : dans `Progression.VisitorInterval` (comme `visitorMult` du prestige), donc aussi dans
  `NotePeak`.
- **Stats des foreuses × 1,25** : la chance appliquée aux tirages des foreuses (`Config.DrillOdds`, `DrillService`
  ligne `Config.ApplyLuck(weights, luck)`) est multipliée : (1 + chance) × 1,25 − 1, foreuses seulement ; les taux du
  pupitre suivent. Vérifier avec l'auteur que c'est bien ce qu'il appelle « stats ».

## Points à régler avec l'auteur (proposer, ne pas trancher seul)

- Ce qu'il faut déplacer sur la place pour faire de la place (montrer une vue de dessus avant / après).
- Seuils (tableau ci-dessus, après la sim), ordre des récompenses, valeur de chaque bonus.
- Avatars des boss : silhouettes parodiques, sans logo ni costume copié à l'identique (`generate_avatar` dans Studio
  ou modèles du pack LihFolk, skill `lihfolk:lihfolk-assets`). Montrer les avatars à l'auteur avant de les garder.
- **Textes** (anglais, dictés par l'auteur) : écrans des boss (nom, difficulté, « Recommended 🎮 20K », 🔒), résultat
  du combat, notification de victoire, ligne du bonus. Proposer des formes courtes + icônes, ne rien écrire sans accord.
- Compteur au départ (migration) : proposer **compteur = `data.practice.points` actuels** (le joueur garde ce qu'il a
  déjà joué).

## Où regarder

- `PracticeService.step` : là où `data.practice.points` monte d'un `gain` par seconde → ajouter le même `gain` au
  compteur.
- `ProgressionService.GetEffects` (chance, `vipWorker`), `Progression.VisitorInterval`, prestige (ne rien remettre à
  zéro du nouveau bloc de données).
- `DrillService` (minuteur des caisses), `DigService` ligne `workers = … + (e.vipWorker or 0)` (ajouter l'ouvrier du boss).
- `Gamer.luau` : pose manette + HUD (barre du niveau au-dessus du EXIT) ; `ClientMain` : HUD.
- `tools/BuildMap.luau` : l'arène (4 tables + écrans + anneaux), comme les stands (`ShopZone`).
- `PassService.apply` : modèle d'un bonus permanent qui s'ajoute dans `Progression.Extra`.

## À faire

1. Présenter à l'auteur : le tableau (après la sim), l'avertissement sur les noms, l'emplacement, les textes proposés.
   Attendre son accord.
2. **Données** (skill `lihfolk:roblox-datastore-safety`) : `data.gaming = { power = n, beaten = { ["1"] = true, … } }`
   (clés texte), version de sauvegarde montée, migration `power = practice.points`. Jamais touché par le prestige.
3. **Config** : `Config.Gaming` (gain = même que l'entraînement), `Config.Bosses` (id, nom, difficulté, min, conseillé,
   force, récompense), `Config.BossWinChance(power, boss)`.
4. **Serveur** : nouveau `BossService` (remote `FightBoss(index)` : skill `lihfolk:roblox-secure-remotes`, le serveur
   vérifie l'anneau, le seuil, le délai, tire le résultat ; état envoyé au client pour l'animation) ; récompenses lues
   par `GetEffects` / `VisitorInterval` / `DrillService` / `DigService`. `StatsService` : événement `BossBeaten` ;
   `PlaylogService` : moment clé `touch` à chaque boss battu.
5. **Carte** : l'arène dans `BuildMap` (skill `roblox-world-level-design`), écran de chaque boss (SurfaceGui : nom,
   difficulté, seuil, récompense, état 🔒 / ⚔️ / ✅), avatars.
6. **Client** : compteur 🎮 en bas à droite (nombre doré + icône manette, `Config.Format`), **au-dessus du bouton de saut
   sur téléphone** (vérifier en taille téléphone) ; animation du combat (deux barres) ; notification de victoire.
   Skill `lihfolk:roblox-ui-builder`, style cartoon.
7. **Guide** : notification « boss disponible » quand le compteur passe un minimum (texte de l'auteur).
8. `StudioDebug` : commande `boss` (`power` n, `"fight:<i>"`, `"beat:<i>"`, `"reset"` avec FreshSave seulement) ;
   test dans `selftest` : bonus appliqués, rien de remis à zéro au prestige.
9. Relancer la sim, mettre à jour `CLAUDE.md` (tableau des services, Remotes) et `docs/JOURNAL_V2.md`.

## Skills

- `roblox-economy-balancing`, `lihfolk:roblox-datastore-safety`, `lihfolk:roblox-secure-remotes`,
  `lihfolk:roblox-ui-builder`, `roblox-world-level-design`, `roblox-policy-compliance` (noms des boss),
  `playtest-jeu-roblox` (mise en situation : un joueur comprend-il le seuil et pourquoi il perd ?).

## Fini quand

- FreshSave : s'asseoir fait monter le niveau d'entraînement **et** le compteur 🎮 (visible en bas à droite, non caché
  par le bouton de saut en taille téléphone) ; sous le minimum, le boss 1 est verrouillé ; au-dessus, combat → victoire
  → bonus visible dans `effects` ; prestige → compteur, boss battus et bonus gardés. Anciennes parties : compteur =
  points d'entraînement. `selftest` + `saveTest` PASS, `check_texts.py` = 0, console sans erreur.

**Fichiers touchés** : `Config.luau`, `PracticeService`, nouveau `BossService`, `ProgressionService`, `DrillService`,
`DigService` (1 ligne), `DataService`, `Main.server.luau`, `StudioDebug`, `StatsService`, `PlaylogService`,
`tools/BuildMap.luau`, `ClientMain` / `Gamer` / `Guide`, `tools/sim/*`, `CLAUDE.md`. Ne pas lancer en même temps que
`09`, `10` (sim, `DrillService`), `12` / `14` (`DigService`).
