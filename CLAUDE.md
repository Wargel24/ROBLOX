# Fouilles & Musée — jeu Roblox

Jeu Roblox de fouille + musée (tout public, jeu en anglais, mobile d'abord). Doc de design :
https://claude.ai/artifact/WM59B9nxyj445VTo64hKfN (« Fouilles & Musée — Script de développement »).

**Refonte v2 en cours : suivre [docs/SCRIPT_V2.md](docs/SCRIPT_V2.md)** (phases, relecture, tests, mise en
situation, auto-évaluation, validation de l'auteur à chaque phase) et tenir `docs/JOURNAL_V2.md` à jour.

## Où est le code

**Source de vérité : le dossier `src/`** (arborescence façon Rojo). La place Studio d'origine n'a pas
été sauvegardée ; une récupération auto (`Template_95206881_AutoRecovery_0.rbxl`) existe mais date du
milieu du développement (ClientMain vide, DigUI/BoxUI/Panels absents) : ne pas s'y fier.

| Fichier | Va dans Studio |
|---|---|
| `src/ReplicatedStorage/Config.luau` | `ReplicatedStorage.Config` (ModuleScript) |
| `src/ReplicatedStorage/Visuals.luau` | `ReplicatedStorage.Visuals` (ModuleScript : modèles 3D des objets posés et des box, partagés serveur / fantôme client) |
| `src/ServerScriptService/Main.server.luau` | `ServerScriptService.Main` (Script) |
| `src/ServerScriptService/StudioDebug.luau` | `ServerScriptService.StudioDebug` (ModuleScript, chargé seulement dans Studio) |
| `src/ServerScriptService/Services/*.luau` | `ServerScriptService.Services.<Nom>` (ModuleScripts) |
| `src/StarterPlayer/StarterPlayerScripts/ClientMain/init.client.luau` | `StarterPlayerScripts.ClientMain` (LocalScript) |
| `src/StarterPlayer/StarterPlayerScripts/ClientMain/*.luau` | modules enfants de ClientMain (UIKit, DigUI, BoxUI, Panels, Build) |
| `tools/BuildMap.luau` | à exécuter (barre de commande ou `execute_luau` en Édition) : construit la ville v2 (Map, Plots), Remotes, dossier Services |
| `tools/Lighting.luau` | à exécuter en Édition : éclairage « plein soleil » (lumineux, saturé) |
| `assets/textures/` | textures (tenons façon briques, flèche du tapis) + `make_textures.py` qui les génère ; envoyées sur Roblox (`upload_image`), ids dans `Config.Textures` |
| `assets/blender/build_assets.py` | modèles 3D et icônes faits dans Blender (`"C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --factory-startup --python build_assets.py -- icons` ou `-- fbx`) ; icônes envoyées par `upload_image` (par paquets de 6 max), ids dans `Config.Icons` |
| `assets/models/` + `assets/blender/import_glb.py` | modèles 3D téléchargés (GLB Sketchfab, crédits/licences dans `assets/models/CREDITS.md`) : `python -I assets/models/clean_textures.py` efface les logos, puis `blender --background --factory-startup --python import_glb.py` (dans `assets/blender`) → FBX, texture, icône ; ids des textures dans `assets/blender/texture_ids.json`, des modèles dans `model_ids.json` |
| `tools/ImportItemModels.luau` | à exécuter en Édition après l'envoi des FBX (Open Cloud) : range les modèles recolorés dans `ReplicatedStorage.ItemModels` (à sauvegarder dans la place) |

Pour remettre le jeu dans Studio : lancer `tools/BuildMap.luau`, puis synchroniser les scripts avec **Rojo**
(installé via winget, exe : `%LOCALAPPDATA%\Microsoft\WinGet\Packages\Rojo.Rojo_Microsoft.Winget.Source_8wekyb3d8bbwe\rojo.exe`) :
`rojo serve default.project.json` (en tâche de fond), puis dans Studio onglet Plugins > Rojo > Connect.
`default.project.json` synchronise les scripts de `src/` et copie `tools/BuildMap.luau` et `tools/Lighting.luau` dans `ServerStorage.Tools` (ModuleScripts : `require(game.ServerStorage.Tools.BuildMap:Clone())` en Édition ; nécessite de relancer `rojo serve` après un changement du projet). La carte et les Remotes restent gérées par BuildMap.
Si `ServerStorage.Tools` manque : servir le dossier en local (`python -m http.server 8766 --bind 127.0.0.1`) et, en Édition,
`HttpService:GetAsync("http://127.0.0.1:8766/tools/BuildMap.luau")` dans un ModuleScript `ServerStorage.Tools.BuildMap`.
Studio réduit dans la barre des tâches = captures blanches : le remettre au premier plan.
Le jeu a le *streaming* activé : côté client, ne jamais supposer qu'une partie de la carte est déjà chargée (`DescendantAdded`).
Toute modification faite dans Studio doit être recopiée dans `src/`.
Place locale : `FouillesMusee.rbxl` à la racine du projet (ignorée par git).
Vérifier les textes : `python tools/check_texts.py` doit répondre 0 chaîne française.

| Emplacement Studio | Rôle |
|---|---|
| `ReplicatedStorage.Config` | Tout l'équilibrage : raretés, box, régions, artefacts, nœuds de l'arbre, prix, `Config.Format` |
| `ReplicatedStorage.Remotes` | RemoteFunctions : StartDig, BuyNode, BuyWorker, UnlockRegion, SelectRegion, Prestige, ServeVisitor, Teleport, PlaceItem, StoreItem, SetHotbar, DropBox, OpenDeposit, Elevator, BuyUpgrade, ClaimDaily, SellItems, BuyCrate. RemoteEvents : DigHit, EndDig, DigUpdate, DigEnded, State, Notify, MarkSeen |
| `ServerScriptService.Main` | Point d'entrée serveur : charge les services (`Init(S)` puis `Start()`), arrivée/départ des joueurs, outil `StudioDebug` |
| `ServerScriptService.Services.DataService` | DataStore `FouillesMusee_v2`, clé `p_<UserId>`, autosave 60 s. Sûreté : `UpdateAsync` + verrou de session `_lock` (serveur + heure, jamais dans la partie en mémoire) ; une partie non lue n'est jamais sauvegardée (`Load` renvoie nil → `Main` expulse « rejoin ») ; seule l'erreur « Studio sans accès aux API » coupe le DataStore |
| `ServerScriptService.Services.ProgressionService` | Effets des nœuds (à niveaux), revenus, état envoyé au client (max 5/s), arbre, barre d'objets (`SetHotbar`), régions, prestige, récompenses quotidiennes à réclamer (`ClaimDaily`, `Config.Daily`, fenêtre DAYPASS), objets vus dans l'Index (`MarkSeen`, `data.seen`), hors ligne |
| `ServerScriptService.Services.DigService` | Grille générée côté serveur, fouille « par éclats » (blocs coupés en `Config.Dig.grains`² grains ; un coup casse un rectangle de la couche visible ; caisse visible par les trous, sortie à `revealShare` = 80 % dégagée ; même nombre de couches sur toute la zone), limite de coups/s, ouvriers, tutoriel |
| `ServerScriptService.Services.BoxService` | Box déposées à l'arrière (`DropBox`, minuteur, `OpenDeposit`), tirage, pity, doublons → niveaux (`Config.LevelCopies` : 3, 4, 5 doubles par niveau, max 4), collections, permis |
| `ServerScriptService.Services.MuseumService` | Plots, objets posés librement au sol (`PlaceItem`/`StoreItem`), étages + ascenseur (`Elevator`), rendu des box déposées, toit plat en tôle + plafonniers (posé sur le dernier étage), petits visiteurs (tombent de la trappe du plafond et y remontent), bulles d'envie, likes, remote Teleport |
| Stand Crate Shop | `ProgressionService` : remote `BuyCrate`, prix `Config.CrateShop` (argent du jeu seulement), caisses connues `data.crates` (`NoteCrates`), état `crateShop` |
| Stand Sell | `ProgressionService` : remote `SellItems`, prix `Config.Sell`, état `sellPrices` ; objet vendu = `artifacts[id].out` (reste dans l'Index, revient s'il ressort d'une caisse : `BoxService.Grant`) |
| `ServerScriptService.Services.DrillService` | 4 foreuses de l'arrière-boutique (`Backroom.DrillSlots.D1..D4`) : portique, foreuse `ItemModels.drill` pointée dans un trou et tournée par un moteur (HingeConstraint), pupitre devant (rareté, prochaine caisse, prix) + ProximityPrompt pour débloquer (verte = Common) puis améliorer jusqu'à Legendary. Sort une caisse de sa rareté et l'empile devant elle (`Rig.Pile`, au plus `Config.Drills.stock`, `data.drills[i].crates`) : elle tourne joueur AFK ou hors ligne (rattrapage), le joueur ramasse la pile en passant à moins de `pickupRadius` studs (vers son sac, max `maxBag`). Foreuses remises à zéro au prestige |
| `ServerScriptService.Services.LeaderboardService` | 3 panneaux de classement de la place (visiteurs, argent gagné, likes) : OrderedDataStore une fois publié, sinon joueurs du serveur |
| `ServerScriptService.Services.CityService` | Ville v2 : vitesse du tapis roulant, zone de fouille (on ne creuse que dans le bac central), points d'arrivée Dig / Shops, zone d'action au sol des stands (`ShopZone` devant le comptoir ; le client ouvre le menu en y entrant et le ferme en sortant ; `Config.City.stallPanels`), vendeur `Keeper` derrière chaque comptoir |
| `StarterPlayerScripts.ClientMain` (+ UIKit, DigUI, BoxUI, Panels, Build) | HUD, onboarding, menus à droite (Research, Index, Prestige, My Collection = objets exposés + STORE), clics objets/box/visiteurs, ascenseur, fouille 2D, roulette, menus, flèches du tapis, planchers traversables d'en dessous. `Build` : barre d'objets (1-5), fantôme de pose, R = rotation. Caméra et déplacements : ceux de Roblox par défaut. `UIKit` contient le style v2 (`Theme`, `Role`, `text`, `roleButton`, `panel`, `itemCard`, `counter`, `compact`) |
| `Workspace.Map`, `Workspace.Plots.Plot1..6` | Île ronde (le Baseplate fait la mer) style briques : `Map.DigSite` (bac central, attribut `Radius`), `Map.Walkway` (tapis, 72 segments, texture `Arrows`), `Map.Stalls`, `Map.Decor`, `Map.Teleports.Shops`, `Map.HubSpawn`. Terrains de 100 × 145 : repère local -Z = vers la place (entrée) ; `Floor` (salle du musée, sans murs), `Roof` (créé au lancement), `Items` (objets posés), `Elevator0` (créé au lancement), `Backroom` (`BoxDeposit`, `Deposits`, `DrillSlots.D1..D4`), `SpawnPoint`, `Floors` (étages : `Slab`, ascenseur) |

## Règles du projet

- **Le serveur décide de tout ce qui vaut quelque chose** (argent, drops, niveaux). Le client affiche et envoie des intentions ; valider chaque argument de remote côté serveur.
- L'équilibrage se fait uniquement dans `Config`.
- Données sauvegardées : clés texte seulement (ex. `displayed["1"]`, `collections["2"]`), jamais de clés numériques creuses.
- Univers et noms originaux : objets pop culture reconnaissables par la forme, sans vraie marque ni logo. Marques parodiques autorisées (décision de l'auteur) : Patatstion, TIBOX, INT ENDO, BLOXSUNG, PAPLE.
- Objets du musée : uniquement les modèles 3D fournis par l'auteur (plus aucun objet fait dans Blender). Répartition voulue par monde dans `Config.Artifacts` (commentaires) ; prestige à la fin du monde 2, mondes 3 à 5 après le prestige.
- Objets posés : « échelle musée » (décision de l'auteur, 2026-12-01) : proportions réelles gardées (`size` en mètres × `Config.Display.studsPerMeter` = 12), mais au moins `minByRank` selon la rareté et au plus `maxSize` (`Visuals.displaySize`), sur un socle cube à la couleur de la rareté, liseré lumineux dès Epic (`Config.Pedestal`).
- Mobile d'abord : boutons au pouce, pas de glisser-déposer obligatoire, menus à droite (le joystick est à gauche). Un seul signal « prochaine action » à la fois (le tracé bleu clair à mi-corps), mais un bouton qui a quelque chose à prendre ou à faire (pastille) bat, et un bouton débloqué apparaît en grand au centre puis file à sa place, en cascade s'il y en a plusieurs (`showButton` dans `ClientMain`, décisions de l'auteur 2026-12-01).
- Garde-fous public jeune : taux de drop affichés, box obtenues uniquement en jouant, pas de pop-up d'achat après un échec.
- **Textes du jeu en ANGLAIS** (UI, panneaux, tutoriel, notifications, noms d'objets) : public mondial. Les textes encore en français dans `src/` sont à traduire. Cette doc reste en français.

## Tester

- La place n'est pas publiée : le DataStore est désactivé en test (avertissement normal dans la console). Après publication, activer *Enable Studio Access to API Services*.
- Outil de test (Studio uniquement, code dans `StudioDebug.luau`) : `game.ServerStorage.StudioDebug:Invoke(cmd, valeur)` depuis un `execute_luau` côté **Server**, avec `cmd` = `money`, `earn` (gain comme en jeu, compte pour le prestige), `research`, `permits`, `skipTutorial`, `box` (valeur = "Basic"/"Rare"/"Epic"/"Legendary"), `item` (id d'objet), `readyBoxes` (finit les minuteurs des box déposées), `state` (JSON des données), `reset` (données neuves), `teleport` ("museum"/"dig"/"shops"), `region` (n : débloque les mondes 1 à n et y creuse), `floors` (n étages en plus, 0 à 20), `drill` (n : débloque / améliore la foreuse n), `readyDrills` (les foreuses sortent leur caisse), `selftest` (invariants serveur → PASS/FAIL, fouille comprise), `digTest` (joue des fouilles sans joueur dans les 5 mondes → PASS/FAIL + coups par fouille), `selftestBroken` (vérifie que `selftest` détecte des défauts injectés) et `saveTest` (rejoue les pannes de sauvegarde sur un faux DataStore : lecture ratée, verrou d'un autre serveur, verrou perdu, verrou périmé → PASS/FAIL ; à relancer après toute modification de `DataService`). Lancer `selftest` après chaque changement.
- Rojo peut rater une mise à jour quand plusieurs sessions modifient les mêmes scripts : comparer `#Source` dans Studio à la taille du fichier sur disque avant un test, et recopier avec `multi_edit` si besoin (le serveur HTTP local est refusé par l'outil `execute_luau`).
- `git` : dépôt distant `origin` = https://github.com/Wargel24/ROBLOX (**public**), branche `main`. Un commit par étape validée de la refonte, puis `git push`.
- `execute_luau` tourne dans une VM séparée : un `require` d'un service ne voit pas l'état du jeu en cours, d'où `StudioDebug`.
- Clics simulés (`user_mouse_input`) : utiliser les coordonnées `AbsolutePosition` des GUI (la capture d'écran a ~58 px de décalage vertical en plus). Le ScreenGui a `IgnoreGuiInset = false` pour que rien ne passe sous la barre Roblox.
- Caméra imposée pour une capture : `RunService:BindToRenderStep(nom, Enum.RenderPriority.Camera.Value + 10, …)` (un simple `CameraType = Scriptable` est annulé par l'outil).

## Pas encore fait

Gamepasses (IDs à créer), musique par région, test multijoueur et sur téléphone, sauvegarde testée en vrai (après publication).
