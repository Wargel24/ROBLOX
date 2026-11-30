# Fouilles & Musée — Script de développement v2

> Ce fichier pilote la refonte v2, phase par phase. Il s'adresse à Claude (qui code) et à
> l'auteur du jeu (qui valide). Les textes **du jeu** sont en **anglais** ; ce document et les
> échanges restent en français.
>
> Doc de design (vision) : https://claude.ai/artifact/WM59B9nxyj445VTo64hKfN
> Journal de bord de la refonte : `docs/JOURNAL_V2.md` (créé en phase 0, complété à chaque phase).

---

## 1. Règles du jeu pour Claude

1. **Une phase à la fois.** Ne jamais commencer la phase N+1 sans le « OK » écrit de l'auteur sur la phase N.
2. **Chaque phase suit le même cycle, sans sauter d'étape :**

   | # | Étape | Ce que ça veut dire |
   |---|---|---|
   | A | **Questions d'abord** | Poser les questions de la phase (section « À valider avant ») avec `AskUserQuestion`. Si un doute apparaît en cours de route, **s'arrêter et demander** plutôt que deviner. |
   | B | **Coder** | Dans `src/` (source de vérité), puis synchroniser dans Studio (`multi_edit`). Équilibrage uniquement dans `Config`. |
   | C | **Relecture** | Relire chaque fichier modifié avec la grille de relecture (§3). Corriger avant de tester. |
   | D | **Tests** | Lancer les tests listés (serveur, exploits, cas limites) en Play via `start_stop_play` + `execute_luau` + `StudioDebug`. Noter chaque résultat dans le journal. |
   | E | **Mise en situation** | Jouer le scénario de la phase comme un vrai joueur (`character_navigation`, `user_mouse_input`, `screen_capture`, `video_capture`). |
   | F | **Auto-évaluation** | Noter la phase sur la grille (§4). Toute note < 4 → retour en B. Être honnête : une note gonflée fait perdre du temps à l'auteur. |
   | G | **Point de validation** | Envoyer à l'auteur : résumé, captures (enregistrées dans `docs/captures/phaseN/` puis `SendUserFile`), notes, problèmes connus, puis ses questions. **Attendre son OK.** |

3. **Essayer de casser.** À chaque phase, Claude cherche activement ce qui peut mal tourner : arguments de remote faux ou absurdes, spam, joueur qui part en plein milieu, deux joueurs en même temps, valeurs à 0 / négatives / énormes, téléphone en petit écran.
4. **Journal.** À la fin de chaque étape D à G : ajouter dans `docs/JOURNAL_V2.md` ce qui a été fait, les tests (✅/❌), les notes, les décisions prises par l'auteur (avec la date).
5. **Tout ce qui est modifié dans Studio est recopié dans `src/`** (ou `tools/`). À la fin de chaque phase, vérifier qu'aucun écart ne reste (`script_read` Studio vs fichier).
6. **Règles du projet (CLAUDE.md) toujours valables** : serveur maître de tout ce qui a de la valeur, clés texte dans les données sauvegardées, univers 100 % original, mobile d'abord, un seul signal « prochaine action », garde-fous (taux affichés, box gagnées en jouant uniquement, pas de pop-up d'achat après un échec).

---

## 2. Rappel de la vision v2 (décidée le 2026-11-30)

- **Jeu en anglais**, tout public, mobile d'abord.
- **Style enfantin et coloré** : panneaux d'interface clairs avec bandeau titre coloré, boutons colorés par rôle (cyan = aller/naviguer, vert = valider/récupérer, doré = spécial, rouge = fermer), gros texte blanc à contour noir, couleur = information (vert argent, violet jetons, orange chance). Décor à picots (studs), couleurs saturées.
- **Ville ronde** : grande place centrale, **zone de fouille au centre**, **3 stands** (Box Shop en jetons, Sell, Upgrades), **tapis roulant circulaire** autour de la place, **6 musées** tournés vers la place.
- **Musée** : grandes **baies vitrées**, **sol vide au départ, placement libre** des objets, **ascenseur** vers les étages + menu qui montre chaque étage. On le **traverse** pour rejoindre l'**arrière-boutique** : **dépôt des box** (côté musée) + **foreuses** (au fond).
- **Argent accumulé sur chaque objet**, récupéré **en s'approchant**, avec animation sur la machine. Aimants : **Collect All** (rejoindre le groupe Roblox du créateur) et **Auto Collect** (gamepass, prix à fixer).
- **Deuxième monnaie : jetons de jeu** (+1 toutes les 60 s connecté).
- **Box très guidées** : emplacement en hologramme + flèches au sol, puis **roulette** qui défile et montre le contenu, contenu selon la rareté de la box.
- **Barre de téléportation** en haut au centre : Dig / My Museum / Shops.
- **Index** = onglet de l'interface (silhouettes des objets non trouvés, paliers de bonus).
- Rétention : calendrier 7 jours, cadeaux de temps de jeu, demande de favori, bonus amis, écran Renaissance refait.

