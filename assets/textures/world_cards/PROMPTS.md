# Fonds des cartes de mondes (Nano Banana)

Une image verticale 2:3 par monde : **une console (ou un objet tech) devant, le monde derrière**. Le haut de la carte
porte le nom du monde et le bas le bouton : la console est au milieu, le haut (ciel) et le bas (sol) restent simples.
Pas de vraie marque ni de logo (règle du jeu).

Deux façons de faire :

- **Une seule planche** (prompt A) : rapide, même style partout, mais chaque case est petite. À faire avec
  **Nano Banana Pro en 2K ou 4K** (Nano Banana simple sort ~1024 px, soit des cases de ~340 px, un peu flou).
- **Une image par monde** (prompts B) : plus net et plus fidèle. Coller le bloc « Style » au début de chaque prompt,
  format **2:3 (portrait)**. Astuce : générer d'abord le monde 1, puis joindre cette image aux suivantes avec
  « same style as this image ».

Ensuite : mettre les images dans `src/`, lancer `make_world_cards.py` (voir son en-tête), envoyer `out/world_<id>.png`
sur Roblox et mettre les ids dans `Config.Textures.worldCard`.

## A. Planche 3 × 3 (les 9 mondes en une image)

Format : **2:3 portrait**.

```
A 3x3 grid of 9 separate vertical game-menu card illustrations, all the same size, separated by thin
plain white gutters, no borders, no text anywhere. Each card shows one cartoon video-game device in the
center foreground, with its own themed world landscape behind it. Bright, saturated 3D cartoon style like
a colorful Roblox simulator game: chunky rounded shapes, soft studio lighting, glossy materials, clean
simple shapes. In every card, the top quarter is mostly open sky or simple background and the bottom
third is simple ground, so text can be placed over them. The device fills about 40% of the card height,
centered slightly above the middle. No letters, no numbers, no logos, no brand names, no watermark.

Row 1, left to right:
1. Pixel Beach: a chunky grey retro handheld console with a small green screen and a cross pad,
   half buried in golden sand, turquoise sea, a palm tree, seashells, sunny blue sky.
2. Console Forest: a white home video game console with a wired controller resting on a mossy tree
   stump, lush green forest, one giant tree, warm sunbeams through the leaves.
3. Tech Quarry: an old flip phone and a chunky beige retro desktop computer on a grey rocky quarry
   ledge, a small waterfall and gravel, bright daylight.
Row 2, left to right:
4. Gamer Town: a gaming desk setup with a tower PC glowing with rainbow lights, a curved monitor and a
   headset, standing on a cobblestone street of a colorful cartoon town at sunset.
5. Legend Volcano: a glowing orange-and-gold futuristic console on a black rock, an erupting volcano and
   rivers of lava behind, dark red sky with sparks.
6. Frozen Peaks: a classic video game console with its controller frozen inside a clear block of ice,
   snowy mountain peaks, pine trees covered in snow, green and pink aurora in the sky.
Row 3, left to right:
7. Crystal Caves: a sleek smartphone and a pair of headphones on a big glowing purple crystal, inside a
   cave full of shining purple and blue crystals.
8. Sky Islands: a retro arcade cabinet on a small floating grassy island among fluffy white clouds,
   little waterfalls falling off the island edges, pastel blue sky.
9. Golden Temple: an ultimate golden game console with a golden controller on a stone altar inside a
   golden temple, rays of light, piles of gold coins.
```

## B. Une image par monde

### Style (à coller au début de chaque prompt)

```
Vertical game-menu card illustration, 2:3 portrait. Bright, saturated 3D cartoon style like a colorful
Roblox simulator game: chunky rounded shapes, soft studio lighting, glossy materials, clean simple shapes.
One video-game device in the center foreground, filling about 40% of the image height, slightly above the
middle, with a themed world landscape behind it. The top quarter is mostly open sky or simple background
and the bottom third is simple ground, so text can be placed over them. No text, no letters, no numbers,
no logos, no brand names, no watermark, no border.
```

### 1. Pixel Beach (Retro Games)

```
Scene: a chunky grey retro handheld console with a small green screen and a cross pad, half buried in
golden sand. Behind it: a turquoise sea with gentle waves, a palm tree, seashells and a starfish on the
sand, sunny blue sky with a few round clouds.
```

### 2. Console Forest (Consoles)

```
Scene: a white home video game console with a wired controller resting on a mossy tree stump. Behind it:
a lush green forest with one giant tree, mushrooms, ferns, warm sunbeams through the leaves.
```

### 3. Tech Quarry (Phones & Computers)

```
Scene: an old flip phone and a chunky beige retro desktop computer with a boxy screen, on a grey rocky
quarry ledge. Behind it: layered grey cliffs, a small waterfall, gravel and a few green bushes, bright
daylight.
```

### 4. Gamer Town (Gaming Setup)

```
Scene: a gaming desk setup with a tower PC glowing with rainbow lights, a curved monitor and a headset,
standing outdoors on a cobblestone street. Behind it: a colorful cartoon town with small shops and
houses, string lights, warm sunset sky.
```

### 5. Legend Volcano (Legendary Tech)

```
Scene: a glowing orange-and-gold futuristic game console on a black volcanic rock. Behind it: an erupting
volcano, rivers of lava, floating sparks and embers, dark red and orange sky.
```

### 6. Frozen Peaks (Console Legends)

```
Scene: a classic video game console with its controller frozen inside a clear block of ice, with light
reflections. Behind it: snowy mountain peaks, pine trees covered in snow, green and pink aurora in a
deep blue sky.
```

### 7. Crystal Caves (Mobile & Gear)

```
Scene: a sleek smartphone and a pair of over-ear headphones resting on a big glowing purple crystal.
Behind it: a cave full of shining purple, pink and blue crystals, soft magical glow.
```

### 8. Sky Islands (Retro Relics)

```
Scene: a retro arcade cabinet standing on a small floating grassy island among fluffy white clouds.
Behind it: other little floating islands, small waterfalls falling off the island edges, pastel blue sky.
```

### 9. Golden Temple (Ultimate Tech)

```
Scene: an ultimate golden game console with a golden controller on a carved stone altar. Behind it: the
inside of a golden temple with tall pillars, rays of light from above, piles of gold coins and gems.
```
