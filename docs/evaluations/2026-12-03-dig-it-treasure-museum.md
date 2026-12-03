# Évaluation — Dig It! Treasure Museum — 2026-12-03 (check-up final)

**Mode :** jeu en construction (refonte v2 presque finie), pas encore ouvert au public. Produits Robux créés sur le Creator Hub.
**Preuves :** code lu (`src/`, commit `5ce179f` + modifications non commitées du HUD téléphone, 31 fichiers, 23 500 lignes,
les 26 remotes serveur relues) ; checker LihFolk (`lihfolk:audit`) ; mesures dans la partie Studio en cours de l'auteur
(lecture seule : console, pièces, réseau, temps serveur) ; `selftest` PASS (16 groupes) et `saveTest` PASS (24) lancés
pendant cette partie ; scripts de Studio identiques au disque (31/31, comparés en octets) ; `JOURNAL_V2.md` du 01/12 au
03/12 (tests FreshSave, sessions de jeu de l'auteur analysées par `AnalyzePlaylog`) ; brouillons de la page (`docs/page/`).
**Pas de nouvelle partie de zéro** : Studio était en Play sur la vraie sauvegarde de l'auteur (règle du projet : ne pas
arrêter sa partie).
**Note : 71/100 — Prometteur** (66/100 le 01/12 après corrections : +5 ; 53 le 30/11)

## En trois lignes
- **Ce qui marche** : le code est sain (aucune faille sérieuse trouvée, sauvegarde et achats Robux solides, tests PASS), et la
  boucle tient maintenant des heures : arbre de recherche en boucle, boss un par prestige, prestiges de plus en plus longs
  (P6 ≈ 60 h simulées), tokens chaque minute, récompenses de la semaine refaites, demande de favori aux moments forts.
- **Ce qui fuit** : toujours rien d'en ligne pour le clic (la place s'appelle encore « Creusez-le ! Collection de jeux »),
  le jeu n'a jamais tourné sur un vrai téléphone ni à 2 joueurs, et les visiteurs coûtent cher en réseau (≈ 75-130 kB/s
  envoyés pour **un seul** joueur).
- **À faire d'abord** : mettre la page en ligne, puis un vrai test téléphone + 2 joueurs, puis une action commune entre amis.

## Parcours du joueur
| Marche | Signal | Note /5 | Ce qui fuit |
|---|---|---|---|
| Clic | taux de clic | 2,5 (estimé) | Icône, 3 miniatures 16:9, vidéo et description prêtes dans `docs/page/`, mais rien en ligne ; nom de place français ; pas encore de miniature « action » (fouille qui éclate, roue sur Legendary) |
| Première minute | first play bounce | 4 (estimé) | Tutoriel allégé de 11 à 9 étapes à la demande de l'auteur (Gift → Drill → Dig), zone gaming fermée avant le prestige 1. Testé par outils (FreshSave), jamais chronométré à la main ni sur téléphone |
| Séance | temps de jeu | 4 | L'auteur enchaîne des sessions de 50 min à 1 h 41 (playlogs). Reste : la fouille est la seule vraie tension |
| Retour | J1 / J7 / J28 | 4 | Hors ligne, foreuses, tokens, 7 jours de récompenses, prestiges longs, favori. Manque : plan d'événements, sauvegarde testée en ligne |
| Amis | co-play | 3 | Bonus +10 % par ami, likes, classements. Toujours aucune action commune |
| Achat | jours d'achat | 3,5 | 5 produits renouvelables + 2 passes, vrais ids, prix lus en direct. 2 passes « Soon », pas de Starter Pack |

