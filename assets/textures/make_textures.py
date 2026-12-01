"""Génère les textures du jeu (tenons façon briques, flèche du tapis). Usage : python make_textures.py <dossier>
Les images sont ensuite envoyées sur Roblox ; leurs ids sont dans Config.Textures."""
from PIL import Image, ImageDraw, ImageFilter
import random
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

def guide_arrow(size):
    """Flèche du chemin de guidage au sol (client, module Guide) : gros chevron bleu clair à bord sombre,
    lisible sur le sable comme sur l'herbe ; pointe vers le haut de l'image, retournée à l'enregistrement
    (même convention que la flèche du tapis : le bas de l'image = sens de la marche)."""
    W = size * S
    img = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    pts = [(W * 0.1, W * 0.72), (W * 0.5, W * 0.3), (W * 0.9, W * 0.72)]
    d.line(pts, fill=(10, 40, 70, 255), width=int(W * 0.3), joint="curve")
    d.line(pts, fill=(80, 230, 255, 255), width=int(W * 0.19), joint="curve")
    return img.resize((size, size), Image.LANCZOS)

def smoke(size, seed=7):
    """Bouffée de fumée blanche à bords très doux (teintée en noir/gris dans le jeu) : arbre de recherche."""
    rnd = random.Random(seed)
    img = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(img)
    c = size / 2
    for _ in range(70):  # amas de disques flous = nuage irrégulier
        a = rnd.uniform(0, 6.283)
        dist = rnd.uniform(0, size * 0.22)
        r = rnd.uniform(size * 0.08, size * 0.2)
        x, y = c + dist * __import__("math").cos(a), c + dist * __import__("math").sin(a)
        d.ellipse([x - r, y - r, x + r, y + r], fill=min(255, rnd.randint(40, 90) + int(img.getpixel((int(x), int(y))) * 0.6)))
    img = img.filter(ImageFilter.GaussianBlur(size * 0.06))
    out_img = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    out_img.putalpha(img)
    return out_img

def floor_tiles(size, studs_per_tile=4, tiles=4, seed=3):
    """Sol du musée façon briques (retour de l'auteur 2026-12-01 : « les tiles doivent ressortir ») :
    grandes dalles séparées par des joints sombres, chaque dalle un peu plus claire ou foncée que sa voisine,
    tenons bien dessinés (contour sombre, ombre portée, reflet). Une image = 16 × 16 studs."""
    rnd = random.Random(seed)
    W = size * S
    img = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    T = W // tiles
    c = T // studs_per_tile
    g = max(3, int(c * 0.09))  # demi-largeur du joint
    for ti in range(tiles):
        for tj in range(tiles):
            x0, y0 = ti * T, tj * T
            shade = rnd.choice([(0, 0, 0, 10), (0, 0, 0, 22), (255, 255, 255, 18), (0, 0, 0, 0)])
            d.rectangle([x0, y0, x0 + T - 1, y0 + T - 1], fill=shade)
            # biseau : clair en haut/gauche, sombre en bas/droite
            d.rectangle([x0 + g, y0 + g, x0 + T - g - 1, y0 + g + g], fill=(255, 255, 255, 45))
            d.rectangle([x0 + g, y0 + g, x0 + g + g, y0 + T - g - 1], fill=(255, 255, 255, 45))
            d.rectangle([x0 + g, y0 + T - 2 * g - 1, x0 + T - g - 1, y0 + T - g - 1], fill=(0, 0, 0, 40))
            d.rectangle([x0 + T - 2 * g - 1, y0 + g, x0 + T - g - 1, y0 + T - g - 1], fill=(0, 0, 0, 40))
    # joints entre les dalles
    for k in range(tiles + 1):
        p = k * T
        d.rectangle([p - g, 0, p + g - 1, W], fill=(40, 20, 50, 95))
        d.rectangle([0, p - g, W, p + g - 1], fill=(40, 20, 50, 95))
    m = int(c * 0.24)
    r = int(c * 0.14)
    e = max(3, int(c * 0.08))
    o = max(2, int(c * 0.035))
    for i in range(tiles * studs_per_tile):
        for j in range(tiles * studs_per_tile):
            x0, y0 = i * c + m, j * c + m
            x1, y1 = (i + 1) * c - m, (j + 1) * c - m
            d.rounded_rectangle([x0 - e // 2, y0 + e, x1 - e // 2, y1 + e], r, fill=(30, 10, 40, 85))  # ombre (bas-gauche)
            d.rounded_rectangle([x0 - o, y0 - o, x1 + o, y1 + o], r + o, fill=(40, 20, 55, 110))  # contour
            d.rounded_rectangle([x0, y0, x1, y1], r, fill=(255, 255, 255, 60))  # dessus plus clair
            d.rounded_rectangle([x0 + e, y0 + e, x1 - e, y1 - e], max(1, r - e), fill=(255, 255, 255, 25))
    return img.resize((size, size), Image.LANCZOS)

floor_tiles(1024).save(out + "/floor_tiles.png")
smoke(256).save(out + "/smoke.png")
studs(512, 8, True).save(out + "/studs_checker.png")
studs(256, 4, False).save(out + "/studs.png")
# Sur la face du dessus d'un segment du tapis, le bas de l'image = sens de la marche : on retourne
chevrons(256).transpose(Image.FLIP_TOP_BOTTOM).save(out + "/chevron.png")
guide_arrow(256).transpose(Image.FLIP_TOP_BOTTOM).save(out + "/guide_arrow.png")