---

## 3. Grille de relecture (étape C)

Pour chaque fichier modifié, cocher :

- [ ] **Serveur maître** : aucune somme, aucun tirage, aucune position validée côté client. Chaque argument de remote est vérifié (type, bornes, appartenance au joueur, distance).
- [ ] **Débit** : chaque remote a une limite (cooldown ou nombre/seconde).
- [ ] **Données** : clés texte uniquement ; nouveaux champs ajoutés à `defaultData()` ; pas de table qui grossit sans limite.
- [ ] **Joueur qui part** : rien ne reste en mémoire (tables indexées par `player` nettoyées dans `Release`).
- [ ] **Textes** : tout ce que voit le joueur est en anglais, court, compréhensible à 10 ans.
- [ ] **Mobile** : zones tactiles ≥ 44 px, rien sous le joystick (bas gauche) ni sous les boutons Roblox (haut gauche).
- [ ] **Config** : aucun nombre d'équilibrage en dur dans le code.
- [ ] **Lisibilité du code** : fonctions courtes, noms clairs, pas de code mort laissé derrière.
- [ ] **Perf** : pas de boucle serrée par objet côté serveur ; un seul `Heartbeat`/boucle par service ; nombre de parts raisonnable.

---

## 4. Grille d'auto-évaluation (étape F)

Note de 1 à 5 sur chaque ligne, avec une phrase de justification et une preuve (test, capture).

| Critère | 5 = … |
|---|---|
| **Ça marche** | Tous les tests de la phase passent, aucune erreur dans la console. |
| **Incassable** | Les tentatives d'exploit de la phase échouent proprement côté serveur. |
| **Lisible à 10 ans** | Dans la mise en situation, chaque action se comprend en moins de 5 s sans lire de paragraphe. |
| **Mobile** | Tout est faisable au pouce sur un écran 812×375 (paysage téléphone). |
| **Joli** | Conforme au style v2 (couleurs, contours, animations) ; comparé côte à côte avec la capture précédente. |
| **Fidèle à la vision** | Correspond à ce que l'auteur a demandé ; rien d'inventé sans validation. |

Règle : **une seule note < 4 → on corrige avant de demander la validation.** Si une note reste < 4 parce qu'il manque une décision, le dire clairement à l'auteur.

---

## 5. Outillage de test (créé en phase 0, enrichi à chaque phase)

