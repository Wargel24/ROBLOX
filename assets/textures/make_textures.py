"""Génère les textures du jeu (tenons façon briques, flèche du tapis). Usage : python make_textures.py <dossier>
Les images sont ensuite envoyées sur Roblox ; leurs ids sont dans Config.Textures."""
from PIL import Image, ImageDraw
import sys
out = sys.argv[1]
S = 4  # supersampling

def studs(size, cells, checker):
    W = size * S
    img = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    if checker:
        h = W // 2
        for (x, y) in [(h, 0), (0, h)]:
            d.rectangle([x, y, x + h - 1, y + h - 1], fill=(0, 0, 0, 22))
    c = W // cells
    m = int(c * 0.22)
    r = int(c * 0.12)
    e = max(2, int(c * 0.06))
    for i in range(cells):
        for j in range(cells):
            x0, y0 = i * c + m, j * c + m
            x1, y1 = (i + 1) * c - m, (j + 1) * c - m
            # ombre portée (bas-droite)
            d.rounded_rectangle([x0 + e, y0 + e, x1 + e, y1 + e], r, fill=(0, 0, 0, 55))
            # dessus du tenon, un peu plus clair
            d.rounded_rectangle([x0, y0, x1, y1], r, fill=(255, 255, 255, 40))
            # reflet haut-gauche
            d.rounded_rectangle([x0, y0, x1 - e, y0 + e], r // 2, fill=(255, 255, 255, 70))
            d.rounded_rectangle([x0, y0, x0 + e, y1 - e], r // 2, fill=(255, 255, 255, 70))
    return img.resize((size, size), Image.LANCZOS)

def chevrons(size):
    W = size * S
    img = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    t = int(W * 0.13)
    # chevron qui pointe vers le haut de l'image (V négatif)
    for y in (int(W * 0.30),):
        pts = [(W * 0.12, y + W * 0.30), (W * 0.5, y - W * 0.02), (W * 0.88, y + W * 0.30)]
        d.line(pts, fill=(255, 255, 255, 235), width=t, joint="curve")
    return img.resize((size, size), Image.LANCZOS)

studs(512, 8, True).save(out + "/studs_checker.png")
studs(256, 4, False).save(out + "/studs.png")
# Sur la face du dessus d'un segment du tapis, le bas de l'image = sens de la marche : on retourne
chevrons(256).transpose(Image.FLIP_TOP_BOTTOM).save(out + "/chevron.png")
