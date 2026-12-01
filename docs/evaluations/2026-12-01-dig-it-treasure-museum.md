# Évaluation — Dig It! Treasure Museum — 2026-12-01

**Mode :** jeu en construction (refonte v2, très avancée), pas encore ouvert au public
**Preuves :** code lu (`src/`, commit `e23974f`, toutes les remotes serveur relues), `JOURNAL_V2.md` (tests en Play du 01/12),
captures récentes (`docs/captures/recolte/`, `zone-gauche/`, `corrections-2026-12-01/`), simulation d'économie v4 du journal,
`check_texts` 0. **Pas de nouvelle partie jouée de zéro** : la place est maintenant enregistrée sur Roblox
(placeId 131388188324465) et le DataStore est actif en test, donc une partie neuve aurait effacé la vraie sauvegarde de l'auteur.
**Note : 62/100 — Prometteur** (53/100 le 30/11 : +9)

## En trois lignes
- **Ce qui marche** : la sauvegarde est devenue sûre, le musée se voit enfin (échelle musée, socles colorés), et le jeu a maintenant beaucoup de raisons de revenir (argent hors ligne posé sur les trésors, foreuses qui tournent sans le joueur, DAYPASS 7 jours, prestiges sur ~12 h).
- **Ce qui fuit** : rien n'est prêt pour le clic (pas d'icône ni de miniatures, nom de la place en français), et rien ne rend le jeu meilleur à plusieurs. Les likes peuvent même être farmés.
- **À faire d'abord** : la page du jeu, un bonus amis avec des likes réparés, puis mesurer le tutoriel avant d'ouvrir le jeu.

## Parcours du joueur
| Marche | Signal | Note /5 | Ce qui fuit |
|---|---|---|---|
| Clic | taux de clic | 2 (estimé) | Pas d'icône ni de miniature ; la place s'appelle « Creusez-le ! Collection de jeux » (français) ; le titre « DIG IT! TREASURE » en haut de l'écran est minuscule |
| Première minute | first play bounce | 4 (estimé) | Les 4 hésitations du 30/11 sont corrigées (captures). Mais le tutoriel compte maintenant 9 étapes et n'a pas été rechronométré |
| Séance | temps de jeu | 3,5 | Beaucoup de systèmes, avec des buts courts partout. Mais l'écran en montre trop d'un coup (4 pastilles « ! » / chiffre sur la capture `tresors.jpg`), et la fouille manque toujours de tension |
| Retour | J1 / J7 / J28 | 3,5 | Il manque un plan de mises à jour et d'événements. Sauvegarde jamais testée en ligne |
| Amis | co-play | 1,5 | Aucun bonus amis, aucune action commune ; likes rejouables en se reconnectant |
| Achat | jours d'achat | 2,5 | Le x2 hors ligne est un bon achat renouvelable, mais aucun ID n'est créé ; 3 gamepasses du Store n'ont aucun effet codé |

