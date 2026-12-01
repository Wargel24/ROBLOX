"""Brouillons de la page du jeu : icône 512×512 et miniatures 16:9 1920×1080.

Sources : captures du jeu (docs/page/raw/, prises dans Studio) et icônes 3D rendues dans Blender
(assets/blender/out/icons/). Sortie : docs/page/. Lancer : python -I tools/make_page.py
Les textes sur les images sont en anglais (jeu mondial) et sont des propositions : l'auteur choisit.
"""
import math
import os

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW = os.path.join(ROOT, "docs", "page", "raw")
ICONS = os.path.join(ROOT, "assets", "blender", "out", "icons")
OUT = os.path.join(ROOT, "docs", "page")
FONT = "C:/Windows/Fonts/seguibl.ttf"  # Segoe UI Black (gros titres arrondis)


def font(size):
    return ImageFont.truetype(FONT, size)


def outlined_text(draw, xy, text, size, fill, outline=(20, 20, 30), width=None, anchor="mm"):
    f = font(size)
    width = width or max(4, size // 9)
    draw.text(xy, text, font=f, fill=fill, anchor=anchor, stroke_width=width, stroke_fill=outline)


def sunburst(size, inner, outer, rays=18, ray_color=None):
    """Fond rayonnant (dégradé radial + rayons), comme les cartes du jeu."""
    w, h = size
    img = Image.new("RGB", size, outer)
    px = img.load()
    cx, cy = w / 2, h / 2
    maxd = math.hypot(cx, cy)
    for y in range(h):
        for x in range(w):
            t = min(1, math.hypot(x - cx, y - cy) / maxd)
            px[x, y] = tuple(int(inner[i] + (outer[i] - inner[i]) * t) for i in range(3))
    if ray_color:
        layer = Image.new("RGBA", size, (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        r = maxd * 1.5
        for i in range(rays):
            a0 = 2 * math.pi * i / rays
            a1 = a0 + math.pi / rays
            d.polygon([(cx, cy), (cx + r * math.cos(a0), cy + r * math.sin(a0)), (cx + r * math.cos(a1), cy + r * math.sin(a1))], fill=ray_color)
        img = Image.alpha_composite(img.convert("RGBA"), layer).convert("RGB")
    return img


def paste_icon(base, name, size, center, angle=0, shadow=True):
    icon = Image.open(os.path.join(ICONS, name + ".png")).convert("RGBA").resize((size, size), Image.LANCZOS)
    if angle:
        icon = icon.rotate(angle, resample=Image.BICUBIC, expand=True)
    x, y = int(center[0] - icon.width / 2), int(center[1] - icon.height / 2)
    if shadow:
        sh = Image.new("RGBA", icon.size, (0, 0, 0, 0))
        sh.putalpha(icon.getchannel("A").point(lambda a: int(a * 0.45)))
        sh = sh.filter(ImageFilter.GaussianBlur(size // 25))
        base.alpha_composite(sh, (x + size // 30, y + size // 18))
    base.alpha_composite(icon, (x, y))


def make_icon():
    img = sunburst((512, 512), (255, 236, 120), (255, 140, 20), rays=16, ray_color=(255, 255, 255, 38)).convert("RGBA")
    # Caisse Legendary ouverte d'où sortent des trésors (une seule idée, lisible à 150 px)
    paste_icon(img, "box_Legendary", 330, (256, 318))
    paste_icon(img, "r1_noire", 190, (150, 170), angle=14)
    paste_icon(img, "r1_manette", 170, (360, 160), angle=-12)
    paste_icon(img, "hud_money", 150, (410, 300), angle=-8)
    d = ImageDraw.Draw(img)
    outlined_text(d, (256, 470), "DIG IT!", 92, (255, 255, 255), width=10)
    img = img.convert("RGB")
    img.save(os.path.join(OUT, "icon_512.png"))
    img.resize((150, 150), Image.LANCZOS).save(os.path.join(OUT, "icon_preview_150.png"))


def cover(src, size=(1920, 1080)):
    """Recadre et agrandit une capture pour remplir le 16:9 (sans déformer)."""
    im = Image.open(src).convert("RGB")
    tw, th = size
    scale = max(tw / im.width, th / im.height)
    im = im.resize((round(im.width * scale), round(im.height * scale)), Image.LANCZOS)
    left, top = (im.width - tw) // 2, (im.height - th) // 2
    return im.crop((left, top, left + tw, top + th))


def banner(img, text, color, y=120, size=118):
    d = ImageDraw.Draw(img)
    # taille réduite jusqu'à tenir dans 90 % de la largeur (contour compris)
    while size > 40:
        w = d.textlength(text, font=font(size)) + 2 * max(4, size // 9)
        if w <= img.width * 0.9:
            break
        size -= 4
    outlined_text(d, (img.width // 2, y), text, size, color, width=max(6, size // 9))


def make_thumbs():
    # 1. Le musée plein de trésors (la promesse du jeu)
    t1 = cover(os.path.join(RAW, "museum_labels.jpg")).convert("RGBA")
    banner(t1, "BUILD YOUR TREASURE MUSEUM!", (255, 225, 60))
    paste_icon(t1, "hud_money", 260, (1740, 900), angle=-10)
    t1.convert("RGB").save(os.path.join(OUT, "thumb_1_museum.png"))
    # 2. La roue de la caisse (surprise, raretés)
    t2 = cover(os.path.join(RAW, "roulette.jpg")).convert("RGBA")
    banner(t2, "OPEN CRATES! FIND RARE TREASURE!", (200, 120, 255), y=1000, size=104)
    paste_icon(t2, "box_Legendary", 300, (200, 160), angle=10)
    t2.convert("RGB").save(os.path.join(OUT, "thumb_2_crates.png"))
    # 3. La place : on creuse au centre
    t3 = cover(os.path.join(RAW, "plaza.jpg")).convert("RGBA")
    banner(t3, "DIG FOR TREASURE!", (255, 170, 40), y=980, size=130)
    paste_icon(t3, "hud_dig", 300, (230, 820), angle=12)
    t3.convert("RGB").save(os.path.join(OUT, "thumb_3_dig.png"))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    make_icon()
    make_thumbs()
    print("ok :", ", ".join(sorted(f for f in os.listdir(OUT) if f.endswith(".png"))))
