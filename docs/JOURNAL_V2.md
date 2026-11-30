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

### Pour la suite
- Synchroniser à la main (copier-coller via `multi_edit`) va devenir lourd à partir de la phase 1 (beaucoup de fichiers touchés). Proposer à l'auteur d'installer **Rojo** (synchronisation automatique `src/` → Studio).
- La place ouverte est un fichier d'**auto-récupération** jamais enregistré : proposer de l'enregistrer sous un vrai nom (ex. `FouillesMusee.rbxl`, ignoré par git).
