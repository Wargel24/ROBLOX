# Évaluation — Dig It! Treasure Museum — 2026-11-30

**Mode :** jeu en construction (refonte v2, phase 3 + économie « incrémental »), pas encore publié
**Preuves :** code lu (`src/`, commit `72c0f27`), `JOURNAL_V2.md`, playtest phase 2, simulation d'économie du journal,
partie neuve jouée dans Studio du début du tutoriel à une fouille libre (~20 actions, captures dans
`docs/captures/evaluation-2026-11-30/`), `selftest` PASS, console sans erreur du jeu.
**Note : 53/100 — Pas encore** (première évaluation, pas de comparaison possible)

## En trois lignes
- **Ce qui marche** : le début est rapide (on creuse avant 10 s), la roue est réussie, le tutoriel suit la vraie boucle, le serveur est solide et testé.
- **Ce qui fuit** : la sauvegarde peut **effacer une partie** (voir drapeaux rouges), les objets du musée sont **presque invisibles** (vraie taille), il n'y a ni icône ni miniature, et rien ne rend le jeu meilleur à plusieurs.
- **À faire d'abord** : sécuriser la sauvegarde, rendre les objets visibles et dignes d'un musée, enlever les 3 frictions du tutoriel.

## Parcours du joueur
| Marche | Signal | Note /5 | Ce qui fuit |
|---|---|---|---|
| Clic | taux de clic | 2 (estimé) | Pas d'icône ni de miniature ; expérience Roblox encore nommée « Expérience sans titre » ; les objets minuscules empêchent une miniature « musée rempli de trésors » |
| Première minute | first play bounce | 3,5 | Fouille à ~8 s ✅, box à ~10 s ✅, mais 14 s de marche sans action, étape « box » qui ne dit pas de toucher la barre, pose refusée sans signe clair, objet invisible une fois posé |
| Séance | temps de jeu | 3 | Boucle complète et récompensée ; peu de tension (chrono de 20 s), choix du monde à chaque fouille, beaucoup d'allers-retours, la fierté du musée ne se voit pas |
| Retour | J1 / J7 / J28 | 2,5 | Hors ligne 4 h à 50 %, box du jour sur 7 jours, ~10 h de progression simulée… mais sauvegarde fragile, mondes 4-5 incomplets, aucun rendez-vous |
| Amis | co-play | 1,5 | Musées des autres visibles, likes, 3 classements ; pas de bonus amis (bouton supprimé), aucune action commune |
| Achat | jours d'achat | 2 | 3 gamepasses permanents, tous à « Soon » ; aucun achat renouvelable prévu ; 5 modèles en licence non commerciale |

