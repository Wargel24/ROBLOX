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
| `src/ServerScriptService/Main.server.luau` | `ServerScriptService.Main` (Script) |
| `src/ServerScriptService/StudioDebug.luau` | `ServerScriptService.StudioDebug` (ModuleScript, chargé seulement dans Studio) |
| `src/ServerScriptService/Services/*.luau` | `ServerScriptService.Services.<Nom>` (ModuleScripts) |
| `src/StarterPlayer/StarterPlayerScripts/ClientMain/init.client.luau` | `StarterPlayerScripts.ClientMain` (LocalScript) |
| `src/StarterPlayer/StarterPlayerScripts/ClientMain/*.luau` | modules enfants de ClientMain (UIKit, DigUI, BoxUI, Panels) |
| `tools/BuildMap.luau` | à exécuter (barre de commande ou `execute_luau` en Édition) : construit la ville v2 (Map, Plots), Remotes, dossier Services |
| `tools/Lighting.luau` | à exécuter en Édition : éclairage « plein soleil » (lumineux, saturé) |

Pour remettre le jeu dans Studio : lancer `tools/BuildMap.luau`, puis synchroniser les scripts avec **Rojo**
(installé via winget, exe : `%LOCALAPPDATA%\Microsoft\WinGet\Packages\Rojo.Rojo_Microsoft.Winget.Source_8wekyb3d8bbwe\rojo.exe`) :
`rojo serve default.project.json` (en tâche de fond), puis dans Studio onglet Plugins > Rojo > Connect.
`default.project.json` synchronise les scripts de `src/` et copie `tools/BuildMap.luau` et `tools/Lighting.luau` dans `ServerStorage.Tools` (ModuleScripts : `require(game.ServerStorage.Tools.BuildMap:Clone())` en Édition ; nécessite de relancer `rojo serve` après un changement du projet). La carte et les Remotes restent gérées par BuildMap.
Toute modification faite dans Studio doit être recopiée dans `src/`.
Place locale : `FouillesMusee.rbxl` à la racine du projet (ignorée par git).
Vérifier les textes : `python tools/check_texts.py` doit répondre 0 chaîne française.

| Emplacement Studio | Rôle |
|---|---|
| `ReplicatedStorage.Config` | Tout l'équilibrage : raretés, box, régions, artefacts, nœuds de l'arbre, prix, `Config.Format` |
| `ReplicatedStorage.Remotes` | RemoteFunctions : StartDig, OpenBox, PlaceArtifact, BuyNode, BuyPedestal, BuyWorker, UnlockRegion, SelectRegion, Prestige, ServeVisitor, Teleport. RemoteEvents : DigHit, EndDig, DigUpdate, DigEnded, State, Notify |
| `ServerScriptService.Main` | Point d'entrée serveur : charge les services (`Init(S)` puis `Start()`), arrivée/départ des joueurs, outil `StudioDebug` |
| `ServerScriptService.Services.DataService` | DataStore `FouillesMusee_v2`, clé `p_<UserId>`, autosave 60 s |
| `ServerScriptService.Services.ProgressionService` | Effets des nœuds, revenus, état envoyé au client (max 5/s), arbre, régions, prestige, récompense du jour, hors ligne |
| `ServerScriptService.Services.DigService` | Grille générée côté serveur, coups validés, limite de coups/s, ouvriers, tutoriel |
| `ServerScriptService.Services.BoxService` | Tirage, pity, doublons → niveaux, collections, permis |
| `ServerScriptService.Services.MuseumService` | Plots, socles, affichage des objets, étages, visiteurs PNJ, bulles d'envie, likes, remote Teleport |
| `ServerScriptService.Services.CityService` | Ville v2 : vitesse du tapis roulant, zone de fouille (on ne creuse que dans le bac central), points d'arrivée Dig / Shops |
| `StarterPlayerScripts.ClientMain` (+ UIKit, DigUI, BoxUI, Panels) | HUD, onboarding, clics socles/visiteurs, fouille 2D, roulette, menus. Caméra et déplacements : ceux de Roblox par défaut. `UIKit` contient le style v2 (`Theme`, `Role`, `text`, `roleButton`, `panel`, `itemCard`, `counter`, `compact`) |
| `Workspace.Map`, `Workspace.Plots.Plot1..6` | Ville ronde : `Map.DigSite` (bac central, attribut `Radius`), `Map.Walkway` (tapis, 72 segments), `Map.Stalls`, `Map.Teleports.Shops`, `Map.HubSpawn`. Terrains de 100 × 110 : repère local -Z = vers la place (entrée) ; `Floor` (salle du musée), socles P1..P10, `Backroom` (`BoxDeposit`, `DrillSlots.D1..D4`), `SpawnPoint`, `Floors` (étages) |

## Règles du projet

- **Le serveur décide de tout ce qui vaut quelque chose** (argent, drops, niveaux). Le client affiche et envoie des intentions ; valider chaque argument de remote côté serveur.
- L'équilibrage se fait uniquement dans `Config`.
- Données sauvegardées : clés texte seulement (ex. `displayed["1"]`, `collections["2"]`), jamais de clés numériques creuses.
- Univers, noms et objets 100 % originaux : objets pop culture reconnaissables par la forme, sans marque ni logo réel.
- Mobile d'abord : boutons au pouce, pas de glisser-déposer obligatoire, menus à droite (le joystick est à gauche). Un seul signal « prochaine action » à la fois.
- Garde-fous public jeune : taux de drop affichés, box obtenues uniquement en jouant, pas de pop-up d'achat après un échec.
- **Textes du jeu en ANGLAIS** (UI, panneaux, tutoriel, notifications, noms d'objets) : public mondial. Les textes encore en français dans `src/` sont à traduire. Cette doc reste en français.

## Tester

- La place n'est pas publiée : le DataStore est désactivé en test (avertissement normal dans la console). Après publication, activer *Enable Studio Access to API Services*.
- Outil de test (Studio uniquement, code dans `StudioDebug.luau`) : `game.ServerStorage.StudioDebug:Invoke(cmd, valeur)` depuis un `execute_luau` côté **Server**, avec `cmd` = `money`, `research`, `permits`, `skipTutorial`, `box` (valeur = "Basic"/"Rare"/"Epic"/"Legendary"), `state` (JSON des données), `reset` (données neuves), `teleport` ("museum"/"dig"/"shops"), `floors` (n étages en plus, 0 à 20), `selftest` (invariants serveur → PASS/FAIL) et `selftestBroken` (vérifie que `selftest` détecte des défauts injectés). Lancer `selftest` après chaque changement.
- `git` local (aucun dépôt distant) : un commit par étape validée de la refonte.
- `execute_luau` tourne dans une VM séparée : un `require` d'un service ne voit pas l'état du jeu en cours, d'où `StudioDebug`.
- Clics simulés (`user_mouse_input`) : utiliser les coordonnées `AbsolutePosition` des GUI (la capture d'écran a ~58 px de décalage vertical en plus). Le ScreenGui a `IgnoreGuiInset = false` pour que rien ne passe sous la barre Roblox.

## Pas encore fait

Gamepasses (IDs à créer), musique par région, test multijoueur et sur téléphone, sauvegarde testée en vrai (après publication).
