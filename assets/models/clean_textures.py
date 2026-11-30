"""Efface les vrais logos (marques) des textures des modèles GLB téléchargés.

    python -I assets/models/clean_textures.py

Lit assets/models/src/<nom>.glb, repeint les zones listées dans FIX (couleur médiane du pourtour),
remplace l'écran de la console portable par un dégradé bleu sans icônes, et écrit
assets/models/clean/<nom>.glb (mêmes données, images remplacées).
Coordonnées des zones : fractions (x0, y0, x1, y1) de l'image n° i du GLB.
"""
import io
import json
import os
import statistics
import struct

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(ROOT, "src")
OUT = os.path.join(ROOT, "clean")

FIX = {
    "8bitdo_gamepad": {0: [(0.645, 0.41, 0.715, 0.59)]},
    "8bitdo_arcade_controller": {0: [(0.91, 0.04, 0.97, 0.14)]},
    "atari2600_console": {0: [(0.89, 0.09, 0.96, 0.17), (0.155, 0.585, 0.275, 0.685), (0.13, 0.775, 0.37, 0.835)]},
    "beamstation_2": {0: [(0.19, 0.12, 0.29, 0.34), (0.72, 0.80, 0.80, 0.855), (0.77, 0.60, 0.81, 0.64), (0.735, 0.87, 0.785, 0.92)]},
    "play_station": {0: [(0.75, 0.18, 0.81, 0.24)]},
    "play_station_4_-_white": {0: [(0.02, 0.70, 0.13, 0.88), (0.82, 0.66, 0.97, 0.88)], 10: [(0.87, 0.63, 0.97, 0.72)]},
    "ps_vita": {4: [(0.495, 0.31, 0.56, 0.40), (0.27, 0.08, 0.31, 0.125), (0.595, 0.14, 0.67, 0.56)]},
    "psx_-_gameboy": {0: [(0.66, 0.695, 0.83, 0.76), (0.68, 0.61, 0.80, 0.65)]},
    "sony_playstation_5": {},
    # Lot 2
    "iphone_6_model": {3: [(0.0, 0.0, 1.0, 1.0)]},
    "macbook": {0: [(0.19, 0.11, 0.30, 0.22)]},
    "playstation_5_dualsense": {7: [(0.43, 0.44, 0.51, 0.55)]},
    "sony_playstation_one_controller": {0: [(0.02, 0.10, 0.17, 0.25)]},
    "xbox_360_controller": {0: [(0.0, 0.895, 0.095, 0.99)]},
    "xbox_controller": {0: [(0.51, 0.92, 0.66, 0.99)], 1: [(0.0, 0.0, 1.0, 1.0)]},
    "xbox_one": {0: [(0.11, 0.12, 0.18, 0.19), (0.0, 0.32, 0.21, 0.44)]},
    "black_gaming_chair": {0: [(0.44, 0.11, 0.49, 0.23), (0.43, 0.49, 0.53, 0.56), (0.29, 0.85, 0.33, 0.93)]},
    "hyperx_gaming_keyboard_low_poly": {0: [(0.10, 0.07, 0.135, 0.13)]},
    "ibm_5110": {0: [(0.04, 0.73, 0.21, 0.86)]},
    "apple_iphone_18_pro_max_burgundy_2026": {},
    "iphone_x": {},
    "pc_gamer_-_low_poly": {},
    "rtx_3090_asus_rog_strix_white_edition_videocard": {},
    "portable_computer_laptop_notebook_computer": {},
    "imac_g3_-_upgraded": {},
    "xbox_series_x_console": {},
    "xbox_360_fat_low_poly": {},
    # Lot 3
    "wii_console": {},
    "samsung_vr": {},
    "apple_ipad_pro_2020": {},
    "xbox_first_generation": {},
    "model_curved_screen": {},
}
SCREENS = {"ps_vita": (7, 9), "portable_computer_laptop_notebook_computer": (0,)}  # images d'écran remplacées entièrement


def ring_color(im, box):
    x0, y0, x1, y1 = box
    px = im.load()
    cols = []
    for x in range(max(0, x0 - 4), min(im.width, x1 + 4)):
        for y in (max(0, y0 - 3), min(im.height - 1, y1 + 3)):
            cols.append(px[x, y])
    for y in range(max(0, y0 - 4), min(im.height, y1 + 4)):
        for x in (max(0, x0 - 3), min(im.width - 1, x1 + 3)):
            cols.append(px[x, y])
    return tuple(int(statistics.median(c[i] for c in cols)) for i in range(len(cols[0])))


def screen(size, full=False):
    w, h = size
    im = Image.new("RGB", size, (12, 12, 14))
    px = im.load()
    x0, x1 = (0, w) if full else (int(w * 0.03), int(w * 0.59))
    for x in range(x0, x1):
        t = (x - x0) / (x1 - x0)
        c = (int(20 + 60 * t), int(70 + 110 * t), int(190 + 50 * t))
        for y in range(h):
            px[x, y] = c
    return im


def patch(name):
    data = open(os.path.join(SRC, name + ".glb"), "rb").read()
    jlen = struct.unpack("<I", data[12:16])[0]
    j = json.loads(data[20:20 + jlen])
    blen = struct.unpack("<I", data[20 + jlen:24 + jlen])[0]
    binc = bytearray(data[28 + jlen:28 + jlen + blen])
    fixes = FIX.get(name, {})
    screens = SCREENS.get(name, ())
    for i, img in enumerate(j.get("images", [])):
        if i not in fixes and i not in screens:
            continue
        bv = j["bufferViews"][img["bufferView"]]
        off = bv.get("byteOffset", 0)
        im = Image.open(io.BytesIO(bytes(binc[off:off + bv["byteLength"]])))
        im = im.convert("RGBA" if im.mode in ("RGBA", "LA", "P") else "RGB")
        if i in screens:
            im = screen(im.size, full=name != "ps_vita")
        d = ImageDraw.Draw(im)
        for b in fixes.get(i, []):
            box = (int(b[0] * im.width), int(b[1] * im.height), int(b[2] * im.width), int(b[3] * im.height))
            d.rectangle(box, fill=ring_color(im, box))
        buf = io.BytesIO()
        im.save(buf, "PNG")
        while len(binc) % 4:
            binc.append(0)
        j["bufferViews"].append({"buffer": 0, "byteOffset": len(binc), "byteLength": len(buf.getvalue())})
        binc += buf.getvalue()
        img["bufferView"] = len(j["bufferViews"]) - 1
        img["mimeType"] = "image/png"
    while len(binc) % 4:
        binc.append(0)
    j["buffers"][0]["byteLength"] = len(binc)
    js = json.dumps(j, separators=(",", ":")).encode()
    js += b" " * ((4 - len(js) % 4) % 4)
    total = 12 + 8 + len(js) + 8 + len(binc)
    out = struct.pack("<4sII", b"glTF", 2, total) + struct.pack("<I4s", len(js), b"JSON") + js
    out += struct.pack("<I4s", len(binc), b"BIN\0") + bytes(binc)
    open(os.path.join(OUT, name + ".glb"), "wb").write(out)
    print("clean", name)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for n in FIX:
        patch(n)