## Notes par axe
| Axe | Note /5 | Points | Preuve |
|---|---|---|---|
| A. Idée & public | 3 | 6/10 | Raison de jouer prouvée (déterrer → collectionner → base qui rapporte $/s → renaissance : Dig and Clean, jeux « base + tapis + raretés » du moment). Twist à nous : la fouille 2D en couches + un musée de consoles parodiques. Mais le thème « vieilles consoles et téléphones » parle plus aux ados/adultes nostalgiques qu'aux 9-12 ans, et la tension est faible (guide §4 : « pour un jeu de fouille, la tension est la brique la plus facile à renforcer ») |
| B. Le clic | 2 | 6/15 | *Estimé.* Rien de prêt (icône, miniatures 16:9, description). Titre clair et cherchable. Montrabilité affaiblie : 30 objets sur 32 font moins de 0,5 m, soit moins de 2 studs à côté d'un personnage de ~5 studs (`Config.luau`, `size` + `studsPerMeter = 4`) |
| C. Première minute | 3,5 | 14/20 | Capture 01 : une seule consigne, le bac en face ✅. Box à ~10 s ✅. Capture 02 : le gros DIG reste au centre alors que la consigne dit d'aller au dépôt. Capture 03 : « Put your box on the blue zone! » mais rien en main, il faut deviner de toucher la case 1. Capture 05 : pose refusée deux fois (centre réservé), le fantôme blanc ne devient pas rouge de façon visible. Capture 06 : objet posé quasi invisible. Nouveau but (Research) avant 3 min ✅ |
| D. Boucle & temps de jeu | 3 | 9/15 | Boucle fouille → box → minuteur → roue → pose → revenu → amélioration ✅, son + effet sur chaque action (`UIKit.sound`). Roue lisible et attrayante (capture 04). Mais : fenêtre « Where do you dig? » à chaque fouille (capture 08), fouille libre de 13 cases sans box entière (fréquent sans recherche), peu d'enjeu, ~220 studs entre le bac et le dépôt. Plafonds : simulation ~10 h, mais monde 4 : 5 objets sur 12 prévus, monde 5 : 2 sur 8 |
| E. Raisons de revenir | 2,5 | 10/20 | Sauvegarde + autosave 60 s, mais non fiable (drapeau rouge). Hors ligne 4 h à 50 % (`ProgressionService.luau:320`), box du jour qui monte jusqu'à Legendary (`Config.DailyBoxes`), collections, prestige. Rien qui « pousse » pendant l'absence au-delà de l'argent ; pas de rendez-vous (réassort, événement) ; pas de plan de mises à jour |
| F. Jeu entre amis | 1,5 | 3/10 | Musées des autres sur la place, likes, classements (`LeaderboardService`). Bouton Friends retiré, pas de bonus amis, pas de coopération ni de rivalité directe |
| G. Monétisation saine | 2 | 2/5 | Garde-fous respectés (taux affichés en tenant une box, box gagnées en jouant). 3 gamepasses permanents (`Config.luau:146-148`, `gamepassId = 0`), aucun produit renouvelable. Licences CC-BY-NC sur 5 modèles (r1_bois, r1_media, r1_monolithe, r3_notch, r3_tour) : à remplacer avant toute vente |
| H. Qualité & mobile | 3 | 3/5 | 0 erreur du jeu, `selftest` PASS (13 groupes), exploits testés à chaque lot. Retour du fantôme peu lisible sur sol blanc, toast « Day 1: a free Basic Box! » sombre sur le décor (capture 07). **HUD réel jamais testé sur téléphone** (reporté depuis la phase 2) |
| **Total** | | **53/100** | |

## Drapeaux rouges
1. **La sauvegarde peut effacer ou bloquer des parties** (`DataService.luau`) :
   - Si la lecture échoue 3 fois (panne Roblox, surcharge), le joueur reçoit une partie **neuve** (ligne 153), que l'autosave écrit ensuite **par-dessus sa vraie sauvegarde** 60 s plus tard (`SetAsync`, ligne 177).
   - Si le message d'erreur contient « API », ce qui est le cas des pannes habituelles (« 502: API Services rejected request »), `store = nil` (ligne 143) **coupe la sauvegarde pour tout le serveur** jusqu'à sa fermeture, sans rien dire aux joueurs.
   - Pas de verrou de session : un joueur qui change vite de serveur peut voir l'ancienne partie écraser la nouvelle.
   - Effet : un enfant qui perd ses objets ne revient pas. C'est le seul point qui peut annuler tout le reste ; il passe avant toutes les autres corrections.
2. (Avant publication) **Licences non commerciales** sur 5 modèles : vendre des gamepasses avec ces objets dans le jeu enfreint leur licence.

## Maillon faible
**Le clic (B, 2/5)** est la première marche sous 2,5. Mais il n'est faible que parce que rien n'est encore fait, et il dépend d'une
correction en amont : on ne peut pas faire une miniature « musée plein de trésors » tant que les trésors
font 1 stud. La vraie fuite à corriger dans le jeu, c'est donc **la récompense visible** : le joueur creuse, ouvre,
gagne… puis pose un objet qu'il ne voit pas. C'est aussi ce qui affaiblit C (le premier gain ne se « sent » pas),
D (aucune fierté de collection) et F (rien à montrer aux autres).