- **`StudioDebug`** (Studio uniquement, `ServerStorage.StudioDebug:Invoke(cmd, value)`) : commandes existantes (`money`, `research`, `permits`, `skipTutorial`, `box`, `state`) + nouvelles commandes ajoutées au fil des phases : `tokens`, `teleport` (`"dig"`/`"museum"`/`"shops"`), `fastTime` (accélère l'accumulation ×60), `place` (pose un objet à une position), `reset` (données neuves), `selftest` (lance la batterie de tests serveur et renvoie un rapport texte).
- **`selftest`** : une suite de vérifications serveur (invariants) qui grandit à chaque phase. Exemples : argent jamais négatif ; toutes les clés de `data` sauvegardées sont des chaînes ; chaque objet posé existe dans `artifacts` ; aucun objet posé hors du terrain ; les jetons n'augmentent pas plus vite que 1/60 s.
- **Tests d'exploit** : depuis un script client temporaire (supprimé après) ou `execute_luau` côté client si disponible, appeler chaque remote avec : mauvais types, `nil`, nombres énormes, ids d'un autre joueur, positions hors terrain, 50 appels en 1 s. Résultat attendu : refus propre, aucune erreur serveur, aucun gain.
- **Captures** : `screen_capture` avant/après pour chaque écran touché, rangées dans `docs/captures/phaseN/`. Pour les animations : `video_capture` courte.
- **Persona de mise en situation** : « **Leo, 10 ans, sur téléphone, ne lit pas l'anglais très bien, joue 15 minutes.** » + « **Sam, 14 ans, joueur régulier, revient le lendemain.** » Chaque scénario dit ce que le persona fait et ce qu'il doit comprendre seul.

---

## 6. Les phases

Ordre choisi pour que chaque phase s'appuie sur la précédente. Durée indicative en sessions de travail.

**Points d'attention entre phases** (trouvés à la relecture du script, à ne pas oublier) :
- **Tutoriel** : l'actuel (`data.tutorial` 0→5, réparti entre DigService, MuseumService, ProgressionService, BoxService) s'appuie sur les socles et l'ancienne fouille. Il sera cassé entre les phases 3 et 10. Pendant ce temps, tester avec `skipTutorial` et prévenir l'auteur ; il est réécrit en phase 10.
- **Nœud « Keeper »** (pose auto des objets sur les socles libres) : à adapter au placement libre en phase 4 (il utilisera « Place best items »).
- **Nœud « Workers »** et gamepass `vipWorker` : à adapter ou remplacer en phase 7 (foreuses).
- **Renaissance** (`doPrestige`) : vide aujourd'hui `displayed` et `pedestals` ; à mettre à jour en phase 4 (`placed`) et en phase 8 (jetons conservés ou non ? à demander).
- **Toutes les sources de box** (fouille, récompense du jour, Box Shop, foreuses) doivent aboutir au même stock puis au dépôt guidé de la phase 6.
- **Jetons dans le HUD** : la pastille est créée en phase 2 mais reste cachée jusqu'à la phase 8.
- **Remotes** : chaque remote ajouté ou supprimé est aussi ajouté/supprimé dans `tools/BuildMap.luau` et dans le tableau de `CLAUDE.md`.

### Phase 0 — Préparation et filet de sécurité (½ session)

**But :** pouvoir revenir en arrière et mesurer l'avant/après.

À valider avant :
- ~~git~~ → décidé : oui, un commit par étape validée.
- Repartir sur un **nouveau DataStore** `FouillesMusee_v2` (le jeu n'est pas publié, aucune vraie sauvegarde à migrer) ?

Étapes :
1. (si OK) `git init`, `.gitignore` (fichiers `.rbxl` d'auto-récupération), premier commit « état v1 ».
2. Vérifier la connexion Studio (`get_studio_state`) ; resynchroniser tout `src/` dans Studio ; lancer Play ; aucune erreur console.
3. Captures « avant » : HUD, chaque menu, plot, fouille, roulette → `docs/captures/phase0/`.
4. Ajouter à `StudioDebug` : `reset`, `teleport`, `selftest` (premiers invariants v1).
5. Créer `docs/JOURNAL_V2.md`.

Tests : `selftest` passe sur une partie neuve et sur une partie avancée (`money`, `box`, `skipTutorial`).
Validation : l'auteur voit les captures « avant » et le journal créé.

---

### Phase 1 — Le jeu passe en anglais (1 session)

**But :** tous les textes joueur en anglais, avant d'écrire du nouveau code.

À valider avant :
- **Nouveau nom du jeu** en anglais (propositions à faire : 3 à 5 noms courts, originaux, faciles à chercher).
- Noms anglais des **régions** et des **25 artefacts** : Claude propose une liste, l'auteur corrige.
- Format des nombres : `1.23K`, `4.5M`, `2B`, `1T` (point décimal, suffixes anglais).

Étapes :
1. `Config` : raretés (Common/Rare/Epic/Legendary), box, régions, artefacts, nœuds, gamepasses, `Config.Format` anglais.
2. Services serveur : notifications, panneaux du monde (« X's Museum », « Floor 2 »), leaderstats (`Money`, `Floors`).
3. Client : HUD, tutoriel, menus, fouille, roulette, cartes.
4. `tools/BuildMap.luau` : panneaux du décor.

Relecture : `grep` des caractères accentués et des mots français dans les chaînes de `src/` et `tools/` → **0 restant** dans le texte joueur (les commentaires de code peuvent rester en français).
Tests : `selftest` ; ouvrir chaque menu en Play et vérifier qu'aucun texte n'est coupé (l'anglais est parfois plus long/court).
Mise en situation : Leo fait sa première fouille et ouvre sa première box ; noter chaque texte qui le ferait hésiter.
Validation : tableau « ancien texte → nouveau texte » des 30 textes les plus visibles + captures.

---

### Phase 2 — Nouveau style d'interface (1 à 2 sessions)

**But :** le look v2 dans `UIKit`, appliqué partout d'un coup.

À valider avant :
- **Planche de style** : Claude construit dans Studio un écran témoin (un panneau, 4 boutons par rôle, HUD, une carte d'objet) et envoie la capture. **L'auteur valide la planche avant qu'elle soit appliquée partout.**
- Police : garder FredokaOne pour tout, ou une seconde police pour les gros titres ?

Étapes :
1. `UIKit` : palette claire (fond de panneau blanc cassé + motif léger), bandeau titre en dégradé, bouton fermer rouge carré, boutons par rôle, contour noir épais sur les textes, tailles de nombres XXL.
2. **HUD bas gauche** empilé : bonus amis (`+0%`), jetons (violet), argent (vert, très gros). Bulle d'aide au tap (« +1 Play Token every 60 seconds! »).
3. **Barre de téléportation** en haut au centre : Dig (orange), My Museum (cyan), Shops (jaune). (Les destinations seront branchées en phase 3 ; d'ici là, elles pointent vers les zones actuelles.)
4. Menus à droite repeints ; cartes d'objets illustrées (fond rayonnant à la couleur de la rareté).

Tests : chaque menu s'ouvre/se ferme ; rien ne déborde à 812×375, 1366×768, 1920×1080 ; zones tactiles ≥ 44 px.
Mise en situation : Leo cherche « où est mon argent ? », « comment je vais à la fouille ? » ; mesurer s'il trouve en < 5 s.
Validation : captures avant/après de chaque écran, côte à côte.

---

### Phase 3 — La nouvelle ville (2 sessions)

**But :** `tools/BuildMap.luau` reconstruit la carte v2.

À valider avant :
- **Dimensions** proposées : place ≈ 160 studs de diamètre ; tapis roulant ≈ 12 studs de large, vitesse ≈ 20 studs/s (tour ≈ 30 s) ; terrain d'un joueur ≈ 100 × 110 studs (musée + arrière-boutique). À confirmer après la première passe « boîtes grises ».
- Sens du tapis : un seul sens (horaire) ou deux anneaux opposés ?
- Thème du décor de la place (plage, jungle, ville ?) et matériau à picots.

Étapes :
1. **Passe « boîtes grises »** : formes simples aux bonnes tailles, sans décor. Capture vue de dessus + vue joueur. → **validation intermédiaire de l'auteur.**
2. Place centrale : zone de fouille au centre (un point de fouille par région débloquée), 3 stands à auvent rayé (Box Shop violet, Sell cyan, Upgrades vert) avec enseignes et effets (billets / jetons qui volent).
3. Tapis roulant en anneau : segments avec vitesse tangentielle + texture de chevrons animée ; allées vers chaque musée.
4. 6 terrains : bâtiment de musée à grandes baies vitrées (structure seulement, l'intérieur vient en phase 4), arrière-boutique avec zone de dépôt + emplacements de foreuses.
5. Points d'arrivée pour la barre de téléportation (`Map.Teleports.Dig/Shops`, `Plot.Teleport`).
6. Décor : couleurs saturées, picots, arbres cartoon, éclairage lumineux.
7. Supprimer les anciens carrés de fouille par terrain ; `DigService` démarre la fouille depuis le centre.
8. **Un seul bouton « Dig » à la fois** (playtest phase 2 : Leo hésitait entre le « Dig » de la barre et le gros DIG) : le gros bouton DIG n'apparaît que dans la zone de fouille ; le « Dig » de la barre sert à y aller.

Tests : faire un tour complet du tapis (temps mesuré, personne ne tombe, on peut monter/descendre partout) ; la téléportation arrive au bon endroit pour les 6 terrains ; on ne reste coincé nulle part (`character_navigation` vers 20 points) ; nombre de parts et FPS notés avant/après.
Mise en situation : Leo arrive, prend le tapis, visite un autre musée, revient au sien par la barre de téléportation.
Validation : captures vue de dessus, depuis la place, depuis le tapis, devant un musée ; vidéo d'un tour de tapis.

---

### Phase 4 — Le musée : placement libre, vitres, étages, ascenseur (2 à 3 sessions)

**But :** sol vide au départ, le joueur pose ses objets où il veut.

À valider avant :
- **Grille** : pas de 4 studs ? Rotation par quarts de tour (bouton « Rotate ») ?
- **Limite** d'objets par étage, et comment on gagne de la place : acheter des étages ? les débloquer par la renaissance (comme aujourd'hui) ? via le shop Upgrades ?
- **À quoi ressemble un objet posé** : chaque artefact sur sa propre « machine »/vitrine (socle + modèle 3D) ? Les modèles 3D sont-ils faits en blocs simples (rapide) ou générés (`generate_mesh`, plus joli mais plus long à valider) ?
- ~~Visiteurs PNJ~~ → décidé : supprimés. Proposer à l'auteur les nœuds qui remplacent « Affiches », « Guide sympa », « Pub à la radio ».

Étapes :
1. Données : `displayed` remplacé par `placed["<uid>"] = { id, floor, x, z, rot }` (clés texte). Nouveau remote `PlaceItem(id, floor, x, z, rot)`, `MoveItem(uid, …)`, `StoreItem(uid)`.
2. Serveur : validation (objet possédé et non posé, case dans le terrain et l'étage, pas de chevauchement, étage débloqué, cooldown).
3. Client : mode placement mobile — tap sur un objet de l'inventaire → fantôme vert qui suit le doigt/la souris sur la grille, rouge si interdit, boutons **Place / Rotate / Cancel** à droite. Aucun glisser-déposer obligatoire.
4. Bouton **« Place best items »** (pose automatiquement les meilleurs objets dans les cases libres).
5. Bâtiment : baies vitrées à chaque étage, panneau « X's Museum ».
6. **Ascenseur** : cabine/plateforme à l'entrée ; menu **Floors** : liste des étages avec mini-icônes ×nombre, bouton Teleport par étage.
7. Supprimer l'ancien système de socles P1..P10 (`BuyPedestal`, `Pedestals`) et tout le code mort.

Tests (exploits inclus) : poser hors terrain, sur un autre objet, sur le terrain d'un autre joueur, un objet non possédé, deux fois le même objet, 50 poses/s ; quitter pendant le mode placement ; étage non débloqué. `selftest` : aucun objet posé invalide après 200 poses aléatoires.
Mise en situation : Leo pose 3 objets au pouce, en tourne un, monte à l'étage 2 par l'ascenseur, utilise « Place best items ».
Validation : vidéo du placement sur écran téléphone + captures du musée vu de dehors à travers les vitres.

---

### Phase 5 — L'argent s'accumule sur chaque objet (1 à 2 sessions)

**But :** remplacer le versement automatique par la récolte en s'approchant.

À valider avant :
- **Plafond** d'accumulation par objet (proposition : 2 h de revenus).
- **Hors ligne** : l'argent continue de s'accumuler sur les objets jusqu'au plafond (proposition) ou rien ?
- **Rayon** de récolte (proposition : 6 studs).
- Bonus de valeur : on garde niveau, raretés, collections, renaissance comme multiplicateurs ? (proposition : oui)

Étapes :
1. Serveur : pour chaque objet posé, `stored` calculé à partir de l'heure de dernière récolte × $/s × multiplicateurs, plafonné. **Aucun remote de récolte** : le serveur vérifie lui-même toutes les 0,25 s la distance des personnages aux objets de leur terrain.
2. Panneau au-dessus de chaque objet : nom, $/s, **montant accumulé** (mis à jour côté client à partir de l'heure de départ envoyée par le serveur, pour éviter de spammer le réseau).
3. Animation de récolte : rebond du socle, gerbe de billets vers le joueur, « +$1.2K » qui monte, son, saut du compteur HUD.
4. **Collect All** : bouton (aimant rouge) actif si `player:IsInGroup(GROUP_ID)` — sinon le bouton explique « Join the group to unlock! ». **Auto Collect** : gamepass (id dans `Config.Store`, 0 = « Soon ») → récolte automatique.
5. Retirer l'ancien revenu par visiteurs et l'ancien calcul hors ligne.

Tests : vitesse d'accumulation exacte (`fastTime`) ; plafond respecté ; un autre joueur ne peut pas récolter chez moi ; téléportation près d'un objet puis départ immédiat ; Collect All refusé hors groupe ; quitter/revenir → montant cohérent.
Mise en situation : Leo comprend seul qu'il faut marcher vers l'objet pour ramasser (sinon : ajouter un indice visuel).
Validation : vidéo de la récolte + chiffres du test d'accumulation.

---

### Phase 6 — Box : dépôt guidé et nouvelle roulette (1 à 2 sessions)

**But :** ouvrir une box devient un moment simple et spectaculaire.

À valider avant :
- **D'où viennent les box et comment arrivent-elles au dépôt** : le joueur les porte (outil dans la main) depuis la fouille jusqu'à son arrière-boutique ? ou elles y apparaissent directement et on va juste les ouvrir ?
- Faut-il un **temps d'attente** avant ouverture (« Ready! ») ou ouverture immédiate ?
- Nombre d'emplacements de dépôt (proposition : 3, plus avec le shop Upgrades).

Étapes :
1. Emplacements de dépôt en hologramme dans l'arrière-boutique + **chevrons animés au sol** du joueur vers l'emplacement libre.
2. Dépôt → box posée physiquement, panneau « Ready! Open it! » ; tap → **la roue se lance directement**, sans écran intermédiaire (décision de l'auteur, 2026-11-30).
3. **Contenu et taux de chaque box consultables dans l'Index** (onglet Boxes, phase 9) — c'est là que le garde-fou « taux affichés » est tenu. Tant que cet onglet n'existe pas, garder les taux visibles quelque part (menu actuel des box).
4. **Roulette v2** : bande horizontale de cartes (fond = couleur de rareté, icône/vignette 3D, nom, $/s), aiguille centrale, ralentissement, bouton **Skip**. Contenu tiré dans la liste de la box (selon sa rareté). Tirage décidé par le serveur **avant** l'animation.
5. Carte de résultat : nouvel objet / doublon (niveau +1) / doublon en trop → inventaire (à revendre au stand Sell, phase 8).

Tests : ouvrir 100 box (`box` + boucle) → distribution conforme aux poids (écart affiché) ; pity respecté ; spam d'ouverture ; départ pendant la roulette (l'objet est quand même donné) ; Skip.
Mise en situation : Leo ramène sa première box en suivant les flèches et l'ouvre sans aide.
Validation : vidéo dépôt → roulette → résultat.

---

### Phase 7 — Les foreuses (1 session)

**But :** des machines visibles qui creusent pour le joueur (remplacent les « ouvriers » invisibles).

À valider avant :
- ~~Ce que produit une foreuse~~ → décidé : des box qui arrivent au dépôt.
- Combien de foreuses, comment on en obtient (argent ? Upgrades ?), niveau max.

Étapes :
1. Modèle de foreuse animé (rotation, particules de terre) dans l'arrière-boutique.
2. Écran sur la machine : `Drill Lv. 7`, production, prix, bouton **Upgrade** (vert).
3. Serveur : production selon le niveau (Config), validation achat/amélioration.
4. Retirer `BuyWorker` et les ouvriers de la fouille (ou les garder si l'auteur le décide).

Tests : production exacte sur 10 min accélérées ; achat sans argent ; spam Upgrade ; plafond de box stockées.
Mise en situation : Sam revient après une pause et trouve ce que ses foreuses ont produit.
Validation : capture de l'arrière-boutique + vidéo d'une amélioration.

---

### Phase 8 — Jetons et stands (1 à 2 sessions)

**But :** la deuxième monnaie et les 3 stands de la place.

À valider avant :
- ~~Nombre de monnaies~~ → décidé : 3 (argent, jetons, recherche) ; les nœuds en permis passent en jetons.
- **Prix en jetons** des box (proposition : Basic 10, Rare 30, Epic 90, Legendary 240 — soit 10 min à 4 h de jeu).
- **Sell** : on revend seulement les doublons en trop (proposition) ou n'importe quel objet de l'inventaire ?
- **Upgrades** : liste des améliorations de base (proposition : +1 emplacement de dépôt, vitesse du tapis… à définir avec l'auteur) et en quoi elles diffèrent de l'arbre de compétences.

Étapes :
1. Serveur : +1 jeton / 60 s de présence (pas en arrière-plan inactif > 20 min ? à décider), sauvegardé.
2. Stands : approche → le menu du stand s'ouvre (et un bouton à droite pour le rouvrir).
3. **Box Shop** (jetons → box, avec taux affichés), **Sell** (liste des doublons, prix, « Sell all duplicates »), **Upgrades**.
4. Conversion des monnaies selon la décision.

Tests : jetons exacts sur 10 min accélérées ; achat sans assez de jetons ; vente d'un objet posé ou non possédé ; prix négatifs/énormes ; spam.
Mise en situation : Leo a 12 jetons, va acheter une box, revend 2 doublons.
Validation : captures des 3 stands et de leurs menus.

---

### Phase 9 — Rétention (2 sessions)

**But :** les boucles qui donnent envie de revenir.

À valider avant (une question par élément, l'auteur peut en refuser) :
- **Index** (onglet) : silhouettes noires, onglets Boxes / Items / Variants, paliers « Discover 10 more items → ×1.05 money ». L'onglet **Boxes** montre, pour chaque box, les objets qu'elle peut donner et leurs taux (remplace tout écran d'aperçu avant ouverture).
- **Calendrier 7 jours** : récompenses de chaque jour (jour 7 = gros objet mystère) — **sans bouton payant « tout débloquer »**.
- **Cadeaux de temps de jeu** : « Play 15 min » → 3 récompenses — **sans bouton payant « débloquer maintenant »**.
- **Demande de favori** : une seule fois, à la fin du tutoriel ou au premier légendaire.
- **Bonus amis** : +X % par ami sur le serveur.
- **Écran Renaissance** refait (ce qu'on débloque en icônes, exigence, « only your money resets »).
- **Variantes / mutations** d'objets (doré, diamant…) : maintenant ou plus tard ?

Étapes : une sous-étape par élément validé, chacune avec ses tests (dates simulées pour le calendrier : `StudioDebug` `setTime`).
Validation : captures de chaque écran.

---

### Phase 10 — Onboarding v2 et mesure (1 à 2 sessions)

**But :** un nouveau joueur comprend tout seul, étape par étape. Et une fois le jeu publié, on voit
où les nouveaux joueurs décrochent, d'où vient l'argent et où il part.

À valider avant :
- La liste des étapes (proposition) :
  1. Go to the dig site (bouton Dig de la barre en surbrillance)
  2. Dig your first treasure
  3. Bring your box to your museum (flèches)
  4. Open your box
  5. Place your item (fantôme + flèches)
  6. Collect your money (s'approcher)
  7. Buy your first skill
- **Plan de mesure** (décidé le 2026-11-30 : tout le module de stats se fait dans cette phase,
  rien avant). Liste des funnels (10 au maximum) et des événements. Proposition :
  - funnel d'onboarding : « Joined » puis les 7 étapes ci-dessus ;
  - funnels répétables : ouverture de box, achat au Box Shop, achat d'un nœud ;
  - économie : chaque gain et chaque dépense d'argent, de jetons et de recherche, avec son
    origine (récolte, hors ligne, récompense du jour, vente, nœuds, étages, box) ;
  - événements personnalisés : gains hors ligne récupérés, collection complétée, renaissance,
    premier légendaire, récompense du jour (jour de la série).

Étapes :
1. Bandeau géant « Step 3/7 », assombrissement de l'écran sauf la cible + main animée, chevrons au sol, une seule consigne à la fois ; réécriture des états `tutorial` côté serveur.
2. **Module `Stats`** (`src/ServerScriptService/Services/Stats.luau`, chargé par `Main` comme les
   autres services) : seul endroit qui appelle l'`AnalyticsService` de Roblox (funnel
   d'onboarding, funnels répétables, économie, événements personnalisés ; signatures exactes à
   vérifier dans la doc Roblox). Une liste unique des événements et des numéros d'étape. Envois
   côté serveur uniquement, au moment où le serveur valide l'action, protégés (une erreur d'envoi
   ne gêne jamais le joueur), sans aucune info personnelle.
3. Brancher les envois dans tous les services concernés (fouille, box, musée, progression, stands).
4. En Studio, Roblox refuse les envois : le module les garde dans un journal. `StudioDebug` :
   nouvelle commande `stats` (derniers événements) ; `selftest` vérifie que les étapes de
   l'onboarding partent dans l'ordre et une seule fois.

Tests : tutoriel complet ; quitter à chaque étape et revenir (on reprend au bon endroit) ; `skipTutorial`. `stats` après un tutoriel complet : 8 étapes, dans l'ordre, une fois chacune ; partie de 10 min : chaque gain et chaque dépense apparaît avec la bonne monnaie et la bonne origine ; envoi en erreur simulé → le jeu continue normalement.
Mise en situation : **Leo, de zéro, sans aucune aide**, chronométré. Objectif : étapes 1 à 7 en moins de 4 minutes. Noter chaque hésitation > 5 s.
Validation : vidéo complète du tutoriel.

---

### Phase 11 — Recette finale (1 session)

1. Partie neuve complète 15 min (Leo) + retour le lendemain (Sam, `setTime`).
2. Test à 2-3 joueurs (Studio : serveur local + plusieurs clients) : plots, tapis, visites, récolte chez les autres impossible, likes.
3. Perf : parts, FPS, mémoire serveur après 30 min ; réseau (nombre d'envois `State`/s).
4. `selftest` complet + tous les tests d'exploit de toutes les phases rejoués.
5. Relecture finale de tout `src/` (grille §3), suppression du code mort.
6. Mettre à jour `CLAUDE.md` (nouvelle architecture, nouveaux remotes, nouvelles commandes de test) et le doc de design.
7. Liste de ce qui reste avant publication : gamepasses (ids), groupe Roblox (id), icône et miniatures, musique, test sur vrai téléphone, sauvegarde testée après publication, et vérifier dans le Creator Hub que les graphiques des stats (Funnels, Economy, Custom events) se remplissent.

Validation finale de l'auteur.

---

## 7. Questions déjà ouvertes (à reprendre dans la phase indiquée)

**Déjà décidé (2026-11-30)** :
- **git** : oui, un dépôt local, un commit par étape validée.
- **Monnaies** : 3 — argent, jetons, points de recherche. Les nœuds payés en permis passent en jetons ; `permits` disparaît (phase 8, mais le HUD de la phase 2 n'affiche déjà plus les permis).
- **Visiteurs PNJ** : **supprimés** (phase 4 ou 5). Conséquences : retirer `ServeVisitor`, les bulles d'envie, le boost visiteurs, et **remplacer les nœuds « Affiches », « Guide sympa », « Pub à la radio »** de la branche Musée par des nœuds utiles au nouveau système (ex. +plafond d'accumulation, +rayon de récolte, +valeur) — liste à proposer à l'auteur. Les likes entre joueurs restent.
- **Foreuses** : produisent des **box qui arrivent au dépôt**, plus nombreuses et plus rares avec le niveau.

| # | Question | Phase |
|---|---|---|
| 1 | Nouveau DataStore `FouillesMusee_v2` ? | 0 |
| 2 | Nom anglais du jeu, des régions, des artefacts | 1 |
| 5 | Grille, rotation, limite d'objets, gain d'étages | 4 |
| 6 | Modèles 3D des objets : blocs simples ou générés ? | 4 |
| 7 | Plafond et hors ligne de l'accumulation | 5 |
| 8 | Box : portées à la main ou apparition directe au dépôt ? Attente avant ouverture ? | 6 |
| 9 | Nombre de foreuses, coût, niveau max, rythme de production | 7 |
| 10 | Prix en jetons, règles de Sell, liste des Upgrades | 8 |
| 11 | Id du groupe Roblox, prix du gamepass Auto Collect | 5 (peut rester « Soon ») |
| 12 | Éléments de rétention retenus, variantes maintenant ou plus tard | 9 |
| 13 | Liste des funnels et des événements de stats | 10 |
