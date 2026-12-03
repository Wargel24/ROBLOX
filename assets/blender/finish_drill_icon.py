"""Finition de l'icône de la foreuse (après drill_icon.py) : recadrée, contour sombre épais comme les
icônes du pack de l'interface, étincelles blanches autour de la mèche.
out/icons/ui_drill_raw.png -> out/icons/ui_drill.png (512 px). Lancer : python -I finish_drill_icon.py
"""
import os
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
SIZE, PAD, OUTLINE = 512, 26, 10
DARK = (32, 28, 44, 255)


def sparkle(d, cx, cy, r, color=(255, 255, 255, 255)):
    """Étoile à 4 branches (avec un contour sombre)."""
    def star(rr, col):
        w = rr * 0.28
        d.polygon([(cx, cy - rr), (cx + w, cy - w), (cx + rr, cy), (cx + w, cy + w), (cx, cy + rr), (cx - w, cy + w), (cx - rr, cy), (cx - w, cy - w)], fill=col)
    star(r + 12, DARK)
    star(r, color)


def main():
    src = Image.open(os.path.join(HERE, "out", "icons", "ui_drill_raw.png")).convert("RGBA")
    src = src.crop(src.getchannel("A").getbbox())
    side = max(src.size) + 2 * PAD
    img = Image.new("RGBA", (side, side))
    img.paste(src, ((side - src.width) // 2, (side - src.height) // 2), src)
    # Contour : la silhouette élargie, en sombre, sous l'image
    a = img.getchannel("A").point(lambda v: 255 if v > 110 else 0)
    grown = a.filter(ImageFilter.MaxFilter(OUTLINE * 2 + 1)).filter(ImageFilter.GaussianBlur(0.7))
    base = Image.new("RGBA", img.size, DARK)
    base.putalpha(grown)
    base.alpha_composite(img)
    # Étincelles dessinées en grand puis réduites (bords nets)
    big = base.resize((SIZE * 2, SIZE * 2), Image.LANCZOS)
    d = ImageDraw.Draw(big)
    for cx, cy, r in ((700, 470, 52), (800, 330, 30), (610, 640, 26)):
        sparkle(d, cx, cy, r, (255, 248, 190, 255))
    img = big.resize((SIZE, SIZE), Image.LANCZOS)
    img.save(os.path.join(HERE, "out", "icons", "ui_drill.png"))
    print("ui_drill.png", img.size)


if __name__ == "__main__":
    main()