## Notes par axe
| Axe | Note /5 | Points | Preuve |
|---|---|---|---|
| A. Idée & public | 3,5 | 7/10 | Boucle prouvée (déterrer → raretés → base qui rapporte → renaissance). Le twist se voit en une image (`thumb_1_museum.png` : socles colorés, objets parodiques, visiteurs). 9 mondes. Le thème « consoles et téléphones » reste plus fort pour les ados que pour les 9-12 ans |
| B. Le clic | 2,5 | 7,5/15 | *Estimé.* +0,5 : visuels prêts. Icône lisible à 150 px (`icon_preview_150.png` : caisse dorée, console, manette, billets, « DIG IT! ») mais assez générique à côté des simulateurs ; `thumb_1` lisible et vivant (un peu chargé en étiquettes) ; `thumb_3` faible (HUD visible, dit le README) ; aucune image de l'action (fouille, roue). Rien en ligne, nom de place français (`list_roblox_studios`) |
| C. Première minute | 4 | 16/20 | *Estimé.* Tutoriel 9 étapes, une consigne à la fois avec icône, leçon de la bulle en 3 touches, caméra qui se tourne vers la bulle (journal 03/12). Simulation v5 : tutoriel ≈ 4 min pour l'enfant sur téléphone. Testé en FreshSave par outils ; pas de playtest « Leo » refait depuis l'allègement |
| D. Boucle & temps de jeu | 4 | 12/15 | +0,5. Buts courts partout (Upgrades, installation gaming, niveaux de trésors × 3, Crate Shop en tokens, quêtes avec argent) et grands buts (9 mondes, boss un par prestige, arbre v9 en boucle, prestiges). Sessions réelles de l'auteur : 50 min et 1 h 41 (`AnalyzePlaylog`). Juice partout (roulette, pièces qui volent, « +61 »). Contre : la fouille reste la seule tension ; l'auteur est un joueur motivé, pas un enfant de 10 ans |
| E. Raisons de revenir | 4 | 16/20 | +0,5. Sauvegarde sûre (`DataService` : `UpdateAsync`, verrou, `BindToClose`, `saveTest` PASS 24/24). Argent hors ligne sur les trésors, foreuses qui tournent sans le joueur, 1 token par minute (`Config.Tokens.every` = 60), 7 jours de récompenses (x2 Money 6 h, 12 h de revenus), prestiges de plus en plus longs (P4 20 h, P5 35 h, P6 60 h, `tune_v6.py`), boss par prestige, favori demandé 3 fois. Manque : plan de mises à jour et d'événements, test de la sauvegarde sur un vrai serveur |
| F. Jeu entre amis | 3 | 6/10 | Inchangé depuis le 01/12 : musées des autres visibles, likes (un par musée et par jour), bonus +10 % par ami (3 max), 3 classements. Aucune action commune ni rivalité directe |
| G. Monétisation saine | 3,5 | 3,5/5 | +0,5. Ids réels vérifiés par `GetProductInfo` (money1h, luck5, fastCrates, income2, x2 hors ligne) + Giant Magnet en passe ; tarification gérée lue au démarrage. Renouvelables et jamais nécessaires ; tokens jamais acceptés au Store ; x5 Luck caché là où `PolicyService` l'interdit, **fail closed** (`Panels.luau:1973`). Reçus idempotents (`ProgressionService.luau:1185`). Manque : Starter Pack, 2 passes « Soon » |
| H. Qualité & mobile | 3 | 3/5 | Aucune erreur de script du jeu dans la console, `selftest`/`saveTest` PASS, temps serveur 1,2 ms par frame. HUD téléphone revu deux fois et vérifié dans l'émulateur 750 × 381. Mais : jamais sur un vrai téléphone ni à plusieurs ; réseau lourd (voir Performance) ; 9 000 pièces dans le Workspace côté serveur |
| **Total** | | **71/100** | |

## Performance technique (mesurée)
Mesures prises dans la partie Studio de l'auteur (1 joueur, prestige avancé, 29 visiteurs), en lecture seule.

| Mesure | Valeur | Avis |
|---|---|---|
| Temps serveur par frame (`HeartbeatTimeMs`) | 1,2 ms | Très bien (budget 16 ms) |
| Physique (`PhysicsStepTimeMs`) | 0,06 ms | Très bien |
| Pièces dans le Workspace (serveur / client) | 9 067 / 9 451 (14 000 / 15 000 instances) | Correct pour un téléphone avec le streaming activé ; à surveiller avec 6 musées pleins |
| Données envoyées par le serveur (`DataSendKbps`, 5 mesures) | 75 à 131 kB/s pour **1 joueur** | **Trop haut** : viser moins de ~50 par joueur. Cause probable : les visiteurs sont déplacés par des tweens de `CFrame` **côté serveur** (`MuseumService.luau:829`, `:1075`) ; chaque frame de chaque visiteur part sur le réseau. Avec 6 joueurs et jusqu'à 36 visiteurs par musée (`Config.Museum.maxVisibleVisitors`), ça peut faire ramer les téléphones en 4G. *Non mesuré à 6 joueurs* |
| Console | Aucune erreur de nos scripts. 6 avertissements `rbxassetid://203785492` « Asset type does not match » à chaque Play : cet id n'est **ni dans `src/` ni dans aucune instance** de la place (cherché côté serveur et client), donc probablement venu d'un plugin ou d'un script interne de Studio. 1 avertissement « DataStore request was added to queue » (sauvegarde rapprochée) | À revoir sur un vrai serveur |

