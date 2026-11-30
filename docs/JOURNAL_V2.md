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

## Phase 2 — Nouveau style d'interface (en cours, 2026-11-30)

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
