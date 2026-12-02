# Règles communes à tous les scripts du retour de jeu du 2026-12-02

À lire par chaque conversation **avant** de toucher au code. Le script de ta tâche dit ensuite quoi faire.

## Avant de commencer

1. Lis `RobloxMuseumGAME/CLAUDE.md` (où est le code, règles du projet, outil de test `StudioDebug`).
2. Lis seulement les parties utiles de `docs/JOURNAL_V2.md` (cherche les mots du script avec Grep).
3. `git status` + `git log --oneline -5` : d'autres conversations travaillent en même temps sur ce dépôt.
   **Ne touche qu'aux fichiers de ta tâche.** Si un fichier a changé sous tes pieds, relis-le avant de l'éditer.
4. Fais une liste de tâches (`update_plan`) avec les étapes du script.

## Pendant

- **Le serveur décide de tout ce qui vaut quelque chose** ; l'équilibrage seulement dans `Config.luau`.
- **Textes vus par le joueur : c'est l'auteur qui les dicte.** Si ta tâche a besoin d'un nouveau texte, propose une
  forme courte (quelques mots + icône, « montrer plutôt qu'écrire ») et **demande-lui** avant de l'écrire dans le jeu.
  Textes du jeu en anglais ; on parle à l'auteur en français. `python tools/check_texts.py` doit répondre 0.
- Sauvegarde touchée → skill `lihfolk:roblox-datastore-safety` d'abord, migration dans `DataService`
  (monter la version de sauvegarde), puis `StudioDebug saveTest`.
- Remote ajouté ou modifié → skill `lihfolk:roblox-secure-remotes` (valider chaque argument côté serveur).
- Bug dont la cause n'est pas évidente → skill `lihfolk:roblox-debugging`.
- Interface → skill `lihfolk:roblox-ui-builder` (forme), style « cartoon » du jeu (`UIKit.CARTOON`), mobile d'abord
  (boutons au pouce, menus à droite).
- Prix ou rythme → skill `roblox-economy-balancing` + simulation `tools/sim/economy_sim_v5.py` / `tune_v5.py`
  (relancer après le changement, donner les chiffres avant / après à l'auteur).
- Savoir Roblox (API, limites) → agent `lihfolk:lihfolk-lookup` plutôt que de deviner.
- Studio : **une seule place Studio pour toutes les conversations.** Avant un Play, vérifie avec
  `get_studio_state` que personne ne joue déjà ; si Rojo a raté la mise à jour, compare `#Source` à la taille du
  fichier (voir CLAUDE.md « Tester »).

## Tester

- Toujours `game.ServerStorage:SetAttribute("FreshSave", true)` avant Play si tu touches à la progression, puis
  le **retirer** après. Jamais `reset` sans FreshSave.
- `StudioDebug selftest` doit être PASS ; ajoute un test dans `StudioDebug` si ta tâche change une règle serveur.
- Vérifie à l'écran (`screen_capture`) ce que le joueur voit, en taille téléphone si c'est de l'interface
  (skill `roblox-mobile-playtest`). Console sans erreur (`get_console_output`).
- Mise en situation courte si le script le demande : skill `playtest-jeu-roblox`.

## Finir

1. Ajoute une entrée datée dans `docs/JOURNAL_V2.md` : avant / après (tableau si chiffres), tests faits ✅,
   ce qui n'est **pas** vérifié.
2. Mets à jour `CLAUDE.md` si une ligne y décrit ce que tu as changé (une ligne, pas un roman).
3. Montre le résultat à l'auteur (capture) et **attends sa validation** avant de commiter.
4. Après sa validation : un commit (message en français, seulement tes fichiers : `git add <fichiers>`, jamais
   `git add -A`), puis `git push`. Ne jamais commiter les packs d'assets (licences).