## Audit du code (LihFolk)
31 fichiers passés au checker : 2 erreurs, 7 avertissements, 2 infos → **0 problème confirmé grave**, 9 écartés (faux
positifs), 2 mineurs. Puis relecture des 26 remotes serveur et des boucles par frame.

| # | P | Zone | Fichier:ligne | Problème | Correction | Effort |
|---|---|---|---|---|---|---|
| 1 | P1 | Réseau | `MuseumService.luau:829`, `:1075` | Visiteurs animés par tweens serveur : 75-130 kB/s pour 1 joueur | Le serveur envoie départ, arrivée et durée (attributs) ; chaque client anime ses visiteurs proches | M |
| 2 | P1 | Achats / règles | `ProgressionService.luau:1169` (`GrantProduct`) | Le blocage `PolicyService` de x5 Luck n'existe que côté client : un exploiteur dans un pays concerné peut forcer l'achat | Vérifier `ArePaidRandomItemsRestricted` côté serveur avant d'ouvrir l'achat (ou refuser l'effet) | S |
| 3 | P2 | Serveur | `MuseumService.luau:1599` | `Elevator` parcourt tous les descendants du musée à chaque appel, sans limite de rythme | Garder la liste des plateformes d'ascenseur ; ajouter un délai par joueur comme `Teleport` | S |
| 4 | P3 | Triche mineure | `BoxService.luau:304`, `MuseumService.luau:1516` | Ouvrir une caisse prête et toucher une bulle de visiteur marchent de loin (pas de contrôle de distance) | Contrôle de distance léger ; gain réel nul (les deux sont gratuits pour le joueur) | S |
| 5 | P3 | Style | `LeaderboardService.luau:95-96`, `CityService.luau:169`, `PracticeService.luau:181,191` | `FindFirstChild(...).Text` sans test ; `Instance.new(class, parent)` | Tester le résultat ; poser `.Parent` en dernier | S |

**Écartés (faux positifs du checker)** : `client-sets-currency` (`init.client.luau:1532` : `moneyValue` est un
`NumberValue` local qui sert à animer le compteur, jamais envoyé) ; `remote-unvalidated-args` ×2 (`DigService.luau:568,585` :
`id` est comparé à l'id de la session serveur, c'est la validation) ; `receipt-grant-before-save` (`ProgressionService.luau:1185` :
l'effet est donné en mémoire avec le `PurchaseId` noté, puis `PurchaseGranted` seulement si la sauvegarde réussit ; un échec
renvoie `NotProcessedYet` et le reçu déjà noté empêche un double don) ; `datastore-no-pcall` (`StudioDebug.luau:291` : faux
DataStore de `saveTest`) ; `connect-in-loop` (`Build.luau:1221` : l'invite n'est créée qu'une fois et sa connexion meurt avec elle).

**Seuils durs (rubrique « système » LihFolk)**
| Seuil | État | Preuve |
|---|---|---|
| Tourne sans erreur | PASS | Console de la partie en cours, `selftest` 16/16, `saveTest` 24/24 |
| Serveur maître de tout ce qui vaut quelque chose | PASS | 26 remotes : type, possession, rythme vérifiés (`BuyCrate`, `BuyUpgrade`, `DropBox`, `Teleport`, `PlaceItem`…) |
| Données : pcall + retry, verrou, `BindToClose`, reçus idempotents | PASS | `DataService.luau:774`, `saveTest` (pannes, verrou), `PurchaseId` gardés (20 derniers) |
| Hasard payant : taux affichés, `PolicyService` fail closed | PASS, avec réserve | Taux affichés chance comprise ; gate fail closed côté client seulement (ligne 2 ci-dessus) |
| Pas d'API dépréciée ni de boucle sans fin | PASS | Aucun `wait`/`spawn`/`delay` nu ; serveur à 1,2 ms par frame |

Estimation de relecteur (pas une note du Council) : ≈ 8/10 pour l'ensemble des systèmes ; le réseau des visiteurs est ce
qui l'empêche de monter. Pour une note indépendante : `/lihfolk:council`.

## Drapeaux rouges
Aucun drapeau de la grille ne s'applique tant que le jeu n'est pas public. **À régler avant de l'ouvrir** :
1. **Nom de la place en français** (« Creusez-le ! Collection de jeux ») : renommer en `Dig It! Treasure Museum`.
2. **Miniatures personnalisées pas encore en ligne** : publié tel quel, B tomberait à 0 (aucune impression sur la page d'accueil).
3. **Max Players = 6** à régler (le serveur expulse le 7e joueur).
4. Produits « Giant Magnet » 3739141524 et « Giant Magnet ! » 3739143854 encore en vente sur le Creator Hub alors qu'ils ne
   donnent rien : à retirer de la vente (un joueur pourrait les acheter depuis la page du jeu).

## Maillon faible
**Le clic (B, 2,5/5)**, première marche sous 3. Ce n'est plus du travail de jeu : les visuels existent, il reste à les choisir,
les compléter par une image d'action et les mettre en ligne avec le bon nom. Juste après viennent **F (3/5)**, l'axe le moins
cher à remonter, et **H (3/5)**, qui reste à 3 tant que personne n'a joué sur un vrai téléphone.

## Les 3 corrections à faire d'abord
1. **Mettre la page en ligne** : nom `Dig It! Treasure Museum`, icône, `thumb_1` + `thumb_2` + une nouvelle miniature
   d'action (la fouille au moment où une caisse sort, ou la roue qui s'arrête sur Legendary) à la place de `thumb_3`,
   description de `docs/page/README.md`, Max Players 6, produits Giant Magnet inutiles retirés de la vente.
   **Si** la page montre le musée plein et un moment fort, **alors** le taux de clic devient mesurable, **parce que** sans
   miniature personnalisée Roblox ne donne aucune impression. Effort : **petit** (surtout des réglages du Creator Hub,
   à faire par l'auteur) · on saura que ça marche avec le playthrough rate des premières pubs (tester 2 miniatures).
2. **Vrai test téléphone + 2 joueurs, et réseau des visiteurs allégé** : publier en privé, jouer le tutoriel sur un vrai
   téléphone, puis à deux (bonus ami, likes, file de visiteurs) en regardant le réseau ; passer l'animation des visiteurs
   côté client (ligne 1 de l'audit).
   **Si** le jeu reste fluide sur téléphone à plusieurs, **alors** le first play bounce et le temps de jeu ne fuient pas,
   **parce que** la majorité joue sur téléphone et qu'on mesure déjà 75-130 kB/s pour un seul joueur. Effort : **moyen** ·
   on saura que ça marche si `DataSendKbps` passe sous ~50 par joueur et que le tutoriel se finit au pouce sans blocage.
3. **Une action à plusieurs** : par exemple un boss de la zone gaming qu'on peut battre ensemble (les 🎮 des joueurs du
   serveur s'additionnent), ou visiter le musée d'un ami donne une bulle bonus aux deux. Choix et textes : à l'auteur.
   **Si** jouer à deux fait avancer plus vite ensemble, **alors** les jours de jeu entre amis et le J7 montent, **parce que**
   F est à 3/5 sans aucune action commune. Effort : **moyen** · on saura que ça marche avec un test à 2 joueurs dans Studio,
   puis les co-play days une fois publié.

## Les deux questions
- **Raison de jouer déjà prouvée** : déterrer → collectionner des raretés → les exposer dans une base qui rapporte → renaissance
  (jeux de fouille et jeux « base + tapis + raretés »).
- **Ce qui n'est qu'à nous** : une fouille 2D par éclats et couches, et un musée d'objets cultes parodiques (Patatstion, TIBOX,
  INT ENDO…) que des visiteurs viennent payer.

## Non vérifié
- **Première minute** : pas de playtest chronométré à la main depuis le tutoriel à 9 étapes (seulement par outils, FreshSave).
- **Téléphone réel, multijoueur, sauvegarde sur un vrai serveur** : jamais faits.
- **Réseau à 6 joueurs** : seulement extrapolé depuis la mesure à 1 joueur.
- **Avertissement `203785492`** : origine non trouvée dans la place (probablement Studio ou un plugin) ; à revoir sur un serveur publié.
- **Économie longue** : P4 à P6 viennent de la simulation `tune_v6.py`, pas de vraies parties.
