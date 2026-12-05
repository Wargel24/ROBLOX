# Fouilles & Musée — fonctionnement des systèmes

À lire quand on touche à un système (le `CLAUDE.md` du jeu n'en garde qu'une ligne par fichier).
- Les **nombres** font foi dans `Config` : ceux cités ici servent à comprendre et peuvent retarder sur le code.
- **Pourquoi / quand** une chose a été décidée : `docs/JOURNAL_V2.md`.
- Un système change → mettre à jour SA section ici (modification ciblée, jamais réécrire le fichier entier : plusieurs
  sessions y écrivent).
- « (texte de l'auteur) » = mots choisis par l'auteur : ne pas les changer sans lui.

## Carte (`Workspace`)

- **Île ronde** style briques (le Baseplate fait la mer) : `Map.DigSite` (bac central, attribut `Radius`), `Map.Walkway`
  (tapis roulant, 72 segments, texture `Arrows`), `Map.Stalls` (3 stands + `Daily` : cadeau géant des récompenses
  quotidiennes, PNJ debout dessus), `Map.Decor`, `Map.Mountains` (anneau de montagnes mesa à strates), `Map.Teleports.Shops`,
  `Map.HubSpawn`, `Map.Arena.Boss1..4` (arène des boss, entre les stands Upgrades et Crate Shop).
- **Terrains** `Workspace.Plots.Plot1..6`, 100 × 145, repère local -Z = vers la place (entrée) :
  - `Floor` (salle du musée, sans murs), `Roof` (créé au lancement), `Items` (objets posés), `Elevator0` (créé au lancement),
    `SpawnPoint`, `Floors` (étages : `Slab`, ascenseur), attributs `FloorsBuilt`, `StoryHeight`.
  - `Backroom` : `BoxDeposit`, `Deposits`, `DrillSlots.D1..D4`.
  - `Queue` : cordons, `QueueSign`, gens en attente.
  - `Totem` (gestion du musée, allée à gauche de l'entrée vue de la place, côté +X) : `Pillar`, `Screen` « 🏛️ MY MUSEUM »,
    anneau `ShopZone` (Panel = `museum`), `PrestigeSpot` au-dessus.
  - `Wing` (partie gauche vue de la place, côté +X) : `Gaming` (cercle `SeatRing`, canapé/télé `Setup`, `UpgradePad` :
    « Upgrade Gaming Setup », niveau, 🍀/s, prix) ; `Lab` (paillasse, anneau `ShopZone` qui ouvre Research, `LabIcon`).
- `ServerStorage.DecorPacks` (dans la place, pas dans `src/`) : packs de déco de l'auteur en assets privés, `Studded`
  (« Luke's Studded Pack V2 », astarisborn, asset 86364425731585 : arbres, rochers, fleurs, collines à tenons) et `LowPoly`
  (« Low Poly Asset Pack », asset 82160249461192). `BuildMap` (`tree`/`bush` → `packModel`) y prend arbres et petite déco ;
  sans eux il refait les arbres en cubes.
- Streaming activé : côté client, ne jamais supposer qu'une partie de la carte est chargée (`DescendantAdded`).

## Remotes

Créées par `tools/BuildMap.luau` (liste à jour : là). Un service peut créer la sienne si BuildMap ne l'a pas faite
(ex. `ClaimQuest`). Chaque argument est validé côté serveur.

## Serveur

### Main
Point d'entrée : charge les services (`Init(S)` puis `Start()`), arrivée / départ des joueurs, outil `StudioDebug`
(Studio seulement).

### DataService
- DataStore `FouillesMusee_v2`, clé `p_<UserId>`, autosave 60 s. Clés texte seulement dans les données.
- Migrations : `migrateTreeV4` rembourse les points retirés de l'arbre ; v6 : permis supprimés, chacun converti en
  `Config.Research.perOldPermit` points de recherche ; v7 : arbre à 2 points max par nœud, baisse des nœuds déjà achetés
  remboursée (`OLD_COSTS_V6`) ; v9 (depuis v7 ou v8) : points retirés de l'arbre remboursés (`REMOVED_COSTS`), puis
  `pruneTree` retire et rembourse tout point acheté qui n'est plus relié au Camp. À chaque chargement : niveaux des trésors recalculés (`Config.LevelCopies`), `worldMaxed`
  complété, anciennes poses rangées par `fixPlaced`.
- Sûreté : `UpdateAsync` + verrou de session `_lock` (serveur + heure, jamais dans la partie en mémoire) ; une partie non lue
  n'est jamais sauvegardée (`Load` renvoie nil → `Main` expulse « rejoin ») ; seule l'erreur « Studio sans accès aux API »
  coupe le DataStore. Nouveau joueur : le verrou est posé dès l'arrivée (`{ _lock }` seul, lu comme une partie neuve).
  `Data.Save` renvoie true seulement si c'est écrit (true aussi dans Studio sans DataStore). Test : StudioDebug `saveTest`
  après toute modification.
- `FreshSave` (attribut de ServerStorage) : partie neuve, rien lu ni écrit.

### ProgressionService
- Effets des nœuds (à niveaux), revenus, état envoyé au client (5/s max), arbre de recherche, barre d'objets (`SetHotbar`),
  régions (mondes), objets vus dans l'Index (`MarkSeen`, `data.seen`).
- Arbre (`Config.TreeSeries`) : une suite = N points alignés ; `first` = numéro romain du 1er niveau (Power Dig V-VIII) ;
  **suite-pont** (`bridge = "<point>"`) : elle relie deux bouts de l'arbre et s'achète par l'un OU l'autre bout (chaque
  point a `anyOf` : un seul de ses `requires` suffit). Toute vérification de prérequis passe par
  `Config.NodeReqsMet(node, has)` (BuyNode, `C.nodeAvailable`, migrations, `check`) ; jamais une boucle « tous les
  `requires` ». Ponts actuels, qui ferment la boucle de l'arbre : Big Crowds I-III → Strong Workers (`crew1`) → Big
  Crowds IV-VI → Gift Shop III ; Big Spenders I-IV → Strong Workers (`crew2`) → Power Dig VIII. Strong Workers :
  `workerArea` (+50 % par point) = éclats des ouvriers plus grands (`s.workerMult`, DigService).
- `Progression.Earn(data, x, source)` / `Progression.Spend(data, x, sink)` : tout gain / dépense passe par là (stats).
- **Prestige** : prix `Config.PrestigeNeed`, payé avec l'argent en poche (`data.money`). Recherche donnée en passant le
  prestige n : `Config.PrestigeResearch(n)` = 5, 10, 15… (`research` + `researchStep` × (n − 1), 2026-12-03).
- **Hors ligne** : l'argent gagné est posé sur chaque trésor (`AddOffline` : `p.bank` + sa part `p.offline`), annoncé par
  la fenêtre « Welcome back! » (`data.offlineGain`). Bouton GO COLLECT (texte de l'auteur ; il ne ramasse rien) =
  `ClaimOffline` : ferme la fenêtre et emmène au musée. x2 = produit Robux `Config.Offline.doubleProductId` (bouton toujours
  visible), traité par `ProcessReceipt` : double l'argent hors ligne et le ramasse d'un coup (retiré des trésors).
- **Achats Robux** (`handleReceipt`, aussi pour les produits du Store) : récompense donnée une fois par achat
  (`data.receipts` = reçu → heure, les 20 plus récents) ; `PurchaseGranted` seulement si `Data.Save` a écrit la partie,
  sinon `NotProcessedYet` (nom exact de l'enum) et Roblox redemande. Test : StudioDebug `receiptTest` (avec FreshSave).
- **Stand Upgrades** : prix fixes `Config.UpgradeCost` ; 2 améliorations seulement après le prestige 1
  (`Config.Upgrades[id].minPrestige`, case grisée « Available after Prestige 1 »).
- **Ouvriers** : débloqués par le monde 3 (`Config.Workers.unlockRegion`, prix fixes `costs`).
- **Récompenses quotidiennes** : `ClaimDaily`, `Config.Daily`, fenêtre DAYPASS ; on les prend au cadeau géant
  `Map.Stalls.Daily` (plus de bouton).
  Lots (2026-12-03) : argent, +40 tokens, chance ×2 pendant 24 h **réelles** (`data.daily.luckUntil`/`luckMult`,
  `Progression.DailyLuck`, fin surveillée par la boucle de PassService ; HUD « 🍀 x2 23:41 »), +5 recherche, x2 Money
  6 h (même bonus `boosts.money` que le Store, temps de jeu), 12 h de revenus d'un coup, cadeau mystère (Legendary + 20
  tokens + 2 h de revenus). Test : `StudioDebug daily (n)` rend le jour n prêt.
- **Stand Crate Shop** : `BuyCrate(key)`, payé en **tokens seulement** depuis le 2026-12-03 (`Config.Tokens.crate`, prix fixe ;
  `CratePrice` en dollars ne sert plus qu'à savoir si la caisse est en vente), caisses connues `data.crates` (`NoteCrates`), état `crateShop`. La caisse achetée s'ouvre
  au comptoir (`Box.OpenCrate` → roulette + carte `C.showOpened`, puis le menu revient). Liste (2026-12-03) : toutes les
  caisses des mondes du prestige en cours (`minPrestige` ≤ prestige, même pas encore débloqués), grisées + cadenas tant
  qu'elles n'ont pas été trouvées en creusant ; bulle « 🌍n » (monde de la caisse) en haut à gauche de l'icône.
- **Tokens** (`Config.Tokens`) : monnaie gagnée seulement en jouant, 1 toutes les 60 s de jeu (`data.tokens`,
  `data.tokenTime`, comptés dans `PassService`, gardés au prestige). Ils paient les caisses du stand
  (prix fixe par type `Config.Tokens.crate`) ; **jamais le Store Robux**. HUD « 🪙 n +1/1min » au-dessus de l'argent (icône
  `ui_token`) ; même ligne en haut du Crate Shop, un seul bouton violet (rôle `token`) par caisse : le bouton en dollars a
  été retiré (décision de l'auteur 2026-12-03).
- **Stand Sell** : `SellItems`, prix `Config.Sell`, état `sellPrices` ; objet vendu = `artifacts[id].out` (reste dans
  l'Index, revient s'il ressort d'une caisse : `BoxService.Grant`). Les caisses du sac (`data.boxes`) s'y vendent aussi
  sans être ouvertes : référence `"b:Type:monde"` dans `SellItems`, prix `Progression.CrateSellPrice` (valeur moyenne de
  vente au niveau 1 d'un trésor tiré × `Config.Sell.crateFactor`), état `crateSell[clé]`.

### DigService
- Grille générée côté serveur, fouille « par éclats » : blocs coupés en `Config.Dig.grains`² grains, un coup casse un
  rectangle de la couche visible ; caisse visible par les trous, sortie à `revealShare` dégagée ; même nombre de couches sur
  toute la zone et à chaque fouille du monde (`Config.Regions[i].layers`). Limite de coups/s, ouvriers, tutoriel.
- **Power Dig** (2026-12-03, `Config.Dig.powerDig`, effet `powerDig` = nombre de points, `s.power`) : sans lui, un coup
  ne casse que les grains de l'éclat restés à la couche tapée (sur un sol en escalier : 2-3 grains). Chaque niveau
  oblige le coup à casser une part `fill` des grains fermés de l'éclat (40 / 60 / 80 / 100 %), complétée avec les grains
  des autres couches, les plus hauts d'abord ; il rend aussi l'éclat moins petit (`areaMin`) et moins étiré (`shape`).
  Ces grains en plus partent au client dans `upd.f` (`DigUI` les casse aussi). Coups du joueur seulement.
- **Treasure Sense** (`upd.sense`) : UN seul bloc par caisse, une fois, jamais sa taille ni sa rareté. I = 1 couche
  au-dessus, II = aussi en creusant à côté, III = dès 2 couches.
- `StartDig` renvoie `crates` = caisses enterrées (compteur « 0/3 » de `DigUI`) ; fouilles par monde
  `data.stats.regionDigs["n"]` ; caisse Epic offerte à la 2e fouille du monde 2 (`Config.StartGifts`, `b.epic` →
  `data.stats.epicGift` = "found").

### BoxService
- Caisses déposées à l'arrière sur des emplacements fixes (`Config.DepositSlots` : 9 ouverts + Bigger Drop Zone ; cubes
  blancs + invite E côté client dans `Build`) : `DropBox`, minuteur, `OpenDeposit`.
- Tirage, pity, doublons → niveaux (`Config.LevelNeed` : 1 double → Lv 2, 3 de plus → Lv 3, puis niveau + 1 doubles :
  4 pour Lv 4, 5 pour Lv 5… ; `Config.LevelProgress(level, copies, max)` pour l'affichage). Valeur × `Config.Museum.levelMult`
  (3) par niveau : Lv 2 = × 3, Lv 3 = × 9, Lv 4 = × 27…
- **Niveau max par prestige** (2026-12-03) : `Config.MaxLevelFor(monde, prestige)` = 3 + prestiges faits depuis l'ouverture
  du monde (`Config.Regions[r].minPrestige`) : mondes 1-2 = 3 / 4 / 5… aux prestiges 0 / 1 / 2, mondes 3-4 = 3 au P1, 4 au P2…
  (`Config.ItemMaxLevel(id, prestige)`, `res.maxLevel` renvoyé par `Grant`). Au chargement, niveaux ramenés à ce max.
- **Doublon d'un objet au max** (2026-12-03) : plus vendu tout seul ; il va dans l'inventaire et la barre
  (`res.extra`, carte « DUPLICATE! » + « Go sell it at the shop! », case « ×n ») pour être vendu au stand Sell. Il sort
  **au niveau 1** et se vend à ce prix (`Progression.SellLevel` : trésor posé ou plusieurs exemplaires dans le sac →
  niveau 1 ; le dernier exemplaire du sac garde son niveau ; état : `sellPrices` = prochain vendu, `sellMain` = le
  trésor lui-même quand il est dans le sac avec son doublon).
  **Un seul exemplaire de chaque trésor au musée** : `Museum.Place` refuse un objet déjà posé ; côté client
  `C.isSpare` (case de la barre « SELL » en or au lieu du niveau, la toucher affiche « Go sell it at the shop! » sans
  prendre l'objet en main, jamais pris en main tout seul). Au chargement, un trésor posé deux fois garde sa plus
  ancienne place, l'autre revient dans le sac. `owned.out` seulement quand le dernier exemplaire est vendu
  (`Progression.OwnsCopy`). Idée de l'auteur pour une mise à jour : plusieurs exemplaires au max débloquent une
  version en or du trésor.
- Poids des caisses par monde : `Config.BoxWeights(kind, region)` (tirage, taux affichés `Config.BoxOdds(kind, luck,
  region)`, roulette) : `Config.Boxes[k].weights` dans les mondes 1 et 2, puis à partir du monde
  `Config.CrateLegendary.fromRegion` (3) la part Legendary fixée par type (3 / 5 / 10 / 35 %, prise sur les Common).
  Rareté absente du monde (monde 4 sans Common, monde 1 sans Epic…) : reportée sur celle que le tirage donne vraiment
  (`Config.RarityIn` : la plus proche en dessous, sinon au-dessus), dans les poids eux-mêmes, donc taux affichés = tirés.
- Type des caisses enterrées : `Config.Dig.crateWeights`, les mêmes dans tous les mondes ; seul le nombre
  (`Config.Regions[i].boxCount`) monte. `Config.Regions[i].drillWeights` ne sert plus qu'aux foreuses (`Config.DrillWeights`).
- Ordre de l'Index et numéros (#001…) : par monde, puis par rareté (Legendary en dernier), puis dans l'ordre de
  `Config.Artifacts` (tri dans `Config`, section INDEX) ; ajouter un trésor n'importe où dans la liste suffit.
- Collections : +3 recherche par collection finie et au 1er Legendary ; 1er exemplaire d'un Epic = `Config.Research.perNewEpic`.
- **Bonus de l'Index par monde** (`Config.IndexBonus`, `Config.WorldBonus(collections, worldMaxed, monde, prestige)`) :
  sur l'argent des trésors de CE monde, deux paliers seulement (règle de l'auteur 2026-12-03) : monde complet **dans la
  partie en cours** (`Config.RunCollections(data.artifacts)`, à donner en 1er argument) = +10 %, à regagner après chaque
  prestige (décision de l'auteur 2026-12-03 ; `data.collections` = « complété au moins une fois » : +3 recherche une seule
  fois, quêtes ; ensuite, finir le monde dans une nouvelle partie affiche « 🏆 … collection complete! +10% money from this
  world » sans recherche) ; Index : « Complete! » et compteur n/total de la partie en cours ; tous ses trésors au niveau max **du moment**
  (`Config.WorldAtMax`, max = `Config.MaxLevelFor`) = +35 % de plus, soit +45 % en tout. Rien entre les deux : après un
  prestige, le max monte de 1 et le +35 % ne compte plus tant que tous les trésors n'y sont pas remontés.
  `worldMaxed["n"]` = plus haut niveau (≥ 3) atteint par TOUS les trésors du monde (`Box.CheckMaxed` ; `true` des
  anciennes parties = 3, `Config.WorldMaxedLevel`) ; message « ⭐ World n maxed! » seulement au max du moment.
  `Config.WorldAtMax` sert aussi aux foreuses et aux quêtes « Max a Collection ». Index : pastille dans la liste des
  mondes = bonus actuel ; en haut de la page du monde, 🔓 +10 % et ⭐ +35 % (doré gagné, gris sinon) ; carte d'un
  trésor au max : « ⭐ +45% ».
- Coups de pouce du début (`Config.StartGifts`) : la 4e caisse ouverte donne au moins un Rare de son monde ; la caisse Epic
  offerte du monde 2 (`data.stats.epicGift` "found" → "done") donne l'Epic du monde 2 (`Box.PickOfRarity` : un objet pas
  encore trouvé d'abord). Test : StudioDebug `giftTest`.

### MuseumService
- **Places fixes** (`PlaceItem` / `StoreItem`) : `Config.TreasureSlots(f)` = autant de places par étage que d'objets dans
  ses mondes (3 lignes au-delà de `TreasureSlotGrid.wide` objets) ; `Config.FloorWorlds` = mondes 1-3 (rez-de-chaussée),
  4-5, 6-7, 8-9. Un trésor va dans n'importe quelle place libre. Étages sans mur invisible. Places en plus
  (`Config.FloorExtraSlots`, rez-de-chaussée + 2) ajoutées après la grille sans la déplacer : case libre de la grille
  (24, 16), puis `Config.TreasureSlotSpare` (fond, (0, 24) d'abord).
- Objets posés à « échelle musée » (`Visuals.displaySize`) : proportions réelles (`size` en mètres ×
  `Config.Display.studsPerMeter`), au moins `minByRank` selon la rareté, au plus `maxSize`, sur un socle cube à la couleur
  de la rareté, liseré lumineux dès Epic (`Config.Pedestal`), avec sur ses 4 côtés le badge du monde de l'objet
  (planète `Config.Icons.ui_planet` + numéro, `worldBadge` dans `Visuals`).
- Étages + ascenseur (`Elevator` : il faut être sur une plateforme ; étages jusqu'au prestige du propriétaire),
  `Museum.FloorCFrame(plot, f, x, z)`. Toit plat en tôle + plafonniers posé sur le dernier étage.
  Entre deux étages, deux plaques séparées : sol `Slab` (0,6) sur plafond `Ceiling` (0,6, dépasse de 0,6), poutres et
  plafonniers accrochés dessous (cotes en tête du bloc ÉTAGES de `MuseumService`). Jamais deux faces tournées du même
  côté au même niveau (sinon z-fighting : le sol clignote). Le client efface le toit et les plafonniers du dernier
  étage seulement quand la caméra passe au-dessus du plafond.
- Rendu des caisses déposées (au-dessus : nom, « 🌍 WORLD n  🍀 +X% » = chance du joueur, minuteur).
- **File d'attente** devant l'entrée (`Config.Queue`, 3 rangées de 16 ; longueur = % de visiteurs en plus,
  `Config.QueueLength` ; une arrivée au plus toutes les `refill` s) + petit panneau du calcul derrière la file
  (💎 trésors sans amélioration `Progression.BaseIncomePerSecond` · 🚶/min · 💵 bonus · = $/s).
- **Visiteurs** : chacun paie `Config.Museum.visitorPay` de la valeur ; un visiteur MONTRÉ toutes les
  `Config.Museum.showEvery` s (flux constant), au plus `Config.MuseumCrowd` à la fois, les autres paient sans être affichés ;
  ils sortent de la file, entrent par la porte, repartent par la trappe du toit. Bulles d'envie (après la leçon du
  tutoriel), attribut `Hold` = figés. Likes : un par musée et par jour (`data.liked`).
- **Remote `Teleport`** (`Museum.TeleportTarget`, 1 fois / 1,5 s, refusé pendant une fouille) :
  - numérotation des étages partout à partir de 0 (Floor 0 = rez-de-chaussée ; menu Museum, ascenseur, cérémonie de
    prestige « Floor n unlocked! ») ;
  - barre du haut / menu Museum : `dig`, `museum` (entrée du musée = Floor 0), `shops`, `floor:<n>` (sortie de l'ascenseur
    de l'étage n, refusé si l'étage n'est pas construit, `FloorsBuilt`) ;
  - zones (menu Museum et notifications) : `lab` (anneau du labo, Research s'ouvre), `practice` (cercle du canapé : on
    s'assoit), `drill` (prochaine foreuse à débloquer) / `drill:<n>`, `crates` (devant la 1re caisse prête ; sans caisse
    posée : bord de la zone de dépôt), `prestige` (anneau du totem), `gift` (anneau du cadeau géant), `upgrades` (anneau du
    stand Upgrades).

### CollectService
- Les visiteurs paient chaque trésor posé, l'argent s'empile dessus (`data.placed[uid].bank`, hors ligne compris ;
  « 💰 $X » sous le nom, à gauche du $/s, `Visuals.setBank`) ; ramassé en passant à moins de `Config.Collect.radius` studs
  (même étage de son musée). Ranger un objet (`StoreItem`) paie son argent empilé. Envoie `Collected` (pièces qui volent vers
  le joueur, anneau de portée côté client).
- **Aimants** (`BuyMagnet`, dollars du jeu, niveaux `Config.Collect.magnet`, un de plus par prestige `minPrestige`,
  `data.magnet`, gardé au prestige) : rayon du niveau, le dernier = tout l'étage.
- **Aimant géant** (gamepass du Store `giantMagnet`, via `PassService` ; bouton caché tant que son id vaut 0) : pas
  d'aimant automatique, seulement le ramassage de base en frôlant un trésor (`Collect.radius` ; décision de l'auteur
  2026-12-03) ; le bouton 🧲 « Collect » ramasse tout
  le musée d'où qu'on soit (`CollectAll`, 1 fois/s). Choisir un aimant à niveaux dans le menu rend le ramassage auto.
- **Menu des aimants** (bouton 🧲 du HUD, `Panels` `magnets`) : les niveaux + l'aimant géant (possédé / prochain à acheter /
  🔒 P n) et le choix de l'aimant utilisé (`UseMagnet`, `data.magnetUse` : 1 à 5 ou `Config.Collect.giantChoice`, nil = le
  meilleur ; `Config.MagnetInUse`).

### DrillService
- 4 foreuses de l'arrière-boutique (`Backroom.DrillSlots.D1..D4`, emplacements 20 × 20 espacés de 24 ; largeur de
  l'arrière-boutique `CITY.backW` dans BuildMap). Machine : portique haut, tête = carter avec bande jaune,
  grilles, moteur rond, pots d'échappement (constantes `HEAD`, `HOUSING_Y`, `DRILL_HEIGHT` en tête du fichier), foreuse
  `ItemModels.drill` tournée par un moteur (HingeConstraint). Pupitre à 3 lignes (titre, taux Common/Rare/Epic/Legendary en
  couleurs chance comprise, bouton) + ProximityPrompt (Unlock / Upgrade).
- Une foreuse marche comme la fouille : elle tire la rareté de chaque caisse selon son niveau (10 niveaux) et **ses mondes**
  (`Config.DrillWorlds` : foreuse 1 = mondes 1-2, 2 = 3-4, 3 = 5-6, 4 = 7-8 ; caisses tirées seulement parmi ses mondes
  déjà débloqués, **sauf ceux finis au max du moment** (`Config.WorldAtMax` : le max monte au prestige, le monde redevient ouvert) ; tous ses mondes au max : de nouveau tous). `Config.DrillWeights` : niveau 1 = taux de la fouille de son 1er monde, niveau 10 = ceux de son dernier
  monde, en ligne droite, jamais mieux que la fouille (`Config.DrillOdds`), avec la chance du joueur (`Config.ApplyLuck`).
  Rythme : voir `Config.Drills`.
- **Prix fixes** en dollars (`Config.DrillCost(i, level, _, prestige)` : `first` avant le prestige 1 ($1.2K → $10K) ;
  ensuite la plus récente foreuse de la partie = `unlockRun` × RunScale, niveaux 2 à 10 = × `newestMult` (bien plus
  raide à partir du niveau 6) ; les plus anciennes = ÷ `olderDiscount` par prestige d'écart puis × `olderGrowth` par
  niveau : au prestige 1, foreuse 1 = $1M → $40M, foreuse 2 = $750M → $5T). Chaque foreuse s'achète, la n° i à partir du
  prestige i - 1 ; le prestige les retire toutes.
- Caisses empilées devant sur une plaque en fer, ancrées (`renderPile`, `Rig.Pile`, au plus `Config.Drills.stock`,
  `data.drills[i] = { level, at, crates }`) ; elle tourne joueur AFK ou hors ligne (rattrapage) ; invite « Collect »
  (`Drill.Collect`, vers le sac, max `maxBag`). Notifications « NEW DRILL! » / « DRILL UPGRADE! » (`Guide`).

### PracticeService (zone gaming)
- Canapé aux couleurs du niveau de l'installation (`Config.Practice.tiers`) ; télé toujours la même
  (`Config.Practice.tvScreen`, 2026-12-03 : en grandissant elle cachait les visiteurs) ; cercle qui assoit le propriétaire ; points
  d'entraînement par seconde assis (`data.practice.points`) → niveaux (`Config.PracticeLevel`) ; chance par niveau
  d'entraînement (`Config.PracticeLuck`, ajoutée dans `GetEffects` ; l'installation ne donne plus de chance, `setupLuck` = 0).
- Barre du niveau sur la télé et dans le HUD au-dessus du EXIT (`Gamer`) ; pastille jaune « Upgrade » (niveau, points/s
  avant ▶ après, prix fixe `Config.SetupCost`, `Config.Practice.price`). **Sans plafond** (2026-12-03, comme
  « Buy an Upgrade ») : **même courbe de prix que Buy an Upgrade** (2026-12-03, nuit : $20K × 1,12 par niveau au
  prestige 1, `price[2]`) pour × `setupGain` points/s par niveau (petites marches) ; même courbe à chaque partie
  × RunScale (`setupPerPrestige` = 0 depuis que l'installation repart au niveau 1) ; `Config.SetupMax` = garde-fou 1000),
  décor tous les 20 niveaux puis le dernier ; achat en appui court (`Config.Practice.holdTime` = 0). Anciennes parties
  (100 niveaux × 1,06, puis 25 niveaux × 1,25 en `sv` = 2) converties une fois à gain égal, `practice.sv` = 3.
- **Fermée avant le prestige 1** (`Config.Practice.minPrestige`, 2026-12-03) : pastille « 🔒 Gaming Setup / 🔒 Prestige 1 »,
  invite désactivée, siège désactivé ; bouton Gaming bleu avec cadenas dans le menu Museum (pas gris : on croyait qu'il ne
  marchait pas), pas de rappel GO PRACTICE!.
- Au prestige 1 l'installation est verrouillée (`data.practice.locked`, siège désactivé) et se débloque (« Unlock ») pour
  presque rien : `Config.SetupCost(0)` = `Config.Practice.unlock` ($1K). S'asseoir fait avancer l'étape « Go Practice »
  du parcours après P1. **À partir du prestige 2** (2026-12-03 soir, retour de l'auteur) : l'installation repart au
  niveau 1, déverrouillée (pas de rachat, comme Buy an Upgrade), avec les points d'entraînement (la chance) à zéro
  (`doPrestige`) ; seuls les boss battus (`data.gaming`) restent.
- Gain de chaque seconde : remote `PracticePop` (serveur → tous les clients : joueur, gain, nouveau niveau) ; `Gamer` dessine
  « +61 » + manette `r1_vague` au-dessus de la tête (gros, contour épais, rebond, monte, s'efface ; « LEVEL n! » en or).

### BossService (boss de la zone gaming)
- Script de la fonctionnalité : `docs/retours/2026-12-02-session-de-jeu/17_boss_zone_gaming.md`.
- Compteur 🎮 `data.gaming.power` : chaque point gagné sur le canapé s'y ajoute aussi (`PracticeService`) ; jamais remis à
  zéro, même au prestige (ancienne partie = ses points d'entraînement). Boss battus `data.gaming.beaten["i"]` (jamais remis à
  zéro).
- Arène `Map.Arena.Boss1..4` (BuildMap, sur la place entre Upgrades et Crate Shop) : écran, boss en briques, table, tabouret
  `BossSeat`, anneau `Ring`. Fermée avant le prestige 1 comme la zone gaming (écrans « 🔒 PRESTIGE 1 », compteur 🎮 du
  HUD caché, aucun combat). Entrer dans l'anneau : compteur ≥ `Config.Bosses[i].need` → assis `Config.Boss.fightTime` s
  puis boss battu (pas de hasard, décision de l'auteur) ; sinon rien (l'écran tremble). Tabouret pris par un autre joueur :
  le combat démarre dès qu'il se libère (on reste dans l'anneau). Tabouret désactivé hors combat, aussi quand le joueur
  quitte le jeu en plein combat.
- Aucun remote client → serveur ; RemoteEvent `BossFight` (serveur → client, créé par BossService : start / win / locked /
  cancel) pour l'animation.
- Bonus permanents (`Config.BossBonus`, lus par `GetEffects`) : visiteurs (`VisitorInterval`), chance, chance des foreuses
  (`e.drillLuck`, `DrillService`), + 1 ouvrier (`e.bossWorker`, `DigService`). Seuils calés sur la sim : boss n battable
  pendant le prestige n (20K, 100M, 30B, 8T ; 2026-12-03), les boss ne reviennent pas.
- Client `ClientMain/Boss` : compteur « 300K 🎮 » en bas à droite (tactile : à gauche du bouton Saut), écrans dessinés par
  chaque client (textes validés par l'auteur : EASY/MEDIUM/HARD/BOSS, nom, « 🎮 20K » ou « 🎮 1.2M / 5M » en rouge,
  récompense, ✅ BEATEN / ⚔️ FIGHT! / 🔒 LOCKED), deux barres pendant le combat, boss qui tombe, récompense en grand à la 1re
  victoire ; pose « il joue » de `Gamer` sur le tabouret. À chaque gain, « +61 » vert sort au-dessus du compteur et le chiffre défile.
- Test : StudioDebug `boss` (n = compteur, `"beat:i"` / `"unbeat:i"`, `"goto:i"` = devant l'anneau du boss i).

### PassService
Bonus non sauvegardés posés dans `Progression.Extra[data]` et lus par `GetEffects` :
- **Gamepasses du Store** (`Config.Store[i].effect`) : Giant Magnet, Golden Shovel `shovelMult` (coups du joueur seulement ;
  « Soon »), VIP Worker `vipWorker` (+1 ouvrier même avant le monde 3). Bouton « Owned », ou « Soon » si l'id vaut 0.
- **Produits du Store** (`kind = "product"`, `GrantProduct` appelé par le `ProcessReceipt` de `ProgressionService` ; ordre
  et prix décidés par l'auteur, dans `Config.Store`) : 1 Hour of Money (revenu/s × 3600, minimum), bonus à durée (`boost` =
  clé de `data.boosts`, secondes qui ne filent qu'en jeu, un rachat ajoute du temps, pastille « ⏱️ 24:10 » sur la carte) :
  x5 Luck (`luck`, chance = (1 + chance) × 5 − 1, « 🍀 x5 9:42 » en or dans le HUD ; caché là où `PolicyService` interdit le
  hasard payant), Fast Crates (`crates`, `crateSpeed` = minuteur des caisses ÷ 2, aussi celles qui attendent), 2x Money
  (`money`, `passIncome` × 2) ; en dernier Open All Crates (toutes les caisses posées prêtes ; sans caisse posée :
  `data.boosts.skips`, la prochaine posée est prête).
- **Bonus amis** (`Config.Friends`) : par ami Roblox sur le serveur (plafonné) : plus d'argent, plus de visiteurs
  (`VisitorInterval`), caisses plus rapides (`Box.OpenTime`, caisses posées ensuite ; amitié demandée à Roblox une fois par
  paire, redemandée toutes les 30 s si la demande a échoué) ; exclu de `NotePeak` pour ne pas
  renchérir les achats ; « 👥 +X% » à droite de la chance dans le HUD. Bouton **Invite** (icône `ui_invite`) à côté de Store
  = `SocialService:PromptGameInvite`, après le tutoriel.
- **Tokens** : comptés ici (voir ProgressionService).

### QuestService (quêtes de la semaine)
- Réglages `Config.Quests`. 4 quêtes qui montent d'un palier à chaque réclamation (`ClaimQuest`) : bulles des visiteurs
  (`MuseumService.ServeVisitor`), caisses ouvertes (`Box.OpenCrate`), collections (palier 1 « Complete a Collection » = plus
  petit monde débloqué pas encore réclamé, `data.questWorlds` ; puis « Max a Collection », « Max 2 Collections »… = mondes au
  niveau max pas encore réclamés, `data.questMaxed` ; ces deux listes ne sont jamais remises à zéro), bulles de recherche
  achetées (« Unlock N Research Bubbles », +1 par `BuyNode`). Pas de quête « Earn » (retirée par l'auteur).
- Chaque réclamation donne des points ⭐ (`Config.QuestPoints`) ; barre de la semaine `Config.Quests.track` (7 récompenses
  données dès que la barre les atteint : argent en minutes de revenu, caisse dans le sac, recherche, bonus à durée
  `data.boosts.qLuck` / `qMoney` qui ne filent qu'en jeu) ; `data.quests` remis à zéro chaque lundi 00:00 UTC.
- Client : bouton 📜 Quests à gauche d'INDEX (pastille = quêtes à réclamer), panneau `quests` de `Panels` (étoiles qui
  volent du bouton à la barre, `Panels.questFly`). Récompense franchie : son icône et son texte grossissent puis
  s'envolent vers le compteur du HUD qui la reçoit (`C.hudCounters` : argent, recherche, chance ; caisse → barre
  d'objets), qui saute à l'arrivée (`rewardFlights` / `flyReward`). Argent : icône dollar `ui_cash` (celle du compteur) ;
  `ClaimQuest` renvoie `money` (argent gagné) et le client le retient hors du compteur et du défilement « +$ » jusqu'à
  l'arrivée de l'icône (`C.holdMoneyBegin` / `C.holdMoney` / `C.releaseMoney` dans `init.client`, filet de 6 s).

### StatsService
Seul module qui appelle `AnalyticsService` : funnel d'onboarding (Joined + une étape par étape du tutoriel, puis « Prestige
Ready » (`data.stats.prestigeReady`) et « Prestige 1 » ; `data.statsStep`, 99 = partie d'avant les stats), économie
(`Earn` / `Spend` additionnés, envoyés toutes les 60 s et au départ), événements (Prestige, RegionUnlocked, DrillUnlocked,
DailyClaimed, CollectionComplete, FirstLegendary, OfflineX2). Dans Studio rien n'est envoyé (Roblox garderait les tests, vu le 2026-12-03) : `Stats.Log`.

### PlaylogService (journal de test, Studio seulement)
But : retracer le parcours d'un joueur sans qu'il ait à le raconter.
- Toutes les 20 s une photo de la partie : zone (museum / museum-fN / backroom / lab / gaming / totem / plot-outside / dig /
  shop:<stand> / visit:PlotN / city), activité (digging / sitting / still / moving), argent, $ empilé, revenu/s et revenu
  décomposé `br` (base × facteurs), gains et dépenses par origine, prix des prochains achats `prices`, boosts, tutoriel,
  prestige, mondes, trésors, caisses, recherche, foreuses, aimant, gaming. Dernière photo du musée `museum` (trésors
  posés et leur niveau, trésors possédés, Index) gardée à part dans le document.
- Événements datés : funnel et événements de `StatsService`, changements de zone, **moments clés** `touch` (vérifiés chaque
  seconde : tout changement de prestige, mondes, améliorations, nœuds, foreuses, gaming, aimant, trésors / niveaux,
  collections, boosts, amis → revenu avant/après, prix payé, rentabilité), caisses `dig` / `drill` / `open` (rareté, chance
  du moment, `forced` = résultat imposé), actions des services enveloppées par `WATCH`.
- DataStore `FouillesMusee_Playtest` (séparé, écrit aussi avec FreshSave), clé `<UserId>_<AAAAMMJJ-HHMMSS>` (UTC), toutes
  les 60 s et au départ, liste `index_<UserId>` ; lignes `[PLAYLOG]` dans l'Output ; StudioDebug `playlog` (n).
- Lecture après Stop : `tools/ReadPlaylog.luau` (chronologie ; `(2)` = l'avant-dernière, `("list")`, `(1, nil, true)` = JSON
  brut) et `tools/AnalyzePlaylog.luau` (résumé et jalons, origine de l'argent, courbe du revenu, moments clés et part de la
  croissance par famille, poids de chaque bonus, revenu par trésor posé et par monde, projections (monde en cours
  complet / au max, monde suivant trouvé / au max → délai du monde suivant et du prochain prestige), prix des prochains
  achats en temps de revenu, taux de drop observés contre attendus, rythme et temps morts). `({ 3, 2, 1 })` = parties de
  la même sauvegarde mises bout à bout ; journal sans `museum` (avant le 2026-12-03) : lit la vraie sauvegarde actuelle.

### LeaderboardService
3 panneaux de classement (visiteurs, argent gagné, likes) : OrderedDataStore une fois publié, sinon joueurs du serveur.
Studio n'écrit jamais dans les classements publics (il les lit pour l'affichage) : une partie de test ne remplace pas les
vrais scores.

### CityService
Vitesse du tapis roulant, zone de fouille (on ne creuse que dans le bac central), points d'arrivée Dig / Shops, zone
d'action au sol des stands (`ShopZone` devant le comptoir : le client ouvre le menu en y entrant et le ferme en sortant ;
`Config.City.stallPanels`), vendeur `Keeper` derrière chaque comptoir.

## Client (`StarterPlayerScripts.ClientMain`)

### ClientMain (`init.client.luau`)
- HUD : argent (icône `ui_cash`), tokens, recherche, chance, amis ; boutons Store, Invite, 🧲 ; à droite Quests, INDEX,
  My Collection (objets exposés + STORE).
- **Barre du haut** : GO DIG et **My Museum**. Après le tutoriel, My Museum ouvre le **menu Museum**
  (`Panels.teleportMenu`) : à gauche les étages construits (« Floor 0 » = rez-de-chaussée en haut, trésors posés les plus
  rares d'abord, bouton Teleport), à droite Research / Gaming / Drills / Drop Zone. Le menu s'ouvre de partout sur la
  carte ; quand le bouton clignote (`C.museumPulse` : caisse à poser ou à ouvrir, trésor à placer, joueur loin), la bonne
  destination bat dans le menu (`C.needMuseumTo` : Drop Zone pour `crates`, Teleport du Floor 0 pour `museum`). Pendant
  le tutoriel il emmène droit au musée (ou droit à `C.needMuseumTo` s'il clignote). Textes du menu provisoires (à valider
  par l'auteur).
- Anneau du totem = menu My Museum (trésors exposés → My Collection, ouvriers, prestige ; après le tutoriel) ; Research =
  anneau du labo ; Prestige = icône 🔄 qui flotte au-dessus du totem (`refreshWorldIcons`).
- Clics caisses / visiteurs (ClickDetector ; bulle d'envie cliquable via une copie dans PlayerGui), fouille 2D, roulette,
  flèches du tapis, planchers traversables d'en dessous.
- Un bouton débloqué apparaît en grand au centre puis file à sa place, en cascade (`showButton`) ; un bouton qui a quelque
  chose à prendre bat (pastille).
- Plus aucun bandeau de texte : `C.toast` n'affiche rien (décision de l'auteur).
- `UIKit.glyphs` branché sur tout `TextLabel` d'un BillboardGui / SurfaceGui de `workspace` (voir Icônes).
- Caméra et déplacements : ceux de Roblox par défaut. Le ScreenGui a `IgnoreGuiInset = false` : rien ne passe sous la
  barre Roblox.

### Visuals (`ReplicatedStorage.Visuals`)
Modèles 3D des objets posés et des caisses, partagés serveur / fantôme client ; caisses posées dans le monde solides
(`opts.solid` : un bloc invisible plein `Hitbox` aux dimensions de la caisse porte la collision, le modèle 3D reste
traversable car sa collision automatique est creuse), sauf une caisse posée sur quelqu'un : traversable tant qu'un personnage est dedans, puis solide
(`letOut` de MuseumService) ; argent empilé affiché par `Visuals.setBank` ; taille « échelle musée » par `Visuals.displaySize`.

### Build
Barre d'objets (1-5), fantôme de pose, R = rotation ; trésor en main = cube bleu + invite E sur chaque place libre de
l'étage où l'on est ; caisse en main = cubes blancs du dépôt. Poser, ouvrir une caisse prête, ramasser les caisses d'une
foreuse, débloquer / améliorer une foreuse et la zone gaming = **appui long `Config.HoldTime`** (0,8 s ; la zone gaming, passée
un moment en appui court, y est revenue à la demande de l'auteur le 2026-12-03) (E tenu, clic gauche tenu ou doigt
posé, barre qui se remplit ; un clic court ne fait rien). Dernière caisse d'un type posée : la main prend la caisse
suivante de la barre, même d'un autre monde (`Build.refresh`, 2026-12-03).

### Guide
- Chemin de flèches au sol vers la prochaine action (PathfindingService, texture `Config.Textures.guideArrow`).
- Projecteur du tutoriel : écran assombri sauf ce qu'il faut toucher + flèche ; sans voile pour Place et Research (2e
  valeur `noShade`) ; cible choisie par `C.spotTarget` dans `ClientMain`, et dans un menu par `current.guide` →
  `Panels.guideTarget`.
- **Notifications** après le tutoriel (caisse prête, foreuse à débloquer ou améliorer, prestige possible, cadeau du jour ;
  depuis le 2026-12-03 : BOSS READY! = 1er boss pas battu dont le compteur 🎮 atteint le seuil, prestige 1 et plus, GO =
  téléport `boss:n` dans son anneau, le combat part ; QUEST DONE! = une quête à réclamer, GO ouvre Quests ; NEW WORLD! =
  monde suivant payable et prestige suffisant, GO ouvre la carte des mondes ; champ `open` = menu à ouvrir au lieu d'une
  téléportation ; pas de carte pendant un combat de boss) :
  carte titre + ✕, icône, texte, bouton GO qui téléporte, barre de temps. Jamais pendant une fouille, une ouverture de
  caisse, une animation, ni **quand un menu est ouvert** (une carte déjà là se retire et revient après). Joueur inactif 7 à
  10 s : la chose à faire la moins récemment proposée, COLLECT MONEY! si de l'argent attend, sinon GO DIG! / GO PRACTICE! à
  tour de rôle (GO PRACTICE! seulement quand la zone gaming est ouverte et débloquée). Même habillage cartoon que les panneaux.
  **Inactif = ne fait rien d'utile, même en marchant** (2026-12-03) : marcher, toucher l'écran, une touche ou le joystick
  ne comptent plus. Comptent : fouille / caisse / animation / menu (`blocked`), objet en main, assis sur le canapé ou au
  siège d'un boss, à moins de 16 studs d'une de ses foreuses (`busyHere`), invite utilisée (`PromptTriggered`), argent
  ramassé (remote `Collected`), bulle de visiteur servie (`Guide.markActive`).
- `C.screenBusy()` (posé par `Guide.init`) : l'écran est occupé (fouille, caisse, menu, cérémonie, gros message, caisse
  trouvée, argent hors ligne, combat de boss, `C.quietUntil`). Sert aux cartes du guide et à la demande de favori.

### Favorite (demande de favori, 2026-12-03)

- Fenêtre Roblox standard « ajouter aux favoris » (`AvatarEditorService:PromptSetFavorite(game.PlaceId, Asset, true)`),
  une seule fois par moment fort, réglages `Config.Favorite` : prestige 1 acheté, premier trésor Legendary posé,
  monde 4 débloqué (1T $). Le serveur (`ProgressionService.AskFavorite`) retient la demande dans la sauvegarde
  (`favAsks["prestige1" | "legendary" | "world4"]`) et pose l'attribut `AskFavorite` du joueur ; le client attend
  `delay` s d'écran calme (`C.screenBusy` faux), puis ouvre la fenêtre (abandon après `maxWait` s).
- `GetFavoriteAsync` (déjà en favori ?) échoue sans l'accès à l'inventaire du joueur : la fenêtre s'ouvre alors quand même.
- Test : la fenêtre est dans `CoreGui.AvatarEditorPromptsApp`, que les captures Studio ne montrent pas.

### Gamer
Canapé de la zone gaming : bouton EXIT + pose « il joue » (manette ; humeurs tirées au sort avec fondu, `MOODS` / `NEXT` :
normal, concentré penché, rage 😡, victoire 🎉 bras en V ; `Transform` modifié à `PreSimulation`, marche avec les
AnimationConstraint des avatars récents). **Caméra fixe** assis sur son canapé (`PracticeSeatCamera`, 2026-12-03) : derrière
le joueur, de biais à 30°, 17 studs en arrière et 13 de haut, regard vers la télé et le musée (les visiteurs et leurs
bulles sont derrière la télé) ; glissé de 0,5 s, rendue à Roblox en se levant, pas pendant la leçon de la bulle.
L'étiquette du pad « Upgrade Gaming Setup », collée à la caméra, est cachée le temps de la vue. La caméra qui se tourne
vers une bulle hors écran (`WishTurnCamera`) ne joue pas assis.

### Panels
Menus (`Panels.open(C, nom)`, table `RENDER` : research, map, museum, upgrades, sell, crates, index, store, magnets, daily,
prestige, collection, quests), ascenseur (`Panels.floors`), menu Museum de la barre du haut (`Panels.teleportMenu`).
Un menu se redessine quand sa clé (`key`) change.

### UIKit
- Style v2 : `Theme`, `Role` (couleurs par rôle : go, ok, special, off, dig, token, store…), `text`, `roleButton`, `panel`,
  `tile`, `itemCard`, `counter`, `compact`, `icon`, `image`.
- **Aucun bouton grisé** (règle de l'auteur 2026-12-03) : `Role.go` (Skip, Finish, Rotate, Teleport, My Museum, pastille
  du monde du sac) est passé du turquoise au bleu vif (30, 140, 255) ; seul `Role.off` a l'air éteint.
- **Cartes d'objet « sombres »** (choix de l'auteur 2026-12-03, inspiré d'un autre jeu) : `UIKit.rarityFill(frame, couleur,
  barre)` = ardoise sombre en haut qui prend la couleur de la rareté vers le bas (42 % de la couleur tout en bas), barre vive
  de la rareté en bas si `barre`, contour `UIKit.CardStroke` (bleu nuit). Utilisé par `itemCard` (roulette : image en haut,
  nom puis rareté écrite en couleur, centrés), la carte gagnée de `BoxUI.showCard` (rareté en couleur) et son encadré du
  niveau, les cartes trouvées de l'Index et les vignettes de My Collection (les cartes pas trouvées de l'Index restent
  blanches). `UIKit.rarityButton(bouton, couleur)` habille une case de la barre d'objets de la même façon (sans reflets ;
  `nil` = case vide en ardoise unie) ; fond de la barre = celui de la roulette (35, 40, 60). Le panneau de recherche de
  `BoxUI` garde l'ancien dégradé clair (`rarityFill` local).
- **Légendaire tout doré** (roulette, carte gagnée et son encadré du niveau) : `rarityFill(frame, couleur, barre, true)`
  / `itemCard{ Gold = true }` = même carte, mais dégradé d'or sombre en haut à or vif en bas, barre et mot en or clair
  `UIKit.GoldLight`. L'Index et la barre d'objets gardent le dégradé normal.
- **Style « cartoon »** (`UIKit.CARTOON = true`, choix de l'auteur : forme de l'« Essential Cartoon UI Pack » de Viral
  Templates, couleurs du jeu sable / turquoise / or) : boutons en dégradé, moitié basse ombrée, reflets diagonaux, double
  contour (`UIKit.doubleStroke`), coins peu arrondis ; panneaux = corps sable marbré + bandeau `UIKit.band` + titre à gauche
  avec ombre + `UIKit.closeButton`. Images = ids Roblox du pack (`UIKit.CartoonImages`), fichiers du pack hors git (licence :
  pas de partage), crédit dans `assets/models/CREDITS.md`. `false` = anciens boutons jouets.
- `UIKit.cardLights(card, opts)` : lumières des cartes du Store (halo, rayons, éclat en vague, étincelles ; intérieur dans un
  CanvasGroup).
- Fonds des panneaux : textures StudUI Lite `Config.Textures.uiStud` (tenons) et `uiStripes` (rayures du bandeau), fichiers
  hors git dans `assets/icon_pack/ui_bg/`.
- Sons : `UIKit.sound(nom, hauteur, volume)` (voir Sons).

## Tutoriel et parcours (textes de l'auteur)

Funnel d'arrivée allégé le 2026-12-03 (décision de l'auteur : « le début est trop intense ») : la zone gaming et les boss
attendent le prestige 1, le Crate Shop et les autres boutons se découvrent seuls.

1. Go Find Treasure → 2. Open the Crate → 3. Place the Treasure → 4. Do Research (tracé vers le labo) →
5. Tap the Visitor (💬, `Config.TutorialWish`, `Config.WishLessonTaps` = 3 bulles, compte `data.wishTaps`) : 1re bulle =
joueur et visiteurs figés (`Hold`), caméra sur le visiteur le plus proche, écran assombri sauf la bulle (`C.wishLesson`) ;
2e et 3e = le jeu repart, les 2 visiteurs les plus proches ont aussitôt une bulle et attendent sur place (seuls eux sont
figés), projecteur sans voile sur la plus proche (`C.lessonBubble`), caméra tournée vers elle si elle est hors de l'écran ;
les bulles d'envie ordinaires ne sortent qu'après → 6. Claim the Gift (🎁, `Config.TutorialGift`) → 7. Buy a Drill (⚙️,
`Config.TutorialDrill`) → 8. Go Find Treasure (`Config.TutorialRedig`) → 9. gestion du musée (`Config.TutorialMuseum`,
2026-12-03) : bandeau « My Museum 🏛️ Goal: Prestige 1 » (validé par l'auteur), flèches vers l'anneau du totem, projecteur sur la
ligne « Goal: Prestige 1 » du menu My Museum ; la toucher envoie la remote `TutorialMuseum` (créée par
`ProgressionService`) → fini (`Config.TutorialDone` = 10, pictos `tutorialPicto` dans `ClientMain`, sauvegardes
`tutorialV` 9 : une partie v8 finie le reste). Une étape impossible est sautée (`Progression.CheckTutorial`).

Après le tutoriel : dès que le joueur peut payer le prestige 1, bandeau « Go Prestige » + 🔄, flèches vers l'anneau du
totem, projecteur sur le bouton Prestige de My Museum puis du menu Prestige (`C.prestigeGuide`).

Après le prestige 1 : parcours `Config.Tour` (`data.tour`, `tourV` 2) : Do Research → Go Find Treasure (puis Open the Crate
/ Place the Treasure tant qu'une caisse ou un trésor attend : une seule étape serveur) → Go Practice (flèche vers la
pastille « Unlock » à $1K, puis le cercle du canapé ; `PracticeService` avance l'étape quand il est assis) → Tap the
Visitor (assis : mêmes bulles 2 et 3 que le tutoriel, 3 bulles ; levé, la flèche ramène au canapé) → Buy an Upgrade →
Go Find Treasure (fin de la fouille : `DigService`). Les foreuses et l'étage 1 sont laissés aux notifications.

## Mondes et objets

9 mondes, 4 prestiges : mondes 1-2 au départ, 3-4 après P1, 5-6 après P2, 7-8 après P3, 9 après P4
(`Config.Regions[i].minPrestige`). 40 objets répartis par l'auteur (`docs/REPARTITION_9_MONDES.md`,
`tools/repartition_objets.html`). Noms, thèmes et emojis des mondes 6 à 9 provisoires, pas encore de fond de fouille.

## Icônes

- Packs achetés (hors git, licence : usage en jeu, pas de redistribution) dans `ROBLOX/Assets Pack/ASSETS DL/` : « Free Icon
  Pack v3.1 » (@gvesster) et « Currency Icons » (licence à confirmer, pas encore utilisé). `assets/icon_pack/ui/` (hors git)
  = les icônes choisies pour ce jeu, nommées par leur clé `ui_*` de `Config.Icons`. Envoi : servir `ui/` en local sur un port
  libre, `upload_image` par 6.
- Icônes Blender (`assets/blender/build_assets.py`) : `hud_*`, `box_*`, objets ; ids dans `Config.Icons`.
- `ui_drill` (bouton Drills du menu Museum) : le modèle 3D de la foreuse penché, cailloux, puis contour épais et étincelles
  (`assets/blender/drill_icon.py` dans Blender, puis `python -I finish_drill_icon.py`) → `out/icons/ui_drill.png`.
  Envoi : les serveurs locaux d'autres sessions occupent souvent 8766-8800 ; copier l'image dans un dossier temporaire et le
  servir sur un port haut, vérifier avec `curl -I` avant `upload_image`.
- `UIKit.EMOJI_ICONS` (emoji → clé) : tout texte de `UIKit.label` / `UIKit.text` qui est cet emoji, ou commence par lui
  suivi d'une espace, montre l'image (`NoGlyph = true` pour garder l'emoji ; `UIKit.textOf(label)` = texte d'origine).
  Nouvel emoji à remplacer : icône dans `ui/`, envoi, une ligne dans `Config.Icons` et dans `EMOJI_ICONS`.
- Panneaux du monde : emoji en tête du texte seulement (le mettre en tête côté serveur) ; `WORLD_GLYPH_FORCE` impose une
  image (CRATE DROP = `box_Basic`) ; 🎮 = icône de `r1_vague`, 🏛 / 🛗 = `hud_*`, ⬇ = `ui_arrow` ; bulle d'envie des
  visiteurs = icône 3D de l'objet.
- **Recherche = potion `ui_potion`** partout (🧪 et 🔬, compteur du HUD, menu Museum, notification RESEARCH!, encadré
  « +1 Research » des caisses) ; l'ancienne icône 3D `hud_research` n'est plus utilisée (2026-12-03).

## Sons

- `assets/audio/make_sounds.py` (synthèse : marimba + clochettes + souffles, pentatonique de do, aucun son téléchargé) :
  `python -I assets/audio/make_sounds.py` → `out/` (un wav par son, `listen.html`, `sprite.wav` = tous les sons à la suite)
  et réécrit `ClientMain/SfxIndex.luau` (début / durée de chaque son).
- Sons choisis par l'auteur dans son « Calm Sounds Pack » (copies dans `assets/audio/calm/`) : `tabOpen` / `tabClose`
  (tout menu, et la fouille), `dig`, `coin` (argent ramassé), `place` = `pick1..3` au hasard (poser / reprendre) ; l'ancien
  « place » s'appelle `slam` (niveau gagné).
- `sprite.wav` envoyé en un seul asset Audio (Open Cloud `open_cloud_invoke`, créateur userId 12088504143), id dans
  `UIKit.SFX_SPRITE` et `Loading.SFX_SPRITE` (+ plages recopiées dans `Loading.SFX`) ; `UIKit.sound` lit une plage
  (`PlaybackRegion`), variantes au hasard, anti-empilement. Après une retouche : relancer, renvoyer le sprite, changer l'id.

## Écran de chargement (`ReplicatedFirst.Loading`)

Fond = miniature « Lvl 1 → Lvl 99 » (`BG_IMAGE`, fichier `docs/page/loading_bg.png`) recadrée plein écran, bande
sombre en bas ; nom du jeu et barre en bas, 👆 au centre ; chaque toucher fait sortir l'icône d'un trésor tiré au hasard selon la rareté. `Config` n'est pas
encore chargé : la liste `ITEMS` (icône + rareté) est recopiée de `Config.Icons` / `Config.Artifacts`, à refaire après
l'ajout d'un objet. Test : attribut `HoldLoading` (s) sur ReplicatedFirst.

## Modèles 3D et textures

- Objets du musée : uniquement les modèles fournis par l'auteur (GLB Sketchfab, crédits et licences dans
  `assets/models/CREDITS.md`). `python -I assets/models/clean_textures.py` efface les logos, puis
  `blender --background --factory-startup --python import_glb.py` (dans `assets/blender`) → FBX, texture, icône ; ids dans
  `assets/blender/texture_ids.json` et `model_ids.json` ; après l'envoi des FBX, `tools/ImportItemModels.luau` en Édition range
  les modèles recolorés dans `ReplicatedStorage.ItemModels` (à sauvegarder dans la place).
- `assets/blender/build_assets.py` : icônes et modèles faits dans Blender
  (`"C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --factory-startup --python build_assets.py -- icons`
  ou `-- fbx`) ; icônes envoyées par `upload_image` (6 max par envoi), ids dans `Config.Icons`.
- `assets/textures/` + `make_textures.py` : tenons façon briques, flèche du tapis ; ids dans `Config.Textures`.

## Outils hors Studio

- `tools/sim/economy_sim_v5.py` + `tune_v5.py` : simulation d'économie (relit `Config`) ; `tune_v5.py` cale les prix des
  mondes et des prestiges sur un rythme visé (joueur moyen, séances de 30 min séparées de 6 h hors ligne : le jeu rapporte
  surtout hors ligne ; ~30 h de jeu actif pour les 9 mondes). Les prix fixes des améliorations y sont calés.
  `tune_v6.py` (2026-12-03) : cale les mondes 8-9 et les prestiges 4 à 6 en jeu CONTINU (joueur moyen) sur P4 20 h,
  P5 35 h, P6 60 h (écarts qui grandissent d'environ × 1,5), sans toucher P1 à P3.
  `tune_v7.py` (2026-12-05, prix en vigueur) : P2 3 h, P3 10 h, monde 8 14 h, puis seuil du P4 pour que le joueur moyen
  ait gagné $8,7Dc à 30 h (monde 9 à $1Dc), P5 15 h après le P4, P6 25 h après le P5. Tableau monde par monde (temps,
  revenu, poche, total) : voir l'entrée du 2026-12-05 de `JOURNAL_V2.md`.
- `tools/repartition_objets.html` (artifact https://claude.ai/artifact/T1YNtiuKMV8BbwZBHLZMSZ) : répartir les trésors dans
  les mondes (quotas par rareté, export texte + Luau).
- `tools/arbre_recherche.html` (artifact https://claude.ai/artifact/DDpoUo3g4aKwxwJwhuxbi8) : arbre de recherche hors Studio,
  export `Config.TreeSeries`. Après un changement de l'arbre dans `Config` : recopier les suites dans `ORIGINAL`, monter
  `DATA_VERSION`, republier.
- `tools/make_page.py` : brouillons de la page du jeu (icône 512, miniatures 1920×1080) depuis `docs/page/raw/` → `docs/page/`
  ; textes proposés dans `docs/page/README.md`.
- `tools/check_texts.py` : doit répondre 0 chaîne française.

## Manette (`ClientMain/Gamepad.luau`, 2026-12-05)

Mapping en tête du fichier. Pour un nouvel écran : `C.Gamepad.modal(root, onBack, prefer)` (la sélection y entre, B
appelle `onBack`), `C.Gamepad.badge(bouton, Enum.KeyCode.ButtonX)` (icône du bouton, manette seulement),
`C.Gamepad.bind(nom, touches, fn, priorité)` (raccourci ; `fn` renvoie true pour garder l'appui). Un bouton transparent
qui couvre l'écran (voile, zone de fouille) doit avoir `Selectable = false`. Pendant la fouille, `C.padDig` bloque la
sélection et l'action `PadDig` garde stick G, croix, A, B, Y, RT.