## Notes par axe
| Axe | Note /5 | Points | Preuve |
|---|---|---|---|
| A. Idée & public | 3,5 | 7/10 | Raison de jouer prouvée : déterrer → collectionner des raretés → base qui rapporte $/s → renaissance (jeux « base + tapis + raretés » et jeux de fouille du moment). Le twist se voit maintenant : 44 objets parodiques à l'échelle musée sur socles de couleur (`tresors.jpg`). Le thème « consoles et téléphones » reste plus parlant pour les ados que pour les 9-12 ans |
| B. Le clic | 2 | 6/15 | *Estimé.* Toujours ni icône, ni miniature 16:9, ni description. La place porte un nom français. Par contre la montrabilité a beaucoup monté : île colorée, montagnes mesa, trésors lisibles, file de visiteurs. Une bonne miniature est maintenant possible |
| C. Première minute | 4 | 16/20 | *Estimé, pas rechronométré.* Corrigé depuis le 30/11 : caisse prise en main automatiquement (`02_box_en_main_auto.jpg`), DIG caché tant qu'une caisse attend (`01`), fantôme rouge qui dit pourquoi (`04`), DIG direct sans fenêtre de monde (`06`), flèches au sol + projecteur du tutoriel, consignes en pictogrammes (« Do Research 🔬 » + points d'avancement, `file_et_panneau.jpg`). Risque : 9 étapes (Research, Practice, Collect, Gift, Drill…) avant d'être libre, avec de la marche entre chaque |
| D. Boucle & temps de jeu | 3,5 | 10,5/15 | Boucle complète + beaucoup de buts courts (stand Upgrades à +0,5 % par niveau, niveaux du canapé, foreuses, aimants, Crate Shop, Sell). Simulation v4 : P1 à 12 min, P3 à 7 h 40, P4 à 11 h 40. Son + effet sur les actions, pièces qui volent à la récolte. Contre : la fouille (chrono) reste la seule tension. L'écran se charge : la capture `tresors.jpg` montre 10 boutons, 4 pastilles en même temps, plus « Soon » et « ON », ce qui va contre la règle « un seul signal à la fois » |
| E. Raisons de revenir | 3,5 | 14/20 | Sauvegarde sûre (`DataService.luau` : `UpdateAsync`, verrou, partie non lue jamais écrite, `saveTest` PASS). Argent hors ligne (4 h à 50 %, `Config.luau:181`) posé sur chaque trésor, à aller chercher, avec la fenêtre « Welcome back! ». Les foreuses sortent des caisses même hors ligne (`DrillService`, stock 6). DAYPASS 7 jours jusqu'à une caisse Legendary (`Config.luau:60`). Collections, 5 mondes, 3 classements (OrderedDataStore). Il manque : un plan d'événements et de mises à jour, un but au-delà de ~12 h, et un test réel de la sauvegarde en ligne |
| F. Jeu entre amis | 1,5 | 3/10 | Comme le 30/11 : musées des autres visibles, likes, classements. Pas de bonus amis (l'icône `hud_friends` existe dans `Config.Textures`, mais rien ne l'utilise). Likes : le « déjà liké » est oublié quand le joueur part (`MuseumService.luau:625`), donc deux comptes peuvent se liker en boucle (+60 s de revenu chacun à chaque fois) |
| G. Monétisation saine | 2,5 | 2,5/5 | Avant publication. Plan en partie sain : x2 de l'argent hors ligne (renouvelable, proposé au bon moment), aimant géant (confort), garde-fous respectés (caisses gagnées en jouant, taux affichés au Crate Shop, aucun pop-up après un échec). Mais tous les IDs valent 0, et les 3 gamepasses de `Config.Store` (2x Money, Golden Shovel, VIP Worker, `Config.luau:427`) **n'ont aucun effet dans le serveur**. Le x2 peut être payé pour rien si la fenêtre est déjà fermée (`ProgressionService.luau:863`). Les taux affichés n'incluent pas la chance du joueur |
| H. Qualité & mobile | 3 | 3/5 | Aucune erreur de script dans les tests du journal, `selftest`, `selftestBroken` et `saveTest` PASS, aucune chaîne française. Mais le jeu n'a **jamais été testé sur téléphone** (reporté depuis la phase 2), ni à plusieurs joueurs. Environ 5 000 pièces de décor ajoutées. 3 défauts trouvés à la relecture du code |
| **Total** | | **62/100** | |

## Drapeaux rouges
Aucun drapeau de la grille ne s'applique tant que le jeu n'est pas public. **À régler avant de l'ouvrir** :
1. **Gamepasses sans effet** : si un ID est rempli dans `Config.Store`, des joueurs paieront pour rien. Il faut coder les effets ou retirer ces entrées.
2. **Nom de la place en français** (« Creusez-le ! Collection de jeux ») pour un jeu en anglais visant un public mondial.
3. **Pas de miniature** : sans miniature personnalisée, le jeu n'aura aucune impression sur la page d'accueil (B tomberait à 0).
4. Régler *Max Players = 6* : le serveur expulse le 7e joueur (`Main.server.luau:47`).

## Maillon faible
**Le clic (B, 2/5)**, encore. Mais ce n'est plus un problème de jeu : la correction « échelle musée » a levé le blocage du 30/11,
et le musée peut maintenant faire une miniature. C'est du travail de page à faire. Juste après vient **F (1,5/5)**, l'axe le plus bas.
Il pèse sur la rétention (on revient pour ses amis) et c'est le moins cher à remonter.

