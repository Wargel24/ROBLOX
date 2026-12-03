"""Fonds des grandes cartes du menu « Where do you dig? » : une image verticale 2:3 par monde
(out/world_<id>.png, 682 x 1024 : la taille max d'une image Roblox).

Deux façons (prompts dans PROMPTS.md) :
  - une planche 3 x 3 (mondes 1 à 9, de gauche à droite puis de haut en bas) :
        python -I make_world_cards.py src/planche.png
  - une image par monde :
        python -I make_world_cards.py 1=src/beach.png 2=src/forest.png ...
Chaque case est rognée de quelques % sur les bords (traits blancs entre les cases), puis recadrée au centre
en 2:3. Lancer depuis assets/textures/world_cards.
"""
import os
import sys
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
W, H = 682, 1024
TRIM = 0.025  # bord rogné de chaque case de la planche (gouttières)


def to_card(img):
    """Recadre au centre en 2:3 puis met à 682 x 1024."""
    img = img.convert("RGB")
    w, h = img.size
    if w / h > W / H:  # trop large : on coupe à gauche et à droite
        nw = round(h * W / H)
        img = img.crop(((w - nw) // 2, 0, (w - nw) // 2 + nw, h))
    else:  # trop haute : on coupe en haut et en bas
        nh = round(w * H / W)
        img = img.crop((0, (h - nh) // 2, w, (h - nh) // 2 + nh))
    return img.resize((W, H), Image.LANCZOS)


def split_sheet(path):
    sheet = Image.open(path)
    sw, sh = sheet.size
    cw, ch = sw / 3, sh / 3
    cards = {}
    for i in range(9):
        col, row = i % 3, i // 3
        x0, y0 = col * cw + cw * TRIM, row * ch + ch * TRIM
        x1, y1 = (col + 1) * cw - cw * TRIM, (row + 1) * ch - ch * TRIM
        cards[i + 1] = sheet.crop((round(x0), round(y0), round(x1), round(y1)))
    return cards


def main(args):
    if not args:
        print(__doc__)
        return 1
    sheet = len(args) == 1 and "=" not in args[0]
    if sheet:
        cards = split_sheet(args[0])
    else:
        cards = {}
        for a in args:
            wid, path = a.split("=", 1)
            cards[int(wid)] = Image.open(path)
    os.makedirs(os.path.join(HERE, "out"), exist_ok=True)
    for wid, img in sorted(cards.items()):
        out = os.path.join(HERE, "out", f"world_{wid}.png")
        to_card(img).save(out)
        print("world_%d.png (%d x %d) <- %s" % (wid, img.width, img.height, "planche" if sheet else "image"))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