## Les 3 corrections à faire d'abord
1. **Sauvegarde sûre** : ne jamais sauvegarder une partie qui n'a pas pu être lue (marquer le profil « non chargé », expulser le joueur
   avec « Data didn't load, please rejoin » après 3 échecs), ne couper le DataStore que pour l'erreur « Studio » exacte, passer à
   `UpdateAsync` avec un verrou de session simple, réessayer les sauvegardes ratées.
   Signal visé : J1 / J7 (zéro perte de partie) · effort : **petit à moyen** · on saura que ça marche si `selftestBroken` simule
   une lecture ratée et vérifie qu'aucune écriture ne part, puis test publié avec deux serveurs.
2. **Objets « échelle musée »** : une taille d'affichage minimale (ex. 2,5 studs, plus grande selon la rareté) au lieu de la vraie taille stricte,
   socle coloré par rareté (le blanc disparaît sur le sol blanc), petit projecteur ou halo sur les Epic et Legendary.
   **Si** les objets posés mesurent au moins la moitié d'un personnage, **alors** le premier gain se voit et la frime devient possible
   (temps de jeu, retour J7, miniature), **parce que** 30 objets sur 32 font moins de 2 studs aujourd'hui.
   Effort : **petit** (`Config.Display`, `Config.Pedestal`, `Visuals.item`) · on saura que ça marche si, sur une capture du musée
   prise depuis l'entrée, chaque objet se reconnaît. ⚠️ Cela revient sur ta décision « vraie taille » : à toi de trancher
   (une solution intermédiaire : garder les proportions entre objets, mais tout multiplier par 3 ou 4).
3. **Trois frictions du tutoriel en moins** :
   - la box (et l'objet) passe **automatiquement en main** quand on entre dans la zone (ou dès la consigne) ;
   - le fantôme devient **vert/rouge bien visible** et dit pourquoi (« Too close to the center ») ;
   - le gros DIG se cache tant qu'une box attend d'être déposée pendant le tutoriel.

   Ensuite, la fenêtre « Where do you dig? » ne s'ouvre plus qu'une fois : DIG relance le dernier monde, et un petit bouton permet de changer.
   **Si** ces 4 hésitations disparaissent, **alors** le bounce 61-180 s baisse, **parce que** chacune m'a fait chercher ou recommencer
   pendant ce test. Effort : **petit** · on saura que ça marche si un playtest « Leo » refait le tutoriel en moins de 90 s sans hésitation > 5 s.

Juste après : **un levier « amis »** (bonus +10 % par ami sur le serveur, ou visite et like d'un musée qui donne un petit cadeau aux deux).
F est l'axe le plus bas et le moins cher à remonter une fois les trois points ci-dessus réglés.

## Les deux questions
- **Raison de jouer déjà prouvée** : déterrer → collectionner des raretés → les exposer dans sa base qui rapporte → renaissance
  (Dig and Clean pour la fouille ; les jeux « base qui produit $/s + tapis + raretés » du moment pour l'économie).
- **Ce qui n'est qu'à nous** : la fouille 2D par couches et un musée de vraies formes d'objets cultes en version parodique
  (Patatstion, TIBOX, INT ENDO…). Le twist est bon, mais **il ne se voit pas encore** tant que les objets sont minuscules.

## Non vérifié
- **Téléphone** : HUD réel, boutons Place/Rotate/Cancel au pouce, colonne en bas à gauche face au joystick. À faire avec l'émulateur de Studio.
- **Temps** reconstruits pendant un test piloté par Claude (mes clics sont plus lents qu'un joueur : la fouille libre s'est terminée
  pendant mes clics). Ce test ne remplace pas un vrai enfant.
- **Économie** : chiffres de la simulation (`tools/sim/`), pas de parties réelles longues.
- **Retour le lendemain** (hors ligne, box du jour) : lu dans le code, pas joué.
- **Multijoueur** : jamais testé à plusieurs.