## Les 3 corrections à faire d'abord
1. **Page du jeu prête** : nom anglais (ex. « Dig It! Treasure Museum »), icône lisible à 150 px (une caisse qui s'ouvre sur un trésor doré, fond vif), 3 miniatures 16:9 (fouille qui éclate, musée plein de socles colorés avec la file de visiteurs, roue de caisse sur Legendary), description courte en anglais.
   **Si** la page montre la fouille et un musée plein, **alors** le taux de clic devient mesurable et peut se comparer, **parce que** sans miniature personnalisée Roblox ne donne aucune impression.
   Effort : **moyen** · on saura que ça marche avec le playthrough rate des premières pubs (tester 2-3 miniatures).
2. **Un vrai levier « amis »** : +10 % d'argent par ami sur le serveur (max +30 %), montré dans le HUD avec l'icône déjà prête ; likes retenus dans la sauvegarde (une fois par musée et par jour).
   **Si** jouer avec un ami rapporte plus, **alors** les jours de jeu entre amis et le J7 montent, **parce que** F est aujourd'hui à 1,5 et que le jeu n'a aucune raison d'inviter quelqu'un.
   Effort : **petit** · on saura que ça marche avec un test à 2 joueurs dans Studio (bonus visible des deux côtés, like refusé après une reconnexion) puis, une fois publié, avec les co-play days.
3. **Mesurer le début avant d'ouvrir** : module `Stats` (phase 10 du script, jamais faite) avec le funnel des 9 étapes du tutoriel, plus un playtest « Leo » chronométré sur un compte de test, avec l'émulateur téléphone de Studio.
   **Si** on sait à quelle étape les joueurs partent, **alors** on corrige le bon endroit au lieu de deviner, **parce que** le tutoriel a doublé de longueur depuis le dernier chrono et qu'on ne l'a jamais vu sur un téléphone.
   Effort : **moyen** · on saura que ça marche si `stats` montre les 9 étapes dans l'ordre et que Leo finit le tutoriel sans hésitation de plus de 5 s.

Petites corrections déjà repérées (rapides) : x2 payé pour rien, taux du Crate Shop sans la chance, gamepasses sans effet.

## Les deux questions
- **Raison de jouer déjà prouvée** : déterrer → collectionner des raretés → les exposer dans une base qui rapporte → renaissance (jeux de fouille et jeux « base + tapis + raretés »).
- **Ce qui n'est qu'à nous** : une fouille 2D par éclats et couches, et un musée d'objets cultes parodiques (Patatstion, TIBOX, INT ENDO…) que des visiteurs viennent payer. Il se voit maintenant.

## Non vérifié
- **Première minute** : pas rechronométrée depuis le 30/11 (la note C = 4 vient des corrections vérifiées une par une, pas d'une partie complète). Pour tester de zéro sans toucher la vraie sauvegarde, il faut un compte de test ou un DataStore séparé en Studio.
- **Téléphone** : HUD, invites E, menus au doigt. Jamais testés.
- **Multijoueur** : plots, likes, file d'attente à 6 joueurs ; perf avec 12 visiteurs × 6 musées.
- **Sauvegarde en ligne** : verrou testé seulement sur un faux DataStore.
- **Économie** : chiffres de la simulation v4, pas de longues parties réelles.

---

## Mise à jour du même jour, après les corrections (62 → 66/100)

Fait après l'évaluation (demande de l'auteur : « tout fais tout ») :

| Correction | Effet sur la note |
|---|---|
| **Bonus amis** : +10 % d'argent par ami sur le serveur (3 au plus), « 👥 +20% » dans le HUD (capture `docs/captures/evaluation-2026-12-01/01_bonus_amis_hud.jpg`) ; likes retenus dans la sauvegarde (un par musée et par jour) | F : 1,5 → **3** (autres joueurs visibles + bonus amis ; toujours pas d'action commune) |
| Gamepasses du Store codés (2x Money, Golden Shovel, VIP Worker) + « Owned » ; x2 hors ligne jamais payé pour rien ; taux du Crate Shop et de la caisse en main **chance comprise** | G : 2,5 → **3** (plan sain, effets prêts ; ids encore à 0) |
| Module **Stats** (funnel d'onboarding en 11 étapes, économie par origine, 7 événements) | Prépare la mesure de C, D, E une fois publié |
| **Playtest du tutoriel de zéro** (mode `FreshSave`, sans toucher la vraie sauvegarde) : 11 étapes franchies, une seule bloquante trouvée et corrigée : dans l'arrière-boutique, après l'ouverture de la caisse, le tutoriel montre « Place » mais aucune place n'est à portée et le bouton ne faisait **rien, sans aucun signe** (les bandeaux d'erreur n'affichent plus rien). Maintenant le trésor va sur la place libre la plus proche | C reste à **4**, maintenant appuyé par une partie jouée |
| Brouillons de la page (icône, 3 miniatures, nom, description) dans `docs/page/` | B reste à **2** tant que rien n'est en ligne |

Autres points vus pendant le playtest (non corrigés, à décider) :
- Étape « Claim the Gift » : le projecteur montre le bouton **GO DIG** (le cadeau est sur la place) : un enfant peut ne pas faire le lien.
- Fenêtre DAYPASS : la case du jour 1 affiche « +$1.12K » avant, puis « +$120 » une fois réclamée (le montant se recalcule).
- La première fouille libre après le tutoriel peut finir sans caisse entière (« No whole crate... ») : fin de tutoriel un peu sèche.
- Les temps du funnel (`stats`) mesurent surtout la lenteur des outils de test (5 à 10 s par action), pas un vrai joueur.

| Axe | Avant | Après |
|---|---|---|
| F. Amis | 3/10 | 6/10 |
| G. Monétisation | 2,5/5 | 3/5 |
| **Total** | **62** | **65,5 ≈ 66** |
