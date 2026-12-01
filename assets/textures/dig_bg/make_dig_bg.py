"""Fonds de la fouille : zoom sur le sol de chaque illustration (dossier src/), avec le décor autour
(mer, herbe, cailloux), une image 16:9 par monde (out/dig_<id>.png, 1024 x 576).
Les boîtes sont en 16:9 dans l'image source (1600 x 1000) : pas de déformation.
Lancer : python -I make_dig_bg.py   (depuis assets/textures/dig_bg)
"""
import os
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
W, H = 1024, 576

# monde -> (image source, x0, y0, largeur) ; hauteur = largeur * 9 / 16
CROPS = {
    1: ("beach.jpg", 560, 445, 980),    # Pixel Beach : sable + mer à droite
    2: ("tree.jpg", 370, 494, 900),      # Console Forest : terre au pied du grand arbre
    3: ("falls.jpg", 280, 430, 920),     # Tech Quarry : terre battue, herbe, haut de la cascade
    4: ("bamboo.jpg", 200, 325, 1200),   # Gamer Town : chemin de sable dans les bambous
    5: ("volcano.jpg", 268, 510, 680),   # Legend Volcano : terre noire, cailloux, roches
}


def main():
    os.makedirs(os.path.join(HERE, "out"), exist_ok=True)
    for wid, (name, x, y, w) in CROPS.items():
        h = round(w * 9 / 16)
        src = Image.open(os.path.join(HERE, "src", name)).convert("RGB")
        assert x + w <= src.width and y + h <= src.height, (name, x, y, w, h)
        src.crop((x, y, x + w, y + h)).resize((W, H), Image.LANCZOS).save(os.path.join(HERE, "out", f"dig_{wid}.png"))
        print("dig_%d.png <- %s (%d, %d, %d x %d)" % (wid, name, x, y, w, h))


if __name__ == "__main__":
    main()
