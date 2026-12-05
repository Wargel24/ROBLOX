# Fouilles & Musée — jeu Roblox

Jeu de fouille + musée, tout public, en anglais, mobile d'abord. Doc de design :
https://claude.ai/artifact/WM59B9nxyj445VTo64hKfN.

## Jeu en ligne (depuis le 2026-12-03)

- Nom sur Roblox : **« Dig & Collect »** (placeId 131388188324465). Le code dit encore « Dig It! Treasure Museum »
  (`Config.GameName`, titre de l'écran de chargement) : à renommer seulement si l'auteur le demande.
- **De vrais joueurs ont des sauvegardes.** Toute modification de `DataService` ou de la forme des données passe par
  `lihfolk:roblox-datastore-safety` : champ nouveau = valeur par défaut au chargement, jamais renommer ni supprimer un
  champ sans migration, `saveTest` avant de publier. Une sauvegarde perdue est le pire bug possible.
- **Version d'essai** : une 2e expérience « [TEST VERSION] DIG & Collect » (accès Testeurs) existe sur le compte de
  l'auteur. Une mise à jour y est publiée et testée (multijoueur, téléphone) avant d'être publiée sur le vrai jeu.
  Avant Alt+P, vérifier dans Studio quelle expérience est ouverte (`game.PlaceId`) : 131388188324465 = le vrai jeu.
- Une session par mise à jour ; chaque mise à jour publiée = une entrée datée dans `JOURNAL_V2.md`.
- Stats Roblox (Creator Hub > Analytique) : rien n'est envoyé depuis Studio ; les données du 1er au 2 déc. sont des
  tests de l'auteur, lire les graphiques à partir de la mise en ligne.

**Refonte v2 en cours : suivre [docs/SCRIPT_V2.md](docs/SCRIPT_V2.md)** (phases, tests, mise en situation, validation de
l'auteur à chaque phase).

| Doc | Contient |
|---|---|
| `CLAUDE.md` (ce fichier) | règles, où est quoi, comment tester ; une ligne par fichier, pas de détail |
| [docs/SYSTEMES.md](docs/SYSTEMES.md) | fonctionnement de chaque système (services, client, tutoriel, icônes, sons…) : à lire avant d'y toucher |
| [docs/MISES_A_JOUR.md](docs/MISES_A_JOUR.md) | ce qui a changé depuis la dernière version publique (une ligne par changement, texte joueur) : **y ajouter chaque changement commité** |
| [docs/JOURNAL_V2.md](docs/JOURNAL_V2.md) | ce qui a été fait, décidé et testé, daté (pourquoi une chose est comme ça) |
| `Config.luau` | tous les nombres (équilibrage, prix, ids) : ils font foi |

**Tenir ces docs à jour** : un nouveau fichier → une ligne ici ; un système change → sa section de `SYSTEMES.md` ; chaque
étape → une entrée datée en fin de `JOURNAL_V2.md`. Plusieurs sessions y écrivent : modifications ciblées (Edit, ajout en
fin de fichier), **jamais réécrire un de ces fichiers en entier**.

## Où est quoi

**Source de vérité : `src/`** (arborescence Rojo). Ne pas se fier à `Template_95206881_AutoRecovery_0.rbxl` (vieille
récupération). Place locale : `FouillesMusee.rbxl` (hors git). Toute modification faite dans Studio est recopiée dans `src/`.

| Fichier | Rôle |
|---|---|
| `src/ReplicatedStorage/Config.luau` | tout l'équilibrage et les ids (icônes, textures, produits) |
| `src/ReplicatedStorage/Visuals.luau` | modèles 3D des objets posés et des caisses (serveur + fantôme client) |
| `src/ReplicatedFirst/Loading.client.luau` | écran de chargement (sa liste `ITEMS` est recopiée de `Config` : à refaire après l'ajout d'un objet) |
| `src/ServerScriptService/Main.server.luau` | point d'entrée serveur, charge les services |
| `src/ServerScriptService/Services/` | un service par système : Data, Progression (prestige, hors ligne, stands, tokens), Dig, Box, Museum (places, étages, visiteurs, `Teleport`), Collect (argent, aimants), Drill, Practice (zone gaming), Boss (boss de la zone gaming), Pass (Store, amis), Quest, Stats, Playlog, Leaderboard, City |
| `src/ServerScriptService/StudioDebug.luau` | outil de test, Studio seulement (commandes listées en tête du fichier) |
| `src/StarterPlayer/StarterPlayerScripts/ClientMain/` | client : `init.client.luau` (HUD, barre du haut), `UIKit` (style), `Panels` (menus), `Build` (pose), `Guide` (flèches, tutoriel, notifications), `Favorite` (demande de favori), `DigUI`, `BoxUI`, `Gamer`, `Boss`, `SfxIndex` |
| `tools/BuildMap.luau` | construit la ville (Map, Plots), les Remotes et le dossier Services |
| `tools/Lighting.luau` | éclairage « plein soleil » |
| `tools/ImportItemModels.luau` | range les modèles importés dans `ReplicatedStorage.ItemModels` |
| `tools/ReadPlaylog.luau`, `tools/AnalyzePlaylog.luau` | lire / analyser une partie de test (voir Tester) |
| `tools/sim/` | simulation d'économie (`economy_sim_v5.py`, `tune_v5.py`, `tune_v6.py`, `tune_v7.py` : calage des prix, v7 en vigueur) ; `dig_power_sim.py` : coups de pioche et caisses sorties (Power Dig) |
| `tools/check_texts.py` | doit répondre 0 chaîne française |
| `tools/make_page.py`, `docs/page/` | brouillons de la page du jeu (icône, miniatures, textes) |
| `tools/repartition_objets.html`, `tools/arbre_recherche.html` | outils hors Studio (répartition des objets, arbre de recherche) |
| `assets/blender/` | icônes et modèles faits dans Blender, import des GLB |
| `assets/models/` | modèles 3D fournis par l'auteur (crédits et licences : `CREDITS.md`) |
| `assets/audio/` | sons du jeu (`make_sounds.py`) |
| `assets/textures/` | textures (tenons, flèches) |
| `assets/textures/world_cards/` | fonds des cartes de la carte des mondes : prompts Nano Banana (`PROMPTS.md`) et découpe (`make_world_cards.py`) |
| `assets/icon_pack/` (hors git) | icônes des packs achetés utilisées par le jeu |
| `ServerStorage.DecorPacks` (dans la place) | packs de déco de l'auteur (arbres, rochers) utilisés par BuildMap |

## Remettre le jeu dans Studio

1. Lancer `tools/BuildMap.luau` en Édition (`require(game.ServerStorage.Tools.BuildMap:Clone())`), puis `tools/Lighting.luau`.
2. Synchroniser les scripts avec **Rojo** : `rojo serve default.project.json` en tâche de fond (exe :
   `%LOCALAPPDATA%\Microsoft\WinGet\Packages\Rojo.Rojo_Microsoft.Winget.Source_8wekyb3d8bbwe\rojo.exe`), puis dans Studio
   Plugins > Rojo > Connect. `default.project.json` copie aussi `tools/*.luau` dans `ServerStorage.Tools` (relancer
   `rojo serve` après un changement du projet).
3. Si `ServerStorage.Tools` manque : servir le dossier (`python -m http.server 8766 --bind 127.0.0.1`) et, en Édition,
   `HttpService:GetAsync("http://127.0.0.1:8766/tools/BuildMap.luau")` dans un ModuleScript `ServerStorage.Tools.BuildMap`.

## Règles du projet

- **Le serveur décide de tout ce qui vaut quelque chose** (argent, drops, niveaux). Le client affiche et envoie des
  intentions ; chaque argument de remote est validé côté serveur.
- L'équilibrage se fait uniquement dans `Config`.
- **Prix FIXES des améliorations** : chaque chose améliorable a sa courbe dans `Config` (`UpgradeCost`, `SetupCost`,
  `DrillCost`…), **jamais liée au revenu ni à l'argent du joueur** ; une courbe par partie (`Config.PriceRun`) puis
  × `Config.RunScale` par prestige. Calées avec `tools/sim/`. Toute nouvelle chose améliorable suit ce modèle.
- Données sauvegardées : clés texte seulement (`collections["2"]`), jamais de clés numériques creuses.
- Univers original : objets pop culture reconnaissables par la forme, sans vraie marque ni logo. Marques parodiques
  autorisées : Patatstion, TIBOX, INT ENDO, BLOXSUNG, PAPLE.
- Objets du musée : uniquement les modèles 3D fournis par l'auteur, posés sur des places fixes (une place par objet de
  l'étage), sur socle à la couleur de la rareté. 9 mondes, 4 prestiges.
- **Textes du jeu en anglais** (UI, panneaux, tutoriel, notifications, noms d'objets). Cette doc reste en français.
- **Montrer plutôt qu'écrire** : une consigne = quelques mots + l'icône que le joueur voit dans le monde. **Les textes sont
  choisis par l'auteur** : reprendre ses mots ; une proposition de Claude est marquée « provisoire, à valider ».
- **Aucun bouton grisé** : un bouton qui marche a une couleur vive (vert, bleu, or, orange…) ; le gris et les couleurs
  ternes (turquoise compris) sont réservés à ce qui ne marche pas (`UIKit.Role.off`).
- **Mobile d'abord** : boutons au pouce, pas de glisser-déposer obligatoire, menus à droite (joystick à gauche). Un seul
  signal « prochaine action » à la fois ; aucune notification pendant une fouille, une ouverture de caisse ou un menu ouvert.
- Garde-fous public jeune : taux de drop affichés, caisses obtenues uniquement en jouant, pas de pop-up d'achat après un
  échec, la monnaie gagnée en jouant (tokens) ne paie jamais le Store Robux.
- Packs achetés (icônes, UI cartoon, LihFolk) : **jamais dans le dépôt** (il est public) ; seulement les fichiers utilisés,
  dans un dossier ignoré par git.

## Tester

- La place est enregistrée sur Roblox (placeId 131388188324465) et le DataStore est actif en test : **une partie jouée dans
  Studio est la vraie sauvegarde de l'auteur**. Pour tester de zéro : en Édition,
  `game.ServerStorage:SetAttribute("FreshSave", true)` avant Play, puis **le retirer** (`nil`) après. Ne jamais lancer
  `reset` sans FreshSave.
- `game.ServerStorage.StudioDebug:Invoke(cmd, valeur)` depuis `execute_luau` côté **Server** (commandes en tête de
  `StudioDebug.luau` : `skipTutorial`, `money`, `floors`, `item`, `teleport`, `state`…). Lancer `selftest` après chaque
  changement, `saveTest` après toute modification de `DataService`.
- Avant un test : Rojo peut rater une mise à jour quand plusieurs sessions modifient les mêmes scripts → comparer `#Source`
  dans Studio à la taille du fichier sur disque, recopier avec `multi_edit` si besoin.
- Studio peut déjà être en Play, lancé par une autre session : ne pas arrêter ni modifier sa partie.
- **Partie jouée par l'auteur** : après son Stop, lancer `require(game.ServerStorage.Tools.AnalyzePlaylog:Clone())()` en
  Édition (et `ReadPlaylog` pour le détail) au lieu de lui demander ce qu'il a fait. Partie jouée en plusieurs fois
  (une entrée par Play dans `ReadPlaylog("list")`) : `AnalyzePlaylog({ 3, 2, 1 })` les met bout à bout.
- `execute_luau` tourne dans une VM séparée : un `require` d'un service ne voit pas la partie en cours (d'où `StudioDebug`).
- Clics simulés (`user_mouse_input`) : coordonnées `AbsolutePosition` des GUI (la capture a ~58 px de décalage vertical).
- Captures : Studio réduit = captures blanches (le remettre au premier plan) ; les `BillboardGui` en `AlwaysOnTop` ne sont
  pas dessinés (les passer à `false` le temps de la capture) ; caméra imposée par
  `RunService:BindToRenderStep(nom, Enum.RenderPriority.Camera.Value + 10, …)` (un simple `CameraType = Scriptable` est
  annulé par l'outil).
- Invites de proximité (ProximityPrompt) : elles ne s'affichent pas quand Studio n'a pas le focus clavier, donc ni E tenu
  ni `InputHoldBegin` par script ; passer par StudioDebug (`drill`, `gamingBuy`…).
- Animation de fin de fouille sans fouiller : côté client,
  `game.Players.LocalPlayer:SetAttribute("TestFlyCrates", "Basic,Basic,Rare")`.
- Streaming activé : côté client, ne jamais supposer qu'une partie de la carte est chargée (`DescendantAdded`).
- `git` : `origin` = https://github.com/Wargel24/ROBLOX (**public**), branche `main`. Un commit par étape validée, puis push.

## Pas encore fait

Ids Robux faits le 2026-12-03 sauf Golden Shovel et VIP Worker (passes « Soon »). Page du jeu en ligne (icône,
miniatures, description) ; vidéo à ajouter. **Classement « 16 ans et plus » à corriger** (questionnaire de maturité,
le jeu vise tout public). À vérifier : *Max Players* = 6. Musique par région, test multijoueur et sur téléphone,
sauvegarde testée en vrai (serveurs publics), cadeaux de temps de jeu. Dernière évaluation :
`docs/evaluations/2026-12-03-dig-it-treasure-museum.md` (71/100).
