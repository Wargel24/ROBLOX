# Journal de la refonte v2

Suivi phase par phase de [SCRIPT_V2.md](SCRIPT_V2.md) : ce qui a été fait, tests, notes, décisions de l'auteur.

---

## Phase 0 — Préparation et filet de sécurité (2026-11-30)

### Décisions de l'auteur
- git local : oui (aucun dépôt distant, distinct du projet ISLAND).
- Nouvelle sauvegarde `FouillesMusee_v2` : oui.
- Décidées avant la phase : 3 monnaies (permis → jetons), visiteurs PNJ supprimés, foreuses → box au dépôt.

### Fait
- `git init` (branche `main`), `.gitignore` (fichiers `.rbxl` de Studio), commit « État v1 du jeu + script de la refonte v2 ».
- Studio vérifié : les 12 scripts de la place ouverte (`Template_95206881_AutoRecovery_0.rbxl`) sont identiques à `src/` (tailles octet pour octet).
- `DataService` : DataStore `FouillesMusee_v2` + `Data.Reset(player)` (utilisé seulement par l'outil de test).
- Nouveau module `ServerScriptService.StudioDebug` (`src/ServerScriptService/StudioDebug.luau`), chargé par `Main` seulement dans Studio. Commandes ajoutées : `reset`, `teleport`, `selftest`, `selftestBroken`. Les commandes inconnues ou les valeurs invalides renvoient une erreur claire au lieu de ne rien faire.
- `selftest` vérifie 11 groupes d'invariants : monnaies ≥ 0 et finies, clés texte partout, données encodables en JSON, artefacts connus et niveaux 1–5, objets exposés possédés / pas en double / pas aussi en inventaire, nombre de socles, box valides, régions, nœuds connus, étape de tutoriel, terrain attribué au bon joueur.
- `CLAUDE.md` mis à jour (nouveau module, DataStore v2, commandes de test, git).

### Tests (en Play dans Studio)
| Test | Résultat |
|---|---|
| `selftest` sur partie neuve | ✅ PASS (11 groupes, 0 échec) |
| `selftestBroken` : 7 défauts injectés exprès (argent négatif, clé numérique, objet fantôme, box inconnue, région inconnue, nœud inconnu, tutoriel 42) | ✅ 7/7 détectés |
| `selftest` sur partie avancée (5000 $, recherche, permis, box légendaire, tutoriel passé) | ✅ PASS |
| `teleport` museum / dig / shops | ✅ le personnage arrive aux 3 endroits |
| `teleport "lune"`, `box "Mega"`, commande inconnue | ✅ refus avec message, aucune donnée modifiée |
| `reset` puis `state` | ✅ argent, recherche, permis, box, tutoriel tous à 0 |
| `selftest` après `reset` | ✅ PASS |
| Console serveur | ✅ seul avertissement : DataStore indisponible (normal, place non publiée) |

### Captures « avant »
- `docs/captures/phase0/avant_hud_arrivee.jpg` : HUD d'arrivée (bouton CREUSER, consigne du tutoriel).
- ⚠️ **Problème** : les captures faites par Claude (`screen_capture`) montrent l'interface mais **la 3D sort blanche**, en Play comme en Édition. Une capture en Édition avec caméra placée a fait perdre la connexion à Studio pendant ~1 min (Studio est revenu seul, rien perdu). → Question posée à l'auteur.

### Relecture (grille §3)
- Serveur maître : outil Studio seulement (`RunService:IsStudio()`), jamais chargé en jeu publié. ✅
- Données : `Reset` remplace tout le profil par `defaultData()` ; clés texte vérifiées par `selftest`. ✅
- Point connu, sans gravité : `reset` pendant une fouille en cours peut laisser la fouille sur l'ancien profil. Outil de test uniquement, noté.
- Pas de code mort laissé dans `Main` (l'ancien bloc de debug a été déplacé, pas copié). ✅

### Auto-évaluation
| Critère | Note | Justification |
|---|---|---|
| Ça marche | 5 | 8 tests sur 8 passent, console propre. |
| Incassable | 5 | Commandes invalides refusées ; le selftest prouve qu'il détecte 7/7 défauts injectés. |
| Lisible à 10 ans | — | Rien de visible côté joueur dans cette phase. |
| Mobile | — | Rien de visible côté joueur dans cette phase. |
| Joli | — | Sans objet. |
| Fidèle à la vision | 4 | Tout le prévu est fait, **sauf les captures « avant » de la 3D** (bloquées par le problème de capture). |

### Validation
- ✅ Validée par l'auteur le 2026-11-30. Il fera lui-même les captures 3D depuis Studio quand il le faut.

### Pour la suite
- Synchroniser à la main (copier-coller via `multi_edit`) va devenir lourd à partir de la phase 1 (beaucoup de fichiers touchés). Proposer à l'auteur d'installer **Rojo** (synchronisation automatique `src/` → Studio).
- La place ouverte est un fichier d'**auto-récupération** jamais enregistré : proposer de l'enregistrer sous un vrai nom (ex. `FouillesMusee.rbxl`, ignoré par git).

---

## Phase 1 — Le jeu passe en anglais (2026-11-30, en attente de validation)

### Décisions de l'auteur
- Nom du jeu : **Dig It! Treasure Museum** (saisi « Dig IT ! Treasure Museum » ; l'espace avant « ! » est retiré, règle anglaise).
- Noms des 5 régions et 25 objets : liste de `docs/phase1_noms.md` validée telle quelle.
- Rojo installé (winget `Rojo.Rojo` 7.7.1 + plugin Studio) et `default.project.json` créé : il ne synchronise que les scripts de `src/` (`$ignoreUnknownInstances` partout, la carte et les Remotes ne sont pas touchées). Serveur : `rojo serve` sur `localhost:34872`.
- La place doit être enregistrée une première fois par l'auteur (Fichier > Enregistrer sous) : Studio refuse l'enregistrement automatique d'un fichier d'auto-récupération.

### Fait
- Traduction de **tous** les textes joueur : `Config` (nom du jeu, raretés, box, régions, artefacts, arbre, boutique), 4 services serveur, `Main`, `DigUI`, `BoxUI`, `Panels`, `init.client`, `tools/BuildMap.luau`.
- Argent écrit à l'anglaise : `$1.23K` au lieu de `1,23k $` ; `Config.Format` → `K / M / B / T` avec point décimal ; leaderstats `Money` et `Floors`.
- Pluriels gérés là où un nombre précède un nom (« 1 research point » / « 3 research points », « 1 floor » / « 2 floors »).
- Les messages de console pour les développeurs (`warn`) et l'outil `StudioDebug` restent en français.
- Nouvel outil `tools/check_texts.py` : liste les chaînes de code qui ressemblent encore à du français (accents + mots courants). Résultat : **0**. Relecture à l'œil de toutes les phrases restantes (≈150) : toutes en anglais.

- Synchronisation Rojo vérifiée : les 13 scripts de Studio sont identiques à `src/` (empreinte du contenu comparée fichier par fichier). Il a fallu que l'auteur active « Injection de script » pour Rojo dans le gestionnaire de plugins.
- Textes du décor déjà construit mis à jour dans la place (19 textes + 24 invites), mêmes textes que `BuildMap.luau`.
- `Config.Format` : zéros inutiles retirés (`1K`, `1.5K`, `2.5B` au lieu de `1.00K`, `1.50K`, `2.50B`).

### Tests (en Play)
| Test | Résultat |
|---|---|
| `selftest` (partie neuve, puis partie avancée) | ✅ PASS |
| `selftestBroken` | ✅ 7/7 défauts détectés |
| `Config.Format` sur 15 valeurs (0 → 1T, négatifs) | ✅ `999`, `1K`, `1.23K`, `12.3K`, `123K`, `1M`, `2.5B`, `1T`, `-1.5K` |
| Leaderstats | ✅ `Money = $1.23M`, `Floors = 1` |
| Panneau du musée | ✅ « Wargel24's Museum · 1 floor · ❤️ 0 » |
| Décor | ✅ plus aucun texte français (liste complète relue) |
| Console | ✅ aucune erreur de script. Avertissement `rbxassetid://203785492` : vient du plugin Rojo (lecteur de son), pas du jeu |

### Mise en situation « Leo » (clics réels dans l'interface, 15 captures dans `docs/captures/phase1/`)
Parcours : arrivée → DIG → première fouille → carte « NEW ITEM! » → salle d'accueil → pose sur le socle → Research → achat « Stronger Shovel » → (fin du tutoriel sautée) → My Boxes → roulette → cartes → Island Map → My Museum → Item Index → Store.

Trouvé et **corrigé** :
- Bandeau « Tap your controller below, then the glowing pedestal in your museum. » trop long → texte rétréci, illisible sur téléphone. Devient « 🎮 Tap your item, then the glowing pedestal! ».
- Boutons « Next » et « Close » de la carte de box collés (le bouton Next grossit en pulsant). Largeurs ajustées.
- « multiplier 1.00x · floors 1 » → « 1.00x multiplier · 1 floor ».

Trouvé, **laissé pour la phase 2** (disposition de l'écran, pas de la traduction) :
- Sur PC, la fenêtre de chat Roblox s'ouvre en haut à gauche et cache le début du titre de la fouille (capture 02).
- Sur un écran étroit, le bandeau d'aide passe sur le compteur de revenus à droite (capture 06).
- Tailles de texte très inégales d'une carte à l'autre (Island Map : « Video Games · Sand » minuscule) et noms d'objets illisibles dans l'Index : effet de `TextScaled` sans taille maximale.
- La ligne des taux de la « Rare Box » (4 raretés) est petite.

### Relecture (grille §3)
- Serveur maître : aucune logique de jeu modifiée, seulement des textes et le format des nombres. ✅
- Données : rien de changé dans les données sauvegardées. Leaderstats renommés (`Money`, `Floors`), aucun code ne lisait les anciens noms. ✅
- Textes : 0 chaîne française (`check_texts.py`) + relecture à l'œil. ✅
- Le nom interne de l'interface reste `FouillesUI` (jamais visible par le joueur).

### Auto-évaluation
| Critère | Note | Justification |
|---|---|---|
| Ça marche | 5 | Tous les tests passent, aucune erreur de script ; parcours complet joué sans blocage. |
| Incassable | 5 | Aucune logique serveur touchée ; `selftest` identique avant/après. |
| Lisible à 10 ans | 4 | Textes courts et simples. Les problèmes restants (tailles de texte, chevauchements) viennent de la disposition actuelle, prévue en phase 2. |
| Mobile | 4 | Le bandeau trop long est corrigé ; la fenêtre de chat qui cache un titre et le chevauchement en écran étroit restent pour la phase 2. |
| Joli | — | Hors sujet de cette phase (style en phase 2). |
| Fidèle à la vision | 5 | Tout le jeu en anglais, noms validés par l'auteur appliqués à l'identique. |

### Validation
- ✅ Validée par l'auteur le 2026-11-30.

---

## Phase 2 — Nouveau style d'interface (2026-11-30, validée)

### Décisions de l'auteur
- Argent + jetons + bonus amis : **en haut à droite** (le bas gauche est la zone du joystick sur téléphone).
- Police : **FredokaOne partout**. Icônes : **emojis pour l'instant**, icônes dessinées plus tard.
- **Ouvrir une box lance directement la roue**, pas d'écran intermédiaire ; contenu et taux visibles dans l'Index (onglet Boxes, phase 9). Script mis à jour (phases 6 et 9).
- Planche v2 **refusée** : « tons trop fades » → couleurs bien plus vives, jeu beaucoup plus lumineux.
- **Caméra et déplacements de Roblox par défaut** : la vue plongeante fixe est supprimée (`init.client`).

### Fait
- `UIKit` : briques du style v2 (`Theme`, `Role`, `text` à taille plafonnée, `roleButton`, `panel` clair à bandeau cyan et bouton fermer rouge, `tile`, `itemCard`, `counter`, pièce `token` violette, `compact`, `panelSize`, `minTouch`, `textPx`).
- Palette passée en couleurs vives (cyan électrique, vert fluo, jaune, rose-rouge) ; raretés : Common devient **vert vif** (était gris), Rare bleu, Epic violet, Legendary or.
- `tools/Lighting.luau` : éclairage plein soleil (lumière ambiante 70 → 150, ciel bleu sans voile, saturation +30 %, flou désactivé, sol vert vif). Appliqué à la place.
- Mode compact (téléphone) : panneaux plus grands, cibles tactiles ≥ 44 px, textes ≥ 72 % de leur taille PC, menu de droite au-dessus du bouton Saut.

### Auto-vérifications de la planche (défauts trouvés par Claude puis corrigés)
| Défaut | Correction |
|---|---|
| Bouton fermer vide (« ✕ » absent de la police) | « X » |
| Icônes jetons / recherche invisibles ou loin du nombre | pièce violette dessinée + `counter` (icône collée au nombre) |
| Téléphone : boutons de barre 31 px de haut | barre plus haute + `minTouch` → 48 px |
| Téléphone : textes des cartes 8–11 px | `textPx` → 16 px |
| Téléphone : bouton Museum sous le bouton Saut | menu raccourci (bas du menu 442 px < haut du Saut 445 px) |
| Téléphone : bouton fermer 37 px | taille minimale 44 px |
| Éclairage v1 : blancs « brûlés » | exposition 0.25 → 0.05, éclat réduit |
| Petit panneau : bandeau titre minuscule | bandeau de hauteur fixe (≥ 48 px) |

Captures : `docs/captures/phase2/`.

### Application du style à tout le jeu (après validation de la planche v3)
- `UIKit.button` réécrit au style v2 (dégradé vif, contour, reflet, texte blanc à contour) : tous les anciens boutons en profitent sans changement d'appel. Palette sombre (`UIKit.Colors`) ravivée, nouvelle palette claire `UIKit.Light` pour les menus.
- **Menus** (`Panels`) : panneau clair à bandeau cyan et fermer rouge (`UIKit.panel`), textes foncés à taille plafonnée, arbre (nœud acquis = couleur vive pleine), carte (cartes vives, textes à contour, gros emojis), contrat, musée, box, index (objets trouvés en couleur vive), boutique (cartes jaune-orangé), cérémonie.
- **HUD** (`init.client`) : compteurs vifs (argent, revenu, recherche, permis), menus sur 3 colonnes × 2 rangées (cibles ≥ 49 px sur téléphone, au-dessus du bouton Saut), Store / Friends, gros bouton DIG, bandeau d'aide façon référence, salle d'accueil aux cases de couleur de rareté, toasts.
- **Barre de téléportation** Dig / My Museum / Shops : remote `Teleport` (serveur : destination connue, personnage vivant, pas pendant une fouille, 1 fois / 1,5 s) ; `Museum.TeleportTarget` partagé avec `StudioDebug`.
- **Fouille** (`DigUI`) : titre cyan à contour, chrono, écran de fin en panneau clair ; la fenêtre de chat Roblox est masquée pendant la fouille puis rétablie (avec un filet de sécurité en cas d'erreur).
- **Box** (`BoxUI`) : roue façon référence (cartes `itemCard` saturées, aiguille blanche, bouton **Skip** cyan), carte de résultat claire.

### Incident (erreur de Claude, corrigée)
En remplaçant `UIKit.button`, Claude a découpé le fichier entre `function UIKit.button` et `function UIKit.sound` : les 9 fonctions v2 situées entre les deux ont été effacées. Détecté au premier lancement (« attempt to call a nil value »), restauré depuis le commit 2994a7c, vérifié (30 fonctions). Leçon : lister les fonctions du fichier avant et après tout remplacement de plage.

### Tests (en Play)
| Test | Résultat |
|---|---|
| `selftest` / `selftestBroken` | ✅ PASS / 7 sur 7 |
| Console | ✅ aucune erreur du jeu |
| `Teleport` : `nil`, nombre, table, « lune », Instance | ✅ refusés, personnage immobile |
| `Teleport` museum / shops / dig | ✅ arrivée au bon endroit |
| Spam immédiat puis rafale de 20 appels | ✅ délai respecté, 0 accepté pendant le délai |
| Téléportation pendant une fouille | ✅ « Finish your dig first » |
| Chat masqué pendant la fouille, rétabli après | ✅ `Enabled` false puis true |
| `check_texts.py` | ✅ 0 chaîne française |
| Chaque menu ouvert en cliquant (Research + achat, Boxes, roue + Skip, carte, Map, Index, Store, fouille, fin de fouille) | ✅ captures `docs/captures/phase2/v2_*` |

### Mise en situation (skill playtest-jeu-roblox, Leo, scénario de phase)
Rapport complet : `docs/playtests/2026-11-30-phase2-leo.md`.
- « Où est mon argent ? » **1 s** ✅ · « Comment j'ouvre mes box ? » **3 s** ✅ · « Comment je vais à la fouille ? » **6,5 s** ❌ (5 s d'hésitation : deux boutons orange « Dig »).
- Première action amusante 8 s, premier gain 34 s, nouveau but 41 s. 0 blocage, 0 erreur console. Sur PC : 0 texte < 14 px, 0 bouton < 44 px. Téléphone : non vérifié sur le HUD réel.
- **Bug trouvé et corrigé** : sur PC, la fenêtre de chat Roblox (475×184 px en haut à gauche) avalait les clics sur la moitié gauche du « Dig » de la barre. La barre se décale maintenant entre le chat et les monnaies (vérifié : clic au centre → téléportation).
- **Bug trouvé et corrigé** : l'argent s'affichait « 0 » au lieu de « $0 » au tout premier affichage.
- Restent (hors phase 2) : écran de box intermédiaire (phase 6, décidé), règle « dégager une box entière » cachée dans une phrase de 9 mots (phase 10), plusieurs pastilles « ! » à la fois (phase 10), icône 💾 de la « Golden Cartridge » (à revoir avec les icônes dessinées).

### Auto-évaluation
| Critère | Note | Justification |
|---|---|---|
| Ça marche | 5 | Tous les tests passent, console propre, chaque menu ouvert en vrai. |
| Incassable | 5 | `Teleport` : 5 arguments invalides refusés, délai respecté sous rafale, interdit pendant une fouille. |
| Lisible à 10 ans | 4 | Argent 1 s, box 3 s ; la fouille à 6,5 s à cause des deux « Dig » (décision demandée à l'auteur). |
| Mobile | 3 | Règles du mode compact vérifiées sur la planche simulée en 812×375, **pas sur le HUD réel** : il faut l'émulateur de téléphone de Studio (réglage manuel de l'auteur). |
| Joli | 4 | Style vif validé sur la planche v3, appliqué partout ; murs du musée encore « brûlés » (carte refaite en phase 3). |
| Fidèle à la vision | 4 | Tout le prévu est fait ; l'écran de box intermédiaire reste jusqu'à la phase 6, comme convenu. |

### Décisions de l'auteur après la mise en situation
- Deux boutons « Dig » : **gardés, à revoir en phase 3** (la fouille passe au centre de la place ; le gros bouton n'apparaîtra que là-bas). Ajouté aux points d'attention de la phase 3.
- Téléphone : l'auteur teste lui-même le HUD réel avec l'émulateur de Studio et fait son retour.

### Validation
- 2026-11-30 : l'auteur passe à la phase 3 (« passons à la phase 3, on fera les tests après »). **Phase 2 validée, test du HUD réel sur téléphone reporté** : à faire par l'auteur avec l'émulateur de Studio avant la fin de la refonte (rappel en phase 11 au plus tard).

## Phase 3 — La nouvelle ville (en cours, 2026-11-30)

### Décisions de l'auteur
- Place centrale de **200 studs** de diamètre (au lieu de 160), tapis roulant **dans un seul sens** (horaire vu de dessus), décor **ville-jouet colorée**, **un seul grand bac** de fouille au centre (la région se choisit toujours dans le menu Map).
- Tests sur téléphone de la phase 2 : reportés (« on fera les tests après »).

### Passe « boîtes grises » (étape 1)
- `tools/BuildMap.luau` réécrit : bac de fouille (rayon 28) → 3 stands (rayon 62 : Box Shop, Sell, Upgrades, entre les musées pour laisser les allées libres) → place (rayon 100) → tapis roulant (100 à 112, 72 segments aux couleurs alternées) → trottoir (jusqu'à 128) → 6 terrains de 100 × 110 : allée d'entrée 15, musée vitré 70 × 60 × 16 (baies vitrées, cadres et toit à la couleur du musée, verrière), arrière-boutique 70 × 35 (dépôt des box côté musée, 4 emplacements de foreuses au fond).
- Nouveau `CityService` : vitesse du tapis (`Config.City.walkwaySpeed` = 20), zone de fouille, points d'arrivée Dig / Shops.
- `DigService` : on ne creuse que dans le bac (marge `Config.City.digZoneMargin` = 6), sauf la toute première fouille du tutoriel. Message « Go to the dig site first! ».
- **Un seul « Dig » à la fois** : le gros bouton DIG n'apparaît que dans le bac (ou pour la 1re fouille du tutoriel) ; ailleurs le « Dig » de la barre pulse ; dans le bac il devient gris. Ancien carré de fouille par terrain et son `ProximityPrompt` supprimés.
- Étages de renaissance : empilés au-dessus du musée (verre + cadres de couleur, « FLOOR n ») ; visuels seulement jusqu'à la phase 4 (ascenseur).
- `StudioDebug` : nouvelle commande `floors n`.
- Pièces dans Workspace : 444 (ville vide, sans décor).

### Premiers tests (en Play)
| Test | Résultat |
|---|---|
| Tapis : personnage posé dessus, 3 s | ✅ rayon stable (106,0 ± 0,1), vitesse mesurée 20,2 studs/s, tour ≈ 33 s |
| Téléportation dig / shops / museum / dig | ✅ dans le bac (r = 10 et 11), devant le Box Shop (r = 44), devant son musée |
| Gros DIG dans le bac / hors du bac | ✅ visible + « Dig » de la barre gris / caché + « Dig » de la barre orange qui pulse |
| `StartDig` hors du bac | ✅ refusé : « Go to the dig site first! » |
| `floors 2` / `-1` / `abc` | ✅ 2 étages construits / refusé / refusé |
| `selftest` | ✅ PASS, 11 groupes |
| Console | ✅ avertissements connus seulement |

Captures : `docs/captures/phase3/grisee_*.jpg`. **En attente : validation intermédiaire de l'auteur sur les tailles et l'emplacement des éléments.**


### Lot de modifications de l'auteur après la passe « boîtes grises » (2026-11-30)
Demandes de l'auteur (capture de référence : sols vert vif en damier à gros tenons carrés, allées saumon,
arbres et caisses en cubes) et réponses aux questions :
- **Plus de verre du tout** : musée ouvert (sol, piliers et toit de couleur), on traverse tout.
- **Box : minuteur puis tap** (Basic 10 s, Rare 30 s, Epic 1 min, Legendary 2 min ; 1re box du tutoriel 3 s).
- **Décor : classiques de musée** (squelette de T-rex, pyramide à degrés, grande tête de pierre, ruines) + arbres,
  buissons et caisses en briques comme sur la référence.
- Style LEGO : textures à tenons créées par Claude (`assets/textures/make_textures.py`), envoyées sur Roblox,
  ids dans `Config.Textures`.

Fait (ce lot touche aussi des étapes prévues en phases 4 et 6, à la demande de l'auteur) :
| Demande | Fait |
|---|---|
| Barre de téléport : Dig + My Museum, collée en haut | Bouton Shops retiré, barre à 2 px du haut |
| Inventaire collé en bas | Nouvelle **barre d'objets** (5 cases + 🎒 sac) au ras du bas ; gros DIG juste au-dessus |
| Tapis : flèches + mouvement visible | Texture chevron sur chaque segment, défilement côté client à la vitesse du tapis (sens vérifié vu de dessus) |
| Plus de vitrines, murs traversables | Plus aucun verre ; piliers, toit, enseigne sans collision ; étages : garde-corps invisibles seulement en hauteur |
| Pas de socle : choisir dans la barre, poser au sol, R pour tourner, 1-5 sur PC | Mode pose (`Build.luau`) : fantôme vert/rouge sur une grille de 4 studs, clic = poser, R = quart de tour, Échap/Q = annuler ; téléphone : fantôme devant le perso ou là où on touche + boutons Rotate/Place/Cancel. Serveur : `PlaceItem`, `StoreItem`, `SetHotbar`. Socles P1..P10, `BuyPedestal`, `PlaceArtifact` supprimés |
| Petits bonshommes qui sortent du sol par un bloc central | Visiteurs mini (≈ 2 studs), sortent du bloc `VisitorSpawn` au centre, vont devant chaque objet (face avant), paient, replongent |
| Arrière doublé, sans murs, dépôt de la largeur de la maison | Terrain 100 × 145 (arrière 70 de profondeur), plus de murs, zone `BoxDeposit` 68 × 28 |
| Sol style LEGO | Damier de tenons sur pelouses, sols des musées, arrière, place ; tenons sur trottoir, allées, décor |
| Monde trop vide | ~40 éléments de décor sur la place et entre les terrains |
| Box : dig → inventaire → déposer à l'arrière → ouvrir | Box dans la barre/sac, `DropBox` (près de la zone, case libre, max 10), minuteur affiché au-dessus, `OpenDeposit` (tap) → roue + carte. Ouverture directe depuis le menu supprimée |
| Fouille : la case disparaît par couches | 2 couches mini par case, dégâts 1,25 qui débordent sur la couche suivante : 1er coup = moitié de la 1re couche, 2e = fin de la 1re + début de la 2e, encore 2 coups. Trou qui grandit au centre de la case. Le nombre de couches n'est pas envoyé au client (il trahirait les grosses box) |
| Arbre : 4-5 niveaux par amélioration | 13 compétences, 3 à 5 niveaux (prix × 1,6 à 2 par niveau), pastilles de niveau, bouton Upgrade. Anciennes sauvegardes migrées (v2) |
| Ascenseur dans un coin après la renaissance | Plateforme dans le coin arrière gauche de chaque étage, invite « Change floor » (E) → menu des étages (verrouillés montrés) ; on arrive tourné vers le centre ; les planchers au-dessus du joueur deviennent non solides chez lui (la caméra ne se colle plus au plafond) |

Données : `version = 2`, `placed["<uid>"] = { id, f, x, z, r }`, `hotbar["1".."5"]`, `deposits["<uid>"]`, `nextUid`,
`nodes[id] = niveau`. Migration : objets des socles rendus à l'inventaire, anciens nœuds convertis en niveaux.

### Tests du lot (en Play)
| Test | Résultat |
|---|---|
| `selftest` / `selftestBroken` | ✅ PASS (12 groupes) / 11 défauts trouvés sur 10 injectés (nouveaux contrôles : objets posés, barre, dépôts, niveaux) |
| Tutoriel 0 → 2 en jouant (fouille, carte, barre, pose au sol avec R, achat recherche) | ✅ objet posé `r = 1`, étape 2 |
| Arbre : 3 achats successifs du même nœud | ✅ coûts 1 → 2 → 3, puis « Upgrade 5 », Lv 3/5 |
| Fouille : 1, 2, 3 coups sur 3 cases | ✅ trou à 62 %, couche 1 finie + trou 25 %, trou 87 % |
| Dépôt de 2 box, minuteurs, ouverture au clic | ✅ après correction (clic sur tout le modèle) : roue + carte |
| Ascenseur rez-de-chaussée → étage 2, pose à l'étage | ✅ arrivée à y = 21,4 (debout), objet `f = 1` |
| Flèches du tapis | ✅ après 2 corrections : défilement 20 studs/s dans le sens de la marche |
| Exploits : 22 appels invalides (hors grille, hors limites, bloc visiteurs, ascenseur, étage verrouillé, rotation 7, objet non possédé, NaN, table, étage 0,5, uid inconnu, case de barre 9, réf. inventée, box inconnue, trop loin, box d'un autre, ascenseur d'un autre musée / loin / étage verrouillé / 0,5) | ✅ tous refusés |
| Double pose sur la même case | ✅ « Something is already here » |
| Rafale de 30 poses sans attente | ✅ 1 acceptée, 29 refusées (délai 0,12 s) |
| 100 poses aléatoires (2 étages, rotations) puis `selftest` | ✅ 27 posées / 73 refusées à raison (étage verrouillé, cases interdites), PASS |
| Console | ✅ aucune erreur du jeu (avertissement DataStore connu ; un asset 203785492 du ciel déjà présent) |
| `check_texts.py` | ✅ 0 chaîne française |

Bugs trouvés et corrigés pendant les tests : clic sur une box sans effet (couvercle/ruban recouvraient la pièce
cliquable) ; flèches immobiles (le jeu charge la carte par morceaux : la liste des flèches était vide au démarrage) ;
flèches à l'envers (image retournée, sens de défilement inversé) ; sortie d'ascenseur tournée vers l'extérieur ;
objets trop plats ; symbole « ⟳ » absent de la police (→ 🔄) ; Config en cache dans BuildMap en Édition.

Non vérifié : téléphone (boutons Rotate/Place, toucher le sol), plusieurs joueurs, équilibrage de la fouille à 4 coups
par case avec 20 s (il sera plus dur d'extraire une box entière : à surveiller au prochain playtest).

Captures : `docs/captures/phase3/v3_*.jpg` (15). Pièces dans Workspace : ≈ 805.
**En attente : retour de l'auteur sur ce lot.**

### Deuxième lot de retouches de l'auteur (2026-11-30)
Demandes (avec 6 captures de référence) et décisions :
- Icônes et objets faits **dans Blender** (pas de gros blocs avec un emoji) → **vrais modèles Blender** pour les objets du musée.
- Enseigne du musée illisible → la refaire, façon enseigne de boutique.
- HUD façon référence (icônes 3D sans boîte, panneaux à bandeau), palette **sable + turquoise égyptien + or**, **jamais de couleurs pâles**.
- **Classements** visiteurs / argent / likes → **panneaux sur la place**.
- Arbre de compétences façon référence (nœuds reliés, détails en bas), en forme de **squelette de T-rex**.
- Le tutoriel donnait un objet avant la box : il doit suivre la vraie boucle.

Fait :
| Demande | Fait |
|---|---|
| Icônes Blender | `assets/blender/build_assets.py` (Blender 5.3 sans interface) : 25 objets + 14 icônes de HUD + 4 box, modélisés en primitives arrondies, contour sombre, rendu EEVEE 512 px transparent. 43 icônes envoyées sur Roblox (`Config.Icons`, `assets/blender/icon_ids.json`). Planche : `docs/captures/phase3/v4_10_icones_blender.png` |
| Objets 3D dans le musée | 25 FBX exportés (une pièce par couleur, nom `NN_R_G_B_F`). **Envoi bloqué** : le dossier `assets` doit être autorisé dans les permissions MCP de l'Assistant. `tools/ImportItemModels.luau` est prêt (import + recoloration → `ReplicatedStorage.ItemModels`), `Visuals.item` les utilise dès qu'ils existent. En attendant : bloc à tenons avec l'icône 3D en façade |
| Enseigne | Panneau turquoise 28 × 8, cadre en briques or, « NOM'S » en or + « MUSEUM » en blanc à gros contour, ligne étages/likes |
| HUD | Menus et Store/Friends en icônes 3D + libellé à contour, sans fond ; argent/recherche/permis avec icônes 3D ; Dig/My Museum et DIG avec pioche et musée 3D ; barre d'objets et sac en icônes 3D ; icônes préchargées à l'arrivée |
| Panneaux | Corps sable, bandeau turquoise avec frise or, cadre or épais ; cartes, roue, sac, index en icônes 3D ; sols des musées et place en couleurs franches |
| Bandeau de quête | Parchemin 3D + « STEP n/5 » en or + objectif en blanc (remplace le bandeau gris) |
| Classements | 3 panneaux en briques sur la place (Top Visitors, Top Money, Top Likes). `LeaderboardService` : OrderedDataStore une fois publié (tous les joueurs), sinon joueurs du serveur ; valeurs en direct toutes les 10 s. Nouvelles stats sauvegardées : `stats.visitors`, `stats.earned`, `likes` (les likes ne repartent plus à 0 à chaque session) |
| Arbre T-rex | 20 compétences + Lab (hanche) : colonne/cou/crâne = Fouille, côtes et queue = Musée, pattes = Box, bras = Permis ; os entre les compétences (gris → clairs une fois achetées), nœuds ronds couleur de branche, coût ou niveau dessous, molette = zoom, glisser = déplacer, bandeau de détails en bas. Nouvelles compétences : Lucky Strike (case entière d'un coup), Golden Pickaxe, Treasure Nose, Comfy Benches, Gift Shop, Double Find (2e objet), Bigger Drop Zone (+2 places de dépôt) |
| Tutoriel = boucle de jeu | 1 creuser (la case qui brille cache une **box**) → 2 la poser derrière le musée → 3 l'ouvrir (3 s, toujours la manette) → 4 poser l'objet → 5 acheter une compétence. Flèche au sol à chaque étape, HUD qui se dévoile au fil des étapes |

Tests (en Play) : tutoriel joué en entier de l'étape 1 à 5 ✅ ; arbre : 4 achats, branches colorées, os éclairés ✅ ;
classements remplis en direct (29 visiteurs, $28) ✅ ; `selftest` PASS (nouveaux contrôles `likes`, `stats.visitors`,
`stats.earned`), `selftestBroken` 11/10 ✅ ; console sans erreur du jeu ✅ ; `check_texts.py` 0 ✅.
Corrigé en route : arbre minuscule (taille mesurée pendant l'animation d'ouverture → tout en proportions),
os peu visibles, carte de box qui chevauchait le texte de fin de fouille, icônes vides au 1er affichage (préchargement).
Note : Rojo signale qu'il ne trouve pas `ServerStorage.Tools` (dossier recréé à la main) ; les outils se chargent
par le petit serveur HTTP local (voir CLAUDE.md).

Captures : `docs/captures/phase3/v4_*.jpg`.

### 2026-11-30 — Arbre de recherche refait (demande de l'auteur)

Demande : partir d'un point de base, ne pas voir tout l'arbre (il se révèle à chaque achat), un point par niveau
(les 5 niveaux d'une amélioration = 5 points distincts), parties par catégorie reliées par un seul point
(Fouille au départ, puis Musée, Chance…), et une interface réduite à un grand cadre noir à fermer, avec seulement
le nombre de points de recherche ; les effets n'apparaissent qu'au clic sur un point.

Fait :
- `Config.TreeSeries` : 24 suites → 75 points générés (`shovel_1`..`shovel_5`, etc.), placés sur une grille.
  Camp (🏕️, gratuit) au centre. **Fouille** visible dès le départ (Stronger Shovel, Longer Digs, Treasure Sense,
  Power Dig, Lucky Strike, Golden Pickaxe, Workers 📜). Trois **portes** (un seul point qui relie la partie) :
  🏛️ Museum Wing après Longer Digs II, 🧿 Lucky Charm (Chance) après Treasure Sense III, 🧰 Box Workshop après
  Stronger Shovel V. Coût total : 229 points de recherche.
- Points de recherche : +1 par nouvel objet **et +1 à chaque montée de niveau d'un doublon** (avant : seulement
  au niveau max, soit 50 points pour tout le jeu, trop peu pour 75 points). Réglable dans `Config.Research`.
- Serveur : un point = un achat, il faut le(s) point(s) d'avant. Sauvegardes v3 : migration des anciens niveaux
  (`shovel = 3` → `shovel_1..3`) en offrant les points qui y mènent.
- Interface : cadre noir plein écran, 🔬 (et 📜 s'il y en a) en haut à gauche, X rouge en haut à droite. On ne
  voit que les points achetés (couleur de la partie) et achetables (sombres, bord coloré, qui pulsent si on peut
  payer). Toucher un point → fiche en bas (nom, effet, bouton Buy) ; toucher le vide la ferme. Glisser = déplacer,
  molette / pincer = zoom. Un nouveau point apparaît avec un saut ; une nouvelle partie est annoncée
  (« New research area: Museum! »).
- `selftest` : nouveau contrôle « point acquis sans le point d'avant » ; `selftestBroken` 12/11 ✅.

Tests (en Play) : cadre noir avec seulement Camp + 2 points ✅ ; clic → fiche, achat → Shovel II révélé ✅ ;
14 achats d'affilée → 3 annonces de nouvelles parties ✅ ; glisser + zoom ✅ ; toucher le vide ferme la fiche ✅ ;
X ferme ✅ ; `selftest` PASS ✅ ; console sans erreur du jeu ✅ ; `check_texts.py` 0 ✅.
À voir : la molette zoome aussi la caméra 3D derrière le cadre ; pincer non testé sur un vrai téléphone.

### Troisième lot de retouches de l'auteur (2026-11-30)
| Demande | Fait |
|---|---|
| Structure rose → plus métallique, avec un toit | Charpente en acier (poteaux `Metal` + pieds, poutres et bord de sol en tôle striée), y compris étages et ascenseur. Toit à deux pans en tôle nervurée, faîtage, gouttières, pignons vitrés (`MuseumService.buildRoof`), posé sur le dernier étage et qui monte avec les étages. Non solide ; le client l'efface (85 %) quand on est dessous pour voir le musée |
| Visiteurs qui tombent du plafond | Ils tombent du plafond du rez-de-chaussée à un endroit au hasard (rebond), visitent, puis remontent d'un bond. Bloc central supprimé, la case du centre redevient libre (`Config.Place.reserved`) |
| Monde = une île, couleurs plus nuancées | Le Baseplate devient la mer (plus basse) ; île ronde en herbe de 300 de rayon + plage ; 70 taches d'herbe claire/foncée. Palette plus profonde (sable ocre, terre cuite, herbe moins fluo), chaque dalle légèrement différente (`tint`). Saturation de l'éclairage 0,3 → 0,12, ombres un peu plus marquées. Sol du musée 1 : brun au lieu de rose |
| Pas de fenêtre en fin de fouille | Plus de panneau « Dig complete » ni de carte : gros message au centre (« 📦 +1 BOX! », nom de l'objet trouvé ou « No whole box... ») qui va se ranger sous la barre de téléportation puis s'efface. Le tracé au sol mène ensuite au dépôt (box), à la box prête ou à la salle (objet), tutoriel ou non ; « My Museum » clignote quand on est loin |
| Retirer l'onglet Bag | Sac supprimé (bouton, panneau). La barre de 5 cases se remplit toute seule côté serveur (`HotbarClean`) ; ce qui ne tient pas attend qu'une case se libère (« +N waiting » à droite de la barre). Les taux de drop, qui étaient dans le sac, s'affichent quand on tient une box |
| Emojis plutôt qu'icônes 3D dans le HUD | 💰 argent, 💵 revenu, 🧪 recherche, 📜 tokens, 🔬 Research, 📖 Index, 🗺️ Map, 🏛️ Museum, 🛒 Store, 👥 Friends, ⛏️ Dig. (Les icônes Blender restent pour les objets et les box.) |
| Revenu, recherche, tokens en bas à gauche | Colonne en bas à gauche (sur téléphone : un peu plus haut, au-dessus du joystick) ; l'argent reste en haut à droite |

Tests (en Play) : `selftest` PASS, `selftestBroken` 12/11 ✅ ; visiteur suivi : y 16 → 1,5 avec rebond ✅ ; toit présent et
effacé sous le toit ✅ ; fin de fouille : message puis rangement sous la barre ✅ ; barre remplie auto (5 cases + « +3 waiting ») ✅ ;
taux affichés en tenant une box ✅ ; console sans erreur du jeu ✅ ; `check_texts.py` 0 ✅.
Corrigé en route : une retouche du texte d'aide des box n'avait pas été appliquée (indentation), refaite.
Non vérifié : rendu sur téléphone (position de la colonne en bas à gauche par rapport au joystick).
→ Retour de l'auteur : « encore des retouches » (lot suivant).

### Quatrième lot de retouches de l'auteur (2026-11-30)
| Demande | Fait |
|---|---|
| Visiteurs : arrivent, tombent et repartent du même bloc | Trappe en acier bordée de jaune au plafond du rez-de-chaussée (centre) : le visiteur en tombe, visite, revient dessous et y remonte d'un bond. Case du centre de nouveau réservée (zone d'atterrissage) |
| Toit plat (plusieurs étages), intérieur éclairé | Toit plat en tôle striée avec rebord, posé sur le dernier étage. Toit et planchers d'étage ne font plus d'ombre ; 4 plafonniers (néon + SurfaceLight) à chaque étage |
| Au début : pas de gros DIG, apparition devant le bac + tracé jaune | Nouveau joueur (tutoriel 0) posé sur la place devant le bac, côté de son musée, caméra derrière lui ; tracé jaune jusqu'au sable. Le gros DIG n'apparaît que dans le bac (serveur : on ne creuse que dans le bac, tutoriel compris) |
| Objet tenu à la main, tutoriel plus simple | Case choisie = petite copie de l'objet (ou de la box) soudée à la main droite. Textes : « Walk to the sand and tap DIG! », « Put your box on the blue zone! », « Tap your box to open it! », « Put your item in your museum! », « Buy a skill in Research! » ; aides de pose raccourcies |
| Box : seulement dans le Box Drop, pas de rotation | Visée limitée à la zone de dépôt (plus le sol arrière) ; bouton Rotate caché et touche R ignorée pour une box |
| Logo de la touche R pour Rotate | Touche « R » dessinée dans le coin du bouton Rotate (claviers) |
| Plus rien en haut à droite | Colonne en bas à gauche : 🛒 Store, puis 💰 argent total, juste dessous 💵 argent/s, puis 🧪 recherche, 📜 tokens |
| Moins d'éléments à l'écran | Flanc droit : Research et Index seulement. Friends supprimé. Bouton Museum retiré : le panneau du musée (ouvriers, renaissance) s'ouvre par l'invite « Manage museum » à l'entrée de SON musée |
| La carte seulement au DIG | Après le tutoriel, DIG ouvre « Where do you dig? » : « ⛏️ Dig here! » sur chaque région possédée (choisit la région puis lance la fouille), déblocage des suivantes au même endroit |

Tests (en Play) : nouveau joueur à 40 studs du centre, face au bac, tracé jaune visible, DIG absent hors du bac puis présent
dedans ✅ ; toit plat + étage + plafonniers + trappe (captures) ✅ ; objet en main, Rotate avec « R » ; box en main, Rotate caché,
taux affichés ✅ ; DIG → carte → « Dig here! » → fouille ✅ ; panneau du musée par l'invite de l'entrée ✅ ; pose au centre refusée ✅ ;
`selftest` PASS, `selftestBroken` 12/11 ✅ ; console sans erreur du jeu ✅ ; `check_texts.py` 0 ✅.
Corrigé en route : boucle client qui plantait quand le musée n'était pas encore chargé (streaming : le joueur apparaît loin de
son musée) ; tracé qui passait sous le sable ; DIG qui sautait la carte (le clic était pris pour « vient de la carte ») ;
taches d'herbe qui transparaissaient dans les musées (plus aucune sous un terrain).
Non vérifié : tutoriel complet rejoué de bout en bout avec ces changements, l'objet tenu n'est visible que par soi (pas par
les autres joueurs), téléphone.
**En attente : retour de l'auteur sur ce lot.**

### Cinquième lot de retouches de l'auteur (2026-11-30)
| Demande | Fait |
|---|---|
| Recentrer Place / Cancel quand il n'y a plus que deux boutons | Box en main (pas de Rotate) : Place et Cancel se recentrent ; avec un objet, les trois boutons reprennent leur place |
| Sol du musée blanc | Sols des 6 musées blancs (238, 238, 234) ; les étages reprennent la couleur du sol |
| Index façon livre / « pokédex » | Livre en cuir à deux pages : à gauche les mondes (onglets : emoji ou 🔒, nom, x / n, 🏆), à droite les objets du monde choisi dans un encadré qui défile, 3 cartes par ligne (numéro, image, nom, rareté, niveau ; « ? » et « ??? » de la couleur de rareté si pas trouvé). Le monde ouvert reste choisi d'une ouverture à l'autre |

Tests (en Play) : index ouvert, changement de monde, défilement, 3 colonnes ✅ ; box en main : Place / Cancel centrés ✅ ;
sol blanc ✅ ; `selftest` PASS ✅ ; `check_texts.py` 0 ✅.
Corrigé en route : cartes de l'index trop grandes puis minuscules (taille calculée pendant l'animation d'ouverture, puis
toile de défilement de largeur nulle) → proportions + contrainte de format.
Note : pendant ce lot, `Config` (objets supplémentaires, `a.number`) et la numérotation de l'index ont été modifiés en
parallèle par ailleurs ; pas touché à ces changements.
**En attente : retour de l'auteur sur ce lot.**

### 2026-11-30 — Modèles 3D téléchargés (consoles et manettes)

| Demande | Fait |
|---|---|
| Mettre 10 modèles GLB (Sketchfab) dans le jeu | 9 modèles distincts (les 2 PS Vita étaient identiques). Remplacent Pixel Controller (manette 8BitDo), Arcade Joystick (stick 8BitDo), Pocket Console (Gameboy) ; **6 nouveaux objets en région 1** (choix de l'auteur) : Woodgrain Console (Common), Gray Disc Console (Common), Slim Disc Console (Rare), Widescreen Handheld (Rare), Slim White Console (Epic), Next-Gen Tower (Legendary). Région 1 : 11 objets |
| Logos | Effacés (choix de l'auteur) : `assets/models/clean_textures.py` repeint SONY, PS4, PS2, Atari, 8BITDO, étiquettes ; écran d'accueil de la Vita remplacé par un dégradé bleu ; logos en relief de la PS4 retirés |
| Conversion | `assets/blender/import_glb.py` : une pièce, simplifiée (≤ 8 000 triangles ; PS5 en 8 pièces par couleur), texture unique, icône même style. 9 FBX envoyés (Open Cloud, approuvés), textures et icônes envoyées ; `tools/ImportItemModels.luau` pose la texture → `ReplicatedStorage.ItemModels` (place sauvegardée, v3) |
| Taille au sol | `Visuals.item` : les objets plats ne dépassent plus 1,8 × leur hauteur de rareté en largeur |
| Index | Numéros `#001…` = rang dans `Config.Artifacts` (n'est plus « 5 par région ») |

Tests : rangée des 9 modèles vue dans Studio (faces avant vers -Z, textures OK) ✅ ; `selftest` PASS ✅ ; `check_texts.py` 0 ✅.
À décider : le modèle Atari est sous licence CC-BY-NC (non commercial) → à remplacer avant les gamepasses.
Crédits CC-BY à afficher (liste : `assets/models/CREDITS.md`).

### 2026-11-30 — Trésors non cliquables + lot 2 de modèles 3D

| Demande | Fait |
|---|---|
| Les trésors ne sont plus cliquables | Plus de ClickDetector sur les objets posés (`MuseumService`), clic et panneau d'infos retirés côté client (`C.onItemClicked`, `Panels.itemInfo`). Conséquence : le bouton « Take back » (reprendre un objet) n'existe plus — le remote `StoreItem` reste en place côté serveur |
| Infos sous « Lv N » | L'étiquette au-dessus de chaque objet affiche « Lv N » puis « +$X/s » en vert (part de l'objet dans le revenu : valeur ÷ intervalle des visiteurs). Mise à jour à la pose et chaque seconde (recherche, collections, prestige). Vérifié : somme des étiquettes = revenu du HUD (+$230/s) |
| 18 modèles GLB | r3_ordi (Bubble Computer) ← iMac G3. **17 nouveaux objets** : région 1 (manettes et consoles) 11 → 18, région 3 (téléphones, ordinateurs, matériel de PC) 5 → 15. Logos effacés (Apple, Xbox, SONY, HyperX, IBM, GTXMAN, ROG/GeForce en relief) ; fond d'écran du portable (personnage de dessin animé) remplacé |
| Conversion | `import_glb.py` : mode « colors » qui regroupe les pièces de même couleur et partage le budget de triangles ; couleurs lues dans le GLB ; pièces parasites retirées (personnage à côté du portable, cube perdu, logos 3D) |

Tests : `selftest` PASS ✅ ; 0 ClickDetector sur les objets posés ✅ ; étiquettes et revenu vérifiés en Play ✅ ; `check_texts.py` 0 ✅ ; place sauvegardée (v8).
Défauts connus : Series X avec quelques facettes en biais (géométrie d'origine) ; carte graphique peu lisible sur sol blanc.
Licences non commerciales : r1_bois, r1_media, r1_monolithe, r3_notch, r3_tour (voir `assets/models/CREDITS.md`).

### 2026-11-30 — Lot 3 de modèles 3D

4 modèles : Prototype VR Headset (r5_vr) ← casque VR ; nouveaux objets Motion Console (r1_mouvement, Rare, Wii),
Big Black Box (r1_gros, Epic, Xbox 1re génération), Pro Tablet (r3_tablette, Epic, iPad Pro). Région 1 : 20 objets, région 3 : 16.
Logos retirés : pomme au dos de l'iPad, lettres « XBOX » en relief. `import_glb.py` : une pièce trop lourde (> 19 000 triangles)
est coupée en morceaux avant simplification (la Xbox d'origine en avait 470 000). Tous en CC-BY-4.0.
Tests : `selftest` PASS ✅, rendu vérifié dans Studio ✅, `check_texts.py` 0 ✅.

### 2026-11-30 — Marques parodiques, vraie taille, socles

| Demande | Fait |
|---|---|
| Noms parodiques | Patatstion (PlayStation), TIBOX (Xbox), INT ENDO (Nintendo), BLOXSUNG (Samsung), PAPLE (Apple) : 22 objets renommés (ex. « Patatstion 5 », « TIBOX Series X », « PAPLE Phone 18 Pro », « BLOXSUNG VR Headset ») |
| Vraie taille | Chaque objet a `size` (plus grande dimension, en mètres) ; affiché à `size × Config.Display.studsPerMeter` (4). Fauteuil 5,2 studs, téléphone 0,6 stud. Largeur bornée au dessus du socle (3,4) |
| Socle | Cube blanc 3,6 × 2,5 × 3,6 à tenons sous chaque objet posé (`Config.Pedestal`) ; pas de socle pour l'objet tenu en main. Paliers de couleur à faire plus tard |
| Écran incurvé | Nouvel objet Curved Monitor (r3_ecran, Rare, CC-BY-4.0) |

Corrigé en route : le pivot du modèle suivait la pièce principale (socle enfoncé dans le sol) → `PivotOffset` réglé sur le bas du socle.
Tests : `selftest` PASS ✅, objets posés vérifiés en Play (socles au sol, tailles réelles) ✅, `check_texts.py` 0 ✅.

### 2026-11-30 — Seulement les modèles de l'auteur, nouvelle répartition des mondes

Décisions de l'auteur : on retire tous les objets faits dans Blender (cartouche, borne, musique, jouets, reliques…),
on ne garde que les 32 modèles 3D fournis. Répartition voulue (46 places) :
monde 1 = 5 C / 2 R / 1 E ; monde 2 = 5 C / 1 R / 1 E / 1 L ; prestige à la fin du monde 2 ;
monde 3 = 3 C / 3 R / 3 E / 1 L ; monde 4 = 5 C / 3 R / 2 E / 2 L ; monde 5 = 2 R / 2 E / 4 L. Le monde 1 doit aller vite.

| Fait | Détail |
|---|---|
| Mondes 1 à 3 complets | 1 Pixel Beach « Retro Games », 2 Console Forest « Consoles », 3 Tech Quarry « Phones & Computers » |
| Mondes 4 et 5 incomplets | 4 Gamer Town : 2 R, 1 E, 1 L posés (manquent 5 C, 1 R, 1 E, 1 L) ; 5 Legend Volcano : 2 L (manquent 2 R, 2 E, 2 L) |
| Prestige | Possible quand 5 objets différents du monde 2 sont trouvés (`Config.Prestige.requiredFinds`) ; mondes 3 à 5 : `minPrestige = 1` |
| Monde 1 plus rapide | 1 à 2 couches, couche plus tendre (1,5), monde 2 à $250 |
| Tirages | Une rareté absente d'un monde donne la plus proche (en dessous, sinon au-dessus) ; trouvailles libres de la fouille en Rare si pas de Common |

Tests : tirages des 4 box × 200 dans chaque monde (bon monde, pas d'erreur) ✅ ; prestige refusé avant 5 trouvailles,
accepté après ✅ ; monde 3 refusé avant prestige, accepté après ✅ ; `selftest` PASS ✅ ; `check_texts.py` 0 ✅.
Non vérifié à l'écran : les nouveaux textes des menus Carte / Prestige.

### 2026-11-30 — Simulation de l'économie actuelle (avant refonte « incrémental »)

Simulateur : `tools/sim/economy_sim.py` (reprend les règles des services et les valeurs de `Config`, 40 parties par profil,
3 profils : enfant sur mobile, joueur moyen, joueur actif PC). Résultats (médianes, joueur moyen) :

| Temps | Argent | Revenu/s | Objets trouvés |
|---|---|---|---|
| 5 min | 4,4K | 67 | 10 |
| 10 min | 60K | 237 | 14 |
| 30 min | 770K | 650 | 16 (tout) |
| 1 h | 2,4M | 820 | 16 |
| 3 h | 9,9M | 864 (plafond) | 16 |

Constats : prestige possible dès **3 à 7 min** (avec ~$5–6K) ; revenu **plafonné à ~860/s** après ~1 h (tous les objets
au niveau 5, rien d'autre à acheter) ; l'argent n'a presque **aucun usage** (monde 2 = $250, ouvriers = $5 250 au total) ;
la recherche (seule vraie progression) est bornée à ~78 points par partie pour un arbre de 229 points.

### 2026-11-30 — Caisse 3D pour les box

Modèle « Crate » (PhoenixGod, CC-BY-4.0) : une seule pièce, teintée selon la rareté de la box (vert Basic, bleu Rare,
violet Epic, or Legendary) par `Visuals.box` ; tailles 3 / 3,4 / 3,8 / 4,3 studs. Nouvelles icônes `box_*` (même caisse
en 4 couleurs) pour la fouille, le sac et la barre d'objets. Tests : 4 box déposées puis ouvertes en Play ✅, `selftest` PASS ✅.

### 2026-11-30 — Proposition d'économie « incrémental » (simulée, pas encore codée)

Paliers voulus par l'auteur : monde 2 vers **$50K à ~5 min**, prestige 1 (fin du monde 2) à **$100M vers ~35 min**,
puis de grands nombres. Simulateur : `tools/sim/economy_sim_v2.py` (valeurs dans `P`), `tools/sim/tune.py` (résumé),
`tune_cli.py`, `search.py`, `search2.py` (recherche de réglages).

Règles proposées : valeur d'un objet = rareté (8 / 40 / 200 / 1 200) × monde × 1,25^(niveau − 1) ; stand Upgrades payé
en argent : Ticket Price (× 1,2 de valeur, prix 50 × 5,5^niveau) et More Visitors (× 1,15 de visiteurs, prix 200 × 7^niveau) ;
doublon au max vendu 20 s de son revenu ; prestige = × 10 000 de revenu, cumulé.

| Palier | Prix | Mult. monde | Joueur moyen | Enfant mobile | Actif PC |
|---|---|---|---|---|---|
| Monde 2 | 50K | × 2 | 5,2 min | 6,6 | 3,4 |
| Prestige 1 | 100M gagnés | — | 32,7 min | 34,4 | 21,5 |
| Monde 3 | 1 Trillion | × 200 | +15 min | +17 | +11 |
| Monde 4 | 1 Quadrillion | × 500K | +28 min | +34 | +21 |
| Monde 5 | 1 Quintillion | × 2B | +34 min | +40 | +25 |
| Prestige 2 | 1 Sextillion gagnés | — | +35 min | +42 | +26 |

Limites : les mondes 4 et 5 sont incomplets (le monde 5 arrive vite après le 4) ; l'écart monde 5 → prestige 2 est court.

### 2026-11-30 — Numéro du monde sur les caisses

Chaque box garde son monde d'origine partout : clé « type:monde » (`Config.BoxKey`, ex. `Basic:2`), entrée de barre
`b:Basic:2`, une case par type ET par monde. La caisse 3D porte le numéro du monde en noir sur ses 4 côtés et le dessus ;
l'icône de la barre aussi ; l'écran d'ouverture affiche « Rare Box · World 2 ». Anciennes entrées `b:Basic` lues comme monde 1.
Tests : box Basic des mondes 1 et 2 dans deux cases séparées ✅, posées avec le bon numéro ✅, `selftest` PASS ✅.
Vu en passant : l'argent affiche « $1000K » au lieu de « $1M » juste sous le million (arrondi de `Config.Format`).

### 2026-11-30 — Économie étirée à ~10 h (remplace la proposition précédente)

Demande de l'auteur : beaucoup plus de temps à partir du monde 3, ~10 h de durée de vie ; calcul avec la répartition
prévue des objets (les objets sans modèle 3D sont simulés en objets fictifs : `PLANNED` dans `economy_sim_v2.py`).
Outil : `python tools/sim/chain.py "joueur moyen" 12 12` (enchaîne les parties, prestige dès que possible).

Changements par rapport à la proposition précédente : mult. des mondes 3/4/5 = × 200 / × 20 000 / × 2 000 000 ;
prestige = × 600 de revenu (cumulé) ; seuils de prestige 100M, 1 Sextillion, 1 Septillion, 10 Octillion, puis × 1 000.

| Palier (temps de jeu actif cumulé) | Prix | Joueur moyen | Enfant mobile | Actif PC |
|---|---|---|---|---|
| Monde 2 | 50K | 5 min | 7 min | 4 min |
| Prestige 1 | 100M gagnés | 34 min | 42 min | 23 min |
| Monde 3 | 1 Trillion | 1 h 34 | 1 h 52 | 1 h 08 |
| Monde 4 | 1 Quadrillion | 2 h 57 | 3 h 23 | 2 h 11 |
| Monde 5 | 1 Quintillion | 5 h 02 | 5 h 49 | 3 h 51 |
| Prestige 2 | 1 Sextillion | 6 h 35 | 7 h 39 | 5 h 05 |
| Prestige 3 | 1 Septillion | 7 h 33 | 8 h 47 | 5 h 51 |
| Prestige 4 | 10 Octillion | ~10 h | ~11 h 30 | 7 h 50 |

### 2026-11-30 — Économie « incrémental » codée dans le jeu

| Fait | Détail |
|---|---|
| `Config` | Valeurs de la simulation (raretés 8/40/200/1 200, mondes ×1/×2/×200/×20 000/×2 000 000 à 0/50K/1T/1Qa/1Qi, niveau × 1,25, vente d'un doublon au max = 20 s de revenu). `Config.Upgrades` (Ticket Price, More Visitors), `Config.UpgradeCost`, `Config.Prestige` (`need`, `needStep`, `incomeMult` = 600), `Config.PrestigeNeed`, ouvriers × valueMult du meilleur monde |
| Grands nombres | `Config.Format` : K, M, B, T, Qa, Qi, Sx, Sp, Oc, No, Dc, UDc… Vg (1e63), Tg (1e93)… Ce (1e303), puis notation « 1.7e308 » ; `Config.FormatName` : « 1 Quadrillion » (prestige, annonces) |
| Serveur | Revenu = … × 1,2^Ticket × 600^prestiges ; visiteurs × 1,15^More Visitors ; remote `BuyUpgrade` (id validé, 0,1 s entre deux achats, plafond 200) ; `data.upgrades`, `data.runEarned` (gain de la partie) ; prestige refusé tant que `runEarned` < seuil (« Earn $100 Million first ») ; prestige remet améliorations et `runEarned` à zéro |
| Classement « Top Money » | OrderedDataStore limité à 2^63 → on y range log10 × 1e6 (`LB_earned_v2`) |
| Stand Upgrades | `CityService` pose un bouton (ProximityPrompt « Upgrades ») sur le comptoir du stand ; le client ouvre le menu `upgrades` (2 lignes, prix en vert si on peut payer) |
| Prestige (client) | Ligne de la boutique : « Earn $100 Million in this run » ; contrat et cérémonie : « x600 money forever » |
| Test | `StudioDebug` : commande `earn` (gain comme en jeu) ; `selftest` vérifie `runEarned` et `upgrades` |

Tests (Play) : `selftest` PASS ✅ ; `selftestBroken` 15/14 défauts détectés ✅ ; formats 1K… 1Ce, ∞, négatifs ✅ ;
`BuyUpgrade` avec "hack", 123, nil, {} refusés ✅, achats corrects (50 puis 275) ✅, refus sans argent ✅ ;
monde 3 refusé avant prestige ✅ ; prestige refusé à 99 999 990 gagnés, accepté à 100M ✅ ; après prestige :
argent 0, améliorations 0, `runEarned` 0, prestige 1, 2e prestige demande « $1 Sextillion » ✅ ; menu du stand
ouvert au clavier (E) et achat au clic ✅ ; console sans erreur de script ✅ ; place sauvegardée (v18).
Non fait : test sur écran de téléphone, pas de signal « prochaine action » vers le stand quand une amélioration est
payable, le 2e prestige ne demande plus de « monde 5 » (seulement l'argent).

### 2026-12-01 — Les 3 corrections de l'évaluation (`docs/evaluations/2026-11-30-dig-it-treasure-museum.md`)

Décision de l'auteur : faire les 3 corrections proposées (dont l'abandon de la « vraie taille » stricte des objets).

| Correction | Fait |
|---|---|
| **Sauvegarde sûre** (`DataService`, `Main`) | Une partie qui n'a pas pu être lue n'est plus jamais sauvegardée : `Load` renvoie nil après 3 échecs et `Main` expulse le joueur (« Your save couldn't load. Please rejoin in a minute! »). Écritures par `UpdateAsync` ; verrou de session `_lock` (serveur + heure, rafraîchi par l'autosave, rendu au départ, abandonné après 150 s) : si un autre serveur tient la partie, on attend ~15 s puis on la reprend ; si on perd le verrou, plus aucune écriture et le joueur est expulsé. Seule l'erreur « Studio sans accès aux API » coupe le DataStore (avant : toute erreur contenant « API », donc les pannes Roblox courantes, coupait la sauvegarde de tout le serveur). Sauvegarde de départ réessayée 3 fois ; `BindToClose` attend la fin des sauvegardes (25 s max) |
| **Objets échelle musée** (`Config.Display`, `Config.Pedestal`, `Visuals`) | `studsPerMeter` 4 → 12, taille mini par rareté (2,6 / 2,9 / 3,2 / 3,4 studs), maxi 6 (`Visuals.displaySize`) ; socle à la couleur de la rareté (fini le blanc sur sol blanc) ; liseré néon + lumière dès Epic |
| **Tutoriel / pose** (`Build`, `init.client`, `Config.PlaceCellWhy`) | La box (ou l'objet) passe en main toute seule en entrant dans sa zone, et se lâche en la quittant (sinon Place / Cancel recouvraient le DIG) ; « Cancel » empêche la reprise tant qu'on reste dans la zone. Fantôme teinté vert / rouge (pièces recolorées : le surlignage seul ne se voyait pas) et raison écrite en rouge (« Keep the center free for visitors! », « That's the elevator spot! », « Something is already here! », « Your drop zone is full: open a box first! »…). PC : la souris sur Place / Cancel ne déplace plus le fantôme (le clic sur Place posait derrière le bouton). Gros DIG caché pendant les étapes 1 à 4 du tutoriel et quand on tient quelque chose |
| **DIG relance le dernier monde** (`init.client`) | Plus de fenêtre « Where do you dig? » à chaque fouille : elle ne s'ouvre d'elle-même que si un nouveau monde est payable ; sinon petit bouton 🗺️ collé à droite du DIG |

Tests (Play) :
| Test | Résultat |
|---|---|
| `saveTest` (nouvelle commande, faux DataStore) : aller-retour, 3 lectures ratées, panne « 502 API Services », 2 échecs puis succès, verrou d'un autre serveur, verrou perdu, verrou périmé | ✅ 15/15 |
| `selftest` / `selftestBroken` | ✅ PASS / 15 sur 14 |
| Joueur chargé en Studio sans accès aux API (le 1er essai l'expulsait : message « 403 … from studio » pas reconnu, corrigé) | ✅ |
| Tutoriel : DIG caché après la box, box en main toute seule au dépôt, Place cliqué à la souris → box posée du 1er coup | ✅ |
| Objet en main tout seul dans la salle, fantôme rouge + « Keep the center free for visitors! » au centre | ✅ |
| 8 objets de 4 raretés posés : reconnaissables depuis l'entrée, socles colorés | ✅ capture 03 |
| Téléportation au bac avec un objet pris tout seul → lâché, DIG + 🗺️ visibles | ✅ |
| DIG avec monde 2 payable → carte ; après déblocage, DIG → fouille directe | ✅ |
| Console | ✅ aucune erreur du jeu |
| `check_texts.py` | ✅ 0 chaîne française |

Captures : `docs/captures/corrections-2026-12-01/`.
Non vérifié : téléphone (auto-prise en main, bouton 🗺️ au pouce), vrai DataStore (place non publiée : le verrou n'a été testé que sur le faux DataStore), deux serveurs réels.
Note : deux autres sessions modifiaient `UIKit` / `init.client` / `Build` en même temps (boutons « jouet ») ; Rojo a raté une mise à jour de `ClientMain` (recopiée à la main). Rien n'est commité : en attente de validation de l'auteur.

## 2026-12-01 — Boutons « jouet » (style des simulateurs Roblox populaires)

Demande de l'auteur : appliquer ce style aux boutons existants, sans en créer de nouveaux, y compris la barre de téléportation Dig / My Museum.

| Changement | Fait |
|---|---|
| `UIKit` (`chunky`, `button`, `roleButton` via `toyBody`) | Face en dégradé posée sur une **lèvre plus foncée** en bas (relief 3D, 13 % de la hauteur), contour noir épais, reflet blanc. À l'appui, la face descend sur la lèvre (UIPadding `Press`) : textes et icônes des appelants suivent sans changement de leur code. `recolor` change face + lèvre ; nouveau `fade` (face + lèvre) |
| Menus Research / Index / Store (`init.client`) | Étaient des emojis sans fond → tuiles colorées (violet / bleu / or), grosse icône qui dépasse en haut, libellé à contour dessous ; pastille rouge en coin |
| Barre de téléportation Dig / My Museum | Lèvre 3D, icône agrandie qui dépasse en haut ; Dig passe en sable (face + lèvre) quand on est déjà au bac |
| `Panels` (prix des Upgrades), `Build` (cases vides de la barre d'objets) | Passent par `recolor` / `fade` (l'ancien `BackgroundColor3` / `BackgroundTransparency` ne touchait plus que la lèvre) |

Tests (Play) : `selftest` ✅ PASS ; HUD sur la place et au bac (Dig, My Museum, DIG, 🗺️, Store, Index, Research, barre d'objets) ✅ ; appui sur Research = face enfoncée ✅ ; panneau Research, bouton fermer rouge en relief ✅ ; console : aucune erreur de script.
Non vérifié : téléphone, panneaux Upgrades / Store / roulette des box ouverts un par un.

## 2026-12-01 — Modèles 3D lot 4 : fin des licences non commerciales + 11 nouveaux objets

Demande de l'auteur : remplacer les 5 modèles CC-BY-NC (pas d'usage commercial) par des modèles utilisables et ajouter de nouveaux objets (17 GLB fournis).

| Fait | Détail |
|---|---|
| Licences | Lues dans l'en-tête de chaque GLB : 16 en CC-BY-4.0 ; `bitcoin.glb` en **CC-BY-NC-4.0 → non utilisé**. `CREDITS.md` à jour |
| Remplacements (ids gardés, sauvegardes intactes) | r1_bois (Atari 2600, seulement la console), r1_media (One S, renommé « TIBOX One S »), r1_monolithe (Series X, logo vert retiré), r3_notch, r3_tour |
| Nouveaux objets (`Config.Artifacts`) | Monde 3 : r3_clapet Flip Phone (C). Monde 4 : r4_souris Gamer Mouse, r4_casque Gamer Headset, r4_canette Volt Energy Can, r4_disque Hard Drive (C), r4_micro Retro Studio Mic (R), r4_tele Flat TV (E). Monde 5 : r5_tablette Touch Tablet, r5_galaxy BLOXSUNG Galaxy Ultra (R), r5_drone Sky Drone (E), r5_robot AI Robot (L) |
| Logos (`clean_textures.py`, nouvelle option couleur imposée / zone d'écran / étiquette redessinée) | Cartouches + logo Atari, Apple + « iPhone » + fond d'écran, NVIDIA / GeForce / Gigabyte / Cooler Master, RCA, fonds d'écran Samsung et tablette ; étiquette Red Bull remplacée par une canette verte et noire à éclairs |
| Envoi | 16 FBX (Open Cloud, tous « Approved »), 11 textures, 16 icônes ; ids dans `model_ids.json`, `texture_ids.json`, `icon_ids.json`, `Config.Icons`, `ImportItemModels` ; place sauvegardée (v26) |

Tests (Play) : `selftest` ✅ PASS ; les 16 objets posés sur socle (`Visuals.item`) : textures et couleurs de rareté OK ✅ ; console : aucune erreur de script.
Reste : il manque toujours 1 Legendary au monde 4, 1 Epic et 1 Legendary au monde 5. La One S (r1_media) a des grilles d'aération en relief qui se simplifient mal (taches sombres irrégulières). Le logo DJI du drone n'a pas été cherché dans sa texture (scan photo). Non commité : en attente de validation.

## 2026-12-01 — Retours de l'auteur : sprint, Crate, FIND TREASURE, HUD argent, arbre en fumée

| Demande | Fait |
|---|---|
| Sprint | `Config.Move` (marche 16, sprint 30) ; Maj gauche maintenue sur PC (sans test « processed » : le verrouillage Maj de Roblox capte la touche) ; bouton rond 🏃 (bascule) en bas à droite, collé à gauche du bouton Saut sur téléphone |
| Box → Crate | Tous les textes joueur (noms des 4 crates, arbre, notifications, tutoriel, panneaux de la carte « CRATE SHOP / CRATE DROP »). Les noms internes (`Box*`, `boxes`, remotes) ne changent pas : sauvegardes intactes |
| DIG → FIND TREASURE | Gros bouton (élargi), bouton de la barre « Find Treasure », tutoriel, bouton de la carte « Find treasure here! », panneau du bac « ⛏️ FIND TREASURE ». Les verbes « dig » dans les phrases restent |
| Moins de crates | Monde 1 : 2 par fouille (la crate facile des 2 premières fouilles compte dedans, avant elle s'ajoutait) ; mondes 2-5 : un peu moins (`boxCount`) |
| Nom de l'objet | Étiquette 3D au-dessus de l'objet posé : « Nom  Lv 3 » sur une ligne, nom à la couleur (éclaircie) de sa rareté (`Visuals.levelTag`) |
| Visiteurs / min | `visitorsPerMin` dans l'état (0 sans objet exposé) ; « 🚶 30/min » sur la ligne de l'argent par seconde |
| Solde total | Icône coffre-fort `hud_safe` (Blender, envoyée) à la place de 💰 |
| Argent qui rentre | Colonne à droite du bloc des monnaies : chaque gain glisse depuis le coffre en « +$X », monte et s'efface ; le total fait un bond + petit tintement (gros gain en or, plus grand) |
| Arbre : symboles | `tag` par suite dans `Config.TreeSeries` (« + », « +3s », « +20% », « x2 », « -4 »…) : pastille en bas à droite de chaque bulle |
| Arbre : fumée | Tout l'arbre caché est dessiné en silhouettes sombres sous des bouffées de fumée (texture `Config.Textures.smoke`, 5 noirs différents) qui dérivent, tournent et respirent ; plus épaisses loin de ce qu'on a découvert |

Tests (Play) : `selftest` ✅ PASS ; HUD (coffre, +$X qui défile, 30/min, Find Treasure, 🏃) ✅ ; étiquette « INT ENDO Controller  Lv 1 » ✅ ; arbre (pastilles, fumée, silhouettes) ✅ ; Maj → vitesse 30, bouton → bascule ✅ ; `check_texts` 0 chaîne française ; console : aucune erreur de script.
Non vérifié : téléphone (position du 🏃 près du bouton Saut), une vraie fouille avec 2 crates. Panneaux de la carte modifiés dans la place ouverte (à sauvegarder). Non commité : en attente de validation.

## 2026-12-01 — Foreuses de l'arrière-boutique (demande de l'auteur)

| Point | Détail |
|---|---|
| Modèle | « Core Drill » (Robert Campos, CC-BY-4.0, `assets/models/CREDITS.md`) → `import_glb.py` id `drill` (pointe en bas, mèche + manche) → asset 127425138128033 (Approved) → `ReplicatedStorage.ItemModels.drill` (place sauvegardée, v30) |
| Règles | 4 foreuses (`Config.Drills`) : débloquer $5K / $200K / $10M / $500M, commence Common (verte), améliorer × 40 / × 2 000 / × 100 000 jusqu'à Legendary. Une caisse de sa rareté (Basic → Legendary) du monde choisi toutes les 90 / 120 / 150 / 180 s, dans les box du joueur (arrêt à 25 box). Gardées au prestige. Hors ligne : une seule caisse par foreuse au retour |
| Rendu | `DrillService` : portique, foreuse teintée à la couleur de sa rareté qui tourne (moteur HingeConstraint, plus vite selon la rareté), terre qui gicle, voyant ; pupitre incliné devant : `DRILL n`, rareté, « Epic Crate in 1:25 », bouton UNLOCK / UPGRADE (vert si assez d'argent) ; ProximityPrompt (E / bouton tactile) |
| Tests | achat sans argent refusé, déblocage + améliorations, foreuse 9 refusée, `readyDrills` → 2 Basic + 1 Epic, selftest PASS, selftestBroken 17/16 |

## 2026-12-01 — Retours de l'auteur (2) : DAYPASS, Index « ! », fouille, foreuses, ascenseur

| Demande | Fait |
|---|---|
| DAYPASS | Bouton doré 🎁 « DAYPASS » à droite de Store (pastille « ! » quand c'est prêt). Fenêtre « Daily Rewards » façon capture : jours 1-6 en deux rangées, jour 7 en grand à droite (fond arc-en-ciel, « Mystery Prize! » + silhouette noire tant qu'on n'y est pas), tuiles en dégradé avec rayons, « Claim! » sur le jour à prendre, ✅ sur les jours pris, bouton « Claim today! » ou « Next reward in 19h 59m ». Récompenses dans `Config.Daily` : argent (10 min puis 1 h de revenus, minimum 500 / 5K), Rare Crate, +3 recherche, Epic Crate, +1 permis, Legendary Crate. On réclame soi-même (remote `ClaimDaily`) : plus de box offerte d'office à la connexion. Pas de « tout débloquer » payant |
| Index | Titre « INDEX » (panneau et bouton). Pastille « ! » ronde blanche sur rouge sur chaque objet trouvé pas encore survolé (ou touché sur téléphone), et sur l'onglet de son monde ; le bouton INDEX compte ces objets. Mémorisé dans la sauvegarde (`data.seen`, remote `MarkSeen`) ; anciennes parties : tout ce qui est déjà trouvé compte comme vu ; remis à zéro au prestige |
| Trésor trouvé seul en fouillant | `Config.Dig.looseArtifactChance = 0` : on ne trouve un objet qu'en ouvrant une caisse |
| Caisse dans la grille de fouille | Plus d'emoji 📦 : icône 3D de la caisse à la couleur de sa rareté (`Config.Icons.box_<type>`), avec l'emoji du monde en coin ; une grande caisse posée sur toutes ses cases quand elle est dégagée |
| Fouille plus courte | `Config.Dig.baseTime` 20 → 15 s |
| Foreuses | D1 (la moins chère, $5K) à gauche vu depuis le musée, D4 ($500M) à droite (`BuildMap` + emplacements inversés dans la place) |
| Ascenseur | Fenêtre plus grande ; chaque étage montre tous ses objets côte à côte (icônes sur fond de rareté, les plus rares d'abord, bande qui défile s'il y en a beaucoup) |

Tests (Play) : `selftest` ✅ PASS ; `saveTest` ✅ 15/15 ; DAYPASS (réclamer jour 1 → +$500, ✅, compte à rebours, 2e réclamation refusée) ✅ ; Index (« ! » objets + monde, disparaissent au survol) ✅ ; fouille 15 s, caisse verte avec 🏖️, « +2 CRATES » ✅ ; foreuses $5K → $500M de gauche à droite ✅ ; ascenseur 6 objets côte à côte ✅ ; console : aucune erreur de script.
Non vérifié : téléphone (toucher une carte de l'Index), jours 2 à 7 réclamés en vrai (il faut attendre 20 h).

## 2026-12-01 — Boutons Prestige et My Collection, sol à dalles (demande de l'auteur)

| Demande | Fait |
|---|---|
| Carré « Prestige » à droite + UI style « Renaissance » | Bouton rose 🔄 Prestige (pastille « ! » quand c'est possible). Panneau : « You get » (3 tuiles : +1 Floor, x600 Money, +1 Permit), « To do » (2 barres : argent gagné dans la partie, 5 trésors du monde 2), ce qui est remis à zéro en orange, ce qu'on garde en vert, gros bouton vert (2 appuis : « Sure? Tap again! », 4 s), étages et prestige actuel. Remplace l'ancien contrat « The Buyout » : tous les textes disent maintenant « Prestige » ; la ligne Prestige du panneau du musée ouvre ce panneau |
| Carré « My Collection » | Bouton vert 🏛️ : liste des objets exposés, du plus rentable au moins rentable (vignette à la couleur de la rareté, nom, $/s, rareté · niveau · étage), bouton STORE (remote `StoreItem` existant : l'objet revient dans la barre), total en haut. Pas de bouton « vendre » (le jeu n'en a pas) |
| Sol trop blanc | Texture `Config.Textures.floorTiles` (`make_textures.py` → `floor_tiles.png`, 16 × 16 studs : dalles 4 × 4 tenons, joints sombres, tenons à contour et ombre) sur le sol des musées, l'arrière-boutique et les étages (`Visuals.studs(..., "tiles")`) ; sol des musées lilas grisé (200, 188, 206). Appliqué dans la place (v35) |

Tests (Play) : boutons visibles (tutoriel ≥ 4) ✅ ; panneau Prestige non prêt → message ; prêt → bouton vert + « ! », confirmation, cérémonie « PRESTIGE! · Floor 2 unlocked! » ✅ ; My Collection : 7 objets, total = revenu du HUD, STORE → 6 objets et revenu mis à jour ✅ ; `selftest` PASS avant et après le prestige ; `check_texts` 0 chaîne française ; console : aucune erreur de script.
Non vérifié : téléphone (lisibilité de « My Collection » dans la tuile, liste au pouce).

## 2026-12-01 — Stands : zone d'action au sol (demande de l'auteur)

| Demande | Fait |
|---|---|
| Menu d'un stand qui s'ouvre en approchant, se ferme en s'éloignant | `CityService` pose devant le comptoir un `ShopZone` (disque néon translucide + 14 tirets, à la couleur du stand, rayon `Config.City.shopZoneRadius` = 7). Le client (boucle 0,1 s) ouvre le menu en entrant dans l'anneau et le ferme en sortant (marge de 1,5 stud à la sortie, pas de clignotement). Fermé à la croix, il ne se rouvre qu'après être ressorti. Menu « en marchant » : pas de voile sombre qui bloque l'écran, posé à droite (le joystick reste libre à gauche). Remplace le ProximityPrompt « Upgrades » |
| Stands concernés | `Config.City.stallPanels` : seulement Upgrades (Crate Shop et Sell n'ont pas encore de menu) |

Tests (Play) : anneau vert visible devant UPGRADES ✅ ; entrer → menu Upgrades à droite, sans voile ✅ ; sortir → fermé ✅ ; re-rentrer → rouvert ✅ ; `selftest` PASS ; `check_texts` 0 chaîne française ; console : aucune erreur de script.
Non vérifié : téléphone (joystick pendant que le menu est ouvert), fermeture à la croix puis rester dans l'anneau (logique simple, pas cliqué en test).

## 2026-12-01 — Retours de l'auteur : Prestige à côté de My Collection, minuteur des foreuses, invite déplacée

| Demande | Fait |
|---|---|
| Prestige à côté de My Collection, autre couleur | Menus de droite sur 2 colonnes (`FillDirectionMaxCells = 2`) : Research + Index en haut, My Collection + Prestige dessous ; Prestige en orange (plus de rose) |
| Minuteur 3D des foreuses | `TimerSpot` + BillboardGui `Timer` devant la foreuse, au-dessus du pupitre, à mi-hauteur : grand « 1:27 » à la couleur (éclaircie) de la rareté + nom de la caisse ; « FULL / Open your crates! » en rouge si le sac est plein ; caché si la foreuse est verrouillée |
| L'invite (E) cachait le panneau | Invite sur une pièce invisible `PromptSpot` à 6,5 studs sur le côté du pupitre (plus près de sa foreuse que de la voisine), texte court « Drill n · Unlock / Upgrade » (le prix est sur le panneau) |

Tests (Play) : minuteurs visibles et qui décomptent ✅ ; vue de face devant la foreuse 2 : pupitre 677-978 px, invite 992-1150 px, pupitre voisin dès 1280 px (l'outil de capture n'affiche pas les invites : position calculée) ✅ ; `selftest` PASS ; `check_texts` 0.
Note : le remote `SellItems` (travail en cours d'une autre session) manquait dans la place et empêchait le serveur de démarrer : créé dans `ReplicatedStorage.Remotes` (déjà listé dans BuildMap). Place non sauvegardée.

## 2026-12-01 — Tutoriel rallongé (stand Upgrades puis re-creuser) et 6e caisse Rare

| Demande | Fait |
|---|---|
| Après le dépôt, la Research et l'Index : retour au centre, tracé vers le shop, 1re amélioration | Étape 5 (« Follow the line to UPGRADES and buy one! ») : tracé jaune vers l'anneau du stand Upgrades, « Find Treasure » clignote si on est loin du centre, le bouton de la 1re amélioration clignote dans le menu ; si l'argent manque : « Earn $50, then… ». `BuyUpgrade` fait passer 5 → 6 |
| Dernière étape : re-miner | Étape 6 (« Dig again: find more crates! ») : tracé vers le bac, gros DIG ; la fin de la fouille fait passer 6 → 7 = terminé (`Config.TutorialDone`). DAYPASS, Store, panneau du musée, bulles d'envie : après l'étape 7 |
| La 6e caisse au moins Rare | `Config.Dig.guaranteedRareCrate = 6`, `stats.crates` (caisses sorties du sable), `stats.rareGift` : la fouille qui peut atteindre la 6e caisse contient une Rare (ou mieux) ; si le joueur la rate, la suivante aussi |
| Anciennes parties | `tutorialV = 2` ; une partie sans ce champ avec tutorial ≥ 5 passe à 7 (déjà finie) |

Outil : `StudioDebug:Invoke("tutorial", n)` saute à une étape.
Tests : `check_texts` 0. **Pas encore testé en Play** (Studio occupé par une autre session au moment du changement).

## 2026-12-01 — Vendeurs dans les stands + stand Sell (demande de l'auteur)

| Demande | Fait |
|---|---|
| Des personnages dans les shops | `CityService` : un vendeur par stand (avatar Roblox par défaut style blocs, × `Config.City.keeperScale` = 1,4 pour que le buste dépasse du comptoir), haut à la couleur du stand, casquette assortie, peau `Config.City.keeperSkins`, animation de repos. Il salue (côté client) quand on entre dans l'anneau. Stands moins profonds (mur du fond 4 studs + murs de côté) pour qu'il tienne derrière le comptoir : `BuildMap` + place (v40) |
| Stand Sell : « MY INVENTORY », vendre les objets | Anneau au sol cyan devant SELL (`Config.City.stallPanels.Sell = "sell"`). Menu : bandeau 🎒 MY INVENTORY + valeur totale + SELL ALL (deux appuis : « Sure? Tap again! »), liste des objets pas encore posés (vignette, nom couleur rareté, prix, rareté · niveau, bouton SELL), message vide « No items in your inventory ». Remote `SellItems(ids)` : le serveur vérifie chaque id (dans l'inventaire, pas de doublon), refuse avant l'étape 4 du tutoriel et pendant une fouille. Prix = `Config.Sell.seconds` (60) s de revenu exposé, envoyé dans l'état (`sellPrices`) : affiché = payé. Objet vendu : `artifacts[id].out = true` (reste trouvé dans l'Index et les collections) ; s'il ressort d'une caisse il revient dans la barre (« IT'S BACK! », +1 niveau). Selftest : un objet vendu n'est ni posé ni en inventaire |
| Menu trop large | Menus des stands à ~55 % de leur largeur d'avant (70 % sur téléphone), plus bas (Sell 0,72, Upgrades 0,6) : ne cachent plus le bouton sprint |

Tests (Play) : 3 vendeurs présents, buste visible, salut à l'entrée ✅ ; menu Sell avec 8 objets, triés par prix ✅ ; remote : argument invalide / liste vide / id inconnu refusés, même id deux fois → vendu une fois (+$528) ✅ ; objet vendu `out`, re-tiré → revient en inventaire, niveau 2 ✅ ; menu Upgrades étroit lisible ✅ ; `selftest` PASS ; `check_texts` 0 ; console : aucune erreur de script.
Non vérifié : clic réel sur SELL / SELL ALL (testé par le remote), téléphone.
Retour de l'auteur : les deux améliorations du stand font +10 % par niveau (avant × 1,2 et × 1,15) ; « Ticket Price » devient « Money per Visitor » 💵 (id `ticket` gardé pour les sauvegardes) ; le menu affiche le bonus total en « +21% » (puis « x12 » au-delà de × 10).

## 2026-12-01 — Niveaux des trésors par doubles (décision de l'auteur)

| Demande | Fait |
|---|---|
| Un double ne fait plus monter d'un niveau | `Config.MaxLevel` 5 → 4, `Config.LevelCopies = { 3, 4, 5 }` : 3 doubles → niveau 2, 4 de plus → niveau 3, 5 de plus → niveau 4 (max, 12 doubles en tout). Au max, un double est vendu (comme avant). `artifacts[id].copies` = doubles réunis vers le niveau suivant ; +1 recherche à chaque montée de niveau (plus à chaque double). Un objet vendu qui revient ne compte pas comme double |
| Valeur | `levelMult` 1,25 → 1,34 : le niveau 4 vaut × 2,4, comme l'ancien niveau 5 |
| Anciennes parties | Au chargement : niveau ramené entre 1 et 4 (les niveaux 5 deviennent 4), `copies` à 0 |
| Affichage | Carte d'ouverture : « DUPLICATE! 1 / 3 », « LEVEL UP! LEVEL 2 », ligne « Level 2 / 4 · 1 / 4 duplicates to Level 3 ». Index : « Lv. 2 · 1/4 » ou « Lv. 4 MAX ». Selftest : doubles entre 0 et le seuil du niveau |

Tests : `Box.Grant` sur une partie factice, 15 fois le même objet → niv 1 (0,1,2), niv 2 au 4e, niv 3 au 8e, niv 4 au 13e, vendu au 14e et 15e ✅ ; `selftest` PASS ; `check_texts` 0.
Non vérifié : la carte d'ouverture et l'Index à l'écran (Studio occupé par un test d'une autre session), chargement d'une vraie ancienne partie au niveau 5.

## 2026-12-01 — Stand Crate Shop (demande de l'auteur)

| Demande | Fait |
|---|---|
| Activer le Crate Shop : acheter une caisse déjà découverte au moins une fois | Anneau au sol violet + vendeur (`Config.City.stallPanels.BoxShop = "crates"`). `data.crates["Type:monde"] = true` noté à chaque envoi de l'état depuis le sac et les caisses déposées (toutes les sources : fouille, foreuses, DAYPASS, outil de test), gardé au prestige. Menu « 📦 Crate Shop » : argent, une ligne par caisse connue d'un monde débloqué (icône + emoji du monde, nom, monde, **taux de tirage**, bouton prix vert / gris), message « No crates yet! » sinon. Remote `BuyCrate(key)` : serveur seul juge (caisse connue, monde débloqué, tutoriel fini, sac < 25, argent), 5 achats/s max ; la caisse va dans le sac (barre) comme une caisse trouvée |
| Prix | `Config.CrateShop` : valeur moyenne d'un objet tiré × `valueMult` du monde × multiplicateur de revenu × `priceFactor` 30 → monde 1 : Basic $556, Rare $1.2K, Epic $3.74K, Legendary $14.4K. Payé avec l'argent du jeu uniquement (pas de Robux : garde-fou « pas de box payantes » respecté) |
| Téléportation « Shops » | Le point d'arrivée tombait dans l'anneau du Crate Shop : on arrive 8 studs plus en arrière (`City.ShopsTarget`) |

Tests (Play) : caisses notées Basic:1 et Epic:1 ✅ ; menu avec taux et prix ✅ ; achats Basic ($556) et Epic ($3 744) → $700, 4 caisses dans la barre ✅ ; Rare:1 jamais trouvée, Epic:2 (monde non débloqué), argent insuffisant, argument invalide → refusés ✅ ; bouton qui passe au gris en direct ✅ ; `selftest` PASS ; `check_texts` 0 ; console : aucune erreur de script. Place sauvegardée (remote BuyCrate).
Non vérifié : téléphone, prix aux mondes 3-5 et après prestige (formule suivant le revenu, à confirmer en jeu).

## 2026-12-01 — Prix ronds aux stands (retour de l'auteur)

`Config.RoundPrice` : 2 chiffres significatifs, le 2e valant 0 ou 5 (556 → $550, 1 202 → $1K, 3 744 → $3.5K, 14 400 → $15K, 2,3e7 → $25M). Appliqué aux prix du Crate Shop et du stand Sell (le serveur arrondit : affiché = payé). Monde 1 : Basic $550, Rare $1K, Epic $3.5K, Legendary $15K.
Tests : arrondis vérifiés de 3 à 4,4e15 ✅ ; menu Crate Shop en jeu ($550 / $1K / $3.5K) ✅ ; `selftest` PASS.

### 2026-12-01 — Zones de fouille à formes + simulation v3 (proposition, pas encore codée)

Proposition : zones non carrées, 6 rangées max (téléphone en paysage), 22 / 30 / 40 / 50 / 60 blocs (crique, manette,
carrière, croix, volcan) ; sol plus dur (couches 1–3 / 2–3 / 2–4 / 3–4 / 3–5, PV 2 / 3 / 3,5 / 4 / 4,5) ; caisses
2 / 2–3 / 3–4 / 3–5 / 4–5 ; pelle à la place du curseur. Simulateur à jour des règles actuelles :
`python tools/sim/economy_sim_v3.py [parties] [heures] [--prix]` ; recherche des prix : `tools/sim/search4.py`.

Constats : (1) la fouille ne freine presque plus la progression : avec l'arbre (dégâts jusqu'à ~7,5) et les ouvriers, la
zone est vidée à ~100 % dès le monde 1 ; le sol proposé ne retarde que de ~5 min. (2) Avec les prix actuels il y a un
mur : joueur moyen au monde 3 à 3 h 15, monde 4 à 11 h 45, **ni monde 5 ni prestige 2 en 30 h** (revenu plafonné une fois
les objets d'un monde au niveau 4 ; chaque monde coûte × 1 000 mais rapporte × 100).

Prix proposés (`--prix`) : mondes 3 / 4 / 5 à 100B / 100T / 30Qa ; prestiges 100M, 10Qi, 30Sx, 100Sp, puis × 1 000.
Joueur moyen (médianes, temps actif) : prestige 1 à 52 min, monde 3 à 1 h 37, monde 4 à 2 h 50, monde 5 à 3 h 47,
prestige 2 à 4 h 32, P3 à 6 h 03, P4 à 9 h 03, P5 à 11 h 31, P6 à 13 h 34 (enfant mobile : +10 à 15 %, PC actif : −20 %).

### 2026-12-01 — Fond de l'écran de fouille par monde

Fond = sol des 5 illustrations de l'auteur (plage, grand arbre, cascade, bambous, volcan), recadré en 16:9 avec le décor
autour (mer, herbe, cailloux) par `assets/textures/dig_bg/make_dig_bg.py`, envoyé sur Roblox, ids dans
`Config.Textures.digBg[id du monde]` ; `DigUI` le pose sous la grille avec un voile sombre à 20 %.
Tests : écran de fouille en jeu, monde 1 (sable + mer) et monde 5 (terre noire) ✅ ; mondes 2-4 non regardés en jeu.

### 2026-12-01 — Zones à formes, pioche, Common = $1 et nouveau rythme (codé)

| Fait | Détail |
|---|---|
| Zones de fouille | `Config.Regions[i].shape` (22 / 30 / 40 / 50 / 60 blocs, 6 rangées max) ; `DigService` : cases seulement sur la forme (index sur le rectangle englobant), box posées parmi toutes les places libres ; envoie `w`, `h`, `shape` ; `DigUI` place les cases à la main (plus de UIGridLayout), socle sombre sous chaque bloc = contour |
| Sol | couches 1–3 / 2–3 / 2–4 / 3–4 / 3–5, PV 2 / 3 / 3,5 / 4 / 4,5 ; caisses 2 / 2–3 / 3–4 / 3–5 / 4–5 |
| Curseur | `Config.Dig.cursorEmoji` = ⛏️ (la pelle 🪏 s'affiche en carré vide dans Roblox) : suit la souris (curseur caché pendant la fouille), apparaît sous le doigt à chaque coup au téléphone |
| Common = $1 | raretés 1 / 5 / 25 / 150 ; prix fixes ÷ 8 : améliorations $6 / $25, foreuses $600 / 25K / 1,2M / 60M, ouvrier $30, DAYPASS 60 / 600 min |
| Rythme | mondes 2 / 3 / 4 / 5 à $1K / $500M / $1Qa / $1Qi ; prestiges $25K, $1T, $1Sx, $1Sp puis × 2 000. Joueur moyen : monde 2 à 5 min, P1 à 10 min, monde 3 à 28 min, P2 à 45 min, monde 4 à 1 h 05, monde 5 à 1 h 32, P3 à 2 h 12, P4 2 h 51, P5 3 h 36, P6 4 h 32, P7 5 h 47, P8 7 h 29, P9 9 h 55 (`tools/sim/milestones.py`, recherches `search5.py`, `search6.py`) |
| Outil | `StudioDebug` : `region n` (débloque les mondes 1 à n et y creuse) |

Tests (Play) : `selftest` PASS ✅ ; crique du monde 1 (22 blocs) et volcan du monde 5 (60 blocs) affichés ✅ ; pioche qui suit
la souris, coup qui creuse ✅ ; valeurs en jeu (Common 1, Legendary du monde 2 = 300, monde 5 = 3e8) ✅ ; seuils du
prestige (P1 25 000, P5 2e27) ✅ ; pas d'erreur de script. Non vérifié : vue téléphone (pioche sous le doigt), mondes 2 à 4
à l'écran, tutoriel non simulé (le joueur réel arrivera un peu plus tard que les temps ci-dessus).
Constat : avec un prestige à 10 min, le joueur prestige avant d'avoir fini la collection du monde 1.

### 2026-12-01 — Fouille « par éclats » (dessin de l'auteur, codé)

Demande : un coup de pioche casse un morceau de la couche visible et montre la couche d'en dessous, petit à petit ;
une caisse se voit à travers les trous une fois la dernière couche cassée ; plus besoin de vider chaque case en entier.

| Fait | Détail |
|---|---|
| Grains | `DigService` : chaque bloc de la forme est coupé en `Config.Dig.grains` × `grains` (4 × 4). Un coup casse un rectangle (taille un peu au hasard, surface ≈ dégâts ÷ PV de la couche × 16 : même travail qu'avant) ; seuls les grains de la couche visible à l'endroit tapé perdent une couche. Grain ouvert = toutes ses couches cassées |
| Couches | même nombre de couches sur toute la zone pendant une fouille (au moins `minLayers` de la plus grosse caisse) : une profondeur par bloc dessinait des carrés et trahissait les caisses |
| Caisses | dessinées sous les couches dès qu'un de leurs grains s'ouvre (visibles par les trous) ; sortent à `revealShare` = 80 % de surface dégagée (le reste s'ouvre) |
| Lucky Strike | éclat × 2,5 (au moins un bloc et demi) qui descend jusqu'au fond ; texte « +8% chance of a mega hit that digs to the bottom » |
| Ouvriers | un éclat sur un grain pas encore ouvert |
| Écran | `DigUI` : un cadre par grain (352 au monde 1, 960 au monde 5), un seul bouton invisible attrape les coups et retrouve le grain sous le doigt ; l'éclat cassé saute et tombe ; indices et bloc qui brille = cadres au-dessus des couches |
| Protocole | `DigHit(id, grain)` ; `DigUpdate` = rectangle + couche cassée + grains ouverts + caisses aperçues / sorties (le client applique la même règle) |
| Test | `StudioDebug digTest` (aussi lancé par `selftest`) : fouilles entières sans joueur, 5 mondes × pioche faible / forte / Lucky Strike |

Tests (Play) : `digTest` PASS, `selftest` PASS ✅ ; tutoriel : la caisse se voit par le trou au 1er coup, sort au 2e ✅ ;
monde 1 : 2 caisses sorties en ~4 s de coups rapides, fin automatique ✅ ; monde 5 : 3 couches visibles, éclats plus petits ✅ ;
pas d'erreur de script. Non vérifié : téléphone (doigt), mondes 2 à 4 à l'écran, équilibrage (coups au hasard dans
`digTest` : 98 au monde 1 sans amélioration, ~2 000 au monde 5 ; un vrai joueur vise les indices). Les couleurs des couches
du volcan sont proches : à éclaircir si on les distingue mal.

### 2026-12-01 — Un Common affiche $1/s (un visiteur par seconde)

Retour de l'auteur : les Common affichaient « +$0.5/s ». Cause : $1 par visiteur, mais un visiteur toutes les 2 s.

| Fait | Détail |
|---|---|
| Visiteurs | `Config.Museum.visitorInterval` 2 → 1 : un Common du monde 1 rapporte $1/s (revenus × 2) |
| Prix × 2 (même rythme) | mondes $2K / $2B… (`unlockCost` 2e3, 1e9, 2e15, 2e18) ; prestiges $50K, $2T, $2Sx, $2Sp (× 2 000 ensuite) ; améliorations $12 / $50 ; foreuses $1.2K / 50K / 2.4M / 120M ; ouvrier $60 ; DAYPASS minimum $120 / $1.2K ; Crate Shop `priceFactor` 60 (monde 1 : $150 / $300 / $950 / $3.5K) ; vœux `wishReward` 50 |
| Inchangé (déjà calculé sur le revenu/s) | stand Sell, vente des doublons au max, argent du DAYPASS en minutes, gains hors ligne |
| Simulateur | `economy_sim_v3.apply_visitor1()`, `python tools/sim/milestones.py 8 6 --visitor1` : mêmes temps à la minute près pour les 3 profils (monde 2 à 6 min, P1 à 10 min, P2 à 45 min pour le joueur moyen), revenus affichés × 2 |

Tests (Play) : `selftest` PASS ✅ ; Common posé → étiquette « +$1/s » et HUD « +$1/s » ✅ ; argent +10 en 10 s ✅ ;
pas d'erreur de script. Rojo n'avait pas recopié `Config` : recopié avec `multi_edit` (tailles vérifiées identiques).

### 2026-12-01 — Montrer plutôt qu'écrire : tutoriel en pictogrammes (principe de l'auteur)

Principe posé par l'auteur : il vaut mieux montrer qu'écrire, pour faire réfléchir le joueur. Le début du jeu passe des
phrases aux pictogrammes (mêmes images que dans le monde et dans la barre d'objets).

| Avant | Après |
|---|---|
| Bandeau « 📜 STEP 1/7 · Walk to the sand and tap FIND TREASURE! » | « GO DIG » + coffre ; 7 points d'avancement (or = fait, blanc = en cours) au lieu de « STEP n/7 » |
| « Put your crate on the blue zone! » | caisse de la vraie couleur (celle de la barre) ➡️ carré cyan (= la zone CRATE DROP) |
| « Wait for your crate to open! » / « Tap your crate to open it! » | caisse ⏳ / 👆 caisse « OPEN! » |
| « Put your item in your museum! » | l'objet trouvé (son icône) ➡️ musée |
| « Buy a skill in Research! » | 🔬 « BUY! » (le 🔬 du bouton Research, qui clignote) |
| « Earn $12, then follow the line to UPGRADES! » / « …and buy one! » | 💵 $12 ➡️ ⬆️ / ⬆️ « UPGRADE! » (le ⬆️ de l'enseigne du stand) |
| « Dig again: find more crates! » | « DIG AGAIN » + coffre |
| Fouille du tutoriel : « ⛏️ Dig the glowing spot: a crate is hiding there! » | ⛏️ ✨ ➡️ coffre (le ✨ est celui de la case qui brille) |
| Gros bouton « ⛏️ FIND TREASURE », bouton du haut « ⛏️ Find Treasure » | « ⛏️ DIG! » + coffre ; « GO DIG » avec l'icône coffre |
| Panneau du bac « ⛏️ FIND TREASURE » | « ⛏️ DIG » + coffre (`BuildMap`, `DigSign`) ; caché quand on est dans le bac (énorme vu de près) |
| Flèche au sol : ⬇️ seul au-dessus de la cible | icône de ce qui attend là-bas au-dessus du ⬇️ (caisse sur le dépôt, 👆 sur la caisse prête, objet sur la salle, ⬆️ sur le stand) |

Code : `setBanner` / `tutorialPicto` / `crateIcon` / `setGuide(target, icon)` dans `ClientMain`, `DigUI` (rangée du tutoriel),
`tools/BuildMap.luau` (panneau du bac, aussi modifié dans la place ouverte).
Tests (Play, partie neuve) : bandeau de chaque étape regardé à l'écran (1 à 6) ✅ ; écran de fouille du tutoriel ✅ ; caisse +
⬇️ au-dessus du dépôt ✅ ; panneau du bac caché dans le bac ✅ ; `selftest` PASS ; `check_texts` 0 ; pas d'erreur de script.
Non vérifié : téléphone (taille du bandeau en vue compacte), un vrai enfant qui découvre le jeu (mise en situation à faire).

### 2026-12-01 — Zones des mondes 1 et 2 réduites (trop dures)

Demande de l'auteur. `Config.Regions[1].shape` : crique 22 → 14 blocs (`.##.` + 3 × `####`) ;
`Config.Regions[2].shape` : manette 30 → 26 blocs (`.####.`, 3 × `######`, `##..##`). Couches, PV et caisses inchangés.
Tests (Play) : `selftest` PASS ✅ ; `digTest` PASS ✅ (monde 1 : 16 à 32 coups par fouille ; monde 2 : 45 à 282 selon dégâts/critique, un seul tirage par cas).

Retour de l'auteur (même jour) : les textes du bandeau, c'est lui qui les donne. Bandeau = son texte + une icône :
Go Find Treasure (coffre) → Open the Crate (caisse, étapes « poser » et « ouvrir ») → Place the Treasure (l'objet trouvé) →
Do Research (🔬) → Buy an Upgrade (⬆️) → Go Find Treasure (coffre). Les rangées « caisse ➡️ zone », « 🔬 BUY! », etc. sont retirées.
Largeur calculée (TextService) : tout tient, y compris petit téléphone 667 × 375 (« Place the Treasure » 266 px / 311).
Non regardé à l'écran : Studio était en test chez une autre session.

### 2026-12-01 — Prestige v2 (prix seul, tout remis à zéro, bonus définitifs) et listes qui défilent

Demande de l'auteur : le menu My Collection doit défiler (PC et téléphone) ; le menu Prestige ne montre que ce
qu'il débloque et son prix ; plus de « Find 5 treasures in Console Forest » ; le prestige remet tout à zéro, même
l'arbre de compétences, mais donne des bonus définitifs (plus de visiteurs, plus d'argent par visiteur, 5 points de recherche).

| Fait | Détail |
|---|---|
| Défilement | `Panels.fitCanvas` : `AutomaticCanvasSize` ne comptait pas les lignes tenues par un `UIAspectRatioConstraint` (6 objets : 500 px au lieu de 1 100, presque pas de défilement). La hauteur vient maintenant de `AbsoluteContentSize` du layout. Appliqué aux 4 listes des menus (My Collection, Sell, Crate Shop, Index) |
| Condition | `CanPrestige` = argent gagné dans la partie ≥ prix (plus de `requiredRegion` / `requiredFinds`, plus de `prestigeFinds` dans l'état) |
| Remise à zéro | en plus d'avant : arbre (`nodes`), recherche, foreuses. Gardés : permis (ceux dépensés dans l'arbre sont rendus : ils ne se gagnent qu'une fois), collections, caisses connues du Crate Shop, tutoriel, DAYPASS |
| Bonus définitifs | `Config.Prestige` : argent par visiteur × 600 (`incomeMult`), visiteurs × 1,3 (`visitorMult`, cumulé), +5 recherche, +1 permis, +1 étage |
| Menu | « You get forever: » 5 tuiles (x600 Money, +30% Visitors, +5 Research, +1 Floor, +1 Permit), « Price: » barre d'argent, bouton (2e appui : « Restart all? Tap again! »). Plus de ligne « resets / you keep », plus d'étages ni de prestige actuel |
| Rythme | `apply_prestige_v2` dans le simulateur ; sans bonus de visiteurs, la remise à zéro de l'arbre retarde P3 de 30 min ; × 1,3 garde le rythme d'avant (joueur moyen : P2 42 min, P3 2 h 11, P5 3 h 39 ; avant 45 min, 2 h 11, 3 h 35) |

Tests (Play) : `selftest` PASS avant et après un prestige ✅ ; My Collection à 6 objets : liste de 1 110 px, la molette
descend de 500 px ✅ ; menu Prestige regardé à l'écran ✅ ; prestige par le bouton (2 appuis) → arbre vide, recherche 5,
foreuses 0, objets 0, argent 0, permis 2 ✅ ; un Common après P1 : 78 visiteurs/min et +$780/s (× 600 × 1,3) ✅ ;
pas d'erreur de script. Non vérifié : défilement au doigt sur téléphone, rendu des permis rendus (aucun point à permis acheté pendant le test).

## 2026-12-01 — Décor : montagnes « mesa » autour de l'île

Demande de l'auteur : un décor de montagnes autour de la carte pour un sentiment de vallée fermée, roches à
strates colorées comme le biome mesa de Minecraft.

| Fait | Détail |
|---|---|
| `Map.Mountains` | construit par `tools/BuildMap.luau` (bloc `MONTAGNES`) : 22 massifs en rangée avant (r 420-440, 35 à 95 studs de haut, en gradins, pied de sable rouge côté île) + 20 massifs en rangée arrière (r 510-540, 100 à 190 studs) qui bouchent les trous ; mer gardée entre la plage (r 322) et les montagnes |
| Strates | 10 bandes (orange, crème, rouge, ocre, terre cuite, brun, rose, gris mauve), Sandstone, fonction de l'altitude seule : les bandes se suivent d'un massif à l'autre ; sommets plats d'herbe sèche + buissons |
| Coût | 2 183 pièces ancrées ; chaque massif est un Model `Atomic` + `LevelOfDetail = StreamingMesh` (silhouette gardée de loin quand le téléphone décharge) |

Vérifié en Édition (captures au sol et vue d'en haut) : horizon fermé dans toutes les directions. Non vérifié :
performance sur téléphone, collision au bord (on peut marcher sur la mer jusqu'aux montagnes, qui bloquent).

## 2026-12-01 — Récolte : l'argent s'empile sur les trésors, aimants

Demande de l'auteur : les trésors empilent leur argent (on voit l'argent accumulé et l'argent par seconde), le joueur
doit s'approcher pour le récupérer ; deux boutons au-dessus de l'argent : un aimant payé en dollars du jeu (le corps
du joueur devient l'aimant, récolte automatique) et, choix de l'auteur, un aimant géant en Robux. Aimant en dollars :
un seul achat (choix de l'auteur).

| Fait | Détail |
|---|---|
| Argent empilé | les visiteurs paient le trésor (`data.placed[uid].bank`) au lieu du joueur ; le hors-ligne aussi (« Go grab it! ») ; ranger un objet (`StoreItem`) paie son argent empilé |
| Étiquette | « 💰 $X » doré au-dessus de « Nom Lv » et « +$X/s » (`Visuals.setBank`, mis à jour 2 fois/s), vide à 0 |
| Récolte | `CollectService` (nouveau) : toutes les 0,15 s, ramasse ce qui est à moins de 7 studs (`Config.Collect.radius`), même étage de son musée → `Collected` : pièces dorées qui jaillissent et filent vers le joueur, « +$X » au-dessus du trésor |
| Aimant 🧲 (vert) | `BuyMagnet`, $5K (`magnetPrice`), un seul achat, gardé au prestige (`data.magnet`) : rayon 22 studs ; anneau bleu au sol autour du joueur (vu par lui seul) dans son musée ; bouton « $5K » puis « ON », bat quand on peut se l'offrir |
| Aimant géant 🧲 (violet) | gamepass `giantGamepassId` (0 = « Soon », toast « Coming soon! ») : tout l'étage où l'on est, dans la salle seulement |
| Tutoriel | étape « Buy an Upgrade » : sans assez d'argent mais avec de l'argent empilé, le tracé mène d'abord au trésor le plus riche (💰) |
| Outils | `StudioDebug` : `magnet`, `giantMagnet`, `bank` ; selftest vérifie `bank` (nombre ≥ 0) |

Tests (Play) : loin des trésors, l'argent du joueur reste à 0 et les tirelires montent ✅ ; à 15 studs rien, à 5 studs
seul le trésor proche est ramassé ✅ ; aimant : achat OK, 2e achat refusé, rayon 22 (coin du musée : rien ; à 16 studs
d'un trésor : seulement lui) ✅ ; aimant géant : tout l'étage depuis un coin, rien hors du musée ✅ ; selftest PASS ✅ ;
aucune erreur de script ✅. Corrigé en route : le défilement « +$X » passait sur les nouveaux boutons ; l'anneau
(disque trop pâle, puis debout à cause du pivot) → bord lumineux à plat. Captures : `docs/captures/recolte/`.
Non vérifié : téléphone (taille des 4 boutons côte à côte), deux joueurs, vrai gamepass (id à créer).

## 2026-12-01 — Caisses plus rapides, Sell en deux appuis, « To Dig » dans l'Index, cadeau DAYPASS

Demandes de l'auteur : raccourcir l'apparition du nouvel objet à l'ouverture des caisses ; double validation au
stand Sell ; montrer dans l'Index quelques objets à trouver par rareté et par monde avec « To Dig » au lieu du « ? » ;
un PNJ sur un cadeau à la place du dinosaure, qui remplace le bouton DAYPASS (écran épuré).

| Fait | Détail |
|---|---|
| Ouverture de caisse | roue 1,9 s + 0,1 s par rang de rareté (avant 2,6 + 0,15) ; pause après l'arrêt 0,35 s (avant 0,6) ; carte de l'objet 1,5 s (avant 3 s) ; envol vers la barre 0,35 s (avant 0,45) |
| Sell | chaque SELL en deux appuis comme SELL ALL : 1er appui = « Sure? » en rouge, 2e dans les 4 s = vente |
| Index | par monde et par rareté, les `Config.IndexTeaser` (= 1) premiers objets pas trouvés : image + nom + tampon « ⛏️ TO DIG » ; les autres restent « ? » ; trouvé → le suivant de la même rareté est montré |
| Cadeau | `BuildMap` : `giftStand` (cadeau rouge, rubans dorés, nœud, panneau « 🎁 DAYPASS ») dans `Map.Stalls.Daily` à la place du `DinoSkeleton` ; `CityService` pose l'anneau devant (menu `daily`, `Config.City.stallPanels`) et le PNJ debout sur le couvercle (haut bleu, attribut `KeeperColor`) ; le client montre un gros « ! » qui sautille au-dessus quand une récompense est prête (après le tutoriel) |
| Bouton DAYPASS | retiré du HUD ; fin du tutoriel : tant que la 1re foreuse n'est pas achetée et qu'une récompense est prête, prochaine action = `daily` (tracé bleu vers l'anneau du cadeau, icône 🎁) |

Tests (Play) : cadeau, PNJ, « ! » et tracé visibles ✅ ; entrer dans l'anneau ouvre « Daily Rewards » ✅ ; Index
monde 1 avec 2 objets : #003 (Common) et #006 (Rare) en « TO DIG », les autres « ? » ✅ ; Sell : 1 appui → « Sure? »,
rien vendu ; 2 appuis → vendu (+$60) ✅ ; selftest PASS ✅ ; pas d'erreur de script. La place Studio a été modifiée en
Édition (dinosaure retiré, cadeau posé) : à sauvegarder. Non vérifié en jeu : la nouvelle durée de l'ouverture des
caisses (changement de valeurs seulement), téléphone.

### 2026-12-01 — File d'attente devant le musée, partie gauche (zone gaming + labo), Prestige et Research hors de l'écran

Demande de l'auteur (+ vidéo de référence : poste d'entraînement en plein air, cercle en pointillés, « +X » qui montent,
pastille jaune d'amélioration avec le prix qui flotte, l'équipement change d'aspect à chaque niveau).
Réponses de l'auteur aux questions : on s'assoit sur le canapé et on joue à la console, **ça améliore la chance** ;
le « % » du panneau = bonus d'argent par visiteur ; on retire la ligne « +$/s · 🚶/min » ; tutoriel : étape « Go Practice ».

| Fait | Détail |
|---|---|
| File d'attente | `Config.Queue` / `QueueLength` / `QueueSlot` : serpentin de 2 × 9 places à droite de l'allée (vu de la place), poteaux + cordons (`BuildMap`, dossier `Plot.Queue`). Longueur = affluence : 60/min = 5 personnes, +3 à chaque doublement, max 18 (`MuseumService.updateQueue`, toutes les 0,3 s). Les visiteurs affichés sortent de la tête, entrent par la porte (`Queue.door`, case réservée « Keep the door free for visitors! »), visitent, puis repartent par la trappe du toit |
| Panneau | `Plot.Queue.QueueSign`, juste derrière la file côté place : 🚶 visiteurs/min · 💵 bonus par visiteur (« +35% », « x600 » au-delà de × 10, ⚡ pendant un boost) · = $/s. Mis à jour chaque seconde par le serveur |
| HUD | ligne « 💵 +$/s 🚶 /min » retirée ; boutons Research et Prestige retirés (restent Index et My Collection) |
| Partie gauche | `Plot.Wing` (côté +X du terrain, pelouse prolongée de 26 studs) : `Gaming` (tapis, cercle `SeatRing`, `CouchSpot`, `TvSpot`, `UpgradePad`, `PrestigeSpot`) et `Lab` (paillasse, fioles, microscope, tableau, anneau `ShopZone` Panel = research, `LabIcon`). Décor entre les terrains décalé (il tombait dedans) |
| Zone gaming | nouveau `PracticeService` : canapé + télé + console à l'aspect du niveau (`Config.Practice.tiers` : Old TV, Flat Screen $1K, Gamer Couch $100K, RGB Setup $50M, Mega Screen $20B, Golden Setup $10T). Entrer dans le cercle assoit le propriétaire (3 s de répit après un saut) ; assis : + gain 🍀 par seconde (« +3 🍀 » qui monte), chance = 0,08 × log2(1 + points/100) ajoutée à `GetEffects().luck` (100 pts = +8 %, 1 000 = +28 %). Télé : « 🍀 +X% ». Pastille : prix (vert/rouge), « +N 🍀/s », ▼, invite E « Upgrade ». Points et installation gardés au prestige. Données : `data.practice = { points, tier }` |
| Prestige | icône 🔄 qui flotte devant la zone gaming (côté place), barre vers le prix, « ! » + pulsation quand c'est possible ; la toucher ouvre le menu Prestige (ClickDetector, chez soi seulement) |
| Labo | entrer dans l'anneau ouvre Research (même règle que les stands) ; 🔬 flotte au-dessus avec « ! » quand une recherche est payable |
| Tutoriel | 8 étapes (`TutorialDone` = 8) : … Buy an Upgrade → **Go Practice** (🎮, tracé vers le cercle du canapé, fini au premier point gagné) → Go Find Treasure. « Do Research » : le tracé mène au labo. Anciennes parties : `tutorialV` 3 (v2 avec 7 = fini → 8) |

Tests (Play, Studio) : `selftest` PASS (avant et après) ✅ ; 2 objets posés → file de 5, 6 visiteurs dedans, panneau « 60/min · +0% · $2/s » ✅ ;
visiteurs qui sortent de la file, passent la porte et entrent ✅ ; labo : entrer dans l'anneau ouvre Research ✅ ; étape 6 :
cercle → assis automatiquement, points +1/s, tutoriel 6 → 7 ✅ ; pastille : $1.5K → Flat Screen (niveau 2) ✅ ; clic sur l'icône
Prestige → menu Prestige ✅ ; `check_texts` 0 ✅ ; pas d'erreur de script. Captures : `docs/captures/zone-gauche/`.
Non vérifié : téléphone (taille des icônes qui flottent, invite E au doigt), plusieurs joueurs (un autre joueur peut s'asseoir
sur mon canapé sans rien gagner), départ par le toit quand la salle est pleine d'objets, équilibrage de la chance.
Rojo n'a pas recopié la toute dernière version de `BuildMap` (modifiée en même temps par une autre session) : le décor
déplacé a été recopié à la main dans la place ouverte.

### 2026-12-01 — Flèches au sol, projecteur du tutoriel, étapes Gift + Drill, pop-ups cliquables

Demandes de l'auteur : flèches au sol pour montrer où aller ; écran assombri sauf l'icône à toucher, avec une flèche,
à chaque clic du parcours (onglets compris) ; ajouter le cadeau DAYPASS et l'achat de la foreuse au tutoriel ; pop-ups
cliquables (foreuse payable, caisse prête) qui téléportent sur place, jamais pendant une fouille.
Réponses de l'auteur : l'achat = la 1re foreuse ; nouvelles étapes après Go Practice ; pop-ups courtes ; les flèches
au sol remplacent le trait bleu à mi-corps.

| Fait | Détail |
|---|---|
| Flèches au sol | nouveau module client `Guide` : chemin de gros chevrons bleu clair à bord sombre (texture `Config.Textures.guideArrow`, générée par `make_textures.py`) sur une bande sombre translucide, qui défilent vers la cible ; PathfindingService (ligne droite posée au sol si pas de chemin ou grand détour), recalculé quand on bouge ; caché tout près de la cible. L'icône + ⬇️ au-dessus de la cible restent |
| Projecteur | tutoriel seulement : voile noir (4 bandes autour d'un trou, `Active = false` : on peut toujours marcher et toucher ailleurs), anneau doré qui pulse, ⬇️ (ou ⬆️ si la cible est en haut) qui sautille. Cibles : DIG (0, 9), GO DIG loin du bac (9), case de la caisse puis invite « Drop » (1), caisse prête (2), case de l'objet puis Place (3), dans Research la recherche puis Buy (4), l'amélioration (5), Claim (7), invite de la foreuse 1 (8) |
| Tutoriel | 10 étapes : … Go Practice (6) → **Claim the Gift** 🎁 (7) → **Buy a Drill** ⚙️ (8) → Go Find Treasure (9) → fini (10). Le cadeau est prêt dès l'étape 7 ; une étape impossible est sautée (cadeau déjà pris, foreuse déjà là : `Progression.CheckTutorial`). Anciennes parties : `tutorialV` 4 (v3 avec 8 = fini → 10) |
| Pop-ups | après le tutoriel, en haut au centre, 8 s avec barre de temps : « New Drill! » ⚙️ (prochaine foreuse payable) et « Crate Ready! » + icône de la caisse ; rappel toutes les 3 min si toujours vrai ; pas si on est déjà sur place ; jamais pendant une fouille / ouverture (`C.busy`). La toucher : `Teleport("drill")` (à côté du pupitre) ou `Teleport("crates")` (devant la caisse), caméra replacée derrière le joueur |

Tests (Play, Studio) : flèches visibles du musée au bac ✅ ; projecteur sur DIG, clic qui passe à travers le voile et lance la
fouille ✅ ; étape 1 : case de la caisse puis invite Drop ✅ ; 2 : caisse prête ✅ ; 3 : Place ✅ ; 4 : recherche puis Buy ✅ ;
5 : amélioration ✅ ; 7 : Claim → étape 8 (+$120) ✅ ; 8 : invite de la foreuse, achat → étape 9 ✅ ; 9 : GO DIG ✅ ; pop-ups
« New Drill! » et « Crate Ready! » (icône Rare) ✅, téléportations drill / crates ✅ ; selftest, saveTest, selftestBroken PASS ✅ ;
`check_texts` 0 ✅ ; pas d'erreur de script. Corrigés en route : point d'arrivée (bac couché, clamp), flèches trop fines,
fentes claires entre les bandes du voile, `popupNear` sur un dossier.
Non vérifié : téléphone (taille de la flèche et des pop-ups, invites tactiles), clic sur la pop-up dans une vraie partie (testé
par la remote, la pop-up avait expiré pendant les captures), position exacte du trou sur l'invite Roblox (la capture ne dessine
pas les invites ; trou centré sur l'invite d'après sa taille réelle). La fouille du tutoriel n'a pas de projecteur (le bloc
qui brille et le bandeau ⛏️ ✨ ➡️ restent).

### Suite : plus imposant, horizon fermé, cactus et acacias

Retour de l'auteur : « encore plus imposante », ne plus voir le fond bleu entre les montagnes, ajouter cactus et arbres.

| Fait | Détail |
|---|---|
| Hauteurs | avant 55 à 130 studs (r 425-445), arrière 150 à 250 (r 520-545), strates plus épaisses (bandes de 3 à 11 studs) |
| Rempart | 36 segments à r 650, 230 à 330 studs de haut, chacun 1,7 × l'écart entre deux segments (ils se chevauchent), gradins rares : aucun trou dans l'horizon |
| Végétation | cactus en blocs (tronc + bras coudés) sur le sable rouge et les sommets avant, acacias (tronc penché, couronne plate) sur les sommets avant et au pied ; `Map.BeachDeco` : 24 cactus sur la plage, seulement entre les terrains |
| Coût | 4 995 pièces ; rangée arrière et rempart sans ombre portée |

Vérifié en Édition (vue d'en haut et au sol depuis l'arrière-boutique) : vallée fermée, plus de fond bleu.
Non vérifié : images/s sur téléphone (≈ 5 000 pièces ancrées de plus).

### 2026-12-01 — Retours de la vidéo de l'auteur (début de partie commenté)

L'auteur a joué le début du jeu en vidéo et l'a commenté (vidéo sans son, remarques reliées à l'écran par la souris).

| Remarque | Fait |
|---|---|
| Flèches au sol : pas d'ombres sur les côtés, plus fluides | plus de bande sombre sous les chevrons (pièce invisible, seule la texture se voit) ; pièces réutilisées d'un calcul à l'autre et défilement compté depuis l'arrivée : les chevrons ne sautent plus quand le chemin est recalculé (avant : saut tous les 4 studs) |
| « On peut rehausser un peu celui-là » (bouton DIG) | DIG! remonté de 5 % de la hauteur d'écran |
| « Follow the arrow: drop it behind your museum! » inutile | phrase retirée sous « +1 CRATE! » et sous le nom d'un objet trouvé |
| Place the Treasure : pas besoin de noircir l'écran | projecteur sans voile pour cette étape (anneau doré + ⬇️ sur Place seulement) ; `Guide.spotlight(target, noShade)`, 2e valeur de `C.spotTarget` |
| Index et My Collection l'un au-dessus de l'autre | grille du flanc droit en une colonne (Index en haut) |
| Labo : un seul logo, avec le « ! », au-dessus de la flèche | le repère du chemin vers le labo = disque violet 🔬 + pastille « ! » posé sur la ⬇️ ; le 🔬 qui flotte au-dessus de la paillasse se cache pendant ce temps |
| Research : pas besoin d'assombrir, la recherche clignote, une flèche sur la recherche puis sur Buy | voile retiré dans Research ; la recherche payable bat, anneau + ⬇️ dessus, puis sur Buy |
| « Il faut enlever cette flèche-là » (stand Upgrades) | plus de ⬆️ au-dessus de la ⬇️ (deux flèches opposées) : juste la ⬇️, le panneau du stand montre déjà ⬆️ UPGRADES |
| Canapé : sortir seulement avec Espace, c'est nul ; animation de jeu | nouveau module client `Gamer` : bouton rouge **EXIT** en bas au centre quand on est assis (au-dessus de Rotate/Place si on tient un objet) ; il lève le joueur et le pose hors du cercle côté caméra (pas rassis). Pose « il joue » : manette tenue devant lui, pouces qui s'agitent, tête qui hoche, pour tout joueur assis sur un canapé de jeu |

Détail technique : les avatars récents n'ont plus de Motor6D mais des `AnimationConstraint` ; tourner leur C0 ou leurs attaches
ne fait rien. La pose modifie `Transform` juste après l'Animator (`RunService.PreSimulation`), ce qui marche pour les deux
types d'articulations, sans animation à publier. Angles réglés en test (mains à ±0,6 stud du milieu, 1,2 stud devant).
Une texture sur une pièce à Transparency = 1 s'affiche bien (vérifié).

Tests (Play, Studio) : chevrons seuls au sol ✅ ; DIG plus haut ✅ ; Place sans voile, anneau + flèche ✅ ; Index au-dessus de
My Collection ✅ ; disque 🔬 « ! » sur la flèche du labo, icône flottante cachée ✅ ; Research sans voile, recherche qui bat +
flèche ✅ ; Upgrades : une seule ⬇️ ✅ ; EXIT visible assis, clic → debout hors du cercle, pas rassis au bout de 4,5 s, manette
retirée ✅ ; pose avec manette ✅ ; selftest, saveTest PASS ✅ ; `check_texts` 0 ✅ ; pas d'erreur de script.
Non vérifié : « +1 CRATE! » sans phrase (changement d'une ligne, pas de fouille complète jouée) ; fluidité des flèches en
marchant (à juger en jouant) ; pose vue par un autre joueur (test multijoueur) ; téléphone.
En attente de l'auteur : déplacer l'icône 🔄 Prestige (« pas de bouton ici, il faut le mettre plutôt ici ») — endroit à préciser.

### Suite : caisses solides, Collect Money, Prestige, panneau de la file, pastille du canapé

Retours de l'auteur (captures) : on ne doit pas traverser les caisses ; après Research, aller directement à Buy an
Upgrade (sans passer par l'argent) ; nouvelle étape « Collect Money » après Go Practice, qui montre qu'il faut
s'approcher des trésors ; Prestige à gauche devant le musée ; panneau de la file plus petit et derrière la file ;
pastille du canapé incompréhensible → « Upgrade Gaming Setup », le niveau et la chance par seconde.

| Fait | Détail |
|---|---|
| Caisses solides | `Visuals.box(…, { solid = true })` : caisses déposées derrière le musée et piles des foreuses (`CanCollide`) ; le fantôme de pose reste traversable |
| Tutoriel | 11 étapes : … Buy an Upgrade (5, flèches directement vers le stand) → Go Practice (6) → **Collect Money** 💰 (7, `Config.TutorialCollect` : flèches vers le trésor le plus chargé ; finie à la première récolte, `CollectService`) → Claim the Gift (8) → Buy a Drill (9) → Go Find Treasure (10) → fini (11). Sautée s'il n'y a aucun trésor posé. Sauvegardes : `tutorialV` 5 (v4 ≥ 7 : +1) |
| Argent avant l'étape 7 | sans ramasser, le joueur n'aurait eu que ~2 $ pour l'amélioration à 12 $ : avant Collect Money, les visiteurs paient directement dans la poche (`MuseumService.payAt`) ; ensuite l'argent s'empile sur les trésors comme avant |
| Prestige | `PrestigeSpot` à l'avant gauche du sol du musée (repère du sol x 28, z -24), case réservée « That's the Prestige spot! » (`Config.Place.reserved`) |
| Panneau de la file | 65 % de la taille, au bord avant du musée (vu de la place : la file, le panneau, le musée) |
| Pastille | étiquette « Upgrade Gaming Setup », « Lv 1 ▶ Lv 2 », « 🍀 +1/s ▶ +3/s », prix, ▼ ; au maximum « Gaming Setup », « Lv 4 », MAX ; invite « Gaming Setup Lv 2 » |

Carte reconstruite (`BuildMap`) dans Studio. Testé : PrestigeSpot et panneau aux nouvelles places (vue de face) ✅ ; textes de
la pastille ✅ (➜ ne s'affichait pas dans la police du jeu : remplacé par ▶, pas revu à l'écran) ; selftest PASS ✅ ;
`check_texts` 0 ✅.
Non vérifié en jeu (Studio repris par l'auteur pendant le test) : caisses qu'on ne traverse plus, étape Collect Money de
bout en bout, paiement direct avant l'étape 7, ▶ affiché. La place n'est pas sauvegardée après la reconstruction.

### Suite : places fixes des trésors, notifications

Demandes de l'auteur : le même système que les caisses pour poser les trésors dans le musée (places fixes indiquées),
avec par étage autant de places que d'objets à récolter (rez-de-chaussée = mondes 1 et 2…) ; et des notifications
(modèle : carte « nouvel aliment débloqué » d'un autre jeu) quand une caisse est prête, une foreuse à débloquer ou
améliorer, un prestige à passer, un cadeau à ouvrir, avec ce que ça dit et un moyen de s'y téléporter.
Réponses de l'auteur : étages par paires de mondes ; un trésor va dans n'importe quelle place libre.

| Fait | Détail |
|---|---|
| Places fixes | `Config.FloorWorlds` = { {1, 2}, {3, 4}, {5} } → 16, 21 et 6 places (étage 3 et au-delà : 0) ; `Config.TreasureSlots(f)` : grille de 6 × 6 cases (pas de 8 studs, allée centrale libre, hors cases réservées), remplie de l'avant vers le fond, du milieu vers les côtés ; `Config.TreasureSlotIndex` |
| Pose | trésor en main : cube **bleu** (le blanc disparaissait sur le sol blanc) + invite « Place » [E] sur chaque place libre de l'étage où l'on est ; le fantôme se cale sur la place libre la plus proche du point visé ; bouton Place toujours là ; « This floor is full: Store or Sell a treasure! » ; serveur : refus hors place (« Put it on a free spot! ») ; le Gardien pose sur la 1re place libre |
| Anciennes parties | `DataService.fixPlaced` : un trésor hors place va sur la 1re place libre de son étage, sinon d'un autre étage ouvert, sinon retourne dans l'inventaire |
| Notifications | remplacent les pop-ups « New Drill! » / « Crate Ready! » : carte (bandeau titre à la couleur + X, icône dans un carré, ligne grise, nom en couleur, prix, bouton **GO!** qui téléporte, barre de 9 s). Cas : CRATE READY! (caisse et nombre), NEW DRILL! / DRILL UPGRADE! (« Drill 2 ▶ Rare », prix), PRESTIGE READY!, GIFT READY! (« Day N »). Une à la fois, en file ; pas si on est déjà à moins de 40 studs ; rappel après 3 min |
| Téléport | nouvelles destinations `drill:<n>`, `prestige` (7 studs devant l'icône 🔄), `gift` (dans l'anneau du cadeau : le menu s'ouvre) |

Testé (Play, Studio) : 16 / 21 / 6 / 0 places ✅ ; 16 cubes sur le rez-de-chaussée avec un trésor en main ✅ ; pose refusée hors
place, acceptée sur une place, le cube disparaît ✅ ; cartes NEW DRILL!, PRESTIGE READY!, DRILL UPGRADE! ✅ ; GO → devant la
foreuse ✅ ; téléport drill:1, drill:3, prestige, gift ✅ ; selftest PASS ✅ ; `check_texts` 0 ✅ ; pas d'erreur de script.
Non vérifié : cubes bleus et « X » du bouton fermer à l'écran (corrigés après les captures), cartes CRATE READY! et GIFT
READY!, invite E sur un cube, places des étages 1 et 2, migration d'une vraie ancienne partie ; toujours pas testés en jeu :
caisses solides, étape Collect Money.

### Suite : découverte d'un trésor, foreuses, rappels, monde des caisses

Demandes de l'auteur : à la 1re découverte, pas d'encadré du niveau (il n'apparaît, en rebondissant, qu'à partir du
2e exemplaire) ; un encadré « +1 Research » à droite de la carte pour montrer que ce sont les nouveaux trésors qui
donnent la recherche ; une animation de déverrouillage (la carte « TO DIG » de l'Index qui s'ouvre) ; foreuses : caisses
des mondes débloqués au hasard ; ramasser la pile d'une foreuse en appuyant (passer dessus n'était pas clair) ; rappels
de temps en temps (amélioration payable, recherche à faire) ; « World 1 » écrit au-dessus des caisses déposées, et une
seule ligne « Common Crate » au lieu de « Basic Crate » + « COMMON ».

| Fait | Détail |
|---|---|
| Carte, 1re découverte | `BoxUI.showCard` : carte blanche « ⛏️ TO DIG » + 🔒 (comme l'Index), elle tremble 4 fois, le cadenas s'ouvre (🔓) et s'envole, le tampon tombe, la carte se retourne sur le trésor (flash, rayons, NEW!) ; un toucher saute l'animation ; reste 2 s au lieu de 1,5 |
| +1 Research | encadré violet carré (icône `hud_research` + « +1 Research ») à droite de la carte, dessous si l'écran est trop étroit ; plus de « +1 🔬 » flottant dans ce cas |
| Niveau | encadré « Lv 1 · 2/3 before Lv 2 » seulement pour un double : monte en rebondissant puis saute |
| Foreuses | chaque caisse : monde tiré au hasard dans `data.regions` ; plus de ramassage en passant : invite « Collect » [E] sur la pile (`Rig.PileSpot.PickupPrompt` → `Drill.Collect`, propriétaire seulement), active quand la pile n'est pas vide ; `Config.Drills.pickupRadius` retiré |
| Rappels | nouvelles notifications UPGRADE! (amélioration du stand la moins chère payable : « Money per Visitor Lv N », prix) et RESEARCH! (recherche payable, après l'étape 4) ; GO → dans l'anneau du stand Upgrades / du labo (le menu s'ouvre) : destinations `upgrades` et `lab` ; rappel toutes les 3 min tant que c'est vrai |
| Caisses déposées | au-dessus : « Common Crate » (nom à la couleur de la rareté), « 🌍 WORLD N », minuteur ; `Config.Boxes.Basic.name` = « Common Crate » (clé `Basic` gardée) |

Testé (Play, Studio) : pile de 6 caisses Basic des mondes 1 et 2 mélangés ✅ ; pas de ramassage en passant, invite Collect → 6
caisses dans le sac, pile vide, invite éteinte ✅ ; carte verrouillée puis carte finale sans niveau, avec +1 Research ✅ ;
étiquettes « Common Crate / WORLD 2 » ✅ ; carte UPGRADE! ✅ ; GO Research → anneau du labo, menu Research ouvert ✅ ;
téléport `upgrades` ✅ ; selftest PASS ✅ ; `check_texts` 0 ✅ ; pas d'erreur de script.
Non vérifié à l'écran : rebond de l'encadré du niveau (double), carte RESEARCH! elle-même, invite Collect vue d'un autre joueur.

### Suite : caisse trouvée qui vole, places étalées, écran calme, pastille du niveau

Demandes de l'auteur : plus de « +1 CRATE! » après une fouille mais la caisse qui apparaît et file dans la barre ;
places des trésors mieux réparties sur tout le sol ; au tutoriel (ex. Buy an Upgrade) montrer qu'on peut se téléporter
avec les boutons du haut ; retirer le bouton « Soon » de l'aimant géant ; pas de notification pendant une fouille, une
ouverture de caisse ou une animation, une seule chose à la fois, un temps de pause après une fouille ; argent empilé sous
le nom, à gauche du $/s, un peu plus gros ; pastille « 1/3 before Lv 2 » qui s'écrase à l'écran et rebondit, carte plus
longtemps à l'écran ; toucher l'écran ne doit plus sauter l'ouverture (seul le bouton Skip).

| Fait | Détail |
|---|---|
| Caisse trouvée | `C.flyCrates` (ClientMain) : chaque caisse en grand au centre (image + numéro du monde, éclats, son), puis elle file dans sa case de la barre ; `C.busy` pendant l'animation |
| Places | `Config.TreasureSlots` : colonnes de part et d'autre de l'allée (|x| 8 à 26), rangées de z -24 à 24, 6 ou 4 colonnes selon l'écart le plus grand ; case réservée décalée d'un cran vers le centre. Rez-de-chaussée 4 × 4, étage 1 6 × 4 (21), étage 2 4 + 2. Anciennes poses rangées par `fixPlaced` |
| Tutoriel | `teleportHint` : étapes Research, Practice, Collect, Drill → « My Museum » mis en avant si on n'est pas sur son terrain ; Buy an Upgrade, Claim the Gift → « GO DIG » si on est à plus de 120 studs de la place |
| Aimant géant | bouton caché tant que `giantGamepassId` = 0 |
| Écran calme | `C.quiet(s)` / `C.quietUntil` : 5 s après une fouille, 3 s après une caisse ouverte, 4 s après les caisses qui volent ; notifications bloquées aussi pendant un menu ouvert, un gros message, un bouton qui apparaît ; une carte affichée se retire si une fouille ou une ouverture commence (elle reviendra) |
| Étiquette | `Visuals` : « Nom Lv N » puis « 💰 $X » (plus gros, à gauche) et « +$X/s » ; sans argent empilé, « +$X/s » seul au centre ; plus de billboard `Bank` séparé |
| Pastille du niveau | arrive 0,35 s après la carte, à × 2,6 et penchée, s'écrase (son, éclats, la carte encaisse) puis rebondit (Elastic) ; un double reste 2,6 s |
| Skip | roue : seul le bouton Skip saute ; plus de saut ni de fermeture au toucher de l'écran (déverrouillage, carte) |

Testé (Play, Studio) : selftest PASS ✅ ; places 16 / 21 / 6, rez-de-chaussée en 4 × 4 sur tout le sol ✅ ; GO DIG mis en avant à
Buy an Upgrade loin de la place ✅ ; bouton « Soon » absent ✅ ; étiquette « 💰 $43 +$1/s » ✅ ; pastille qui s'écrase ✅ ;
`check_texts` 0 ✅ ; pas d'erreur de script.
Non vérifié : `C.flyCrates` sur une vraie fouille, délai des notifications après une fouille, étages 1 et 2 à l'écran.

### Suite : anneau du labo visible, caisses qui sautent, cartes des mondes, fouilles égales, argent empilé

Demandes de l'auteur : l'anneau du labo était blanc sur blanc ; une petite animation des caisses qui attendent ; retirer la
rangée d'icônes des objets sur les cartes des mondes (« pas beau ») ; toutes les fouilles doivent suivre les mêmes règles
(parfois une seule couche) ; argent empilé de chaque trésor plus visible (contour noir plus gros, couleur qui brille).

| Fait | Détail |
|---|---|
| Anneau du labo | `BuildMap` : `ring(…, dashColor, discTransparency)` ; labo = pointillés violets en Neon + disque à 0,6 (avant : pointillés blancs sur le sol blanc). Anneau du canapé inchangé (blanc sur le tapis violet). Place en cours corrigée à la main en Édition (les 6 terrains) |
| Caisses qui attendent | `ClientMain` : les caisses de la pile des foreuses de son terrain sautent toutes les 2,6 s (0,8 stud, 0,34 s, petite bascule), en vague ; les caisses d'une même colonne sautent ensemble ; rien au-delà de 120 studs |
| Cartes des mondes | `Panels.renderMap` : plus de rangée d'icônes ; « Collection N/M » un peu plus gros à la place |
| Fouilles égales | Cause : profondeur tirée au hasard (`layers = { 1, 3 }`…) puis augmentée par les grosses caisses (`minLayers`). Maintenant `Config.Regions[i].layers` = un nombre fixe par monde (2, 2, 3, 4, 4) ; `minLayers` supprimé des caisses |
| Argent empilé | `Visuals` : « 💰 $X » avec `UIStroke` noir de 3 px + dégradé blanc-or → jaune → orange, un peu plus haut |

Testé (Play, Studio) : selftest PASS ✅ ; digTest PASS ✅ (monde 1 : 17 à 44 coups, monde 2 : 44 à 199, monde 5 : 184 à
1 546 au hasard) ; 2 caisses de la foreuse 1 qui sautent l'une après l'autre (mesure de la hauteur) ✅ ; anneau du labo violet
à l'écran ✅. Non vérifié à l'écran : saut des caisses (vu en chiffres seulement), étiquette d'argent, cartes des mondes.

### Suite : plus de visiteurs qui paient moins, panneau de la file avec le calcul complet

Demandes de l'auteur : plus de visiteurs, qui donnent moins chacun ; le panneau de la file doit montrer le calcul de
l'argent par seconde : une ligne pour ce que produisent les trésors, puis les deux lignes existantes (visiteurs, bonus) qui
mènent au total après les améliorations.

| Fait | Détail |
|---|---|
| Visiteurs | `Config.Museum.visitorInterval` 1 → 0,25 s (240/min au début au lieu de 60) et nouveau `visitorPay` = 0,25 : un visiteur paie le quart de la valeur (`ArtifactValue`). Revenu par seconde inchangé (un Common = $1/s), prix de vente, hors-ligne, récompenses quotidiennes inchangés ; l'envie exaucée reste 50 s de revenu (÷ `visitorPay`) ; `Panels.itemIncome` suit |
| Visiteurs à l'écran | `maxVisibleVisitors` 6 → 12 ; file : `QueueLength` = 3 + 3 × log2(vpm / 60) (240/min = 9 personnes, une rangée pleine ; 18 à 1 920/min), `refill` 0,6 → 0,4 s |
| Rythme rapide | `Heartbeat` : tous les visiteurs dus depuis la dernière image arrivent ensemble (`spawnVisitor(player, plot, n)`, `payAt(…, times)`) : un seul est montré, les autres paient d'un coup ; plus de perte au-delà de 60 visiteurs/s |
| Panneau | 4 lignes : 💎 trésors sans amélioration (`Progression.BaseIncomePerSecond` : valeurs × niveaux au rythme de base), 🚶 visiteurs/min, 💵 bonus, trait doré, = total $/s. `BuildMap` (panneau plus haut, `H` = 8,4) ; place en cours corrigée à la main en Édition (les 6 terrains) |

Testé (Play, Studio) : selftest PASS ✅ ; 4 Commons posés : 4,0 visiteurs/s mesurés, $4,4 empilés/s (paiements en marche),
panneau « $4/s · 240/min · +0% · = $4/s » ✅ ; après 3 Visitor Flow + 2 Ticket : « $4/s · 277/min · +10% · = $5.1/s »
(4 × 277/240 × 1,1 = 5,08) ✅, étiquettes des trésors +$1.3/s ✅ ; file de 9, 12 visiteurs dans le musée ✅ ; `check_texts` 0 ✅.
Non vérifié : performances avec 12 visiteurs × 6 joueurs sur téléphone.

### Suite : arbre de recherche v4 (page de l'arbre hors Studio)

Outil : `tools/arbre_recherche.html` (publié en artifact : https://claude.ai/artifact/DDpoUo3g4aKwxwJwhuxbi8) : l'arbre
jouable comme en jeu (brouillard, achats, effets cumulés) et modifiable (prix, effets, places), export Luau de
`Config.TreeSeries`. Décisions de l'auteur prises dessus : le joueur part vers le haut (musée, plus de visiteurs) d'abord.

| Fait | Détail |
|---|---|
| Fouille | Stronger Shovel 2, 2, 2, 2, 3 ; Longer Digs +2 s (au lieu de +3), 1, 1, 2, 3, 3 ; Power Dig +0,25 (au lieu de +0,5), 1, 2, 3, 4 ; Lucky Strike 3 niveaux (3, 4, 5) ; Golden Pickaxe retiré ; Workers au bout de Power Dig IV (case 5, -2) : 12 🧪 + 1 📜 pour les avoir |
| Retirés | Rich Deposit (`extraBoxes` supprimé de `GetEffects` et `DigService`) ; Keeper (`Museum.AutoPlace` supprimé : le joueur pose lui-même ses trésors) |
| Treasure Sense | Plus de contour « ? » dès le départ. `DigService.Hit` : quand un coup laisse une seule couche au-dessus d'une caisse pas encore aperçue, `upd.sense` ; niveau I = ce bloc, II = toute la caisse, III = toute la caisse avec sa rareté (`kind`). `DigUI` : cadre qui bat + ✨, doré pâle ou couleur de la rareté, effacé quand la caisse sort. Texte : « Crates glow when you're close », sans pastille |
| Sauvegardes | `DataService` v4 (`migrateTreeV4`) : points disparus remboursés à leur ancien prix (Golden 5/6/8, Rich Deposit 4/5/6, Lucky Strike IV 5, Keeper 1 📜) ; un point sans son point d'avant (Workers sans Power Dig IV) est retiré et remboursé |
| Tests | `digTest` vérifie Treasure Sense III (des caisses brillent dans chaque monde, toujours une caisse entière avec sa rareté, jamais au tutoriel) ; `selftestBroken` injecte `power_3` sans `power_2` (au lieu de `golden_3`) |

Testé (Play, Studio) : selftest PASS ✅ ; digTest PASS ✅ ; saveTest PASS ✅ ; selftestBroken PASS (18/16) ✅ ; fouille du
monde 1 avec Treasure Sense III : 2 caisses Common qui brillent en vert avec ✨ ✅ ; `check_texts` 0 ✅.
Non vérifié : migration v3 → v4 sur une vraie sauvegarde (DataStore fermé en test) ; tutoriel rejoué avec les nouveaux prix.
À surveiller : sans Golden Pickaxe la pelle plafonne à 3,5 de dégâts (1,25 + 2,25) ; digTest donne ~1 200 coups (monde 4)
et ~1 600 (monde 5) à la pelle de base et ~260 / ~340 à +6 : les mondes 4 et 5 seront longs.

### 2026-12-01 — Simulation v4 : temps des prestiges, mondes et paliers d'argent

Demande de l'auteur : simuler plusieurs joueurs avec les règles actuelles. Nouveau simulateur `tools/sim/economy_sim_v4.py`
(fouille par éclats grain par grain, argent empilé, 4 visiteurs/s, envies, foreuses, canapé, cadeau du jour, hors-ligne,
places fixes par étage, prestige v2 ; mondes, objets et arbre relus dans `Config`), rapport `tools/sim/report_v4.py` →
`docs/simulations/rythme-v4.html` (publié : https://claude.ai/artifact/FyASWELammmLnzhHPYHUA7). 20 joueurs par profil.

| Joueur moyen (jeu d'affilée) | Visé (Config) | Simulé |
|---|---|---|
| Monde 2 / Prestige 1 | 5 / 10 min | 9 / 15 min |
| Monde 3 / Prestige 2 | 28 / 45 min | 40 min / 1 h 13 |
| Monde 4 / Monde 5 | 1 h 05 / 1 h 32 | 2 h 17 / 4 h 47 |
| Prestige 3 | 2 h 12 | 8 h 20 |

Enfant sur téléphone : P1 21 min, P2 1 h 43, P3 10 h 02 ; joueur actif PC : P1 10 min, P2 1 h 00, P3 7 h 01, P4 10 h 44.
En séances : enfant 20 min/jour → P3 au jour 13 ; joueur moyen 30 min/jour → P3 jour 9, P6 jour 23 (le hors-ligne,
2 h de revenu par jour, pèse beaucoup). Cause principale de la lenteur : améliorations du stand à +5 % (à +10 % : P3 à 3 h 00) ;
puis 3 h 24 sans rien à débloquer entre la collection du monde 5 et le prestige 3. Pas de changement de `Config` (en attente de l'auteur).

### 2026-12-01 — Nouveaux prix (P3 en 8 h, P4 en 12 h), ouvriers au monde 3, fenêtre « Welcome back! »

Demandes de l'auteur après la simulation v4 : More Visitors seulement après le prestige 1, prestige 1 à $20K, monde 3 vers
$100M, améliorations à +10 % ; foreuses et canapé au max vers le prestige 3 ; 1er ouvrier au début du monde 3 ; un jeu un peu
dur au milieu : les 5 mondes et le prestige 3 en 8 h, le prestige 4 en 12 h ; au retour d'une déconnexion, une fenêtre propose
de récolter l'argent gagné hors ligne ou de le doubler pour 15 Robux ; aimant géant à l'équivalent de 0,99 €.

| Fait | Détail |
|---|---|
| Prix (`Config`) | prestiges $20K, $10T, $20Sx, $40Sp puis × 2 000 ; mondes 3 / 4 / 5 à $100M, $20Qa, $20Qi ; améliorations +10 % (More Visitors : `minPrestige = 1`) ; foreuses `unlock` 1 200 / 1e6 / 1e9 / 1e12, `upgradeMult` 100 / 1e5 / 3e9 ; canapé 1e3, 1e7, 1e12, 1e17, 3e21 ; trouvés par recherche dichotomique au simulateur, étape par étape |
| Ouvriers | plus de point « Workers » dans l'arbre : débloqués par le monde 3 (`Config.Workers.unlockRegion`), prix fixes 2e7 / 2e16 / 2e19 (`Config.WorkerCost(owned)`) ; sauvegardes v5 : le point acheté est retiré et son permis rendu ; ligne du menu « Unlock ⛰️ Tech Quarry to hire them » |
| Stand Upgrades | More Visitors affiché « 🔒 Prestige 1 » tant qu'on n'a pas de prestige ; serveur : « Prestige first to unlock this! » ; le rappel UPGRADE! l'ignore |
| Hors ligne | `ApplyOffline` ne pose plus l'argent sur les trésors : `data.offlineGain` (après le tutoriel), fenêtre « WELCOME BACK! » (💰, montant, COLLECT ; ✕ = COLLECT), remote `ClaimOffline` ; x2 = developer product `Config.Offline.doubleProductId` (0 = bouton caché), `ProcessReceipt` (reçus dans `data.receipts`, sauvegarde aussitôt) ; pas de notification par-dessus la fenêtre |
| Aimant géant | prix affiché `Config.Collect.giantPrice` = 80 R$ (≈ 0,99 €, plus petit pack) ; bouton toujours caché tant que `giantGamepassId` = 0 |
| Simulateur | `economy_sim_v4.py` relit maintenant prestiges, améliorations, foreuses, canapé et ouvriers dans `Config` ; rapport régénéré (https://claude.ai/artifact/FyASWELammmLnzhHPYHUA7) |

Simulation (20 joueurs moyens, jeu d'affilée) : monde 2 8 min, P1 13 min, monde 3 22 min, 1er ouvrier 23 min, P2 1 h 13,
monde 4 2 h 26, monde 5 4 h 45, 4 foreuses Legendary 5 h 59, canapé au max 6 h 20, P3 7 h 37, P4 11 h 38 (P5 ~15 h 45).
Enfant sur téléphone : P1 18 min, P2 1 h 37, P3 9 h 13, P4 après 14 h ; joueur actif : P3 6 h 20, P4 10 h 03.
En séances : enfant 20 min/jour → P3 jour 12 ; joueur moyen 30 min/jour → P3 jour 8, P4 jour 12, P7 jour 24.
Tests (Play, Studio) : selftest PASS ✅ ; saveTest PASS ✅ ; digTest PASS ✅ ; More Visitors refusé avant P1, acheté après ✅ ; ouvrier
refusé avant le monde 3, acheté au monde 3, remis à zéro et rebloqué au prestige ✅ ; fenêtre Welcome back ($4,2M) ouverte,
COLLECT donne l'argent une fois, la fenêtre se ferme ✅ ; stand Upgrades « Prestige 1 » à l'écran ✅ ; `check_texts` 0 ✅ ; pas d'erreur de script.
Non vérifié : vraie reconnexion (DataStore coupé en Studio), achat Robux x2 (produit à créer), fenêtre sur téléphone,
`tools/arbre_recherche.html` montre encore le point Workers.

### 2026-12-01 — Totem du musée à gauche de l'entrée

Demande de l'auteur : la gestion du musée (trésors, prestige, ouvriers…) n'avait pas de place à elle (menu « My Museum »
caché derrière une invite « Manage museum » invisible à l'entrée ; icône Prestige sur le sol du musée).

| Fait | Détail |
|---|---|
| Totem (`tools/BuildMap.luau`, `Plot.Totem`) | dans l'allée, à gauche de l'entrée vue de la place (x 17, z hallFront - 1) : socle, pilier bleu-vert à tenons, chapeau doré, écran « 🏛️ MY MUSEUM » tourné vers la place ; anneau `ShopZone` devant (Panel = `museum`) ; `ring` sorti du bloc de la partie gauche pour servir aux deux |
| Menu « 🏛️ My Museum » (`Panels`, `renderMuseum`) | ouvert en entrant dans l'anneau (après le tutoriel), fermé en sortant ; menu de stand à droite : On display (nombre, $/s, See → My Collection), Workers, Prestige (See → menu Prestige) ; ancien nom `shop` |
| Prestige | icône 🔄 + barre déplacées au-dessus du totem (`Totem.PrestigeSpot`) ; notification PRESTIGE READY! : GO téléporte dans l'anneau du totem (le menu s'ouvre) |
| Retiré | invite « Manage museum » sur `LikePart` ; `PrestigeSpot` / `PrestigeBase` du sol. La case réservée du sol (`Config.Place.reserved`) est gardée pour ne pas décaler les places des trésors déjà posés |

Tests (Play, Studio, après BuildMap) : selftest PASS ✅ ; menu ouvert dans l'anneau (On display, Workers 🔒 Tech Quarry, Prestige
« Earn $20K ») ✅ ; fermé en sortant ✅ ; teleport `prestige` → au centre de l'anneau, menu ouvert ✅ ; icône 🔄 sur le totem ✅ ; pas d'erreur de script.
Non vérifié : rendu à l'écran (Studio réduit, pas de capture), téléphone.

### 2026-12-01 — « Buy an Upgrade » retirée du tutoriel, More Visitors grisé avant le prestige 1

Demandes de l'auteur. Tutoriel en 10 étapes : … Do Research (4) → Go Practice (5, `Config.TutorialPractice`) → Collect Money (6)
→ Claim the Gift (7) → Buy a Drill (8) → Go Find Treasure (9) → fini (10). Sauvegardes `tutorialV` 6 : une partie v4 / v5 au-delà
de l'étape 5 recule d'un cran (celle qui était sur Buy an Upgrade arrive sur Go Practice). Retirés : tracé vers le stand
Upgrades, bouton qui bat et projecteur dans le menu, passage d'étape à l'achat d'une amélioration.
Stand Upgrades : tant qu'on n'a pas de prestige, la case More Visitors est couverte d'un voile gris
« 🔒 Available after Prestige 1 » (toucher = la case tremble).
Tests (Play) : recherche achetée à l'étape 4 → bandeau « Go Practice » ✅ ; une amélioration achetée ne fait plus avancer ✅ ;
assis sur le canapé → étape suivante ✅ ; voile gris à l'écran ✅ ; selftest PASS ✅ ; `check_texts` 0 ✅.
Non vérifié : migration d'une vraie sauvegarde v5 (DataStore coupé en Studio), téléphone.

### 2026-12-01 — L'argent s'empile toujours sur les trésors, hors ligne compris

Décisions de l'auteur : même avant l'étape Collect Money, les trésors empilent leur argent (plus de paiement direct dans la
poche) ; au retour, l'argent gagné hors ligne est posé sur chaque trésor (sa part), le joueur va le chercher à pied ; s'il
paie le x2, chaque trésor reçoit encore sa part.

| Fait | Détail |
|---|---|
| Visiteurs | `MuseumService.payAt` : toujours `p.bank` (la branche « dans la poche avant l'étape 7 » est retirée) |
| Hors ligne | `Progression.AddOffline(data, secondes)` : `p.bank += part`, `p.offline` = sa part, `data.offlineGain` = total (fenêtre, après le tutoriel ; pendant le tutoriel : message « Go grab it! » comme avant) |
| Fenêtre | « Your museum made $X / Go grab it on your treasures! » ; COLLECT (ou X) ferme la fenêtre (`ClaimOffline`) et téléporte au musée ; x2 → `CloseOffline(data, true)` : chaque trésor reçoit encore `p.offline` (la part d'un trésor rangé entre-temps va dans la poche) |
| Outils | `StudioDebug` : `offline` = n secondes hors ligne (0 = ferme la fenêtre), `offlineX2` = comme un achat du x2 |

Tests (Play) : étape 4 du tutoriel, trésor posé, loin du musée : $5,25 sur le trésor, $0 en poche ✅ ; 1 h hors ligne : +$1 800
sur le trésor, fenêtre « $1.8K » ✅ ; x2 : +$1 800 de plus sur le trésor, rien en poche, fenêtre fermée ✅ ; COLLECT : fenêtre
fermée, téléport au musée, argent toujours sur le trésor ✅ ; selftest PASS ✅ ; `check_texts` 0 ✅.
Non vérifié : vraie reconnexion (DataStore coupé en Studio), vrai achat Robux.

### 2026-12-01 — Retours de l'auteur : caisse en main, plus de bandeaux, rappel d'inactivité, HUD

| Retour | Fait |
|---|---|
| Tutoriel : la caisse trouvée doit arriver dans la main | étape « Open the Crate » : la caisse est prise en main dès que l'animation est finie (`Build.selectKind("b")`, une fois), le tracé mène au dépôt |
| Les 2 améliorations après le prestige 1 | `Config.Upgrades.ticket.minPrestige = 1` aussi : les deux cases grisées « 🔒 Available after Prestige 1 ». Simulation : rythme inchangé (joueur moyen P1 12 min, P3 7 h 40, P4 11 h 40) ; simulateur mis à jour (plus d'étape amélioration, argent toujours empilé) |
| Supprimer les bandeaux (« 📦 +1 CRATE »…) | `C.toast` n'affiche plus rien (tous les messages courts, erreurs comprises) |
| Pastille du niveau : faire ressortir Lv 1 / Lv 2 | « Lv 1 » jaune dans une pastille foncée bordée de jaune ; « Lv 2 » en jaune dans « 1/3 before Lv 2 » (RichText) |
| Joueur qui ne fait rien 7 à 10 s | `Guide` : carte de notification (même style, GO!) : la chose à faire la moins récemment proposée (recherche, foreuse, caisse prête, amélioration, prestige, cadeau, COLLECT MONEY! si de l'argent attend sur les trésors), sinon GO DIG! / GO PRACTICE! à tour de rôle ; nouvelle destination de téléport `practice` (cercle du canapé). Activité = toucher / touche / déplacement / fouille / menu ouvert |
| Panneau de la file : 💎 incompréhensible | 🏛️ (`BuildMap` ; panneaux déjà posés dans la place : à corriger en Édition) |
| HUD : chance à droite de la recherche, tout plus grand | « 🧪 N   🍀 +X% » (chance de l'arbre + du canapé) ; colonne du bas à gauche agrandie (recherche et permis 0,15 au lieu de 0,13, textes 36 au lieu de 28) |
| Recherche : montrer les points au tutoriel, plus voyants | menu Research : compteur 🧪 plus gros (52), cadre sombre à bord cyan ; étape « Do Research » : le projecteur le montre 3 s, puis la recherche à acheter |
| Totem : retirer la pastille flottante | plus d'icône 🔄 (ni sa barre « PRESTIGE ») au-dessus du totem ; le totem reste cliquable |

Panneaux de la file déjà posés dans la place : 💎 → 🏛️ corrigé en Édition (6 terrains, place à sauvegarder).
Corrigé en test : la carte du rappel d'inactivité se fermait aussitôt (elle n'est pas dans la liste des notifications) ;
elle reste maintenant ses 9 s (`pop.idleCard`).
Tests (Play, Studio) : selftest PASS ✅ ; HUD « 🧪 7  🍀 +0% » ✅ ; stand Upgrades : 2 cases grisées « Available after Prestige 1 » ✅ ;
pas d'icône au-dessus du totem ✅ ; Do Research : projecteur sur le compteur 🧪 (cadre cyan) puis sur la recherche ✅ ;
Open the Crate : caisse en main (case 1, Place / Cancel), tracé de 10 flèches ✅ ; inactif : GO PRACTICE! / GO DIG! en
alternance toutes les 7 à 10 s, COLLECT MONEY! quand de l'argent attend ✅ ; pastille « Lv 1 » / « Lv 2 » à l'écran ✅ ;
pas d'erreur de script. Non vérifié : téléphone, bouton GO de GO PRACTICE! (téléport dans le cercle du canapé).

### 2026-12-01 — Foreuses : rareté fixe, plus d'amélioration, prix revus

Retour de l'auteur : au début du prestige 2, 2 foreuses Rare très vite et bientôt une Epic : au moins deux fois trop fort.

| Avant | Maintenant |
|---|---|
| Chaque foreuse commence Common et s'améliore jusqu'à Legendary (`upgradeMult`) | Rareté fixe : D1 Common, D2 Rare, D3 Epic, D4 Legendary ; on les débloque seulement (`Config.Drills.unlock`) |
| Prix $1.2K / $1M / $1B / $1T (+ améliorations) | $1.2K / $1Qa (1e15) / $10Qi (1e19) / $1Sp (1e24) |

Anciennes sauvegardes : la rareté est ramenée à celle de l'emplacement (`Drill.Tick`). Pupitre verrouillé : « 🔒 RARE »
dans la couleur de la rareté + « Finds a Rare Crate every 2:00 » ; débloquée : plus de bouton. Notification : « NEW DRILL! /
Rare Drill » seulement (plus de « DRILL UPGRADE! »). Selftest : rang = numéro de l'emplacement.

Simulation v4 (12 joueurs, joueur moyen) : avant le P2, seulement la Common ; P2 à 1 h 12 (inchangé) ; Rare 20 min après le P2
(1 h 33) ; Epic à 4 h 04 (avant le monde 5) ; P3 à 7 h 49 (+15 min) ; Legendary après le P3 (8 h 45). Joueur actif : Rare à 1 h 09,
Epic 3 h 19, Legendary 7 h 21. Avant : 4 foreuses dès 35 min (P1), 4 Legendary à 5 h.
Tests (Play, Studio) : déblocage des 4 (rang 1 à 4, argent retiré au bon prix), 2e achat refusé, pupitres verrouillés « 🔒 EPIC » /
« 🔒 LEGENDARY », selftest et selftestBroken PASS, pas d'erreur de script.

### 2026-12-01 — Chance visible sur les caisses, prestige payant

Chance : au-dessus de chaque caisse déposée, « 🌍 WORLD 1  🍀 +X% » (chance du joueur en vert, mise à jour chaque seconde ;
rien si 0 %). Un 1er essai (pastilles de % par rareté au-dessus des caisses prêtes) a été refusé par l'auteur : « pas beau ».
Prestige (demande de l'auteur) : il faut AVOIR le prix en poche (`data.money`) et il est payé, au lieu de l'avoir gagné dans la
partie (`runEarned`, gardé pour les stats). Menu Prestige : la barre montre l'argent en poche / le prix ; My Museum : « Price: $X ».
Tests (Play, Studio) : avec 66 nœuds de recherche, « 🍀 +110% » sur les 6 caisses ; prestige refusé à $19 990 / $20K même avec
$40K gagnés dans la partie (« You need $20K »), accepté à $20K (prestige 1, argent 0) ; selftest PASS ; check_texts 0.

### 2026-12-01 — Stand Upgrades : petits paliers de +0,5 %

Décision de l'auteur : +0,5 % par niveau au lieu de +10 %, mais beaucoup plus de niveaux (on achète souvent). Même rythme que
la simulation v4 : 19,1 niveaux = +10 %, prix × 1,0934 (Money per Visitor) et × 1,1071 (More Visitors) par niveau, bases 0,85
et 3,7 → coût cumulé de x2 / x10 / x100 à ±20 % de l'ancien réglage. Prix arrondis, au moins $1 ; `UpgradeMaxLevel` 5000.
Menu : bonus total avec une décimale sous 10 % (« now +2.5% »). Prix vérifiés en Édition (niveau 0 : $1 / $4 ; 100 : $6.42K /
$97K ; 200 : $48.4M / $2.54B). Pas testé en Play : la sauvegarde DataStore est active dans Studio (voir la réponse à l'auteur).

### 2026-12-01 — Zone gaming : niveaux d'entraînement

Demande de l'auteur : chance de l'entraînement trop forte, il faut s'entraîner longtemps et monter beaucoup en niveau, avec une
barre de progression. Assis : +20 points/s (Old TV) → 60 / 200 / 600 / 2 000 / 6 000 avec les installations suivantes ;
60 points pour le niveau 1, puis ×1,15 par niveau ; +0,5 % de chance par niveau (`Config.PracticeLevel`, `PracticeLuck`).
Repères : Old TV 5 min = Lv 19 (+9,5 %), 2 h = Lv 42 (+21 %) ; Golden Setup 2 h = Lv 82 (+41 %) ; l'ancien calcul donnait 2 à
3 fois plus. Télé : « 🎮 Lv n », barre, « 🍀 +x% » ; HUD (assis) : même barre au-dessus du EXIT ; « LEVEL n! » en jaune au-dessus
de la tête au passage d'un niveau. Anciennes sauvegardes : points gardés tels quels (gagnés à l'ancien rythme, donc moins de niveaux).
Tests : PracticeLevel cohérent de 0 à 200 000 points (niveau croissant, barre jamais pleine) ; Play : assis, Lv 8, barre et chance
sur la télé et dans le HUD (capture), selftest PASS, pas d'erreur.

### 2026-12-01 — Évaluation complète (62/100, « Prometteur », +9 depuis le 30/11)

Rapport : `docs/evaluations/2026-12-01-dig-it-treasure-museum.md`. Maillon faible : le clic (pas d'icône ni de miniature, place
nommée en français), puis les amis (1,5/5). Corrections proposées : page du jeu, bonus amis + likes réparés, module Stats +
playtest chronométré sur téléphone. Relecture du code : likes rejouables en se reconnectant, x2 Robux payé pour rien si la
fenêtre est fermée, taux du Crate Shop sans la chance, gamepasses de `Config.Store` sans effet. Pas de partie neuve jouée :
la place est enregistrée sur Roblox et le DataStore actif en test (une partie neuve écraserait la vraie sauvegarde).

### 2026-12-01 — Corrections de l'évaluation (« tout fais tout »)

| Fait | Détail |
|---|---|
| Mode test sans sauvegarde | `ServerStorage` attribut `FreshSave = true` en Édition avant Play : partie neuve, DataStore ni lu ni écrit (la place est enregistrée sur Roblox, une partie dans Studio est la vraie sauvegarde). Retiré après chaque test |
| Likes | un par musée et par jour, retenu dans la sauvegarde (`data.liked["<UserId>"] = jour`, seulement les likes du jour) : plus de like rejoué en se reconnectant |
| x2 hors ligne | fenêtre déjà fermée quand l'achat arrive : le montant de la dernière fenêtre (`data.offlineLast`) va dans la poche (sinon 10 min de revenu) ; plus jamais payé pour rien. `Progression.HandleReceipt` exposé pour les tests |
| Taux affichés | `Config.ApplyLuck` / `Config.BoxOdds` / `BoxOddsText` : même formule que le tirage ; Crate Shop et caisse en main montrent les taux **chance comprise** (ex. Common Crate à +110 % : 74 / 21 / 5,6 %) |
| Gamepasses du Store | effets codés (`Config.Store[i].effect`, `PassService`) : 2x Money (revenu × 2), Golden Shovel (éclats × 2, coups du joueur seulement), VIP Worker (+1 ouvrier même avant le monde 3) ; bouton « Owned » |
| Bonus amis | `Config.Friends` (+10 % par ami Roblox sur le serveur, 3 au plus), `PassService` (IsFriendsWith en cache par paire) ; HUD « 👥 +X% » à droite de la chance |
| Module Stats | `StatsService` : funnel d'onboarding (Joined + 10 étapes du tutoriel, `data.statsStep`), économie (`Progression.Earn(data, x, source)` / `Progression.Spend(data, x, sink)`, envoi groupé toutes les 60 s et au départ), 7 événements |
| Tutoriel « Place the Treasure » | bloquant trouvé au playtest : dans l'arrière-boutique, Place ne faisait rien (rien de visé, bandeaux d'erreur muets). `Build.fallbackTreasureTarget` : la place libre la plus proche de l'étage (sinon du rez-de-chaussée) |
| Arbre de recherche (page) | point Workers retiré, `DATA_VERSION` 6, artifact republié |
| Page du jeu | brouillons `docs/page/` (icône 512, 3 miniatures 1920×1080, nom, description), `tools/make_page.py` |
| StudioDebug | `stats`, `effects`, `pass`, `friends`, `receiptX2` |

Tests (Play, FreshSave) : selftest PASS, selftestBroken PASS (18/16), saveTest PASS (15), digTest PASS ✅ ; funnel 1 → 11 dans l'ordre
une fois chacun ✅ ; multiplicateur 1 → 2 (2x Money) → 2,4 (+2 amis) → 2,6 (5 amis, plafond 3) → 1 après retrait ✅ ; VIP Worker :
`workers = 1` au monde 1 ✅ ; x2 avec fenêtre fermée : +$1 800 puis +$600 (10 min) ✅ ; like : +$60, 2e like refusé, `liked` sauvegardé ✅ ;
HUD « 👥 +20% » à l'écran ✅ ; tutoriel joué de zéro jusqu'à « Tutorial Done » ✅ ; Place dans l'arrière-boutique → trésor posé ✅ ;
`check_texts` 0 ✅. Non vérifié : vraie reconnexion pour le like (le cache de session refuse aussi), vrais achats Robux, vrais amis,
envoi réel à l'AnalyticsService (Studio n'enregistre rien), téléphone.
Évaluation mise à jour : 66/100.

### 2026-12-01 — Défauts du playtest + premier test téléphone (simulateur Studio)

| Fait | Détail |
|---|---|
| Étape « Claim the Gift » | un 🎁 posé sur le bouton GO DIG pendant l'étape (le renvoi vers GO DIG, décidé par l'auteur, est gardé) |
| DAYPASS | la case réclamée garde l'argent vraiment reçu (`data.daily.got`, cycle de 7 jours) au lieu d'un montant recalculé (« +$1.12K » puis « +$120 ») |
| Fouille de fin de tutoriel | la caisse basique garantie brille (✨) : le tutoriel ne finit plus sur « No whole crate... » |
| Téléphone (Galaxy A06, 705×338) | l'argent / la recherche / la chance étaient **sous le joystick** : colonne remontée sur écran tactile (bas à 60 % de la hauteur) ; boutons trop petits pour le doigt (cases de la barre 28 px, Index 36×44, Store 36 px) : `UIKit.touchScale()` = ×1,35 sur écran tactile (barre 39-43 px, Index / My Collection 49×60) ; captures `docs/captures/evaluation-2026-12-01/02_a06_avant.jpg`, `03_a06_apres.jpg` |
| Orientation | `StarterGui.ScreenOrientation` = LandscapeSensor (était Sensor : le portrait était possible) ; posé dans la place et dans `tools/BuildMap.luau`. **Place à sauvegarder** |

Tests (Play, FreshSave) : 🎁 visible sur GO DIG à l'étape 7 ✅ ; jour 1 réclamé : « +$1.2K » gardé ✅ ; fouille de l'étape 9 : bloc qui brille (`glow`) ✅ ;
selftest, selftestBroken, saveTest, digTest PASS ✅ ; A06 : plus rien sous le joystick ✅. Restent un peu serrés sur A06 : l'argent touche presque
la ligne recherche/chance, la croix des notifications (27×44). Non vérifié : vrai téléphone, iPhone à encoche, tablette.


## 2026-12-02 — Refonte des foreuses (niveaux + taux comme la fouille)

Décision de l'auteur : une foreuse tire Common / Rare / Epic / Legendary selon son niveau, la chance du joueur s'applique, on gagne
une foreuse par prestige, le prestige remet tout à zéro (niveaux, piles). Cadence : 90 s jusqu'au niveau 7, 60 s aux niveaux 8 à 10.

| Niveau | Common | Rare | Epic | Legendary | Cadence | Prix du niveau |
|---|---|---|---|---|---|---|
| 1 | 85 | 14 | 1 | 0 | 90 s | achat 1re foreuse $1 200 |
| 2 | 78 | 19 | 3 | 0 | 90 s | 30 s de revenu |
| 3 | 70 | 24 | 5,5 | 0,5 | 90 s | 48 s |
| 4 | 62 | 28 | 9 | 1 | 90 s | 1 min 17 |
| 5 | 53 | 32 | 13 | 2 | 90 s | 2 min |
| 6 | 44 | 35 | 17,5 | 3,5 | 90 s | 3 min 15 |
| 7 | 35 | 37 | 22 | 6 | 90 s | 5 min |
| 8 | 26 | 38 | 27 | 9 | 60 s | 8 min |
| 9 | 17 | 38 | 32 | 13 | 60 s | 13 min |
| 10 | 8 | 36 | 38 | 18 | 60 s | 21 min |

Foreuses : 1 (achetée au tutoriel), puis 1 + prestiges (4 au plus), données au niveau 1. Anciennes sauvegardes (`rank`) → niveau 1.
L'étape « Buy a Drill » du parcours après le prestige 1 se saute toute seule (la foreuse 1 est déjà là).

Tests (Play, FreshSave) : achat + 2 améliorations ✅ ; `drillOdds` 1 et 10 : tirages à ±0,5 point des taux ✅ ; niveau 8 → minuteur 60 s ✅ ;
prestige 1 → 2 foreuses LV 1, piles vidées, D3 « 🔒 PRESTIGE 2 » ✅ ; notification DRILL UPGRADE! ✅ ; selftest / selftestBroken PASS ✅ ;
console sans erreur. Non vérifié : équilibrage en vraie partie (la simulation d'économie v4 suppose encore les anciennes foreuses).

## 2026-12-02 — Règle commune des améliorations

Retour de l'auteur : la foreuse montait trop vite (niveau 10 en 56 min de revenu) ; tout ce qui s'améliore doit suivre le même taux.
`Config.LevelCost(k, steps, ref)` : prix en secondes de revenu, `steps` achats pour aller au bout, prix × ratio^(1/steps) à chaque achat ;
`Config.Leveling = { maxSeconds = 4 h, ratio = 34 }` (choix de l'auteur : 4 h).

| | Avant : 50 % / 100 % | Après : 1er achat | Dernier | 25 % | 50 % | 75 % | 100 % |
|---|---|---|---|---|---|---|---|
| Foreuse (9 achats) | 8 min / 56 min | 3 min | 80 min | 9 min | 28 min | 1 h 50 | 4 h |
| Gaming (99 achats) | 41 min / 2 h 30 | 16 s | 9 min | 10 min | 34 min | 1 h 35 | 4 h |
| Upgrades (repère 200 niv.) | 3 min (50 niv.) / 21 min (100) | 8 s | 4 min | 10 min | 35 min | 1 h 35 | 4 h |

Vérifié dans Studio (vrai `Config`) : chiffres identiques ; partie neuve : foreuse LV 2 = $2.1K, LV 3 = $3.1K (revenu de référence au plus bas
10 $/s), gaming LV 1 = $100 ; selftest PASS. Non vérifié : rythme en vraie partie (simulation d'économie v4 à refaire).

## 2026-12-02 — 9 mondes, 4 prestiges

Demande de l'auteur : allonger la durée de vie, mondes 1 et 2 plus courts (on y passe peu de temps), plus de mondes après.
Plan de l'auteur : 9 mondes (C/R/E/L : 2/1/0/0 · 2/1/1/0 · 3/1/2/0 · 0/1/2/1 · 1/1/1/2 · 0/1/2/1 · 1/1/2/2 · 1/1/1/2 · 0/0/0/3),
40 objets ; répartition faite par l'auteur dans `tools/repartition_objets.html` (artifact) → `docs/REPARTITION_9_MONDES.md`.
Aucun nouveau modèle : 11 raretés changées, Office Laptop, Rainbow Keyboard et Vintage Terminal retirés. 4 prestiges, pas 6
(décision de l'auteur) : mondes 1-2 au départ, 3-4 après P1, 5-6 après P2, 7-8 après P3, 9 après P4 ; un étage par prestige
(`FloorWorlds` 1+2, 3+4, 5+6, 7+8, 9 → 7 / 10 / 9 / 11 / 3 places).

- `Config.Artifacts` : mondes et raretés de l'auteur ; `Loading` (écran de chargement) suit. 1re caisse du tutoriel :
  Patatstion Controller (`r1_pad`, monde 1) au lieu de l'INT ENDO Controller (passée au monde 2).
- `Config.Regions` 6 à 9 : noms, thèmes, emojis PROVISOIRES (Frozen Peaks, Crystal Caves, Sky Islands, Golden Temple),
  zones de 60 à 72 blocs, 4 couches ; pas de fond de fouille (`digBg`) : fond uni. valueMult × 100 par monde.
- Carte des mondes (`Panels.renderMap`) : 2 rangées (5 + 4) ; « 🔒 After Prestige N » sur tout monde fermé par le prestige.
- Simulation v5 (`tools/sim/economy_sim_v5.py`) : la v4 ne tournait plus (améliorations, foreuses, canapé au prix commun
  `Config.LevelCost`, prestige payé avec l'argent en poche). `tools/sim/tune_v5.py` cale par dichotomie le prix de chaque
  monde et prestige sur un rythme visé (joueur moyen, temps actif). Ouvriers : 1/5 du monde 3, prix du monde 5, du monde 7.

| Étape (joueur moyen) | Prix | Temps |
|---|---|---|
| Monde 2 | $2K (choix de l'auteur) | 14 min |
| P1 | $25K | 23 min |
| Monde 3 / 4 | $9.5M / $10B | 33 min / 1 h 04 |
| P2 | $10T | 1 h 29 |
| Monde 5 / 6 | $3Qa / $1.5Qi | ≈ 2 h 15 / 3 h |
| P3 | $600Qi | 4 h 55 |
| Monde 7 / 8 | $60Sx / $30Sp | ≈ 5 h 45 / 7 h 10 |
| P4 | $10Oc | 9 h 07 |
| Monde 9 | $300Oc | ≈ 9 h 50 |
| P5 / P6 / P7 / P8 | × needStep 3e3 | 10 h 02 / 10 h 34 / 11 h 29 / 16 h 30 |

Enfant sur téléphone : P1 28 min, P2 2 h, P3 6 h 30, P4 11 h 30. needStep : 5e3 et plus font un mur (P7 à 17 h 40 ou jamais) ;
3e3 garde des écarts qui grandissent. Correction de la simulation : la 1re foreuse s'achète avant le monde 2 (tutoriel), sinon
le cadeau du jour 1 payait le monde 2 et le faisait arriver à 3 min (faux).

Tests (Play, FreshSave) : selftest PASS ; digTest PASS dans les 9 mondes (coups par fouille, dégâts +6 : monde 5 ≈ 350,
mondes 7-9 réduits à 4 couches) ; carte des 9 mondes vérifiée à l'écran. Non vérifié : partie réelle jusqu'aux mondes 6-9,
joueur « actif (PC) » plus lent que le moyen dans la simulation (il dépense plus au Crate Shop).

## 2026-12-02 — Boutique : 3 produits + 2 gamepasses (décision de l'auteur)

Prix visés par l'auteur : 0,20 à 0,50 € pour les petits achats (15 à 40 R$ ; 80 R$ ≈ 0,99 €, le créateur touche
≈ 0,27 centime par Robux). `Config.Store` a maintenant `kind` ("pass" / "product") et `price` (Robux affichés).

| Achat | Type | Prix | Effet |
|---|---|---|---|
| 💵 1 Hour of Money | produit | 25 R$ | revenu/s (au moins le meilleur de la partie) × 3600, au moins $1000 |
| 🍀 x5 Luck | produit | 25 R$ | 10 min (cumulables), chance = (1 + chance) × 5 − 1 ; le temps ne file qu'en jeu ; caché si `ArePaidRandomItemsRestricted` |
| ⚡ Open All Crates | produit | 15 R$ | caisses posées toutes prêtes (grisé s'il n'y en a pas) |
| ⏱️ Fast Crates | gamepass | 99 R$ | minuteur des caisses ÷ 2 |
| 🧲 Giant Magnet | gamepass | 99 R$ | tout l'étage en passant + bouton « Collect » = tout le musée, d'où qu'on soit (remote `CollectAll`) |

Store : 8 cartes sur 2 rangées (produits en vert, passes en or). Exemple de chance ×5 pour un débutant : caisse Common
82 / 15 / 3 % → 58 / 32 / 11 % ; Legendary Crate 72 / 28 → 65 / 35 %.

Tests (Play, FreshSave) : selftest PASS ; chacun des 3 produits (`StudioDebug product`) et des 2 passes vérifié :
caisses posées 300 s → 0 avec Open All Crates, Legendary 600 s → 300 s avec Fast Crates, caisse prête tout de suite
quand Open All Crates est payé sans caisse posée, ramassage de tout le musée depuis la zone de fouille ; Store et HUD
(« 🍀 x5 18:28 ») vus à l'écran. Non vérifié : vrais achats Robux (IDs à créer sur le Creator Hub), téléphone.


## 2026-12-02 — Icônes du Free Icon Pack à la place des emojis (accord de l'auteur)

L'auteur a fourni deux packs (`assets/icon_pack/`, hors git car le dépôt est public) : « Free Icon Pack v3.1 » (130 icônes
cartoon à contour sombre, licence @gvesster : usage en jeu, pas de redistribution) et « Currency Icons » (140 icônes
d'argent en 512 px, coffres-forts compris ; pas de fichier de licence : à confirmer avant usage).

25 icônes du premier pack envoyées sur Roblox (`Config.Icons.ui_*`) et reliées à leur emoji dans `UIKit.EMOJI_ICONS` :
💰 billets, 🔒/🔓 cadenas, ⬆️ flèche verte, 🔄 rebirth, 🎁 cadeau, 🧲 aimant, 🍀 trèfle, ⛏️ pelle, 📖 livre, 📜 parchemin,
🏆 trophée, ⭐ étoile, 👥 ami, ⚙️ engrenage, ✅/✔ coche, 🛒 caddie, 📦 carton, 🧰 coffre, 🧪 potion, 🎯 cible, ⚡ éclair,
🎒 sac, 🗺️ repère. `UIKit.label` et `UIKit.text` remplacent tout seuls un texte qui est cet emoji (image en entier) ou qui
commence par lui (image à gauche du reste, centrée avec le texte) ; un emoji au milieu d'une phrase reste un emoji.
Restent en emoji (rien d'adapté dans le pack) : 🔬, 🏛️, 👷, 🎮, 🛗, 🚶, 💡, ✨.

Tests (Play, FreshSave) : selftest PASS ; HUD (potion, trèfle, parchemin, Store, aimant), menus Upgrades, My Museum,
Daily Rewards vus à l'écran ; 11 icônes posées, aucune image vide ; console sans erreur du jeu. Non vérifié : fouille,
notifications du Guide, Index, téléphone.

## 2026-12-02 — 9 mondes en ~30 h, calés avec le jeu hors ligne

Retour de l'auteur : avec 9 mondes, viser environ 30 h au total ; le jeu rapporte surtout HORS LIGNE ; après P4, des prestiges
qui s'espacent (« un peu exponentiel ») au lieu d'un mur. Choix de l'auteur : étirer les mondes jusqu'à ~28 h (pas de prestiges
en série après un monde 9 à 10 h).

`tools/sim/tune_v5.py` joue désormais par séances (30 min de jeu, puis 6 h hors ligne : 4 h de revenu à 50 % empilées sur les
trésors, foreuses qui remplissent leur pile, cadeau du jour au début de la séance), repart de l'état des joueurs à l'étape
précédente (beaucoup plus rapide) et cale aussi P5 à P10 (liste `need`), `needStep` seulement au-delà. Monde 2 ($2K) et P1 ($25K)
fixés par l'auteur. Bug corrigé dans l'outil : pendant le calage du monde 9, un prestige au-delà de la liste coûtait le prix du
précédent (needStep = 1) → prestiges en boucle, revenus qui s'emballent, monde 9 à $5.5e54.

| Étape (temps de jeu actif) | Prix | Temps |
|---|---|---|
| Monde 2 / P1 | $2K / $25K | 14 / 26 min |
| Monde 3 / 4 | $35M / $1T | 40 min / 2 h |
| P2 | $950T | 3 h 45 |
| Monde 5 / 6 | $1Qi / $150Qi | 6 h 20 / 8 h 45 |
| P3 | $30Sx | 12 h 40 |
| Monde 7 / 8 | $7Sp / $1.5Oc | 16 h / 18 h 15 |
| P4 | $550Oc | 21 h 45 |
| Monde 9 | $100No | 25 h 20 |
| P5 … P10 | $45Dc … $15QiDc | 30 h 30, 34 h, 36 h 30, 41 h, 44 h 30, 51 h ; au-delà × 1 000 |

Ouvriers : $7M, $1Qi, $7Sp (1/5 du monde 3, prix du monde 5, du monde 7). Vérifié dans Studio : prix relus par `Config`.
Non vérifié : vraie partie aussi longue ; seulement le profil « joueur moyen » en séances (un joueur qui joue d'affilée sans
hors ligne irait bien plus lentement : le hors ligne fait l'essentiel du revenu).

## 2026-12-02 — Style « cartoon » de l'interface (Essential Cartoon UI Pack)

L'auteur a acheté l'« Essential Cartoon UI Pack » (Viral Templates) et veut ce rendu. Le pack est un mini-framework complet
(sauvegarde, Daily, boutique Robux, roue, codes, Cmdr : ~180 scripts) : rien de ses scripts n'est importé, ils feraient
doublon avec les nôtres. Choix de l'auteur : **la forme du pack, nos couleurs** (sable / turquoise / or), vue en essai dans le
jeu puis gardée.

`UIKit.CARTOON = true` : boutons (`chunky`, `button`, `roleButton`) en dégradé pleine hauteur, moitié basse ombrée, reflets
diagonaux (images du pack), double contour bleu nuit / clair, coins moins ronds, appui = léger rétrécissement (plus de
lèvre) ; panneaux : corps sable marbré, bandeau turquoise plus étroit posé à cheval (`UIKit.band`), titre à gauche avec
ombre décalée, ✕ rouge à courbes de niveau (`UIKit.closeButton`) ; cases (`tile`) à double contour ; cartes de notification
du `Guide` habillées pareil. Crédit Viral Templates dans `assets/models/CREDITS.md` (licence : citer si des éléments restent
tels quels, aucun fichier du pack dans le dépôt public).

Vérifié dans Studio : Welcome back, Index, HUD (Store, aimants, barre d'objets, Index, Collection, Run). Non vérifié :
téléphone, roulette, fouille.

## 2026-12-02 — Taux des foreuses liés au meilleur monde

Retour de l'auteur : avec $1M (avant le prestige 1), une foreuse montait à 8-18 % de Legendary alors que la fouille des mondes 1-2
n'en donne que 0-1 %. Décision : `Config.DrillWeights(level, best)` = taux de la fouille du monde 1 au niveau 1, du meilleur monde
débloqué (`Config.BestWorld(data.regions)`) au niveau 10, en ligne droite ; la chance s'ajoute ; cadence et prix inchangés.
LV 10 → Legendary : 1 % (monde 2), 8 % (monde 4), 27 % (monde 6), 45 % (monde 9).

Tests (Play, FreshSave) : `drillOdds` LV 1 / monde 1, LV 5 et 10 / monde 2, LV 10 / monde 4 : tirages à ±0,7 point des taux ✅ ;
pupitre LV 10 au monde 4 = 36 / 35 / 21 / 8 % ✅ ; selftest PASS ✅. Effet de bord : tant que seul le monde 1 est débloqué (~8 min de jeu),
monter la foreuse ne change pas ses taux (seule la cadence change, au niveau 8).

## 2026-12-02 — Chaque foreuse a ses mondes

Décision de l'auteur (remplace « liés au meilleur monde ») : la foreuse n° i sort les mondes du prestige qui l'a donnée
(`Config.DrillWorlds` : 1 → mondes 1-2, 2 → 3-4, 3 → 5-6, 4 → 7-8), même pas encore débloqués ; taux du 1er monde au niveau 1,
du dernier au niveau 10 (`Config.DrillWeights(level, i)`). Pupitre : « 🌍 1-2 · 1 crate every 1:30 ». Le monde 9 (prestige 4) n'a
pas de foreuse (4 foreuses au plus). Plus d'effet de bord du monde 1 seul : la foreuse 1 va de 0 à 1 % de Legendary.

| Foreuse | Mondes | LV 1 (C/R/E/L) | LV 10 (C/R/E/L) |
|---|---|---|---|
| 1 | 1-2 | 78 / 20 / 2 / 0 | 62 / 28 / 9 / 1 |
| 2 | 3-4 | 48 / 33 / 15 / 4 | 36 / 35 / 21 / 8 |
| 3 | 5-6 | 0 / 40 / 35 / 25 | 0 / 35 / 38 / 27 |
| 4 | 7-8 | 0 / 30 / 40 / 30 | 0 / 25 / 40 / 35 |

Tests (Play, FreshSave) : `drillOdds` des 4 foreuses à ±0,5 point ✅ ; foreuse 1 avec seul le monde 1 débloqué → caisse du monde 2 ✅ ;
pupitres D1 / D2 (🌍 1-2, 🌍 3-4 · 🔒 PRESTIGE 1) ✅ ; selftest PASS ✅. Non vérifié : ouverture et pose d'un trésor d'un monde
pas encore débloqué (aucun contrôle de monde dans BoxService / MuseumService, rien ne devrait bloquer).

## 2026-12-02 — Boutique revue par l'auteur

Ordre et prix décidés par l'auteur (capture du Store) : 1 Hour of Money 25 R$ et x5 Luck 10 min 25 R$ gardés ;
**Fast Crates** devient un bonus de 30 min (produit, 99 R$) ; **2x Money** devient un bonus de 6 h (produit, 120 R$
≈ 1,50 €) ; Giant Magnet (gamepass 99 R$) gardé ; Golden Shovel reste « Soon » ; **Open All Crates** passe en
dernier, au prix du gros achat : 400 R$ ≈ 4,99 € (carte violette). Bonus à durée généralisés : `Config.Store[i].boost`
= clé de `data.boosts` (`luck`, `crates`, `money`), secondes qui ne filent qu'en jeu, un rachat ajoute du temps,
pastille « ⏱️ 24:10 » sur la carte du Store.

Tests (Play, FreshSave) : selftest PASS ; Fast Crates → crateSpeed 2 (deux achats = 60 min), 2x Money → multiplicateur
d'argent ×2 pendant 6 h ; Store vu à l'écran (ordre, carte violette, chronos qui défilent).

## 2026-12-02 — Début facilité, leçon de la bulle, gaming plus fort, cap sur le prestige

Demandes de l'auteur (une session) :

1. **Coups de pouce du début** (`Config.StartGifts`) : la 4e caisse ouverte donne au moins un Rare (de son monde, un
   pas encore trouvé d'abord : `Box.PickOfRarity`) ; une fois le monde 2 débloqué, sa 2e fouille contient une caisse
   Epic (`data.stats.regionDigs["2"]` ; ratée → la suivante aussi), qui donne l'Epic du monde 2 (TIBOX 360) à
   l'ouverture (`data.stats.epicGift` : "found" puis "done"). Une fois par partie (stats gardées au prestige). Les
   parties existantes commencent à compter les fouilles du monde 2 maintenant.
2. **Leçon de la bulle** : nouvelle étape du tutoriel en 7, après Collect Money (`Config.TutorialWish`, Gift / Drill /
   re-creuser / fin passent à 8 / 9 / 10 / 11, sauvegardes `tutorialV` 7, migration +1 dès l'étape 7). Le jeu s'arrête :
   dans son musée, tous les visiteurs montrés se figent (attribut `Hold`, `tweenTo` en pause), le plus proche du joueur
   a tout de suite une bulle ; côté client, contrôles coupés, caméra qui glisse jusqu'au visiteur, écran assombri sauf
   la bulle (`C.wishLesson`, `C.wishSpot`). Toucher la bulle (ou le visiteur) : argent de la bulle, étape suivante,
   tout repart. Les bulles normales sortent dès cette leçon faite (avant : après le tutoriel). Texte proposé
   « Tap the Visitor » + 💬, validé par l'auteur.
3. **Zone gaming** (« j'ai amélioré 4 fois et ça ne faisait pas trop de différence ») : 25 niveaux au lieu de 100,
   × 1,25 points/s par niveau (4 achats : 20 → 49/s au lieu de 25/s), chaque achat plus cher (règle commune sur
   24 achats : 69 s → 39 min de revenu), nouveau décor tous les 4 niveaux, et chaque niveau multiplie la chance de
   l'entraînement (`Config.Practice.setupLuck` = 0,1 : × 1,4 après 4 achats, × 3,4 au niveau 25), visible tout de suite
   sur la télé et la pastille (« 🍀 +12% ▶ +13.2% »). Anciennes parties converties à gain égal (`practice.sv` = 2).
   `tools/sim/economy_sim_v5.py` lit `setupLuck`, mais la simulation ne tourne plus depuis la refonte des foreuses
   (`DrillWeights` est devenu une fonction, la simulation lit 0 rangée de taux) : à réparer avant de recaler l'économie.
4. **Welcome back** : le bouton devient « GO COLLECT » (texte de l'auteur).
5. **Fouille** : le compteur « 🧰 n » devient « trouvées/enterrées » (« 0/3 ») ; `StartDig` renvoie `crates`.
6. **Cap sur le prestige** : dès que le joueur (tutoriel fini, prestige 0) a de quoi payer le prestige 1 ($25K), le
   guidage y mène : bandeau « Go Prestige » + 🔄 (texte proposé, validé par l'auteur), flèches vers l'anneau du totem, projecteur
   sur le bouton Prestige de My Museum puis du menu Prestige (`C.prestigeGuide`). Funnel d'onboarding : étapes
   « Visitor Tapped », « Prestige Ready » (`data.stats.prestigeReady`) et « Prestige 1 ».

Tests (Play, FreshSave) : selftest PASS ; nouveau `giftTest` PASS (4e caisse : 0/40 sous Rare, 3e caisse : 34/40 sous
Rare ; caisse Epic offerte : 0/30 à la 1re fouille du monde 2, 30/30 à la 2e et tant qu'elle n'est pas sortie, 0/30 après ;
ouverture → TIBOX 360, epicGift = done). Leçon de la bulle : 22 visiteurs figés, 1 bulle, caméra posée de côté (le
joueur cachait le visiteur au 1er essai), joueur figé (vitesse et saut à 0 : le PlayerModule n'est pas dans
PlayerScripts, le 1er essai attendait indéfiniment), vrai clic sur la bulle sous le voile → $ de la bulle, étape 8,
visiteurs relâchés, caméra et vitesse rendues, funnel « Visitor Tapped ». Prestige : à $30K bandeau « Go Prestige »,
flèches vers le totem, projecteur sur Prestige dans My Museum puis dans le menu Prestige, funnel « Prestige Ready ».
Gaming : nouvelle commande `gaming "n:points"` ; 3 000 points = +7,5 % (Lv 1), +10,5 % (Lv 5), +25,5 % (Lv 25), HUD
« 🍀 +11% » ; pastille « 🎮 +20/s ▶ +25/s », « 🍀 x1 ▶ x1.1 », $532. Non vérifié : achat d'un niveau d'installation dans le
jeu (l'appui long simulé ne déclenche pas l'invite), dernier recentrage de la caméra sur la bulle, téléphone, compteur
« 0/3 » à l'écran, bouton GO COLLECT à l'écran.

## 2026-12-02 : permis supprimés (décision de l'auteur)

Plus aucun point de l'arbre ne se payait en permis depuis le retrait de Workers : ils s'accumulaient sans usage.

| Avant | Après |
|---|---|
| Collection finie : +1 permis | +3 recherche (`Config.Research.perCollection`) |
| 1er Legendary : +1 permis | +3 recherche (`Config.Research.firstLegendary`) |
| DAYPASS jour 6 : +1 Permit | +5 Research |
| Prestige : +1 permis (+ permis de l'arbre rendus) | rien de plus (+5 recherche comme avant) ; tuile « +1 Permit » retirée |
| Compteur 📜 au HUD, dans l'arbre, menu Prestige | retirés ; branche « Permits » et icône `hud_permit` retirées de Config ; commande debug `permits` retirée |
| Sauvegardes v5 | v6 : chaque permis devient 3 points de recherche (`perOldPermit`), champ `permits` effacé |

Tests : `selftest` PASS (15 groupes) ; partie existante chargée en v6 sans champ `permits` ; 1er Legendary donné
(`item r5_robot`) : recherche 9 → 13 (1 nouvel objet + 3) ; aucun élément « permit » ni 📜 dans le PlayerGui ;
aucune erreur de script. Non vérifié : l'écran DAYPASS du jour 6, la fin d'une collection en jeu.

## 2026-12-02 — Retours de la grosse session de jeu de l'auteur (15 corrections)

Scripts de départ : `docs/retours/2026-12-02-session-de-jeu/` (un par problème, décisions prises avec l'auteur).

| # | Avant | Maintenant |
|---|---|---|
| 01 Roulette | ≈ 2 s, 34 cartes, Quart | ≈ 4 s, 72 cartes, Quint (départ presque flou, long ralentissement), tic du son limité à 1 / 45 ms |
| 06 Piles des foreuses | sursaut côté client ; position de départ gardée dans une table à clés faibles, perdue → la caisse repartait de sa hauteur en plein saut et montait | plus de sursaut ; caisses ancrées, alignées sur une plaque en fer (`DiamondPlate` + rebord) |
| 07 Bulles d'envie | 3,3 studs | × 1,4 quand le joueur est assis sur SON canapé (côté client, transition 0,2 s) |
| 03 Textes qui frétillent | `UIKit.glyphs` : marge ↔ TextBounds en boucle (DIG, DRILLS : 180 changements en 3 s, immobile) | marge recalculée seulement si la taille du label change (4 réajustements puis figée) ; même icône + texte qui change = marge gardée |
| 05 Niveaux des trésors | 3 / 4 / 5 doubles, max 4, × 1,34 par niveau | 1 double → Lv 2 (« 2/2 »), 3 de plus → Lv 3 = max ; × 1,55 par niveau (Lv 3 = ancien Lv 4 : × 2,4) ; sauvegardes : Lv 4 → 3, doubles en trop → niveaux + recherche |
| 11 Buy an Upgrade | « +0.25% money per visitor · now +2.5% » | « +2.50% ▶ +2.75% » + « +$X/s » (revenu gagné par ce clic, vert, saute après l'achat) |
| 08 Recherche | nœuds jusqu'à 5 🧪, total 191 | 2 🧪 au plus, total 115 ; 1er Epic = 2 points ; sauvegardes v7 : différence remboursée ; `tools/arbre_recherche.html` à jour (DATA_VERSION 7, **artifact pas encore republié**) |
| 04 Fin de fouille | défilé caisse par caisse, `C.busy` (TP bloqués) | une carte par type, compteur x1 → xN, ≈ 1,5 s ; ne bloque rien (TP utilisables, l'animation finit par-dessus) |
| 16 Crate Shop | +15 % par achat, mais arrondi à un demi-chiffre ($1 200 → 1 380 affiché $1K) ; caisse dans le sac | arrondi à 2 chiffres ($270 → $310) ; caisse ouverte tout de suite au comptoir (`Box.OpenCrate`, roulette, le menu revient) |
| 02 Index | +10 % de TOUT le revenu par collection | par monde, sur ses trésors seulement : +10 % (tous trouvés) puis +25 % (tous au max), gardés au prestige ; onglet 🏆 / ⭐ dans l'Index |
| 12 Treasure Sense | I = un bloc, II = toute la caisse, III = + rareté | toujours UN bloc par caisse, une fois, même couleur ; II = aussi en creusant à côté (choix provisoire, à valider) ; III = dès 2 couches |
| 13 Étages | RDC mondes 1-2, étages 3-4, 5-6, 7-8, 9 ; murs invisibles aux bords | RDC mondes 1-3 (13 places, 3 lignes), puis 4-5, 6-7, 8-9 ; plus de murs invisibles (aucune vraie vitre trouvée : c'était sûrement eux) |
| 09 Gaming | prix sur `peakEver` (ne redescend jamais) ; chaque niveau × la chance | prix sur `peakIncome` (comme Upgrades) ; l'installation ne donne que des points/s ; au prestige verrouillée (siège désactivé) et à racheter (« Unlock ») |
| 10 Foreuses | 1 offerte par prestige ; règle commune × 10 / 100 / 1 000 | chacune s'achète (n° i dès le prestige i - 1), même après prestige ; prix fixes `Config.Drills.prices` (D1 $1,2K → $3,8M, D2 $20K → $500B, D3/D4 estimés) |
| 14 Ouvriers | invisibles | un 👷 par ouvrier, arrive par le bas, marche jusqu'à l'éclat cassé par le serveur et pioche |

Simulation v5 réparée (elle plantait : ancien format des foreuses) puis mise aux nouvelles règles (niveaux, Epic,
bonus d'Index, gaming verrouillé, foreuses à prix fixes). Joueur moyen : prestige 1 à 16 min (inchangé), foreuse 1 LV3
8 min après son achat, foreuse 2 LV3 3 min après la sienne ; 1 Qa gagné à 3 h 33.

Tests (Play, FreshSave, retiré à la fin) : roulette 4,4 s ; piles immobiles 6 s ; bulles 3,3 → 4,6 ; 0 changement des
glyphes en 3 s ; niveaux 1 → 2 → 3 → vendu et migration simulée ; Epic +2, coût max 2 ; flyCrates (attribut
`TestFlyCrates`) 2 cartes x3 / x1 ; Crate Shop $270 → $310 + roulette au comptoir ; bonus monde 1 ×1,10 puis ×1,35 +
capture de l'Index ; `digTest` PASS ; 13 trésors au RDC ; gaming verrouillé après prestige, déblocage $138 ; foreuses
(achat, LV2, LV3 refusé, D2 🔒 PRESTIGE 1, après prestige 0 foreuse, D2 $20K) ; ouvriers ×2 en fouille (capture) ;
`selftest` / `saveTest` PASS ; `check_texts` 0. Non vérifié : téléphone réel, ouverture d'une vraie sauvegarde ancienne
(migrations v7 testées sur données simulées), foreuses 3 et 4 en partie réelle, le Legendary du monde 3 (attend l'export
de l'auteur).

## 2026-12-02 (soir) — 2e retour de l'auteur : prix fixes, foreuses, Index, My Collection

Vérifié d'abord : Studio avait bien toutes les modifications (16 fichiers à l'octet près). Partie de l'auteur (prestige 1,
$489B, 2B/s) : le gaming coûtait 69 s de revenu par niveau ($138B → $288B), les foreuses à prix fixes étaient presque
gratuites (foreuse 1 LV10, foreuse 2 LV8).

| Retour | Avant | Maintenant |
|---|---|---|
| « Buy an Upgrade a sa propre courbe », gaming et foreuses aussi | prix = secondes × revenu de la partie (Upgrades, gaming) ; foreuses à prix fixes calés sur la 1re partie | prix FIXES par partie (`Config.PriceRun`, `RunScale` × 1 000 au-delà du prestige 1) : Upgrades $2.4B × 1,036^niveau (prestige 1+) ; gaming $70 × 2^niveau (1re partie), déblocage $1B puis × 1,535 (prestige 1) ; foreuse 1 $1.2K → $18M ×3 (1re partie), puis la plus récente de la partie $1B (anciennes ÷ 4), LV2 = 5 × déblocage, × 1,94 par niveau |
| Foreuse 2 donnait le monde 4 pas débloqué | mondes de la foreuse même verrouillés | seulement ses mondes débloqués (sinon le meilleur monde débloqué) |
| Bulles pas assez grosses assis | × 1,4 | × 2 |
| Index | « 🏆 +10% » | « 🏆 Complete! » + pastille dorée « +10% » / « +35% » qui bat, à droite de l'onglet |
| My Collection | triée par revenu | rangée par étage : en-tête « 🛗 FLOOR n · nombre · $/s », puis par revenu |

Simulation v5 (8 joueurs moyens, 12 h) : prestige 1 à 16 min ; après le prestige 1, foreuse 2 achetée vers 19-25 min,
LV3 9 min plus tard, LV10 vers 1 h ; gaming Lv10 vers 46 min ; Upgrades Lv200 vers 2 h ; 1 Qa vers 3 h.
Tests (Play, FreshSave) : tableau des prix lus dans Config ; foreuse 2 au prestige 1 avec mondes 1-3 → caisses du monde 3
seulement ; My Collection FLOOR 1 (3) / FLOOR 2 (1) ; pastille de l'Index (capture) ; `selftest` PASS. Non vérifié : prix
des prestiges 2 et plus (estimés), un vrai téléphone.

## 2026-12-02 (nuit) — 3e retour : visiteurs, Rotate, prix du début du prestige 1

Sauvegarde Studio de l'auteur ramenée au début du prestige 1 à sa demande (prestige rejoué : collections, caisses connues,
tutoriel gardés ; copie de l'ancienne partie dans le dossier temporaire de la session).

| Retour | Avant | Maintenant |
|---|---|---|
| Visiteurs par vagues | un visiteur montré à chaque paiement tant que le musée n'est pas plein → la file se vidait d'un coup quand un groupe repartait, puis se remplissait d'un coup | un visiteur montré par seconde (`Config.Museum.showEvery`), les autres paient sans être affichés : ≈ 1 entrée/s mesurée sur 40 s |
| File d'attente | longueur selon les visiteurs/min (16 au début), refill 0,15 s | elle montre le % de visiteurs en plus : 8 sans bonus, +1 par +10 % (+100 % = 18), arrivées toutes les 0,5 s (se remplit peu à peu) |
| Bouton Rotate | 🔄 = icône du prestige | 🔃 |
| Prix au début du prestige 1 (revenu ≈ $4K/s) | gaming $1B, Upgrades $2.4B | gaming : même courbe que la 1re partie (× 2), départ $60K ($120K, $240K…) ; Upgrades $20K × 1,12 par niveau (réglage provisoire : l'auteur veut repenser ce stand) |

Simulation v5 : elle n'économisait jamais pour le monde suivant (achetait toute petite amélioration) ; elle met maintenant
de côté si le monde suivant coûte moins de 2 h de revenu. Constat : depuis que la foreuse 2 ne sort plus de caisses du
monde 4 avant son déblocage, le revenu plafonne vers $250M/s pendant ~1 h avant le monde 4 ($1T) ; prestige 1 à 14 min,
monde 4 à 1 h 45, 1 Qa à 3 h 49. **À décider avec l'auteur : baisser le prix du monde 4.**
Tests (Play, FreshSave) : file 8 personnes stable, entrées ≈ 1/s ; prix gaming / Upgrades du prestige 1 lus dans Config.

## 2026-12-03 — Plus de sprint

Retour de l'auteur : bouton 🏃 RUN retiré (et la touche Maj sur PC) ; une seule vitesse de marche, 23
(`Config.Move.walkSpeed`, entre l'ancienne marche 16 et l'ancien sprint 30 ; `CharacterWalkSpeed` de BuildMap aussi à 23).

## 2026-12-03 — Icône du solde : billets au lieu du coffre-fort

Retour de l'auteur : le coffre-fort `hud_safe` n'avait pas de sens à côté du solde. Le compteur d'argent du HUD prend
`Config.Icons.ui_cash` (liasse de billets du Free Icon Pack, déjà envoyée). `hud_safe` reste dans `Config.Icons`, plus utilisé.

## 2026-12-03 — Tokens : une monnaie gagnée en jouant

Demande de l'auteur : une monnaie qu'on gagne seulement en jouant (1 toutes les 3 min) et qui achète les caisses du
Crate Shop, ouvertes tout de suite, pour avancer sans payer. (1er essai : sur les cartes du Store Robux ; corrigé par
l'auteur, le Store est payant en argent réel : plus aucun token dans le Store.) `Config.Tokens = { every = 180, per = 1,
crate = { Basic = 1, Rare = 3, Epic = 8, Legendary = 20 } }` (prix proposés, à régler par l'auteur ; temps de jeu compté
côté serveur, `data.tokenTime`, gardé au prestige). `BuyCrate(key, "tokens")` : prix fixe, le prix en dollars ne monte
pas. Icône « Purple Coin 1st Outline » (Free Icon Pack) envoyée : `ui_token`. HUD : « 🪙 n +1/3min » au-dessus de
l'argent (le chiffre saute quand un token arrive) ; même ligne en haut du Crate Shop ; bouton violet à gauche du prix en
dollars de chaque caisse.
Décision de l'auteur (2026-12-03) : on garde les deux prix, dollars ET tokens, sur chaque caisse.

## 2026-12-03 — Bouton My Museum du haut : menu Museum (étages + zones)

Demande de l'auteur (modèle : un menu « Ma base » d'un autre jeu) : le bouton My Museum de la barre du haut ouvre un menu
au lieu de téléporter. `Panels.teleportMenu` : à gauche les étages construits de SON musée (« Floor 0 » = rez-de-chaussée,
en haut ; trésors posés de l'étage, les plus rares d'abord ; bouton Teleport), à droite 4 zones : Research (`lab`),
Gaming (`practice`, assis sur le canapé), Drills (`drill:1`), Drop Zone (`crates`). Pendant le tutoriel le bouton
téléporte toujours droit au musée (`museum`).
Serveur (`Museum.TeleportTarget`) : nouvelle destination `floor:<n>` (sortie de l'ascenseur de l'étage n, refusée si
l'étage n'est pas construit, `FloorsBuilt`) ; « Go to Floor 1 » du parcours après P1 compte aussi par ce menu ; `crates`
sans caisse posée = bord de la zone de dépôt (avant : rien).
Textes provisoires (à valider par l'auteur) : « Museum », « Floor n », « Teleport », « Research », « Gaming », « Drills »,
« Drop Zone ». L'ascenseur numérote encore à partir de « Floor 1 ».
Tests (Play, FreshSave, tutoriel passé, 2 étages) : menu ouvert par My Museum ✅ (3 étages, vignette d'un trésor posé au
Floor 0) ; clic Teleport du Floor 2 → étage 2 ✅ ; clic Drop Zone → bord du dépôt sans caisse ✅ ; serveur : museum,
floor:0..2, lab, practice (assis), drill:1, crates ✅, floor:3 (pas construit) refusé ✅ ; selftest PASS ; check_texts 0 ;
console sans erreur de script. Non vérifié : bouton pendant le tutoriel (téléportation directe), téléphone. Vu : une
notification (GO DIG!) passe par-dessus la croix des menus ouverts.

## 2026-12-03 — Pas de notification quand un menu est ouvert

Retour de l'auteur : un menu ouvert veut dire que le joueur fait quelque chose, donc aucune notification. Une nouvelle carte
était déjà bloquée, mais une carte affichée AVANT l'ouverture du menu restait (elle cachait la croix du menu Museum).
`Guide` : la carte affichée se retire aussi dès qu'un menu est ouvert (`Panels.current()`), remise en tête de file.
Test (Play, FreshSave, tutoriel passé) : carte à l'écran → menu Museum ouvert → carte retirée ✅, aucune carte pendant 8 s
menu ouvert ✅, menu fermé → carte revenue 8 s après ✅ ; console sans erreur de script.

## 2026-12-03 — Boss de la zone gaming (compteur 🎮, arène, bonus permanents)

Demande de l'auteur (script `docs/retours/2026-12-02-session-de-jeu/17_boss_zone_gaming.md`, décisions dans le script).
- **Compteur 🎮** `data.gaming.power` : chaque point gagné sur le canapé s'y ajoute aussi (même courbe que l'entraînement) ;
  jamais remis à zéro, même au prestige (l'entraînement, lui, repart à zéro). Ancienne partie : compteur = ses points
  d'entraînement. HUD : « 300K » doré + manette (`r1_vague`) en bas à droite ; tactile : à gauche du bouton Saut.
- **Arène** sur la place, entre Upgrades (180°) et le Crate Shop (-60°) : pyramide déplacée à 84°, arbres de -95° et
  -145° retirés. 4 postes : écran haut (au-dessus du boss), boss en briques (parodies : BOWSBLOX, THARNOS, JOKKER,
  CUBEMAN), table orange, tabouret, anneau au sol de la couleur de la difficulté.
- **Combat** : entrer dans l'anneau avec compteur ≥ seuil → assis 6 s (pose « il joue »), deux barres sur l'écran, le boss
  tombe à la renverse ; 1re victoire : récompense en grand + confettis. Sous le seuil : l'écran tremble. Pas de hasard.
- **Seuils** (sim v5, joueur moyen 30 min/jour) : 20K (≈ J2), 250K (≈ J4), 1M (≈ J8), 5M (≈ J21-29, vers P4).
- **Bonus permanents** : visiteurs × 1,25 ; chance × 1,25 ; chance des foreuses × 1,25 (`e.drillLuck`) ; + 1 ouvrier.
- Sim : `economy_sim_v5.py` note les jalons « 🎮 10K … 1B ».
Tests (Play, FreshSave) : compteur visible ; combat THARNOS → BEATEN, chance +0 % → +25 % ; JOKKER → foreuses × 1,25 ;
barres pendant le combat ; CUBEMAN sous le seuil : pas de combat ; les 4 bonus via `boss beat:i` ; selftest PASS ;
saveTest PASS ; check_texts 0 ; console sans erreur de script. Non vérifié : téléphone (bouton Saut), plusieurs joueurs en
même temps, migration d'une vraie ancienne partie (code relu seulement). Carte reconstruite par BuildMap dans Studio :
**place pas encore enregistrée**.

## 2026-12-03 — Ménage des docs : CLAUDE.md court + docs/SYSTEMES.md

Demande de l'auteur (« ce n'est pas trop du spaghetti ? ») : le `CLAUDE.md` du jeu faisait 45 Ko, lu à chaque session, et
mélangeait carte du code, fonctionnement détaillé, chiffres recopiés de `Config` et historique daté ; il prenait du retard
sur le code. Nouvelle organisation :
- `CLAUDE.md` (9 Ko) : règles, une ligne par fichier, remettre le jeu dans Studio, tester, pas encore fait.
- `docs/SYSTEMES.md` (nouveau) : fonctionnement de chaque système (carte, services dont BossService, client, tutoriel,
  icônes, sons, modèles, outils), sans dates ; les nombres font foi dans `Config`.
- `JOURNAL_V2.md` : l'historique (inchangé).
- En-tête de `StudioDebug.luau` : liste complète des commandes (11 manquaient), le CLAUDE.md y renvoie.
- Règle ajoutée : plusieurs sessions écrivent ces fichiers → modifications ciblées, jamais de réécriture complète.
Vérification : chaque nom de code cité dans l'ancien CLAUDE.md (525) retrouvé dans le nouveau, SYSTEMES.md ou StudioDebug,
sauf des reformulations et l'ancienne règle `Config.LevelCost` (abandonnée). Mémoire : notes « Vision v2 » et « Montrer
plutôt qu'écrire » réduites (elles décrivaient un état périmé : musée vitré, placement libre, ancien tutoriel).

## 2026-12-03 — Revue de code « high » (serveur) : 4 corrections + 1 bug trouvé en route

Revue des points d'entrée du serveur (remotes, achats Robux, sauvegarde). Corrigé :
- **Achats Robux** (`ProgressionService.handleReceipt`) : la sauvegarde partait sans attendre et l'achat était confirmé à
  Roblox tout de suite ; maintenant `PurchaseGranted` seulement si `Data.Save` a écrit la partie, sinon `NotProcessedYet`
  (Roblox redemande, le reçu déjà noté empêche de donner deux fois). `Data.Save` renvoie true / false.
- **Bug trouvé par le contrôle LihFolk** : le code écrivait `Enum.ProductPurchaseDecision.NotYetProcessed`, qui n'existe pas
  (le nom est `NotProcessedYet`) : le gestionnaire plantait au lieu de répondre « pas encore traité ».
- **Reçus** : `data.receipts` = reçu → heure ; au-delà de 20, le plus vieux part (avant : un au hasard).
- **Nouveau joueur** (`DataService.readAndLock`) : verrou posé dès l'arrivée (`{ _lock }`), lu comme une partie neuve ;
  un 2e serveur attend puis reprend au lieu de lancer sa propre partie.
- **Étages** : l'ascenseur et la cérémonie de prestige comptent aussi à partir de Floor 0 (comme le menu Museum et
  « Go to Floor 1 » de l'auteur).
- `BuyCrate` : `pay` vérifié (nil ou "tokens").
Tests ajoutés : `saveTest` (cas 7 à 9 : verrou d'arrivée, Save true/false), nouvelle commande `receiptTest`.
Non testé dans Studio pour l'instant : une partie sur la vraie sauvegarde de l'auteur était en cours.

## 2026-12-03 — Revue de code « high » (reste du jeu) : 8 corrections

- **Classements** (`LeaderboardService`) : Studio n'écrit plus dans les classements publics (une partie FreshSave y
  remettait les scores de l'auteur à 0) ; un nom introuvable n'est plus gardé comme « Player » pour toujours.
- **Boss** (`BossService`) : joueur parti en plein combat → tabouret désactivé (sinon le suivant s'y asseyait sans combat
  et restait bloqué) ; tabouret pris par un autre joueur → le combat démarre dès qu'il se libère, sans ressortir de
  l'anneau. Client (`Boss`) : une animation d'un ancien combat s'arrête (jeton), plus de barres qui sautent.
- **My Museum qui clignote** : emmène droit à la zone de dépôt (caisse) ou au musée (trésor) au lieu d'ouvrir le menu
  Museum sans indication (`C.museumPulse`, `C.needMuseumTo`).
- **Amis** (`PassService`) : une vérification ratée n'est plus gardée comme « pas amis » ; redemandée toutes les 30 s.
- **Canapé** : le gain qui monte au-dessus de la tête affiche « +X 🎮 » (points) au lieu de « +X 🍀 ».
Non testé dans Studio pour l'instant (partie de l'auteur en cours sur sa vraie sauvegarde).

## 2026-12-03 — Tests des deux revues (Play, FreshSave)

- `saveTest` PASS (20 vérifications, dont verrou d'arrivée d'un nouveau joueur et Save true/false) ; `receiptTest` PASS
  (achat pendant une panne de sauvegarde : pas confirmé, bonus donné une fois, confirmé ensuite ; 20 reçus gardés, les
  plus vieux partis) ; `selftest` PASS.
- Boss 1 : assis pendant le combat, battu, tabouret désactivé ensuite ✅. Boss 2 avec le tabouret pris (mannequin) :
  pas de combat, puis combat lancé dès qu'il se libère, sans ressortir de l'anneau ✅.
- My Museum qui clignote (caisse dans le sac, joueur au bac) → droit à la zone de dépôt, caisse en main, sans menu ✅ ;
  près du musée (ne clignote plus) → menu Museum ✅.
- Canapé : « +20 🎮 » puis « LEVEL 1! » au-dessus de la tête ✅. Console : aucune erreur de script.
- **Erreur de ma part trouvée par ce test et corrigée** : un commentaire mis au milieu de la ligne de la cérémonie de
  prestige (`Panels.luau`) avalait la fin de la ligne → `Panels` ne se chargeait plus, plus de HUD du tout. La partie
  de l'auteur, lancée avant cette modification, n'a pas été touchée.
- Non vérifié à l'écran : libellé « Floor 0 » de l'ascenseur, cérémonie de prestige, classements depuis Studio (lecture
  du code seulement), joueur qui quitte en plein combat, bonus amis.

## 2026-12-03 — Index : bonus qui attirent l'œil

Retour de l'auteur : « les mentions de +10 +25 doivent être plus visibles, globalement les bonus doivent attirer
l'œil ». Une seule pastille (`bonusPill`, `Panels.luau`) pour les onglets des mondes, la page du monde et la pastille
« ⭐ +35% » des cartes au max : gros chiffre (vert argent si gagné, blanc sinon), icône 💵 / ⭐ à gauche, « /item » en
petit à droite. Gagné = doré + halo doré qui respire + éclat qui traverse la pastille toutes les 3 s (en vague d'une
pastille à l'autre) ; pas gagné = gris, mais chiffre bien lisible. Onglets : pastille presque de la hauteur de
l'onglet ; page du monde : rangée des 2 paliers plus haute (la grille des cartes descend un peu). Mêmes textes qu'avant.
Vérifié dans Studio (FreshSave, PC) : chiffres environ deux fois plus grands, aucune erreur. Pas vérifié en taille téléphone.
Retour de l'auteur (« à peine trop gros ») : pastilles réduites d'environ 10 % (chiffre, onglets, rangée des paliers,
pastille des cartes). Validé par l'auteur.

## 2026-12-03 — Zone gaming : « +61 » plus visible, compteur qui défile ; Crate Shop en tokens seulement

Demandes de l'auteur (captures du « +61 » et du Crate Shop).
- « +61 » au-dessus de la tête : n'est plus un texte « +61 🎮 » créé par le serveur (petit, émoji brut) mais dessiné par
  chaque client (remote `PracticePop`, `Gamer.popGain`) : chiffre vert ~1,5× plus grand, contour épais, un peu penché,
  rebond à l'apparition, monte puis s'efface ; icône du jeu `r1_vague` (celle du compteur 🎮) à la place de l'émoji ;
  « LEVEL n! » en or plus gros. Le sien passe devant le décor.
- Compteur 🎮 en bas à droite (`Boss.luau`) : « +61 » vert qui sort au-dessus du chiffre à chaque gain, chiffre qui défile
  de l'ancienne valeur à la nouvelle (pas de « +300K » à l'arrivée en jeu).
- Crate Shop : bouton en dollars retiré, un seul bouton violet en tokens ; `BuyCrate` n'encaisse plus que des tokens.
  Phrase du bas réduite à « 💡 Dig up a crate once to unlock it. » (« Price goes up each time you buy » devenu faux).
  À noter : les caisses ne sont plus une dépense en dollars (la sim d'économie les comptait).
Vérifié dans Studio (FreshSave, PC) : bulles « +233 » et « LEVEL 19! » lisibles avec l'icône, « +233 » au-dessus du compteur,
achat Epic refusé faute de tokens, Basic payé 1 token, argent inchangé, selftest PASS. Menu du Crate Shop pas capturé
(une autre session testait l'Index dans la même partie) ; pas vérifié en taille téléphone.

## 2026-12-03 : retouches d'interface (5 captures de l'auteur)

- Caisse prête au dépôt : plus de main 👆 au-dessus, la flèche seule (`init.client.luau`, `setGuide` du dépôt).
- Crate Shop : l'enseigne du stand montre le token (`🪙 CRATE SHOP`, `tools/BuildMap.luau` ; changée aussi à la main
  dans la place). Le rythme « +1/3min » quitte le HUD (à côté du compteur de tokens) ; il reste dans le menu du stand,
  espacé : « +1  /3min ».
- Carte « Where do you dig? » : bouton « Find treasure here! » des mondes débloqués où l'on ne creuse pas en vert
  (`UIKit.Role.ok`) ; le bleu-gris donnait l'impression d'un bouton qui ne marche pas. Le monde actuel reste orange.
- Menu Prestige refait : plateau nuit violette à liseré doré avec rayons qui tournent, cartes avec les lumières du
  Store (`UIKit.cardLights` : halo, rayons, éclat, étincelles) et icône qui respire ; icônes du HUD (`ui_cash`,
  `ui_player`, `ui_potion` 🧪, `hud_elevator` 🛗) ; barre du prix dans le même style (`needBar(..., night)`).
- Testé dans Studio (Play) : HUD, enseigne, carte et menu Prestige vus en capture, aucune erreur de script.
- Récompenses quotidiennes : à revoir avec l'auteur (interface et lots), rien de changé.

## 2026-12-03 : Curved Monitor passe Legendary (un Legendary dès le monde 3, ticket 15)

Décision de l'auteur (faite dans l'outil de répartition) : `r3_ecran` « Curved Monitor » Epic → **Legendary**. Monde 3 =
3 Common, 1 Rare, 1 Epic, 1 Legendary ; total 10 C / 8 R / 10 E / 12 L.
- Changé : `Config.Artifacts` (rareté + commentaire du monde 3), `Loading.client.luau` (liste `ITEMS`),
  `docs/REPARTITION_9_MONDES.md` (plan, comptes, ligne du monde 3 ; « pas encore appliquée » corrigé).
- Suit tout seul (lu dans `Config`) : socle doré et taille mini Legendary (`Visuals`), valeur 150 × 200 = 30 000 $ de base
  (au lieu de 5 000), tirage des caisses et des foreuses du monde 3 (avant, un tirage Legendary au monde 3 retombait sur
  un Epic ; le monde tire déjà 4 % de caisses Legendary), 1er Legendary (+3 recherche), Index, places du musée (même
  nombre d'objets par monde). Sauvegardes : l'objet reste au monde 3, rien à migrer ; un joueur qui l'avait déjà ne
  touche pas après coup le bonus du 1er Legendary.
- Simulation v5 (40 joueurs × 10 h, avant → après), enfant téléphone / moyen / actif PC :
  1er Legendary 2 h 41 → 1 h 02 / 2 h 04 → 41 min / 1 h 31 → 34 min ; revenu avant le monde 4 ≈ $260M/s → $500M/s ;
  monde 4 débloqué 2 h 17 → 1 h 44 / 1 h 46 → 1 h 18 / 1 h 19 → 1 h 00 ; collection monde 3 +3 à +7 min ; « monde 3 au
  max » plus long (le Legendary à monter). Après le monde 4, le rythme revient au même (même revenu à 3 h).
  Prix non retouchés : décision de l'auteur (2026-12-03), garder le monde 4 plus tôt tel quel.
- Non testé dans Studio : la place était en Play (partie d'une autre session ou de l'auteur, pas arrêtée). Rojo tourne :
  le changement arrive dans Studio au retour en Édition. À faire : `box Legendary` au monde 3, Index, `selftest`.

## 2026-12-03 : récompenses quotidiennes refaites (lots de l'auteur)

- Lots choisis par l'auteur : 1 argent, 2 tokens (+5, provisoire), 3 chance ×2 sur la journée (24 h réelles), 4 +3 recherche,
  5 caisse Legendary, 6 x2 Money 2 h, 7 gros cadeau mystère (contenu provisoire : Legendary + 20 tokens + 2 h de revenus,
  au moins $5 000). Nouvelles sortes de lot dans `Config.Daily` et `Progression.ClaimDaily` : tokens, luck, boost, mystery.
- Menu refait : lumières du Store sur les jours à venir, icônes du HUD, « x2 » sur les billets du jour 6, cadeau qui se
  trémousse avec un gros « ? » au jour 7 ; jours pris = couleurs éteintes + coche dans une pastille dorée (plus de voile noir).
- HUD : la chance du jour s'affiche « 🍀 x2 23:59 » en or (heures:minutes), comme la chance ×5 du Store.
- `StudioDebug daily (n)` : rend le jour n (ou le suivant) prêt.
- Testé dans Studio (FreshSave) : jours 1 à 7 réclamés un par un, chaque lot reçu (tokens, chance ×2 dans les effets,
  recherche, caisses, 7 200 s de x2 Money, mystère), menu capturé, selftest PASS, aucune erreur. Pas testé : la fin de la
  chance après 24 h, l'affichage téléphone.

## 2026-12-03 : funnel d'arrivée allégé (tutoriel en 9 étapes, zone gaming au prestige 1)

Demande de l'auteur : « le début est trop intense, trop d'informations, trop complexe ». Funnel dicté par l'auteur ;
ordre « Gift → Drill → Dig », 3 bulles dans la leçon et cadenas visible proposés par Claude, approuvés par l'auteur.
- **Tutoriel** (9 étapes au lieu de 11) : Go Find Treasure → Open the Crate → Place the Treasure → Do Research →
  Tap the Visitor (3 bulles : la 1re figée comme avant, puis 2 visiteurs proches ont aussitôt une bulle et attendent) →
  Claim the Gift → Buy a Drill → Go Find Treasure. « Go Practice » et « Collect Money » retirées (l'argent se ramasse en
  passant ; rappel COLLECT MONEY! après le tutoriel). `Config.TutorialWish/Gift/Drill/Done` = 5/6/7/9,
  `Config.WishLessonTaps` = 3, `data.wishTaps`. Sauvegardes `tutorialV` 8 (v7 : étapes ≥ 5 reculent de 2, au moins 5).
- **Zone gaming et boss fermés avant le prestige 1** (`Config.Practice.minPrestige` = 1) : pastille « 🔒 Prestige 1 »,
  siège désactivé, bouton Gaming gris + cadenas dans le menu Museum, pas de GO PRACTICE!, écrans des boss
  « 🔒 PRESTIGE 1 », compteur 🎮 caché, aucun combat. Après un prestige, déblocage pour presque rien :
  `Config.Practice.unlock` = $1K × RunScale (`Config.SetupCost(0)`), puis la courbe des niveaux inchangée.
- **Parcours après le prestige 1** refait (`Config.Tour`, `tourV` 2) : Do Research → Go Find Treasure (Open the Crate /
  Place the Treasure) → Go Practice → Tap the Visitor assis sur le canapé (3 bulles, on s'entraîne en même temps) →
  Buy an Upgrade → Go Find Treasure. Buy a Drill et Go to Floor 1 retirés (laissés aux notifications). Anciennes
  parties : Buy an Upgrade reste Buy an Upgrade, les étapes retirées → parcours fini.
- **Caméra** : assis sur le canapé, la caméra regarde la télé et les visiteurs sont dans le dos (trouvé au test). Quand
  la bulle à toucher est hors de l'écran, la caméra se tourne vers elle en 0,6 s (une fois par bulle, 25° de côté et
  14 studs de haut pour que le personnage ne la cache pas).
- Funnel d'analytics : 9 étapes + Prestige Ready + Prestige 1 (« Practiced » et « Money Collected » retirées, « Visitors
  Tapped »). `StudioDebug gamingBuy` = achat comme la pastille jaune.
- **Simulation v5** (12 joueurs × 6 h, avant → après), enfant téléphone / moyen / actif PC : prestige 1 22 → 21 min /
  16 → 14 min / 10 → 10 min (l'argent n'est plus dépensé dans l'installation avant P1) ; tutoriel 5 → 4 min pour
  l'enfant ; zone gaming, boss (🎮 20K ≈ 50 min) et prestige 2 inchangés. Aucun prix retouché.
- Testé dans Studio (FreshSave, trois parties) : zone fermée à P0 (pastille, siège, menu, boss à 50K 🎮 sans combat,
  compteur caché) ; leçon 1re bulle figée puis 2 visiteurs en attente, 3e bulle → Claim the Gift ; cadeau → foreuse →
  étape 8 ; prestige 1 → Research → trésor → Go Practice (déblocage $1K) → assis → Tap the Visitor (caméra tournée) →
  3 bulles (+$90K) → Buy an Upgrade → fouille → parcours fini. `selftest` et `saveTest` PASS, aucune erreur. Pas testé :
  une vraie partie à la main (fouille et pose à la souris), le téléphone, la conversion d'une vraie ancienne sauvegarde.

## 2026-12-03 : niveaux des trésors × 3, menu Museum de partout, icône de la recherche

Retours de l'auteur :
- « Monter un objet de niveau ne le fait même pas × 2 » : `Config.Museum.levelMult` 1,55 → **3** (Lv 2 = × 3, Lv 3 = × 9
  au lieu de × 1,55 / × 2,4 ; l'auteur proposait × 3 ou × 4). `economy_sim_v5.py` relit maintenant `levelMult` dans
  Config. Simulation (8 joueurs, 8 h) : début presque inchangé (Prestige 1 joueur moyen 13 → 11 min, Monde 4 1 h 14 →
  59 min) ; plus loin tout va plus vite : Monde 4 au max 2 h 12 → 1 h 47, **Prestige 2 vers 4 h** (avant : pas atteint
  en 8 h par la moitié des joueurs). **Décision de l'auteur : garder × 3 et ce rythme, prix pas recalés.**
- Menu Museum (bouton My Museum) : ne s'ouvrait que dans le musée, car loin du musée avec une caisse ou un trésor à poser
  le bouton clignotait et téléportait directement. Maintenant il ouvre le menu de partout après le tutoriel ; la bonne
  destination bat dans le menu (Drop Zone ou Teleport du Floor 0). Pendant le tutoriel : inchangé.
- Icône de la recherche : l'ancienne icône 3D `hud_research` remplacée par la potion `ui_potion` du compteur du HUD dans
  le menu Museum (Research), la notification RESEARCH! / YOU CAN NOW RESEARCH, l'encadré « +1 Research » des caisses et
  l'emoji 🔬 (`UIKit.EMOJI_ICONS`).
- Testé dans Studio (FreshSave) : `selftest` PASS ; joueur au bac de fouille (≈160 studs du musée) avec une caisse en
  main, My Museum clignote → le menu s'ouvre, Drop Zone bat, icône Research = potion ; Drop Zone téléporte ; +30
  recherche → notification RESEARCH! avec la potion. Aucune erreur de script. Pas testé : le téléphone.

## 2026-12-03 — Analyse de la session de l'auteur (50 min, 3 parties) et projections

- `AnalyzePlaylog({ 4, 3, 2 })` : parties de la même sauvegarde mises bout à bout. Nouvelles sections « revenu par
  trésor » et « projections » ; `PlaylogService` garde la dernière photo du musée (`museum`) et compte le boss
  (`bosses` dans `br.f`).
- Constats (niveaux × 1,55) : le monde 3 fait 99,1 % du revenu, le monde 2 0,8 %, le monde 1 0,1 % (61 K$/s sur
  57,3 M$/s). Le Legendary du monde 3 ×4 le revenu (monde 4 en 1,2 h au lieu de 4,8 h) ; prestige 2 ≈ 11,5 h avec le
  monde 4 trouvé, 4 h avec le monde 4 au max (1 h avec les niveaux × 3). Les 192 jours affichés avant = prix ÷ revenu
  du moment, sans le monde 4.

## 2026-12-03 : Skip de la roue plus réactif

Retour de l'auteur : après Skip, l'attente avant la carte du trésor était trop longue. `BoxUI.roulette` : la pause après l'arrêt de la roue passe de 0,35 s à 0,08 s quand on a appuyé sur Skip (0,35 s gardé à l'arrêt normal). Non testé en Play.

## 2026-12-03 : foreuses après le prestige 1, texte de la quête Research

Retours de l'auteur :
- « Après le prestige 1, la 1re foreuse doit être autour de 1 million, et après elle augmente un peu vite » et « la 2e
  foreuse est à peine trop chère » : `Config.DrillCost` sépare la plus récente foreuse de la partie et les plus
  anciennes. Plus récente : `unlockRun` $1B → **$750M** (toute l'échelle 25 % moins chère, LV 10 $1T → $750B). Plus
  anciennes : ÷ `olderDiscount` (8 → **750**) puis × `olderGrowth` (**3,5**) par niveau : foreuse 1 au prestige 1 = $1M,
  $3.5M, $10M, $45M… $80B au LV 10 (avant : $125M, $650M… $126B). Lu « augmente un peu vite » comme voulu (prix qui
  grimpe vite après un déblocage pas cher), **confirmé par l'auteur**. Simulation (joueur moyen, minutes après le
  prestige 1, avant → après) : foreuse 1 13 → 3, sa LV 3 16 → 9, foreuse 2 15 → 14, LV 3 de la foreuse 2 46 → 38,
  LV 10 des deux 55-58 → 42-48. `economy_sim_v5.py` suit le nouveau calcul.
- Quête « Unlock 10 Research » lue comme 10 sortes de recherche : texte → « Unlock %s Research Bubbles » (mot de
  l'auteur, « bulles de recherche »). Le compteur comptait déjà une bulle achetée = +1.
- Vente des doublons (« 20 s de revenu, il faut au moins 1 min ») : déjà traité par la session « Ajustements gameplay
  monde 3 » (doublon au max dans la barre, vendu au stand Sell = 60 s de revenu, `Config.Sell.seconds`) ; pas touché ici.
- Testé dans Studio (FreshSave) : `selftest` PASS, prix relus (`Config.DrillCost`), quête affichée en entier dans le
  panneau Quests. Pas testé : un achat réel de foreuse au prestige 1 en jeu.

## 2026-12-03 : 7 retours de l'auteur (foreuses, Legendary mondes 3-4, trésor max gardé, télé, quêtes, caisses en main)

- **Prix des foreuses après P1** (« le niveau 2 de la foreuse 1 coûte plus que la foreuse 2 ») : réglé par une autre
  session en même temps (`unlockRun` $750M, `olderDiscount` 750, `olderGrowth` 3,5 : foreuse 1 LV 2 = $3.5M, foreuse 2
  = $750M au prestige 1) ; rien d'autre changé ici.
- **Cadence des foreuses** (décision de l'auteur) : 2 min du niveau 1 au 7, 90 s aux niveaux 8 à 10 (avant 90 s / 60 s).
- **Legendary dans toute caisse des mondes 3 et 4** : `Config.Regions[3/4].crateLegendary = 1` et `Config.BoxWeights` →
  caisse Common 81 / 15 / 3 / **1 %** (les Rare / Epic / Legendary en avaient déjà). Tirage, taux affichés (barre, Crate
  Shop), roulette et prix interne du Crate Shop passent par `BoxWeights` (`BoxOdds` prend le monde).
- **Trésor déjà au max** : plus vendu par la caisse ; il va dans l'inventaire (carte « MAX! » qui file vers la barre, case
  « ×n »), à vendre au stand Sell ou à poser (un exemplaire au max de plus). Pas de « Place the Treasure » pour ces
  exemplaires (`C.itemToPlace`). `out` (vendu) seulement quand le dernier exemplaire part. `selftest` accepte plusieurs
  exemplaires d'un objet au max. `Config.Museum.sellSeconds` supprimé. Pas de migration de sauvegarde (format inchangé).
- **Zone gaming** : la télé ne grandit plus (`Config.Practice.tvScreen` = 5, plus de rétroéclairage) ; seul le canapé
  prend les couleurs du décor (demande de l'auteur).
- **Quêtes** : une récompense franchie grossit puis s'envole avec son texte (« +5 », « 15 min »…) vers son compteur du
  HUD (argent, recherche, chance ; caisse → barre d'objets), qui saute. L'auteur a dit « en bas à droite » : les compteurs
  sont en bas à gauche, c'est là qu'elle va.
- **Caisses en main** : après la dernière caisse d'un monde posée, la main prend la caisse suivante, même d'un autre monde.
- **Simulation v5** (40 joueurs × 10 h, avant → après, mêmes prix de foreuses ; hypothèse : le joueur vend ses exemplaires
  au max au stand, 60 s de revenu au lieu de 20 s), enfant téléphone / moyen / actif PC :

  | Étape | Avant | Après |
  |---|---|---|
  | Prestige 1 | 17 / 12 / 8 min | 18 / 12 / 8 min |
  | 1er Legendary | 57 / 38 / 31 min | 1 h 02 / 35 / 26 min |
  | Monde 4 | 1 h 22 / 58 / 43 min | 1 h 19 / 53 / 39 min |
  | Monde 3 au max (moyen) | 1 h 42 | 1 h 06 |
  | Prestige 2 | 4 h 45 / 4 h 16 / 4 h 01 | 4 h 20 / 3 h 42 / 3 h 36 |

  Prix non retouchés (à décider par l'auteur).
- Testé dans Studio (FreshSave) : taux affichés mondes 2-5 ; 6 exemplaires d'un objet → Lv 3 au 5e, le 6e dans
  l'inventaire ; barre « ×9 » / « ×2 » sans flèche de pose ; télé petite avec canapé coloré (setup 17) ; quêtes : 15 min
  versé, puis Epic + +5 qui s'envolent (recherche 6 → 11) ; `selftest` PASS ; aucune erreur de script ; `check_texts` 0.
  **Pas testé** : la prise de la caisse suivante (pose au doigt / E impossible par script), la vente d'un exemplaire au
  stand Sell, le téléphone.

## 2026-12-03 — Prix des foreuses revus (retours de l'auteur)

- Constat (journal de la session + simulation v5) : personne n'améliorait la foreuse 1 avant le prestige 1 (son
  niveau 4 coûtait déjà $25K, le prix du prestige) ; après les prestiges 1 à 3, chaque échelle finissait en 20 à 50 min.
- Avant le prestige 1 : `first` = $1.2K → $10K au niveau 10 (total $44K). Foreuses plus anciennes : `olderGrowth`
  3,5 → 1,507 (foreuse 1 au prestige 1 : $1M → $40M). Plus récente : `newestMult` (remplace `levelGrowth`), niveaux 2 à
  5 inchangés, puis $100B, $250B, $700B, $2T, $5T au prestige 1 (avant : $752B au niveau 10), car elle donne des
  caisses du monde 4. Mêmes formules × RunScale aux prestiges suivants (à tester par l'auteur).
- Simulation v5 (joueur moyen, jeu continu) : foreuse 1 LV3 à 8 min avant le prestige 1 ; après le prestige 1,
  foreuse 1 LV10 à +12 min, foreuse 2 LV3 à +20 min, LV10 à +54 min (après le monde 4), prestige 2 à 3 h 38.

## 2026-12-03 : vrai bug du Skip, rappels d'inactivité, caméra du canapé, bouton Gaming

Retours de l'auteur (vidéo du Skip + messages) :

- **Skip de la roue** (suite de « Skip de la roue plus réactif ») : la vidéo montre la roue figée ~3 s après Skip. Cause :
  la boucle de `BoxUI.roulette` attendait `strip.Position.X.Offset == targetX`, or `UDim2.Offset` est arrondi à l'entier :
  jamais égal, on attendait toute la durée de la roue (3,9 à 4,2 s). Elle teste maintenant le drapeau `skipped`. L'intro
  du cadenas d'une 1re découverte reste telle quelle (choix de l'auteur).
- **Rappel d'inactivité** (`Guide`) : marcher n'est plus une action (tourner en rond, revenir de la place au musée = carte
  au bout de 7 à 10 s). Ne comptent plus : `MoveDirection`, touches, toucher l'écran, clics. Comptent : fouille, caisse,
  menu, objet en main, canapé / siège de boss, près d'une foreuse, invite utilisée, argent ramassé, bulle servie.
  Testé en Play : en marchant de gauche à droite sans arrêt, COLLECT MONEY! arrive à 6,6 s.
- **Caméra fixe sur le canapé** (`Gamer`) : réglée en 4 essais (captures). Le musée est derrière la télé, donc la caméra est
  derrière le joueur, de biais, en hauteur : perso au-dessus de la barre du niveau et du EXIT, télé et visiteurs au milieu.
  Étiquette du pad d'amélioration cachée pendant la vue (elle couvrait l'écran).
- **Menu Museum** : le bouton Gaming reste bleu quand la zone est fermée (cadenas gardé). Les boutons Teleport des étages
  étaient déjà turquoise.

Skip vérifié en Play sans ouvrir de vraie caisse (roue appelée seule avec un faux résultat) : Skip à 0,77 s, carte à 0,87 s.
Non vérifié : téléphone ; caméra du canapé avec les décors des niveaux supérieurs.

## 2026-12-03 : cartes d'objet sombres (roulette et carte gagnée)

Idée de l'auteur (vidéo d'un autre jeu : roulette de caisse de skins) : cartes qui partent du sombre et vont vers la couleur
de la rareté. Maquette de 4 rendus (A actuel, B comme l'autre jeu, C compromis cartoon, D lueur) : **l'auteur a choisi B**.

- `UIKit.rarityFill` : ardoise (59, 65, 98) en haut → couleur de la rareté mêlée au bleu nuit en bas, barre vive de la
  rareté, contour bleu nuit `UIKit.CardStroke`. `itemCard` refait : image en haut, nom et rareté (en couleur) centrés.
- `BoxUI.showCard` : même fond + barre, mot de rareté en couleur ; encadré du niveau assorti (sans barre).
- Vérifié en Play sans ouvrir de vraie caisse (roue et carte appelées seules avec un faux résultat) : captures
  `docs/captures/cartes-sombres-2026-12-03/`. À surveiller : les objets gris foncé (souris, casque) ressortent moins sur
  fond sombre. Non vérifié : téléphone.

## 2026-12-03 : aucun bouton grisé

L'auteur valide les cartes sombres, puis : le bouton Skip (turquoise) a l'air grisé ; « grisé, c'est la couleur du truc qui
ne fonctionne pas », donc aucun bouton qui marche ne doit l'être (règle ajoutée au `CLAUDE.md`). C'était déjà le reproche
fait au turquoise du bouton de rangement (2026-12-02). `UIKit.Role.go` passe du turquoise (0, 190, 180) au bleu vif
(30, 140, 255) : Skip, Finish (fouille), Rotate (pose), Teleport (menu Museum), My Museum (barre du haut), pastille du
monde dans le sac. Restent turquoise : bandeaux des panneaux et écran de chargement (pas des boutons). `Role.off` (sable
sombre) reste pour ce qui ne marche pas vraiment (trop cher, verrouillé, déjà acheté).
Non vérifié en jeu : Studio était en Play (partie d'une autre session ou de l'auteur).


## 2026-12-03 : 3 nouvelles notifications (boss, quête, monde)

Choisies par l'auteur dans la liste proposée. Titres et sous-titres proposés par Claude, **validés par l'auteur** le 2026-12-03 :

| Carte | Quand | GO |
|---|---|---|
| BOSS READY! / YOU ARE STRONG ENOUGH / nom du boss / récompense | 1er boss pas battu dont le compteur 🎮 ≥ seuil, prestige ≥ 1 | téléport `boss:n` (nouvelle destination de `Museum.TeleportTarget`) dans l'anneau : le combat part |
| QUEST DONE! / CLAIM YOUR REWARD / texte de la quête / +⭐ | une quête du `st.quests.list` finie (`done`) | ouvre le menu Quests |
| NEW WORLD! / YOU CAN NOW UNLOCK / World n · nom / prix | monde suivant pas débloqué, prestige suffisant, argent ≥ prix | ouvre la carte des mondes |

Aussi : plus de carte pendant un combat de boss (une carte GO DIG! restait à l'écran pendant le combat).
Testé en Play avec FreshSave (prestige 1 fait par la remote) : les 3 cartes s'affichent ; `boss:1` assoit au poste du
boss et lance le combat ; GO de NEW WORLD! ouvre la carte, bouton $2K qui bat. Aucune erreur de script. GO de QUEST DONE!
pas cliqué (même chemin `Panels.open` que NEW WORLD!).

## 2026-12-03 : carte des mondes en grandes cartes verticales qui défilent

Demande de l'auteur : une grande carte verticale par monde avec une image de fond, en bande qui défile de gauche à
droite (barre en bas, glisser au doigt sur téléphone). `renderMap` (Panels) : `ScrollingFrame` horizontal, cartes
largeur = 0,62 × hauteur, nom et thème en haut, collection et bouton en bas sur des bandes sombres en dégradé (le texte
se lit sur n'importe quelle image). Image : `Config.Textures.worldCard[id]` ; sans image, dégradé des couleurs du monde
+ son emoji. Monde fermé : image assombrie. Textes et boutons inchangés. La bande garde sa position quand le menu se
redessine et s'ouvre sur le monde actuel.
Images : prompts Nano Banana (une planche 3 × 3 ou une image par monde : console devant, le monde derrière) et découpe
dans `assets/textures/world_cards/` (`PROMPTS.md`, `make_world_cards.py` → `out/world_<id>.png` 682 × 1024).
Syntaxe vérifiée dans Studio ; **pas encore vu en Play** (Studio était en Play, lancé par une autre session) ; images
à générer par l'auteur puis à envoyer sur Roblox.

## 2026-12-03 : cartes sombres dans l'Index et la barre d'objets

Demande de l'auteur : les cartes de l'Index au style de la roulette, et la barre d'objets dans le même style sombre.

- Index : carte d'un objet trouvé = fond sombre qui prend la couleur de la rareté + barre de la rareté, contour bleu
  nuit (nom et barre de niveau un peu remontés pour laisser la place à la barre). Les cartes pas encore trouvées
  (blanches, « TO DIG », « ??? ») ne changent pas. Vignettes de My Collection assorties.
- Barre d'objets : fond bleu nuit de la roulette ; chaque case = carte sombre à la couleur de la rareté de l'objet
  ou de la caisse, barre en bas, sans reflets ; case vide = ardoise unie. « Lv » et « ×N » un peu remontés.
- Non vérifié en jeu : Studio était en Play (test de l'auteur).


### 2026-12-03 : Skip de la roulette garde la fin

- Retour de l'auteur : Skip montrait directement le trésor. Maintenant Skip coupe le défilement, replace la bande
  3 cartes avant le trésor et la fait ralentir jusqu'à l'aiguille en 0,75 s (Quint Out, tics conservés), puis flash et
  carte du trésor comme avant. Le bouton Skip disparaît après l'appui (`BoxUI.roulette`).
- Non vérifié en jeu.

### 2026-12-03 : « +$ » de la récolte : plus près de l'objet, un peu plus petit
- Retour de l'auteur (vidéo) : le « +$X » de la récolte partait à 6,5 studs à droite de l'objet, se mêlait au « +$ » de
  l'objet voisin et prenait trop de place. Il part maintenant du bord droit du socle (moitié de l'emprise + 1,4 stud,
  ≈ 3,2 studs), monte du milieu du socle jusqu'à la ligne « Nom  Lv n », en 4 × 1,25 studs au lieu de 5 × 1,6.
- Règle commune dans `Visuals.moneyPopPath` / `Visuals.MONEY_POP_SIZE`, utilisée par la récolte (client, `flyCoins`)
  et par le « +$ » des visiteurs (`MuseumService.popMoney`).
- Trajet calculé sur les objets de la partie en cours ; pas encore vu en jeu (Studio était en Play).

## 2026-12-03 : un seul exemplaire par trésor, 2 places de plus au rez-de-chaussée

Retours de l'auteur : un trésor au max ressorti d'une caisse arrivait au max et pouvait être posé une 2e fois.

- Essai abandonné : un 2e exemplaire qui repart du niveau 1, avec le choix « sell » / « upgrade a new one » sur la
  carte. L'auteur préfère le garder pour une mise à jour (plusieurs exemplaires au max → une version en or du trésor).
- **Décision de l'auteur** : un seul exemplaire de chaque trésor au musée. Le doublon d'un trésor au max va dans le sac
  ; la carte dit « DUPLICATE! » et « Go sell it at the shop! » (textes de l'auteur) ; il se vend au stand Sell.
  `Museum.Place` refuse un trésor déjà posé ; dans la barre, sa case dit « SELL » (en or, à la place du niveau ;
  provisoire, à valider) et la toucher affiche « Go sell it at the shop! » sans le prendre en main. Sauvegardes du
  jour avec un trésor posé deux fois : le plus récent revient dans le sac (argent empilé versé). `selftest` : un
  objet posé deux fois = échec.
- **Rez-de-chaussée + 2 places** (`Config.FloorExtraSlots`) : la case vide de la dernière rangée (24, 16) et le
  milieu du fond (0, 24). Les 13 places existantes ne bougent pas. Le centre reste libre (trappe des visiteurs).
- Pas testé en jeu : Studio était en Play (partie d'une autre session ou de l'auteur). À vérifier : carte DUPLICATE!,
  case SELL, refus de pose, les 2 nouvelles places (la place du fond (0, 24) près du mur), `selftest`.
- 2e retour de l'auteur (même jour) : « il monte trop haut, encore un peu plus petit, moins imposant ». Trajet court :
  2,2 studs depuis le milieu du socle (`Visuals.MONEY_POP_RISE`), il s'arrête vers le milieu de l'objet au lieu de la
  ligne du nom ; taille 3,2 × 1 stud ; un peu plus près du socle (moitié de l'emprise + 1,1 stud). Pas encore vu en jeu.
- 3e retour de l'auteur (vidéo) : les pièces de la récolte sautaient de 2-3 studs et cachaient « Nom  Lv n » ; « le nom
  doit rester clair en toutes circonstances » (les pièces peuvent cacher le « +$ »). Bond de 0,3 à 0,7 stud, écart sur
  les côtés ±1,2 stud, et plafond : aucune pièce ne monte au-dessus du bas de l'étiquette (`flyCoins`, `capY`).
  Pas encore vu en jeu (Studio en Play).

Suite (retour de l'auteur, même jour) : le doublon sortait au niveau 3 et se vendait au prix du niveau 3 (Xbox à $2B :
« plus rentable de revendre que de collectionner »). Il sort maintenant **au niveau 1** (carte « Lv 1 », revenu du
niveau 1, pas de « 1/2 before Lv 2 ») et se vend au prix du niveau 1, soit 9 fois moins (`Config.Museum.levelMult` 3,
niveau 3 = × 9) : `Progression.SellLevel`. Stand Sell : lignes « Lv 1 » pour les doublons ; si le trésor lui-même est
dans le sac avec son doublon, sa ligne garde son prix (`sellMain`) et c'est le doublon qui part en premier. Pas testé
en jeu (Studio en Play).

## 2026-12-03 : caisse posée sur le joueur, sortie sans téléportation
Retour de l'auteur : la caisse posée sur lui le poussait sur le côté le plus proche… et dans la caisse voisine.
`MuseumService.pushOut` remplacé par `letOut` (idée de l'auteur) : la caisse reste traversable tant qu'un personnage
est dans son emprise, il en sort en marchant ; dès que plus personne n'est dedans (vérifié toutes les 0,2 s), elle
redevient solide et on ne peut plus y rentrer. Plus aucune téléportation. Pas encore testé en jeu.

## 2026-12-03 : récompense d'argent des quêtes, icône dollar et argent à l'arrivée
Retour de l'auteur (« 15 min » de production réclamée) : l'argent entrait avant la fin du vol, et l'icône n'était pas
le dollar. Icône `hud_money` remplacée par `ui_cash` (celle du compteur d'argent) sur la barre et pendant le vol.
`Quest.Claim` renvoie aussi `money` ; le client retient ce montant (compteur et « +$ ») dès la demande et le relâche
quand l'icône dollar touche le compteur (`C.holdMoney*` / `C.releaseMoney`, tout relâché au bout de 6 s par sécurité).
Pas encore testé en jeu.

## 2026-12-03 : bulles des visiteurs plus fréquentes au canapé
Demande de l'auteur : assis au canapé de la zone gaming, une bulle au moins toutes les 4,5 s (au lieu de 6 s), et parfois
2 d'un coup (« une fois sur 3, une fois sur 4 »). `Config.Museum.wishIntervalPractice = 4.5`,
`wishDoubleChancePractice = 0.3` ; la boucle des bulles de `MuseumService` tourne toutes les 0,5 s (au lieu de 1 s) et
pose 2 bulles sur 2 visiteurs différents quand le tirage tombe. Hors canapé : inchangé (12 s, une bulle). Pas encore
testé en jeu.

## 2026-12-03 : icône de la recherche dans les quêtes

Retour de l'auteur (« pas le bon sticker ») : la récompense « +5 » recherche de la barre des quêtes montrait encore
l'ancienne fiole 3D `hud_flask`. Elle montre maintenant la potion `ui_potion` du compteur du HUD, sur la barre et dans
l'icône qui s'envole vers le compteur. `hud_flask` n'est plus utilisée nulle part.

## 2026-12-03 : foreuses et collections finies, caisses vendables au stand Sell
Demande de l'auteur : une foreuse ne donne plus de caisses d'un monde dont la collection est finie au max
(`data.worldMaxed`, tous les trésors au niveau max) ; foreuse 1 avec le monde 1 au max → seulement des caisses du monde 2 ;
mondes 1 et 2 au max → de nouveau les deux (`DrillService.Tick`). Les caisses du sac se vendent au stand Sell sans être
ouvertes, dans la même liste que les trésors (SELL et SELL ALL) : prix = valeur moyenne de vente au niveau 1 d'un trésor
tiré de cette caisse, × `Config.Sell.crateFactor` = 1 (provisoire, à valider). Pas encore testé en jeu (Studio était en Play).

## 2026-12-03 : icône de la foreuse (bouton Drills du menu Museum)

Retour de l'auteur : l'engrenage du bouton Drills n'est pas la bonne icône ; faire « un truc un peu design » avec le
modèle 3D de la foreuse. `assets/blender/drill_icon.py` reprend le modèle du jeu (`core_drill`, via `import_glb.load`),
le penche comme s'il creusait, mèche or vif, poignée gris-bleu, cailloux qui volent ; `finish_drill_icon.py` ajoute un
contour sombre épais (comme les icônes du pack) et 3 étincelles. Envoyée : `Config.Icons.ui_drill`
(rbxassetid://80559077751401). `import_glb.py` ne lance plus son traitement quand on l'importe (`__main__`).
Les autres foreuses du jeu (⚙️ du tutoriel « Buy a Drill », notifications, carte d'amélioration) gardent l'engrenage.

## 2026-12-03 : on restait coincé dans la caisse Legendary

Retour de l'auteur : coincé dans la caisse Legendary déposée, le correctif des autres caisses ne s'y appliquait pas.
Cause (vue en jeu : personnage à l'intérieur d'une Legendary solide, état Climbing) : la collision automatique du modèle
3D `box_crate` (MeshPart, `CollisionFidelity` Default) suit sa forme creuse ; la Legendary (11,4 × 7,6 studs) est assez
large pour qu'on y tombe en sautant dessus. `letOut` n'aidait pas : il n'agit qu'à la pose de la caisse. Correctif
(`Visuals.solidify`) : les pièces du modèle ne collisionnent plus, un bloc invisible plein `Hitbox` (largeur × hauteur ×
profondeur de la caisse) porte la collision, pour toutes les caisses solides (dépôt et piles des foreuses) ; `letOut`
le rend traversable comme avant. Pas encore testé en jeu (Studio était en Play).

## 2026-12-03 : légendaire tout doré dans la roulette

Demande de l'auteur (« comme dans CS:GO ») : quand la bande défile, une carte Legendary doit se repérer à l'œil. Même
design, mais toute la carte est dorée : or sombre (147, 117, 54) en haut → or vif (255, 196, 32) en bas, barre et mot
« Legendary » en or clair (255, 240, 160). Aussi sur la carte gagnée et son encadré du niveau (la carte où s'arrête
l'aiguille garde son look). Les autres raretés, l'Index et la barre d'objets ne changent pas.
Vu en aperçu navigateur avec les couleurs du code ; non vérifié en jeu (Studio en Play, test de l'auteur).


## 2026-12-03 : taux des caisses refaits (décision de l'auteur)

- **Contenu des caisses** : mondes 1 et 2, Legendary 0 / 2 / 5 / 28 % (Common, Rare, Epic, Legendary Crate ; Rare Crate
  65/27/6/2, Epic Crate 19/56/20/5). À partir du monde 3 : `Config.CrateLegendary` = 3 / 5 / 10 / 35 % (pris sur les
  Common, puis Rare, puis Epic : Common Crate 79/15/3/3, Rare 62/27/6/5, Epic 14/56/20/10, Legendary 0/0/65/35).
  Remplace `crateLegendary = 1` des mondes 3 et 4.
- **Caisses trouvées en fouille** : mêmes poids partout, `Config.Dig.crateWeights` = 60 / 27 / 10 / 3 ; la progression
  vient du nombre de caisses par fouille (2 au monde 1 → 5-6 au monde 9). Raison : l'auteur a eu 2 Legendary d'affilée
  au monde 4 (8 % de Legendary Crate là-bas). Les anciens poids par monde sont renommés `drillWeights` et ne servent plus
  qu'aux foreuses (inchangées). `DigService`, `AnalyzePlaylog` et `tools/sim/economy_sim_v5.py` suivent.
- Mondes 5 à 9 : ils n'avaient plus de Common Crate, ils en ont 60 % (une Common tirée sans objet Common dans le monde
  donne un Rare, `Box.RollArtifact`) ; nettement moins de Legendary qu'avant dans ces mondes. Prix non recalés
  (`tune_v5.py` pas relancé).
- Vérifié : les fonctions de caisses du nouveau `Config` dans Studio (taux affichés, 100 000 tirages = 2,97 % de
  Legendary pour la Common Crate du monde 3) et la simulation relit les mêmes poids. Partie en Play non arrêtée :
  `selftest` et le jeu complet à refaire au prochain Play.

## 2026-12-03 : Index trié par rareté

- Retour de l'auteur : dans l'Index de Tech Quarry, le Legendary (Curved Monitor) n'était pas en dernier (il était écrit
  avant la Patatstion 4 dans `Config.Artifacts`). `Config` trie maintenant chaque monde par rareté (Common → Legendary,
  puis ordre de la liste) et les numéros #001… suivent ce tri : Patatstion 4 = #012, Curved Monitor = #013. Les autres
  mondes ne bougent pas. Ordre vérifié hors Studio (relecture de la liste) ; à voir en jeu au prochain Play.

## 2026-12-03 : niveau max des trésors qui monte au prestige

- Décision de l'auteur : chaque prestige donne +1 niveau max aux trésors des mondes déjà ouverts
  (`Config.MaxLevelFor` : mondes 1-2 = 3 / 4 / 5 / 6 / 7 aux prestiges 0 à 4 ; mondes 3-4 = 3 au P1, 4 au P2…).
  Chiffres validés par l'auteur : 4 doubles pour passer de 3 à 4, puis niveau + 1 (5, 6…) (`Config.LevelNeed`) ; argent
  toujours × 3 par niveau (Lv 4 = × 27) ; bonus ⭐ de l'Index selon le niveau atteint par tous les trésors du monde :
  +25 % au niveau 3, +45 % au 4, +65 % au 5… (+20 % par niveau, à la place du palier d'avant ; 🏆 +10 % en plus).
- `data.worldMaxed["n"]` devient un niveau (les `true` des anciennes parties = 3) ; foreuses, quête « Max a Collection »
  et pastilles ⭐ de l'Index suivent le max du moment (`Config.WorldAtMax`). Après un prestige, un monde fini au niveau 3
  redevient ouvert aux foreuses.
- Message quand tous les trésors d'un monde atteignent un niveau sans être au max du moment (cas rare : ancien max
  dépassé plus tard) : « ⭐ World 1 all Lv 4! +45% money from this world » (texte proposé par Claude, validé par l'auteur).
- Testé dans Studio (FreshSave) : P0 max 3 puis doublon à vendre ; P1 : 3 → 4 en 4 doubles, palier ⭐ 4 quand les 3
  trésors du monde 1 sont au niveau 4, Index « +45% » doré et « +55% » sur l'onglet ; P2 : cartes « 1/5 → ⭐ MAX »,
  pastille « +65% » grise, « 0/3 MAX ». `saveTest` (2 cas ajoutés : ancienne partie au P1, niveau 5 ramené à 3) et
  `selftest` PASS. Pas refait : simulation d'économie (`tools/sim`, ne compte pas ces niveaux).

## 2026-12-03 — Zone gaming sans plafond et boss un par prestige (session de l'auteur, 1 h 41 au prestige 1)

- Analyse (`AnalyzePlaylog` sur 12 parties) : 54 B$/s à la fin (monde 4 = 97 %), installation au niveau 25 dès 1 h 39
  (dernier niveau = 18 s de revenu), THARNOS battu dès le prestige 1. Prestige 2 : ≈ 4 h 40 de jeu actif sans monter les
  trésors du monde 4, 1 h 40 avec les 4 au niveau 2, 28 min au max ; hors ligne ≈ 3 absences de 4 h.
- Décisions de l'auteur : l'installation est gardée au prestige (à partir du prestige 2) et chaque prestige ouvre 25
  niveaux de plus (`Config.SetupMax`, prix `Config.SetupCost` : même courbe × RunScale) ; boss n battable pendant le
  prestige n (seuils 20K, 100M, 30B, 8T), les boss ne reviennent pas. SUPER BOSS caché (easter egg) : plus tard.
- Simulation v5 mise au même calcul (marques « Boss n battu ») : joueur moyen, boss 1 à +36 min du prestige 1, boss 2 à
  +1 h 09 du prestige 2, boss 3 à +1 h 11 du prestige 3, boss 4 à +1 h 06 du prestige 4 ; installation au max de la
  partie 20 à 40 min après chaque prestige.
- Testé dans Studio (FreshSave) : selftest PASS ; prestige 1 → déblocage $1K ; prestige 2 → installation gardée au 25,
  niveau 26 à $60M, plafond 50.

## 2026-12-03 — Demande de favori (demande de l'auteur)

- Fenêtre Roblox standard « ajouter aux favoris » à trois moments forts, une fois chacun (retenu dans la sauvegarde,
  `favAsks`) : prestige 1 acheté, premier trésor Legendary posé au musée, monde 4 débloqué (1T $). Affichée seulement
  quand l'écran est calme depuis 2,5 s (après la cérémonie de prestige, jamais pendant une fouille, une caisse ou un
  menu). Pas de texte à nous : c'est la fenêtre de Roblox. Réglages : `Config.Favorite` ; client : `ClientMain/Favorite.luau`.
- Testé dans Studio (FreshSave) : prestige 1 → `prestige1`, mondes 2-4 → `world4` (rien aux mondes 2 et 3), objet
  Common posé → rien, Legendary posé → `legendary` ; fenêtre « Veux-tu ajouter … à tes préférés ? Oui / Non » ouverte
  dans le CoreGui. `selftest` et `saveTest` PASS. Pas testé sur téléphone.

## 2026-12-03 : Power Dig enlève les petits coups de pioche

Demande de l'auteur : la pioche reste trop faible malgré l'arbre, trop de caisses ratées aux mondes 3 et 4 ; « parfois
elle casse 2 petits carrés, c'est ça qui casse tout », Power Dig doit l'enlever de plus en plus.

| Quoi | Détail |
|---|---|
| Cause | un coup ne cassait que les grains de l'éclat restés à la couche tapée : sur un sol en escalier, 2-3 grains seulement |
| Règle | `Config.Dig.powerDig` : Power Dig I..IV oblige le coup à casser 40 / 60 / 80 / 100 % des grains fermés de l'éclat (complété avec les autres couches, les plus hautes d'abord), éclat moins petit (`areaMin` 0,9 → 1,1 au lieu de 0,8) et moins étiré (`shape`) ; coups du joueur seulement |
| Effet | `effect = { damage = 0.25, powerDig = 1 }` (dégâts inchangés) ; `DigService` `s.power`, grains en plus dans `upd.f`, cassés aussi par `DigUI` |
| Sim | `tools/sim/dig_power_sim.py` (150 coups au hasard, Stronger Shovel V) : caisses sorties monde 3 = 92 % → 100 %, monde 4 = 22 % → 78 % à Power Dig IV ; coups de 3 grains ou moins 7 % → 1 % |
| Texte | « +0.25 shovel damage » inchangé (texte à choisir par l'auteur) |

Tests (Play, FreshSave) : `digTest` PASS dans les 9 mondes, avec un cas Power Dig IV qui vérifie qu'aucun grain fermé de
l'éclat ne reste intact ✅ ; fouille du monde 3 avec Power Dig IV achetée par `BuyNode` : 20 coups sur 24 cassent des
grains en plus (103), dessinés par `DigUI`, pas d'erreur ✅. Non vérifié : ressenti en vraie partie de l'auteur.

## 2026-12-03 — Prestiges de plus en plus longs (P4 20 h, P5 35 h, P6 60 h)

- Constat (simulation, jeu continu, joueur moyen) : P2 3 h 17, P3 10 h 10, P4 18 h 19, puis P5 21 h 40 et environ 1 h
  par prestige ensuite (plus de nouveau monde, mais × 600 de prestige et + 1 niveau max des trésors : le revenu monte
  plus vite que le prix).
- Décision de l'auteur : écarts qui grandissent (3, 7, 10, 15, 25 h). `tools/sim/tune_v6.py` (jeu continu) : P1 à P4
  gardent leurs prix ; monde 8 $1.5Oc → $8.5Oc (vers 13 h 30, milieu de la partie du prestige 3), monde 9 $100No →
  $2.5Dc (vers 22 h 50), P5 4.5e34 → 2e35, P6 2e37 → 1.2e39 ; au-delà, × 5 000 par prestige (provisoire).
- Vérifié (simulation 75 h, 4 joueurs moyens) : P1 12 min, P2 3 h 11, P3 10 h 09, P4 19 h 59, P5 34 h 23, P6 59 h 04 ;
  boss 1 à 4 toujours un par prestige. Prix des achats (`RunScale` × 1 000 par prestige) inchangés : ils suivent le
  revenu du début de chaque partie (× 100 à × 1 450 mesuré), mais dans les longues parties (P4 et plus) foreuses,
  installation et mondes se rachètent en moins d'une heure, puis seuls les niveaux des trésors font avancer.

## 2026-12-03 — Arbre v8 : trois suites remplacées, l'arbre forme une boucle

- Décisions de l'auteur (captures de l'arbre) : Treasure Nose → encore des Power Dig, vers la droite (Power Dig V-VIII,
  +0,25 de dégâts chacun : l'effet « plus de petits coups » est déjà au max à IV) ; Better Pity → plus de visiteurs, qui
  rejoint Gift Shop (Big Crowds I-VII, +10 % chacun, vers la gauche puis vers le haut) ; Quick Unboxing (inutile : on peut
  passer l'attente) → plus d'argent par visiteur, vers le bas sous Crate Workshop, jusqu'aux nouveaux Power Dig (Big
  Spenders I-V, +10 % chacun). Crate Workshop : « Crates open 5% faster » → « +5% money per visitor ».
- Jonction : « un seul côté suffit » (choix de l'auteur) → suites-ponts (`bridge`, `anyOf`), achetables par les deux bouts.
- Prix (2 max) : Power Dig V-VIII 1,2,2,2 ; Big Crowds 1,2,2,2 + 2,2,2 ; Big Spenders 1,2,2,2,2. Arbre : 21 🧪 retirés,
  29 ajoutés. Noms Big Crowds / Big Spenders : **provisoires, à valider par l'auteur**.
- Sauvegarde v8 : points retirés remboursés au prix v7 ; `saveTest` cas 11. Outil `tools/arbre_recherche.html` à jour et
  republié (l'artifact était resté à la v6).

## 2026-12-03 — Arbre v9 : Double Find à 2 niveaux, coins de la boucle = Strong Workers

- Décisions de l'auteur (captures) : Double Find perd 2 niveaux (4 → 2) ; les deux coins de la boucle (Big Spenders V
  contre Power Dig VIII, et le coin de Big Crowds) deviennent chacun UN boost des ouvriers, « il casse plus fort encore ».
- Fait : `crew1` et `crew2` « Strong Workers » (2 🧪, suites-ponts d'un point) : `workerArea` 0,5 → éclats des ouvriers
  × 1,5 (le Power Dig du joueur ne s'applique pas aux ouvriers). Big Crowds I-III + IV-VI, Big Spenders I-IV.
  Nom, texte et +50 % : **provisoires, à valider par l'auteur**.
- Sauvegarde v9 (au lieu de modifier la v8, déjà possiblement chargée par une partie Studio) : depuis v7 ou v8, points
  retirés remboursés (`REMOVED_COSTS`), puis `pruneTree` rembourse les points détachés du Camp ; `saveTest` cas 11 et 12.
- Testé dans Studio (FreshSave) : selftest PASS, saveTest PASS (24, dont v7 → v9 et v8 → v9) ; achats par `BuyNode` :
  Strong Workers refusé tant qu'aucun voisin n'est acheté, puis Big Spenders acheté à l'envers depuis Power Dig VIII ;
  effets justes (ouvriers × 2 avec les deux points) ; arbre affiché dans le jeu ✅. Non vérifié : ressenti en vraie partie.
- Validé par l'auteur : noms Big Crowds, Big Spenders, Strong Workers, texte « Workers dig 50% bigger chunks » et +50 %.

## 2026-12-03 — Store relié au Creator Hub

- Décisions de l'auteur : 2x Money 59 R$, x2 hors ligne 25 R$, Giant Magnet 399 R$ (ramasse tout le musée), **Open All
  Crates retiré** du Store (le code de l'effet reste dans BoxService/PassService, inutilisé).
- Ids des produits développeur dans `Config` : money1h 3739140067, luck5 3739140227, fastCrates 3739140357, income2
  3739140655, x2 hors ligne 3739140792 (vérifiés par `GetProductInfo` : noms et prix justes).
- Giant Magnet a été créé comme **produit développeur** (3739141524) au lieu d'un **passe** : id non utilisé, à recréer dans
  Monétisation → Passes (le jeu le traite en gamepass, possédé pour toujours).
- Tarification gérée activée sur le Creator Hub : le client lit au démarrage le vrai prix de chaque produit/passe
  (`GetProductInfoAsync`, `PriceInRobux`) et remplace le prix de `Config` dans sa copie (init.client.luau, en tête).
  Non testé en partie : Studio était déjà en Play.
- Giant Magnet recréé en **passe** : gamepassId 2108802097 dans `Config` (vérifié : bien un passe ; au moment du test il
  n'était pas encore en vente, sans prix). Les produits « Giant Magnet » 3739141524 et « Giant Magnet ! » 3739143854 ne
  servent pas (à retirer de la vente).

## 2026-12-03 — Tokens et récompenses de la semaine

- Décisions de l'auteur : 1 token par minute de jeu (`Config.Tokens.every` 180 → 60 ; le Crate Shop affiche « +1 /1min »
  tout seul). Récompenses : jour 2 +40 tokens (au lieu de 5), jour 4 +5 recherche (au lieu de 3), jour 5 x2 Money 6 h
  (remplace la caisse Legendary), jour 6 12 h de revenus d'un coup (`kind = "money"`, `minutes = 720`, `min = 5000`
  provisoire ; remplace x2 Money 2 h). Titres : « +40 Tokens », « +5 Research », « x2 Money 6h », « 12h of Money ».
- Non testé en partie (Studio déjà en Play) : à vérifier avec `StudioDebug daily (n)`.

## 2026-12-03 : HUD téléphone (retour de l'auteur sur capture d'écran)

- Store, Invite et les deux aimants : un carré de 2 × 2 (`UIGridLayout`), un peu plus haut, au lieu d'une rangée de 4 sur
  la place du joystick.
- Carte de notification (COLLECT MONEY!…) : sur téléphone, plus petite (20 % de la hauteur) et plus haute, dans la bande de
  la barre Roblox à droite de GO DIG / My Museum quand il y a la place. Plus de ✕ (elle part seule), bouton GO plus gros.
- Colonne Quests / INDEX / Collection collée au bord droit (4 px).
- Barre du haut (GO DIG, My Museum) plus petite sur téléphone (29 % de la largeur au lieu de 37 %).
- Gardés tels quels, sur décision de l'auteur : étiquettes au-dessus des objets et barre d'objets.
- Pas encore vérifié dans Studio (Studio était en Play).

## 2026-12-03 : HUD téléphone, deuxième passe (retour de l'auteur sur capture)

- GO DIG / My Museum : texte coupé par les icônes (« O DIG ») → icône plus petite, texte à sa droite, barre à 33 % de la
  largeur sur téléphone.
- Compteur 🎮 (Boss.luau) : plus petit sur tactile, collé à droite de la barre d'objets, aligné sur son bas (ne chevauche
  plus la barre ni le bouton Saut) ; les « +61 » suivent.
- Bloc en bas à gauche (carré de boutons + compteurs) : `UIScale` 0,75 sur téléphone.
- Colonne Quests / INDEX / Collection : 25 % plus grande sur téléphone ; `placeSide` garde son bas 8 px au-dessus du bouton
  Saut de Roblox.
- Vérifié en Play (émulateur 750 × 381) : carte de notification dans la bande du haut à droite, rien ne se chevauche.

## 2026-12-03 : check-up final et nouvelle évaluation (71/100)

- Évaluation `docs/evaluations/2026-12-03-dig-it-treasure-museum.md` : **71/100, Prometteur** (66 le 01/12). Maillon faible :
  le clic (page pas en ligne, place encore nommée en français). Puis amis (aucune action commune) et téléphone réel.
- Audit LihFolk (31 fichiers, 26 remotes relues) : aucune faille sérieuse ; 9 alertes du checker écartées (faux positifs).
  À faire : visiteurs animés par tweens **côté serveur** (75-130 kB/s envoyés pour 1 joueur, mesuré), blocage
  `PolicyService` de x5 Luck seulement côté client, `Elevator` sans limite de rythme.
- Mesuré pendant la partie de l'auteur (lecture seule) : serveur 1,2 ms par frame, ≈ 9 000 pièces, aucune erreur de nos
  scripts ; `selftest` PASS, `saveTest` PASS ; scripts de Studio = disque (31/31). Avertissement `rbxassetid://203785492`
  introuvable dans la place (Studio ou plugin).
- Disposition par plateforme (retour de l'auteur : « sur ordi c'est pas fou ») : le carré de 4 boutons et la colonne collée
  au bord ne valent que sur téléphone (`UIKit.compact()`) ; ordinateur et tablette gardent la rangée de 4 et la colonne à
  0,985. Tout le reste de ces deux passes était déjà réservé au téléphone. Pas revérifié sur ordi (Studio en Play).
- Ordinateur (capture de l'auteur en 1914 × 753) : compteur 🎮 de nouveau dans l'angle (sa place « téléphone » ne vaut plus
  que pour `UIKit.compact()`, la place « tablette » pour tactile sans clavier) ; colonne de droite centrée en hauteur
  (ancre 0,5 à 53 %), à 0,975, boutons deux fois plus espacés ; `placeSide` ne touche plus l'ordinateur. Pas revérifié :
  la partie de l'auteur tournait encore sur l'ancien code.

## 2026-12-03 : aimant géant, ramassage au bouton seulement

- Décision de l'auteur (capture : pièces attirées sans arrêt de tout l'étage, « pas beau ») : avec le Giant Magnet en
  service, **plus d'aimant automatique** : seul le ramassage de base en frôlant un trésor reste (`Collect.radius`, choix
  de l'auteur) ; le reste s'empile sur les trésors jusqu'au toucher sur 🧲 « Collect » (`CollectAll`), qui ramasse tout
  le musée d'un coup, d'où qu'on soit (`CollectService.collectFor` ignore le niveau d'aimant quand le géant est en service). Un aimant à niveaux choisi dans le menu
  des aimants garde son ramassage automatique. Pas encore testé en Play (l'auteur teste).

## 2026-12-03 — Gaming Setup sans plafond (demande de l'auteur)

- Demande : « je n'aime pas qu'il soit bloqué à 25 avec 25 par palier, je veux qu'on puisse l'augmenter sans
  restriction, comme Buy an Upgrade ». Le plafond par prestige (`Config.SetupMax` = 25 × prestige) est retiré :
  `SetupMax` ne renvoie plus que le garde-fou technique `setupMaxCap` = 1000. C'est le prix qui freine (× 2 par niveau
  pour × 1,25 points/s). `setupMax` renommé `setupPerPrestige` (25) : il ne fait plus que décaler la courbe de prix à
  chaque prestige (installation gardée), formule de `Config.SetupCost` inchangée.
- Repère (partie de l'auteur, 54 B$/s à la fin du prestige 1) : Lv 25 = 37 s de revenu, Lv 28 = 2 min 30, Lv 30 =
  20 min, Lv 32 = 1 h 20 → environ Lv 28-31 avant le prestige 2 au lieu de 25.
- Seuils des boss calés sur l'ancien plafond (peuvent tomber un peu plus tôt) : gardés tels quels, décision de
  l'auteur. Simulation v5 mise à jour
  (`setupPerPrestige`, `setupMaxCap`) mais pas relancée : elle plante avant (`KeyError: 'workerArea'`, changement
  d'une autre session).
- Testé dans Studio (FreshSave) : prestige 1, installation 25 → achat des niveaux 26 ($2T) et 27 ($4T) ; pastille au
  niveau 60 : « Lv 60 ▶ Lv 61 », $69Sx (plus de « MAX ») ; `selftest` PASS.

## 2026-12-03 : bonus de l'Index = +10 % puis +45 % au max du moment

- Retour de l'auteur (prestige 1) : Pixel Beach affichait « +35%/item » alors que ses 3 trésors n'étaient qu'au
  niveau 3 (max 4) ; le palier ⭐ gagné au prestige 0 restait compté. Règle de l'auteur : « une fois le prestige 1 passé
  c'est +10 % si tous ont été découverts puis +35 % quand ils sont maxés, c'est tout, donc +45 % une fois tout complété ».
- `Config.IndexBonus = { found = 0.10, maxed = 0.35 }` ; `Config.WorldBonus` prend le prestige et compte le +35 %
  seulement si `Config.WorldAtMax` (tous les trésors au max du moment). Retirés : `Config.MaxedBonus` et le +20 % par
  niveau de l'entrée « niveau max des trésors qui monte au prestige ». Après un prestige, le +35 % ne compte plus tant
  que tous les trésors ne sont pas remontés au nouveau max. `data.worldMaxed` ne change pas (anciennes parties : rien
  à migrer).
- Index : pastille de la liste = bonus actuel ; détail : 🔓 +10 % et ⭐ +35 % ; carte au max : « ⭐ +45% ».
  `Box.CheckMaxed` : « ⭐ World n maxed! +35% … » seulement au max du moment ; le message « all Lv n » (niveau sous le
  max) est retiré, puisque ce cas ne donne plus de bonus. `AnalyzePlaylog` et `tools/sim/economy_sim_v5.py` suivent la règle.
- Testé dans Studio (FreshSave, retiré après) : P0, monde 1 au Lv 3 → +45 % ; passage au P1 (Lv 3, max 4) → +10 %
  (« +10% » à gauche, ⭐ « +35% » gris, « 0/3 MAX ») ; deux trésors au Lv 4 → +10 % ; les trois → +45 % (⭐ doré,
  « 3/3 MAX », « ⭐ +45% » sur les cartes) ; P2 (max 5) → +10 %. `saveTest` (2 vérifications ajoutées sur le bonus)
  et `selftest` PASS.

## 2026-12-03 : sol des étages qui clignote (z-fighting)

- Vidéo de l'auteur (étage 2) : le sol passait du blanc au gris « tôle à losanges », bord en dents de scie qui bouge avec
  la caméra. Ce n'était pas une lumière (aucune `Light` dans les terrains) : dans `MuseumService.buildFloor`, la dalle
  `Slab` (dessus à `base`) et son cadre `Edge` (1,2 de haut, centré à -0,6) avaient le dessus **à la même hauteur**.
- Correction : `Edge` centré à -0,8 (dessus 0,2 sous la dalle). Pas de couche en plus : deux faces au même niveau se
  battent toujours, il faut les écarter. Vérifié dans Studio par deux dalles côte à côte (ancienne : grise ; nouvelle : propre).
- Rez-de-chaussée (`BuildMap`) : `FloorEdge` et `Lawn` sont 0,05 sous `Floor` ; rien de visible dans la vidéo, à surveiller.
- Suite (2e vidéo) : le milieu de l'étage est propre, mais une bande sombre clignotait encore au bord. C'étaient les
  poutres `RoofBeam` du plafond de l'étage du dessous (dessus à 18,00 = dessus de la dalle de l'étage 2, mesuré en jeu).
  Poutres ramenées à 0,7 de haut (dessus 0,3 sous la dalle et sous `Edge`) dans `MuseumService.buildFloor` et
  `BuildMap` ; panneau du toit descendu de 0,3 pour reposer sur elles. Toit et plafonniers existaient déjà (le toit
  devient transparent à 85 % quand on est dessous) : rien à ajouter de ce côté.
- Suite (capture de l'auteur à l'étage 2 : toit absent, plafonniers qui flottent dans le ciel ; idée de l'auteur : une
  plaque de plafond pour l'étage du dessous et une autre, au-dessus, qui sert seulement de sol). Fait :
  - `MuseumService` : `Edge` remplacé par `Ceiling` (plaque à part de N-1,2 à N-0,6), `Slab` ramené à 0,6 (N-0,6 à N),
    poutres et plafonniers accrochés sous le plafond (avant, depuis la 1re correction, les plafonniers étaient noyés
    dans `Edge`). Le toit refait le même plafond sous sa tôle. `BuildMap` : poutres du rez-de-chaussée au même niveau.
  - Client (`updateRoofs`) : le toit reste plein quand la caméra est sous le plafond ; effacé seulement caméra
    au-dessus, avec les plafonniers du dernier étage.
  - Vérifié par calcul (toutes les faces d'une limite d'étage et du toit) : plus aucune face au même niveau entre
    pièces différentes, sauf aux croisements poutre/poutre et rebord/rebord (même couleur, invisible).

## 2026-12-03 : socles plus carrés + badge du monde (essai)

- Demande de l'auteur : présentoirs « un peu plus carrés » et, dessus, la planète 🌍 avec le numéro du monde de l'objet
  (comme « 🌍 WORLD n » au-dessus des caisses). Fait : `Config.Pedestal.height` 2,5 → 3,3 (largeur 3,6) ;
  `Visuals.worldBadge` : SurfaceGui sur les 4 côtés du socle, image `ui_planet` + numéro blanc à contour noir.
- Non vérifié en jeu : Studio était en Play à ce moment (à voir au prochain Play).
  - Place mise à jour en Édition : les 24 `Frame.RoofBeam` du rez-de-chaussée (6 terrains) à [16,1 ; 16,8], sous le
    plafond de l'étage 2 (avant [17 ; 18], au ras du sol de l'étage 2 : la bande du bord clignotait encore). Contrôle en
    jeu par l'auteur à l'étage 2 : bord propre.

## 2026-12-03 : retours du prestige 2 (zone gaming, recherche, barre du haut)

- Retour de l'auteur après son prestige 2 : « la Zone Gaming n'a pas reset comme les Buy an Upgrade, la chance non
  plus ; seule la chance des boss reste (×1,25) ». Playlog : installation gardée au niveau 53 → entraînement 0 → 36 en
  8 s après le prestige (la chance revenait aussitôt). Décision (remplace « installation GARDÉE à partir du P2 ») :
  `doPrestige` remet l'installation au **niveau 1, déverrouillée** (pas de rachat), points à zéro ; boss battus gardés.
  Prix : `Config.Practice.setupPerPrestige` 25 → 0 (même courbe à chaque partie × RunScale : Lv 1 → 2 = $120M au P2).
  Simulation v5 suivie (pas relancée). Seuils des boss inchangés (calés avec l'installation gardée : le boss 3 peut
  arriver plus tard ; à revoir si l'auteur le trouve trop loin).
- Recherche du prestige qui monte : `Config.PrestigeResearch(n)` = `research` + `researchStep` × (n − 1) → 5, 10, 15,
  20… (valeurs provisoires, à valider). Cérémonie et menu Prestige affichent la bonne valeur.
- Barre GO DIG / My Museum pas centrée (capture de l'auteur) : avec le chat ouvert, le bandeau (bien plus large) touchait
  le chat et `layoutTop` décalait barre ET bandeau à droite du chat, donc à gauche du milieu. Maintenant chacun reste
  centré et rétrécit seulement s'il touche lui-même le chat (décalé seulement s'il deviendrait trop petit) ; `layoutTop`
  relancé quand le chat s'ouvre, se ferme ou change de taille.
- Testé dans Studio (FreshSave, retiré après) : P1 avec installation Lv 20 et 5M points → P2 : installation Lv 1
  déverrouillée, chance 0, recherche 10 ; achat Lv 2 = $120M ; barre centrée (957 / 1914) ; `selftest` PASS. Barre avec
  chat ouvert vérifiée par calcul seulement (le chat ne s'ouvre pas par script).
- Sauvegarde de l'auteur remise avant le prestige 2 (sa demande) : version DataStore de 18:59 UTC (P1, mondes 1-4,
  17 trésors, foreuses Lv 10, installation Lv 28), argent $945T (prix du P2 : $950T), compteur 🎮 et boss gardés.

## 2026-12-03 : bonus de l'Index (+10 %) à regagner à chaque prestige

- Capture de l'auteur au prestige 2 : Tech Quarry et Gamer Town (verrouillés, 0/6 et 0/4) affichaient « Complete! » et
  +10 %. Cause : le +10 % venait de `data.collections`, gardé au prestige (mondes complétés avant). Décision de l'auteur :
  « à regagner ».
- `Config.RunCollections(artifacts)` = mondes dont tous les trésors sont trouvés dans la partie en cours (`data.artifacts`,
  vidé au prestige) ; tous les appels de `Config.WorldBonus` (revenu, prix de vente des caisses, Index, My Collection,
  Playlog, AnalyzePlaylog) lui passent ça au lieu de `data.collections`. `data.collections` reste « complété une fois »
  (+3 recherche une seule fois, quêtes). Index : « Complete! », barre dorée et 🔓 +10 % selon la partie en cours.
- `Box.CheckCollection` : monde déjà complété dans une partie d'avant puis retrouvé en entier → message « 🏆 <monde>
  collection complete! +10% money from this world » (texte de l'ancien message sans la recherche, provisoire).
- Testé dans Studio (FreshSave, retiré après) : P0 monde 1 complet (+10 %) → P1 : bonus 1,00, 2 trésors sur 3 → 1,00,
  le 3e → 1,10 (+1 recherche, pas +3) ; Index au P1 : Pixel Beach doré +10 %, Console Forest 1/4 sans bonus ; P2 : Pixel
  Beach 0/3 sans bonus. `saveTest` (une vérification ajoutée) et `selftest` PASS.

## 2026-12-03 (nuit) : zone gaming améliorable comme Buy an Upgrade

- Retour de l'auteur : « je veux qu'elle soit améliorable à la manière des Buy an Upgrade : j'ai monté 90 niveaux sur
  Buy an Upgrade, pas du tout pareil avec la zone d'entraînement ». Cause : prix × 2 par niveau ($16T au Lv 28 du P1)
  contre × 1,12 pour Buy an Upgrade ($478K au Lv 28). Le retour au niveau 1 à chaque prestige (sans rachat) était déjà
  fait (entrée précédente).
- Décision (validée par l'auteur) : `Config.Practice.price[2]` = courbe de Buy an Upgrade ($20K × 1,12 par niveau,
  × RunScale) ; `setupGain` 1,25 → 1,05 ; décor tous les 20 niveaux (`setupPerTier` 4 → 20) ; pastille en appui court
  (`Config.Practice.holdTime` = 0). Sauvegardes `sv` = 2 converties une fois à gain égal (`sv` = 3 : Lv 28 → Lv 124).
- Simulation v5 (réparée : effet de recherche `workerArea` inconnu → compté à 0) : la zone gaming suit maintenant Buy an
  Upgrade (joueur moyen : Gaming Lv 90 à 29 min du P1, Lv 200 vers 3 h 30, Upgrades Lv 200 à 4 h). Effets de bord :
  prestige 2 plus tard (joueur moyen 3 h 10 → 3 h 54, l'argent part aussi dans la zone gaming) ; avec × 1,05, THARNOS
  (boss 2) retombe pendant le P1 (3 h 11 – 3 h 45), contre la règle « boss n pendant le prestige n ». Avec × 1,04 :
  boss 1 au P1 (32-42 min), boss 2 au P2 (≈ 7 h), comme avant. Décision de l'auteur : **garder × 1,05** (THARNOS
  peut donc tomber pendant le P1 ; seuils des boss inchangés).
- Pas testé dans Studio : une partie était en cours (Play), non interrompue.

## 2026-12-03 (nuit) : foreuses sur leurs seuls mondes, Lucky Strike réduit

- Retour de l'auteur : « la drill 3 donne du monde 4, elle ne doit pas ». Cause : une foreuse dont aucun monde n'est
  encore débloqué (foreuse 3 = mondes 5-6, offerte au prestige 2) se rabattait sur le meilleur monde débloqué (le 4).
  Même chose pour la foreuse 2 au prestige 1 avant le monde 3. Maintenant elle attend sans prendre d'avance
  (`DrillService` : `unlockedWorlds`), minuteur « 🔒 » + monde à ouvrir (« 🌋 Legend Volcano », texte provisoire, à
  valider). Les caisses du monde 4 déjà empilées restent. Simulation suivie (même attente) : prestige 3 du joueur moyen
  10 h 49 → 11 h 04.
- Décision de l'auteur : « on retire 2 bulles sur les 3 qui donnent le +8 % Lucky Strike, c'est trop fort ». La suite
  `crit` passe à une bulle (`costs = { 2 }`, id « crit » au lieu de crit_1..3). Sauvegarde v10 : crit_1 → crit,
  crit_2 et crit_3 remboursés (2 🧪 chacun) ; sauvegardes plus anciennes : crit_1..3 remboursés (`REMOVED_COSTS`).
  `saveTest` : cas 13 ajouté, cas 11-12 attendent la version 10.
- Pas testé dans Studio : une partie était en cours (Play), non interrompue. À lancer : `selftest` et `saveTest`.

## 2026-12-03 (nuit) : seuils des boss, monde 4 trop pauvre

- Décision de l'auteur : seuils des boss remis à **25K / 500K / 50M / 500M** (`Config.Bosses[i].need`, avant : 20K /
  100M / 30B / 8T). Simulation (joueur moyen) : boss 1 à 42 min, 2 à 1 h 16, 3 à 3 h 15 (tous pendant le P1), boss 4
  après le P2 (11 h 35).
- Retour de l'auteur : « l'impression de loot uniquement la Rare du monde 4 ». Cause : le monde 4 n'a aucun Common
  (1 Rare, 2 Epic, 1 Legendary) ; les caisses Basic (36 % des tirages) se rabattent sur la Rare (`Box` : rareté absente →
  plus proche) : ≈ 7 caisses sur 10 = INT ENDO Pocket Console. L'auteur refait lui-même la répartition (il veut plus
  d'objets pour que l'argent monte assez vite) : artefact « Répartition des trésors » remis à jour
  (`tools/repartition_objets.html` : objets et mondes du jeu au 2026-12-03, repère = répartition actuelle, les 3 modèles
  retirés en réserve : Office Laptop, Rainbow Keyboard, Vintage Terminal, toujours dans `ItemModels`).
- À signaler : la simulation donne le prestige 2 bien plus tard qu'en début de soirée (joueur moyen 3 h 54 → 8 h 31,
  revenu plafonné vers $296B/s). Ni les boss ni Lucky Strike n'y sont pour rien (vérifié en remettant les anciennes
  valeurs) ; changement fait en parallèle dans `Config` : `IndexBonus` (bonus des collections au max sans `perLevel`).

## 2026-12-03 : boutons carrés, fin du tutoriel « gestion du musée », Crate Shop par prestige, zone gaming à 0,8 s

- Demandes de l'auteur (captures du HUD et du Crate Shop) :
  - « Mettre en mode carré les boutons » : Quests / Index / Collection passent de 0,88 à 1 (carrés) ; Store, Invite et
    les deux aimants aussi (ordinateur : contrainte sur chaque case ; téléphone : contrainte sur la grille).
  - Fin du funnel : nouvelle étape 9 « aller dans la gestion du musée » en citant l'objectif, passer le prestige 1
    (`Config.TutorialRedig` = 8, `Config.TutorialMuseum` = 9, `Config.TutorialDone` 9 → 10). Bandeau « My Museum 🏛️
    Goal: Prestige 1 », flèches vers l'anneau du totem (logo 🏛️), projecteur sur la ligne Prestige du menu My Museum,
    renommée « Goal: Prestige n » (pour tout le monde). La toucher → remote `TutorialMuseum` → fini. Textes
    **validés par l'auteur** (« Oui, on garde », 2026-12-03). Sauvegardes `tutorialV` 9 (v8 finie = 9 → 10). Funnel Analytics :
    « Second Dig » (9), « Tutorial Done » (10), « Prestige Ready » (11), « Prestige 1 » (12).
  - Crate Shop : bulle « 🌍n » au lieu du seul numéro ; toutes les caisses des mondes du prestige en cours (au P0 : mondes
    1 et 2, même le 2 pas encore débloqué), grisées + cadenas tant qu'on ne les a pas creusées.
  - « Le bouton d'amélioration de la zone gaming n'a pas le délai de 0,8 s » : `Config.Practice.holdTime` (0) retiré, la
    pastille prend `Config.HoldTime` (0,8 s) comme les autres achats.
- Testé dans Studio (FreshSave, retiré après) : `selftest` et `saveTest` PASS ; étape 9 : bandeau + projecteur sur My
  Museum (loin), au totem projecteur sur « Goal: Prestige 1 », remote → `tutorial` = 10 ; Crate Shop au P0 : 8 lignes
  (mondes 1 et 2), bulle 🌍1 ; boutons 86×86 et 116×116 ; pastille gaming `HoldDuration` 0,8. Pas testé : la mise en
  page téléphone (grille carrée) et le clic réel sur « See ».

## 2026-12-03 — Taux affichés = tirés dans les mondes sans une rareté (analyse du prestige 2 de l'auteur)

- Constat (`AnalyzePlaylog`, 96 caisses après le prestige 2) : à partir du monde 3, Basic 52 % de Rare pour 17 %
  affichés. Cause : le monde 4 n'a pas de Common ; le tirage donnait la rareté au-dessus (Rare) mais l'affichage
  annonçait 75 % de Common (même cas : monde 1 sans Epic, reporté sur les Rare).
- Correction : `Config.RarityIn(region, rarity)` (la plus proche en dessous, sinon au-dessus) appliquée dans
  `Config.BoxWeights` (taux affichés, prix de vente des caisses, Crate Shop, roulette) et dans `BoxService.RollArtifact`.
  Monde 4 : Basic = Rare 94 %, Epic 3 %, Legendary 3 %. `AnalyzePlaylog` : taux attendus par monde (Legendary dès le
  monde 3) et projections jusqu'au 2e monde ouvert par le prestige. Testé dans Studio (FreshSave) : selftest PASS.

## 2026-12-03 — Écran de chargement : fond = miniature de la page

- Miniature « Lvl 1 → Lvl 99 » de l'auteur envoyée sur Roblox (`rbxassetid://130609061149220`, fichier
  `docs/page/loading_bg.png`) et mise en fond plein écran (recadrée) de `ReplicatedFirst.Loading`, à la place des rayons.
  Titre et barre descendus en bas sur une bande sombre. Testé dans Studio (écran large) : image, titre et barre lisibles ;
  le haut (« Lvl 1 / Lvl 99 ») et le bas (« $…/s ») sont un peu rognés sur écran très large.

## 2026-12-03 : boutons de gauche en carré de 4 partout, colonne de droite 20 % plus petite

- Correction de l'entrée « boutons carrés » ci-dessus : l'auteur voulait dire « les boutons de gauche rangés en carré »
  (Store, Invite, aimant, aimant géant en 2 × 2, comme sur téléphone), pas des cases carrées. Le carré de 4 sert
  maintenant aussi sur ordinateur et tablette (avant : la rangée de 4) ; les contraintes carrées ajoutées sont retirées.
- Quests / Index / Collection : forme d'avant rendue (0,88) et colonne 20 % plus petite sur tous les écrans
  (`SIDE_GROW` × 0,8), demande de l'auteur.
- Testé dans Studio (FreshSave, retiré après) : `selftest` PASS ; ordinateur : grille 2 × 2 en bas à gauche, boutons de
  droite 81 × 93 (avant ≈ 101 × 116). Pas testé sur téléphone.

## 2026-12-03 — Stats Roblox : plus aucun envoi depuis Studio

- Constat (Creator Hub > Économie, 1–2 déc.) : les parties de test dans Studio étaient bien enregistrées par Roblox
  (190 Md « collect », solde moyen 6 Md : les sauvegardes de test de l'auteur). `StatsService` n'envoie plus rien quand
  `RunService:IsStudio()` ; `Stats.Log` garde tout pour les tests. Les données déjà envoyées restent (Roblox ne permet
  pas de les effacer) : lire les graphiques à partir de la mise en ligne publique.

## 2026-12-04 — Prix en Robux : le symbole Robux à la place de « R$ »

- Demande de l'auteur (comme dans la boutique de Christmas Fizz) : partout où un prix en Robux s'affiche, le symbole
  Robux des polices Roblox (U+E002) précède le nombre. Nouveau `UIKit.robux(prix)` ; tout prix en Robux passe par lui.
- Endroits changés : cartes du Store, aimant géant (carte des aimants de `Panels`, bouton 🧲 de la barre du magasin et
  son rafraîchissement), bouton « x2 » de l'argent hors ligne. Les prix restent ceux lus chez Roblox au démarrage.
- Pas testé dans Studio à l'écriture, pas publié.

## 2026-12-05 : recalage des prestiges et des mondes 8-9 ($8,7Dc gagnés vers 30 h)

- Demande de l'auteur : un tableau « monde par monde » (temps, revenu, poche, total), puis « vers 30 h il faudrait
  arriver à $8,7Dc » gagnés en tout, à faire sur la version test.
- Constat (simulation v5, jeu continu, joueur moyen, prix du 2026-12-03) : le revenu plafonne une fois tous les trésors
  au max (P1 vers $290B/s dès 4 h, P2 vers $3,6Qi/s dès 12 h) et l'argent part dans les petites améliorations : P2 à
  8 h 31, P3 à 31 h 26, mondes 8 et 9 jamais atteints en 75 h, $412Sx gagnés à 30 h.
- Essai aux rythmes du 2026-12-03 (P2 3 h, P3 10 h, P4 20 h) : $357Dc à 30 h, 40 fois trop. Le prix du monde 9 seul ne
  suffit pas (à $1Dc il s'ouvre vers 22 h 45, dès $1,2Dc plus avant 30 h) : c'est le seuil du P4 qui règle le total à 30 h.
- `tools/sim/tune_v7.py` → `Config.Prestige.need` = { 2.5e4, **3e14**, **1e20**, **3e29**, **4e34**, **2e38** } (avant
  9.5e14, 3e22, 5.5e29, 2e35, 1.2e39) ; monde 8 **3.5e27** (avant 8.5e27), monde 9 **1e33** (avant 2.5e33). Rien d'autre
  ne change (prix des améliorations, foreuses, gaming, ouvriers, mondes 2 à 7). Aucune donnée sauvegardée touchée.
- Résultat (6 joueurs moyens simulés, médiane) :

  | Étape | Temps actif | Prestige | Revenu $/s | En poche | Gagné en tout |
  |---|---|---|---|---|---|
  | Monde 2 | 7 min | 0 | 22 | 1,1K | 4,5K |
  | Prestige 1 | 15 min | 0 → 1 | 240 | 31K | 67K |
  | Monde 3 | 26 min | 1 | 231K | 16M | 54M |
  | Monde 4 | 58 min | 1 | 848M | 137B | 1,3T |
  | Prestige 2 | 2 h 50 | 1 → 2 | 268B | 327T | 2,2Qa |
  | Monde 5 | 4 h 02 | 2 | 517T | 15Qa | 1,2Qi |
  | Prestige 3 | 9 h 12 | 2 → 3 | 46Qa | 104Qi | 1,2Sx |
  | Monde 6 | 9 h 35 | 3 | 1,2Qi | 61Qi | 1,4Sx |
  | Monde 7 | 10 h 24 | 3 | 4,1Sx | 200Sx | 7,8Sp |
  | Monde 8 | 12 h 47 | 3 | 487Sx | 6,8Sp | 4,4Oc |
  | Prestige 4 | 25 h 56 | 3 → 4 | 69Sp | 306Oc | 4No |
  | Monde 9 | 29 h 27 | 4 | 139Oc | 11No | 1,4Dc |
  | (30 h) | | 4 | ≈ 7No | | ≈ 10Dc (3 à 48Dc selon le joueur) |
  | Prestige 5 | 40 h 16 | 4 → 5 | 9,2No | 41Dc | 524Dc |
  | Prestige 6 | 62 h 49 | 5 → 6 | 23Dc | 202UDc | 2,7DDc |

  Enfant sur téléphone : P2 3 h 31, P3 11 h, P4 31 h 30, monde 9 36 h 40. Joueur actif (PC) : P2 2 h 56, P3 9 h,
  P4 23 h 10, monde 9 25 h 55.
- À savoir : le P3 ($100Qi) arrive avant le monde 6 ($150Qi) : le joueur moyen ouvre le monde 6 juste après le P3. Le
  plateau de revenu reste : entre le monde 8 (12 h 45) et le P4 (26 h), 13 h sans nouveau monde (le P4 est le seul
  réglage qui tombe sur $8,7Dc à 30 h ; un P4 plus tôt fait exploser le total). Le total monte de ×10 par heure vers
  30 h : la cible tient à une demi-heure près.
- Testé sur la version test (placeId 117148553375530 ; `Config` identique au dépôt avant, 112 175 octets après) avec
  FreshSave (retiré après) : `selftest` PASS ; P1 à $25K ; à $200T le P2 est refusé (« You need $300 Trillion »), à $310T
  il passe ; le P3 demande « $100 Quintillion ». Place test enregistrée (version 5), publiée par l'auteur et **validée
  par l'auteur** (« Publié et validé », 2026-12-05). Vrai jeu pas encore publié.

## 2026-12-05 — Carte des mondes et bulles des visiteurs (demande de l'auteur)

- `Panels.renderMap` : badge 🌍 + numéro du monde sous le thème de chaque carte (même forme qu'au Crate Shop) ; à
  l'ouverture la bande est centrée sur le monde sélectionné (avant : collée à gauche) ; carte sélectionnée = contour
  doré épais (8 + 4 px) au lieu du contour sombre à liseré doré.
- `MuseumService.setWish` : la petite bulle « ? » montre l'icône d'argent du HUD (`Config.Icons.ui_cash`).
- Testé dans Studio et **validé par l'auteur** (« c'est good j'ai testé », 2026-12-05).

## 2026-12-05 — Manette (console Xbox / PlayStation)

- Nouveau `ClientMain/Gamepad.luau` : détecte la manette (`PreferredInput`, sinon `GetLastInputType`), icônes des
  boutons de Roblox (`GetImageForKeyCode` : formes Xbox ou PlayStation) visibles seulement manette active, cadre doré
  autour du bouton choisi (`PlayerGui.SelectionImageObject`), « écrans modaux » qui gardent la sélection dedans
  (`SelectionGroup`) et la retrouvent après un redessin (bouton le plus proche ; à l'ouverture, la cible du tutoriel).
- Mapping (provisoire, à valider par l'auteur) : stick G marcher, stick D caméra, A sauter (Roblox) ; X tenu = invites
  (poser, déposer, ouvrir une caisse, stands, foreuse) ; LB/RB = case de la barre d'objets ; Y = tourner ; B = lâcher
  l'objet / fermer le menu / sortir du HUD / EXIT de la zone gaming ; croix haut = boutons du HUD (DIG d'abord) ;
  RT = servir le visiteur dont la bulle est au centre de l'écran (icône RT dessus, marche assis) ; fouille : pioche au
  stick G ou à la croix, A ou RT frappe, Y = Finish ; roue : Skip choisi d'office (A) ; notification « GO! » : croix
  droite ; arbre de recherche : stick D déplace, gâchettes zooment, le nœud choisi reste à l'écran.
- `Build` : invites dessinées aussi au téléphone avec une manette ; « Press [Y] to rotate! » (icône Y à la place de R).
- Pas testé dans Studio : la seule place ouverte était un autre jeu, en Play (autre session). `check_texts` = 0.
  À faire : émulateur de manette sur la version test, `selftest`.
