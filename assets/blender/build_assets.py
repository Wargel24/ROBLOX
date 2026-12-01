"""
Dig It! Treasure Museum — modèles 3D et icônes, faits dans Blender (sans interface).

Usage (depuis ce dossier) :
  blender --background --factory-startup --python build_assets.py -- <mode> [noms...]
    mode = icons   : rend les icônes PNG (512 px, fond transparent) dans out/icons/
    mode = fbx     : exporte un FBX par objet de musée dans out/fbx/
    mode = preview : planche de contrôle out/preview.png
    noms (optionnel) : seulement ces ids (ex. r1_manette hud_dig)

Chaque pièce d'un modèle s'appelle  NN_R_G_B_F  (F = P plastique, N néon, M métal, G verre) :
Roblox importe un MeshPart par pièce et l'outil tools/ImportItemModels.luau lui redonne sa couleur
et sa matière à partir de ce nom.
Designs 100 % originaux : objets reconnaissables par la forme, sans marque ni logo.
"""
import bpy
import math
import os
import sys
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "out")

# OUTILS ------------------------------------------------------------------------------------
_counter = [0]
_mats = {}


def lin(v):
    v = v / 255
    return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4


def material(rgb, flag="P"):
    key = (rgb, flag)
    if key in _mats:
        return _mats[key]
    m = bpy.data.materials.new(f"M_{rgb[0]}_{rgb[1]}_{rgb[2]}_{flag}")
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    col = (lin(rgb[0]), lin(rgb[1]), lin(rgb[2]), 1)
    bsdf.inputs["Base Color"].default_value = col
    bsdf.inputs["Roughness"].default_value = {"P": 0.38, "N": 0.3, "M": 0.22, "G": 0.05}[flag]
    bsdf.inputs["Metallic"].default_value = 0.85 if flag == "M" else 0.0
    if flag == "N":
        bsdf.inputs["Emission Color"].default_value = col
        bsdf.inputs["Emission Strength"].default_value = 2.5
    if flag == "G":
        bsdf.inputs["Alpha"].default_value = 0.55
        try:
            m.surface_render_method = "BLENDED"
        except Exception:
            pass
    _mats[key] = m
    return m


def finish(obj, rgb, flag="P", bevel=0.0, smooth=True):
    _counter[0] += 1
    obj.name = f"{_counter[0]:02d}_{rgb[0]}_{rgb[1]}_{rgb[2]}_{flag}"
    obj.data.materials.clear()
    obj.data.materials.append(material(rgb, flag))
    if bevel > 0:
        b = obj.modifiers.new("Bevel", "BEVEL")
        b.width = bevel
        b.segments = 3
        b.limit_method = "ANGLE"
    if smooth:
        try:
            bpy.ops.object.shade_auto_smooth(angle=math.radians(35))
        except Exception:
            bpy.ops.object.shade_smooth()
    return obj


def _active():
    return bpy.context.active_object


def box(size, loc, rgb, flag="P", bevel=0.06, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=[math.radians(a) for a in rot])
    o = _active()
    o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    return finish(o, rgb, flag, bevel)


def cyl(r, depth, loc, rgb, flag="P", rot=(0, 0, 0), verts=40, bevel=0.03):
    bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=depth, vertices=verts, location=loc, rotation=[math.radians(a) for a in rot])
    return finish(_active(), rgb, flag, bevel)


def cone(r1, r2, depth, loc, rgb, flag="P", rot=(0, 0, 0), verts=40, bevel=0.02):
    bpy.ops.mesh.primitive_cone_add(radius1=r1, radius2=r2, depth=depth, vertices=verts, location=loc, rotation=[math.radians(a) for a in rot])
    return finish(_active(), rgb, flag, bevel)


def ball(r, loc, rgb, flag="P", scale=(1, 1, 1), rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, segments=40, ring_count=20, location=loc, rotation=[math.radians(a) for a in rot])
    o = _active()
    o.scale = scale
    bpy.ops.object.transform_apply(scale=True)
    return finish(o, rgb, flag)


def ring(R, r, loc, rgb, flag="P", rot=(0, 0, 0), half=False):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, major_segments=48, minor_segments=16, location=loc, rotation=[math.radians(a) for a in rot])
    o = _active()
    if half:  # arceau : on garde la moitié y >= 0 (avant rotation)
        import bmesh
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.y < -0.01], context="VERTS")
        bm.to_mesh(o.data)
        bm.free()
    return finish(o, rgb, flag)


def gem(r, loc, rgb, flag="N", scale=(1, 1, 1), rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_ico_sphere_add(radius=r, subdivisions=1, location=loc, rotation=[math.radians(a) for a in rot])
    o = _active()
    o.scale = scale
    bpy.ops.object.transform_apply(scale=True)
    return finish(o, rgb, flag, smooth=False)


def prism(points, depth, loc, rgb, flag="P", rot=(90, 0, 0), bevel=0.04):
    """Polygone 2D (x, y) extrudé sur `depth` (étoile, flèche, cape...)."""
    mesh = bpy.data.meshes.new("prism")
    n = len(points)
    verts = [(x, y, -depth / 2) for x, y in points] + [(x, y, depth / 2) for x, y in points]
    faces = [list(range(n))[::-1], list(range(n, 2 * n))]
    for i in range(n):
        j = (i + 1) % n
        faces.append([i, j, n + j, n + i])
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    o = bpy.data.objects.new("prism", mesh)
    bpy.context.collection.objects.link(o)
    o.location = loc
    o.rotation_euler = [math.radians(a) for a in rot]
    bpy.context.view_layer.objects.active = o
    for ob in bpy.context.selected_objects:
        ob.select_set(False)
    o.select_set(True)
    return finish(o, rgb, flag, bevel, smooth=False)


def star_points(R, r, n=5, start=90):
    pts = []
    for i in range(n * 2):
        a = math.radians(start + i * 180 / n)
        rad = R if i % 2 == 0 else r
        pts.append((math.cos(a) * rad, math.sin(a) * rad))
    return pts


# COULEURS ------------------------------------------------------------------------------------
BLACK = (40, 40, 50)
DARK = (60, 62, 78)
WHITE = (245, 245, 245)
GREY = (170, 175, 190)
SILVER = (200, 205, 215)
GOLD = (255, 190, 40)
RED = (235, 50, 60)
BLUE = (40, 130, 255)
GREEN = (60, 200, 80)
YELLOW = (255, 215, 40)
PURPLE = (150, 70, 230)
ORANGE = (255, 140, 30)
PINK = (255, 100, 170)
CYAN = (40, 220, 240)
SAND = (235, 195, 120)
TEAL = (0, 170, 165)
BROWN = (140, 85, 50)

# OBJETS DU MUSÉE (Z = haut, posés sur z = 0) ----------------------------------------------------


def r1_manette():
    body = (110, 90, 200)
    box((2.4, 1.1, 0.5), (0, 0, 0.5), body, bevel=0.22)
    for x in (-1.05, 1.05):
        ball(0.55, (x, -0.35, 0.42), body, scale=(1, 1.3, 0.75))
    box((0.6, 0.18, 0.12), (-0.75, 0, 0.8), BLACK, bevel=0.04)
    box((0.18, 0.6, 0.12), (-0.75, 0, 0.8), BLACK, bevel=0.04)
    for (x, y), c in zip([(0.6, 0), (0.95, 0), (0.78, 0.18), (0.78, -0.18)], [RED, GREEN, YELLOW, BLUE]):
        cyl(0.12, 0.14, (x, y, 0.8), c)
    for x in (-0.2, 0.2):
        box((0.22, 0.1, 0.06), (x, 0.15, 0.77), DARK, bevel=0.02)


def r1_cartouche():
    box((1.6, 0.45, 1.9), (0, 0, 0.95), GOLD, "M", bevel=0.08)
    box((1.2, 0.08, 0.9), (0, -0.24, 1.15), RED, bevel=0.03)
    box((0.7, 0.09, 0.3), (0, -0.25, 1.15), WHITE, bevel=0.02)
    for i in range(6):
        box((0.12, 0.5, 0.06), (-0.55 + i * 0.22, 0, 1.92), (220, 160, 30), "M", bevel=0.01)
    box((1.3, 0.47, 0.25), (0, 0, 0.12), (200, 140, 20), "M", bevel=0.03)


def r1_joystick():
    box((2.2, 1.6, 0.6), (0, 0, 0.3), BLACK, bevel=0.15)
    box((2.1, 1.5, 0.05), (0, 0, 0.62), RED, bevel=0.02)
    cyl(0.1, 1.3, (-0.4, 0, 1.25), SILVER, "M")
    ball(0.33, (-0.4, 0, 2.0), RED)
    cyl(0.25, 0.08, (-0.4, 0, 0.66), DARK)
    for x, c in ((0.45, YELLOW), (0.85, BLUE)):
        cyl(0.2, 0.18, (x, 0.1, 0.72), c)


def r1_poche():
    shell = (190, 230, 120)
    box((1.4, 0.4, 2.2), (0, 0, 1.1), shell, bevel=0.14)
    box((1.05, 0.06, 0.85), (0, -0.2, 1.6), DARK, bevel=0.03)
    box((0.85, 0.07, 0.65), (0, -0.215, 1.6), (90, 200, 120), "N", bevel=0.02)
    box((0.42, 0.08, 0.13), (-0.35, -0.2, 0.75), BLACK, bevel=0.03)
    box((0.13, 0.08, 0.42), (-0.35, -0.2, 0.75), BLACK, bevel=0.03)
    for x, z in ((0.25, 0.68), (0.48, 0.85)):
        cyl(0.12, 0.1, (x, -0.21, z), PINK, rot=(90, 0, 0))


def r1_borne():
    body = (130, 60, 230)
    box((1.4, 1.2, 1.4), (0, 0, 0.7), body, bevel=0.06)
    box((1.4, 1.0, 1.4), (0, 0.1, 2.0), body, bevel=0.06)
    box((1.2, 0.5, 0.15), (0, -0.4, 1.35), DARK, bevel=0.03, rot=(-25, 0, 0))
    box((1.15, 0.05, 0.85), (0, -0.42, 2.0), (40, 230, 240), "N", bevel=0.02)
    box((1.4, 0.4, 0.4), (0, -0.25, 2.85), YELLOW, "N", bevel=0.05)
    ball(0.12, (-0.3, -0.45, 1.6), RED)
    cyl(0.04, 0.25, (-0.3, -0.45, 1.47), SILVER, "M")
    for x in (0.15, 0.4):
        cyl(0.08, 0.06, (x, -0.43, 1.42), CYAN)


def r2_cassette():
    box((2.4, 0.35, 1.5), (0, 0, 0.75), BLACK, bevel=0.06)
    box((2.0, 0.06, 0.95), (0, -0.18, 0.85), ORANGE, bevel=0.02)
    box((1.3, 0.07, 0.4), (0, -0.19, 0.75), DARK, bevel=0.02)
    for x in (-0.38, 0.38):
        cyl(0.16, 0.08, (x, -0.2, 0.75), WHITE, rot=(90, 0, 0))
        cyl(0.07, 0.1, (x, -0.21, 0.75), BLACK, rot=(90, 0, 0))
    box((1.0, 0.36, 0.2), (0, 0, 0.18), DARK, bevel=0.04)


def r2_casque():
    ring(1.0, 0.12, (0, 0, 0.6), DARK, rot=(90, 0, 0), half=True)
    for x in (-1.0, 1.0):
        cyl(0.48, 0.32, (x, 0, 0.55), RED, rot=(0, 90, 0))
        cyl(0.4, 0.12, (x * 0.8, 0, 0.55), BLACK, rot=(0, 90, 0))


def r2_vinyle():
    cyl(1.3, 0.08, (0, 0, 1.4), BLACK, rot=(80, 0, 0), verts=64, bevel=0.01)
    for R in (0.55, 0.8, 1.05):
        ring(R, 0.015, (0, -0.06, 1.4), (90, 90, 110), "M", rot=(80, 0, 0))
    cyl(0.4, 0.1, (0, -0.02, 1.4), RED, rot=(80, 0, 0))
    cyl(0.05, 0.14, (0, -0.03, 1.4), WHITE, rot=(80, 0, 0))
    box((1.0, 0.7, 0.18), (0, 0.15, 0.09), SAND, bevel=0.05)


def r2_radio():
    box((2.6, 0.9, 1.5), (0, 0, 0.75), SILVER, "M", bevel=0.12)
    for x in (-0.8, 0.8):
        cyl(0.5, 0.1, (x, -0.45, 0.75), BLACK, rot=(90, 0, 0))
        cyl(0.22, 0.12, (x, -0.47, 0.75), GREY, "M", rot=(90, 0, 0))
    box((0.7, 0.08, 0.45), (0, -0.45, 0.85), DARK, bevel=0.03)
    box((0.5, 0.09, 0.15), (0, -0.46, 0.85), ORANGE, bevel=0.02)
    ring(0.6, 0.07, (0, 0, 1.55), DARK, rot=(90, 0, 0))
    for i in range(4):
        box((0.12, 0.1, 0.08), (-0.25 + i * 0.17, -0.45, 0.45), [RED, YELLOW, GREEN, BLUE][i], bevel=0.02)


def r2_guitare():
    prism(star_points(1.0, 0.5), 0.35, (0, 0, 1.0), RED, rot=(90, 0, 0))
    box((0.3, 0.22, 2.2), (0, 0, 2.6), BROWN, bevel=0.05)
    for i in range(5):
        box((0.32, 0.24, 0.04), (0, 0, 1.8 + i * 0.4), SILVER, "M", bevel=0)
    box((0.55, 0.25, 0.7), (0, 0, 3.95), DARK, bevel=0.1)
    for z in (3.75, 3.95, 4.15):
        for x in (-0.33, 0.33):
            cyl(0.06, 0.12, (x, 0, z), SILVER, "M", rot=(0, 90, 0))
    box((0.6, 0.4, 0.14), (0, -0.05, 0.85), BLACK, bevel=0.03)
    box((0.1, 0.4, 0.6), (0, -0.05, 1.25), WHITE, bevel=0.02)
    for x in (0.45, 0.65):
        cyl(0.09, 0.15, (x, -0.2, 0.6), GOLD, "M", rot=(90, 0, 0))


def r3_clapet():
    shell = (60, 100, 220)
    box((1.0, 0.25, 1.4), (0, 0, 0.7), shell, bevel=0.1)
    box((1.0, 0.25, 1.4), (0, 0.42, 2.0), shell, bevel=0.1, rot=(-20, 0, 0))
    box((0.75, 0.06, 0.8), (0, 0.25, 2.1), (120, 220, 255), "N", bevel=0.03, rot=(-20, 0, 0))
    for i in range(3):
        for j in range(4):
            box((0.16, 0.06, 0.12), (-0.25 + i * 0.25, -0.13, 0.35 + j * 0.22), SILVER, bevel=0.02)
    cyl(0.06, 0.4, (0.35, 0.5, 2.85), DARK)


def r3_oeuf():
    ball(0.95, (0, 0, 1.1), PINK, scale=(0.9, 0.7, 1.1))
    box((0.85, 0.2, 0.65), (0, -0.55, 1.25), (200, 240, 200), "N", bevel=0.05)
    box((0.95, 0.15, 0.75), (0, -0.5, 1.25), DARK, bevel=0.05)
    for x in (-0.3, 0, 0.3):
        ball(0.11, (x, -0.6, 0.6), YELLOW)
    ring(0.25, 0.05, (0, 0, 2.3), SILVER, "M", rot=(90, 0, 0))


def r3_mp3():
    box((1.2, 0.3, 2.0), (0, 0, 1.0), WHITE, bevel=0.15)
    box((0.9, 0.06, 0.7), (0, -0.16, 1.45), (80, 170, 255), "N", bevel=0.03)
    cyl(0.38, 0.06, (0, -0.16, 0.6), GREY, rot=(90, 0, 0))
    cyl(0.14, 0.08, (0, -0.17, 0.6), WHITE, rot=(90, 0, 0))
    cyl(0.03, 1.2, (0.35, 0, 2.5), DARK, rot=(0, 30, 0))
    ball(0.1, (0.65, 0, 3.0), WHITE)


def r3_photo():
    box((2.0, 0.8, 1.2), (0, 0, 0.6), YELLOW, bevel=0.1)
    box((2.02, 0.82, 0.4), (0, 0, 0.35), GREEN, bevel=0.06)
    cyl(0.38, 0.3, (0.2, -0.45, 0.7), DARK, rot=(90, 0, 0))
    cyl(0.25, 0.32, (0.2, -0.46, 0.7), (100, 160, 255), "G", rot=(90, 0, 0))
    box((0.5, 0.1, 0.28), (-0.6, -0.42, 0.95), WHITE, "N", bevel=0.03)
    box((0.3, 0.3, 0.2), (0.6, 0, 1.28), DARK, bevel=0.03)
    cyl(0.12, 0.2, (-0.7, 0.2, 1.25), RED)


def r3_ordi():
    shell = (0, 190, 190)
    box((2.0, 1.8, 1.8), (0, 0.1, 1.5), shell, "G", bevel=0.4)
    box((1.6, 0.4, 1.3), (0, -0.7, 1.6), WHITE, bevel=0.15)
    box((1.25, 0.1, 0.95), (0, -0.92, 1.6), (40, 70, 120), "N", bevel=0.05)
    box((1.4, 1.0, 0.5), (0, 0, 0.25), WHITE, bevel=0.15)
    box((1.8, 0.7, 0.15), (0, -1.4, 0.08), WHITE, bevel=0.05)
    for i in range(5):
        box((0.25, 0.25, 0.06), (-0.7 + i * 0.35, -1.4, 0.18), SILVER, bevel=0.02)


def r4_robot():
    box((1.2, 0.9, 1.3), (0, 0, 1.25), SILVER, "M", bevel=0.1)
    box((0.9, 0.8, 0.75), (0, 0, 2.35), SILVER, "M", bevel=0.12)
    for x in (-0.2, 0.2):
        ball(0.12, (x, -0.42, 2.4), CYAN, "N")
    box((0.4, 0.06, 0.08), (0, -0.42, 2.15), DARK, bevel=0.02)
    cyl(0.04, 0.4, (0, 0, 2.9), DARK)
    ball(0.12, (0, 0, 3.12), RED, "N")
    for x in (-0.75, 0.75):
        cyl(0.15, 0.9, (x, 0, 1.25), GREY, "M")
        ball(0.18, (x, 0, 0.75), RED)
    for x in (-0.3, 0.3):
        box((0.35, 0.5, 0.6), (x, 0, 0.3), DARK, bevel=0.06)
    box((0.6, 0.08, 0.4), (0, -0.46, 1.35), BLUE, "N", bevel=0.03)


def r4_toupie():
    cone(0.1, 0.9, 1.0, (0, 0, 0.55), SILVER, "M")
    cyl(1.25, 0.25, (0, 0, 1.15), BLUE, verts=12, bevel=0.06)
    cyl(1.0, 0.2, (0, 0, 1.35), RED, verts=8, bevel=0.05)
    cyl(0.45, 0.5, (0, 0, 1.65), GOLD, "M")
    ball(0.3, (0, 0, 1.95), WHITE)


def r4_dino():
    body = (60, 200, 90)
    ball(0.85, (0, 0, 1.2), body, scale=(1.3, 0.8, 0.9))
    cone(0.45, 0.05, 1.5, (-1.5, 0, 1.0), body, rot=(0, -75, 0))
    box((0.8, 0.6, 0.6), (1.1, 0, 2.0), body, bevel=0.2)
    box((0.6, 0.55, 0.15), (1.25, 0, 1.68), (40, 160, 70), bevel=0.05)
    for x in (-0.4, 0.4):
        box((0.35, 0.35, 0.8), (x, 0.3, 0.4), body, bevel=0.1)
    for y in (-0.22, 0.22):
        ball(0.08, (1.3, y, 2.15), BLACK)
    for i in range(4):
        cone(0.15, 0, 0.3, (-0.6 + i * 0.4, 0, 1.95 - abs(i - 1.5) * 0.05), ORANGE)


def r4_heros():
    suit = (220, 40, 60)
    prism([(-0.9, 0), (0.9, 0), (0.6, 2.2), (-0.6, 2.2)], 0.1, (0, 0.35, 0.0), BLUE, rot=(90, 0, 0), bevel=0.02)
    box((0.9, 0.55, 1.1), (0, 0, 1.5), suit, bevel=0.15)
    ball(0.38, (0, 0, 2.45), (255, 210, 170))
    box((0.7, 0.1, 0.2), (0, -0.33, 2.5), BLACK, bevel=0.04)
    prism(star_points(0.25, 0.11), 0.06, (0, -0.29, 1.6), GOLD, "M", rot=(90, 0, 0))
    for x in (-0.25, 0.25):
        box((0.35, 0.45, 0.95), (x, 0, 0.5), BLUE, bevel=0.1)
    for x in (-0.6, 0.6):
        box((0.28, 0.35, 0.9), (x, 0, 1.55), suit, bevel=0.1)


def r4_fusee():
    cyl(0.55, 2.0, (0, 0, 1.4), WHITE, verts=40)
    cone(0.55, 0.0, 1.0, (0, 0, 2.9), RED)
    cyl(0.28, 0.08, (0, -0.53, 1.8), (80, 200, 255), "N", rot=(90, 0, 0))
    ring(0.3, 0.06, (0, -0.54, 1.8), SILVER, "M", rot=(90, 0, 0))
    for a in (0, 120, 240):
        rad = math.radians(a)
        prism([(0, 0), (0.7, -0.3), (0.7, 0.6), (0, 1.0)], 0.1, (math.cos(rad) * 0.5, math.sin(rad) * 0.5, 0.4), RED, rot=(90, 0, a), bevel=0.02)
    cone(0.35, 0.2, 0.4, (0, 0, 0.25), DARK)


def r5_disquette():
    box((2.0, 0.2, 2.0), (0, 0, 1.0), (40, 80, 200), bevel=0.06)
    box((1.0, 0.22, 0.65), (0.1, 0, 1.6), SILVER, "M", bevel=0.03)
    box((0.25, 0.23, 0.45), (0.25, 0, 1.6), DARK, bevel=0.02)
    box((1.4, 0.22, 0.75), (0, 0, 0.55), WHITE, bevel=0.03)
    box((1.1, 0.23, 0.08), (0, 0, 0.7), RED, bevel=0.01)


def r5_vr():
    box((2.0, 1.0, 1.0), (0, 0, 1.4), WHITE, bevel=0.3)
    box((1.85, 0.2, 0.8), (0, -0.48, 1.4), BLACK, bevel=0.15)
    for x in (-0.45, 0.45):
        cyl(0.22, 0.05, (x, -0.6, 1.4), CYAN, "N", rot=(90, 0, 0))
    ring(0.95, 0.09, (0, 0.5, 1.4), DARK, rot=(0, 0, 0))
    box((1.2, 0.8, 0.3), (0, 0.2, 0.15), SAND, bevel=0.06)


def r5_holo():
    cyl(0.8, 0.35, (0, 0, 0.18), DARK, verts=6, bevel=0.05)
    cyl(0.65, 0.1, (0, 0, 0.4), CYAN, "N", verts=6)
    gem(0.6, (0, 0, 1.6), (90, 230, 255), "N", scale=(0.8, 0.8, 1.7))
    gem(0.25, (0.65, 0.2, 1.1), (200, 120, 255), "N", scale=(0.8, 0.8, 1.5))
    gem(0.2, (-0.6, -0.1, 0.95), (200, 120, 255), "N", scale=(0.8, 0.8, 1.5))


def r5_couronne():
    cyl(1.0, 0.7, (0, 0, 0.6), GOLD, "M", verts=48, bevel=0.04)
    cyl(0.82, 0.75, (0, 0, 0.62), (200, 30, 60), verts=48, bevel=0.02)
    for i in range(6):
        a = math.radians(i * 60)
        cone(0.28, 0.0, 0.8, (math.cos(a) * 0.85, math.sin(a) * 0.85, 1.35), GOLD, "M", verts=16)
        ball(0.11, (math.cos(a) * 0.85, math.sin(a) * 0.85, 1.8), WHITE, "M")
        gem(0.15, (math.cos(a + 0.52) * 1.02, math.sin(a + 0.52) * 1.02, 0.6), [RED, BLUE, GREEN][i % 3], "N")
    ring(1.02, 0.08, (0, 0, 0.28), GOLD, "M")


def r5_dragon():
    egg = (130, 60, 220)
    cyl(1.0, 0.4, (0, 0, 0.2), BROWN, verts=16, bevel=0.08)
    ball(0.85, (0, 0, 1.35), egg, scale=(0.95, 0.95, 1.25))
    import random
    rnd = random.Random(7)
    for i in range(14):
        th = rnd.uniform(0, math.pi * 2)
        ph = rnd.uniform(0.6, 2.4)
        x = math.sin(ph) * math.cos(th) * 0.82
        y = math.sin(ph) * math.sin(th) * 0.82
        z = 1.35 + math.cos(ph) * 1.03
        box((0.2, 0.2, 0.2), (x, y, z), [ORANGE, YELLOW, (255, 80, 40)][i % 3], "N", bevel=0.02)


ITEMS = {
    "r1_manette": r1_manette, "r1_cartouche": r1_cartouche, "r1_joystick": r1_joystick, "r1_poche": r1_poche, "r1_borne": r1_borne,
    "r2_cassette": r2_cassette, "r2_casque": r2_casque, "r2_vinyle": r2_vinyle, "r2_radio": r2_radio, "r2_guitare": r2_guitare,
    "r3_clapet": r3_clapet, "r3_oeuf": r3_oeuf, "r3_mp3": r3_mp3, "r3_photo": r3_photo, "r3_ordi": r3_ordi,
    "r4_robot": r4_robot, "r4_toupie": r4_toupie, "r4_dino": r4_dino, "r4_heros": r4_heros, "r4_fusee": r4_fusee,
    "r5_disquette": r5_disquette, "r5_vr": r5_vr, "r5_holo": r5_holo, "r5_couronne": r5_couronne, "r5_dragon": r5_dragon,
}

# ICÔNES DU HUD (rendues seulement, pas exportées) -------------------------------------------------


def hud_dig():
    box((0.32, 0.32, 3.0), (0, 0, 1.4), BROWN, bevel=0.08, rot=(0, 30, 0))
    box((0.4, 0.4, 0.35), (-0.62, 0, 0.25), DARK, bevel=0.06, rot=(0, 30, 0))
    head = [(-1.6, -0.25), (-0.9, 0.2), (0, 0.45), (0.9, 0.2), (1.6, -0.25), (0.9, -0.05), (0, 0.1), (-0.9, -0.05)]
    prism(head, 0.5, (0.78, 0, 2.6), SILVER, "M", rot=(90, 30, 0), bevel=0.06)
    box((0.5, 0.55, 0.5), (0.75, 0, 2.62), GOLD, "M", bevel=0.08, rot=(0, 30, 0))


def hud_museum():
    box((3.0, 1.6, 0.35), (0, 0, 0.18), SAND, bevel=0.05)
    box((2.7, 1.4, 0.25), (0, 0, 0.48), SAND, bevel=0.05)
    for x in (-1.0, -0.35, 0.35, 1.0):
        cyl(0.18, 1.5, (x, -0.4, 1.35), WHITE, verts=16)
    box((2.9, 1.5, 0.3), (0, 0, 2.2), SAND, bevel=0.05)
    prism([(-1.5, 0), (1.5, 0), (0, 0.9)], 1.4, (0, 0, 2.35), TEAL, rot=(90, 0, 0), bevel=0.05)
    box((0.9, 0.1, 0.32), (0, -0.78, 2.6), GOLD, "M", bevel=0.03)


def hud_research():
    cyl(0.7, 0.2, (0, 0, 0.1), DARK, bevel=0.05)
    box((0.3, 0.3, 1.6), (0.3, 0, 0.9), TEAL, bevel=0.08, rot=(0, -15, 0))
    cyl(0.28, 1.2, (-0.15, 0, 1.8), WHITE, rot=(0, 35, 0))
    cyl(0.32, 0.2, (-0.5, 0, 1.3), GOLD, "M", rot=(0, 35, 0))
    box((0.9, 0.6, 0.08), (-0.1, 0, 0.75), SILVER, "M", bevel=0.02)
    ball(0.22, (0.55, 0, 2.2), GOLD, "M")


def hud_index():
    for s in (-1, 1):
        box((1.3, 1.7, 0.12), (s * 0.66, 0, 0.6), WHITE, bevel=0.03, rot=(0, -s * 12, 0))
        box((1.35, 1.75, 0.1), (s * 0.68, 0, 0.5), TEAL, bevel=0.03, rot=(0, -s * 12, 0))
    for i in range(4):
        box((0.8, 0.07, 0.02), (-0.7, -0.5 + i * 0.3, 0.75), DARK, bevel=0, rot=(0, 12, 0))
    gem(0.3, (0.7, 0.1, 0.9), GOLD, "M")


def hud_map():
    box((2.4, 1.8, 0.08), (0, 0, 0.3), SAND, bevel=0.02)
    for x in (-1.25, 1.25):
        cyl(0.18, 1.9, (x, 0, 0.35), (210, 160, 90), rot=(90, 0, 0))
    for i in range(5):
        box((0.18, 0.07, 0.05), (-0.8 + i * 0.3, -0.3 + math.sin(i) * 0.25, 0.36), BROWN, bevel=0)
    box((0.55, 0.12, 0.05), (0.75, 0.3, 0.37), RED, bevel=0.02, rot=(0, 0, 45))
    box((0.55, 0.12, 0.05), (0.75, 0.3, 0.37), RED, bevel=0.02, rot=(0, 0, -45))


def hud_store():
    prism(star_points(1.3, 0.6), 0.45, (0, 0, 1.3), GOLD, "M", rot=(90, 0, 0), bevel=0.08)


def hud_friends():
    for x, c in ((-0.6, TEAL), (0.6, ORANGE)):
        box((0.9, 0.6, 1.0), (x, 0, 0.6), c, bevel=0.2)
        ball(0.42, (x, 0, 1.5), (255, 205, 150))


def hud_bag():
    box((1.6, 1.0, 1.8), (0, 0, 1.0), (200, 90, 50), bevel=0.3)
    box((1.2, 0.3, 0.8), (0, -0.6, 0.7), (230, 120, 60), bevel=0.15)
    ring(0.4, 0.08, (0, 0, 2.0), BROWN, rot=(90, 0, 0))
    box((1.65, 0.1, 0.2), (0, -0.5, 1.4), GOLD, "M", bevel=0.04)


def hud_money():
    for i in range(3):
        box((2.0, 1.0, 0.2), (0, 0, 0.12 + i * 0.22), (80, 200, 80), bevel=0.03)
        box((0.4, 1.02, 0.21), (0, 0, 0.12 + i * 0.22), (230, 230, 200), bevel=0.01)
    cyl(0.4, 0.12, (0.6, -0.6, 0.9), GOLD, "M", rot=(70, 0, 0))


def hud_flask():
    ball(0.8, (0, 0, 0.8), (120, 230, 255), "G")
    ball(0.65, (0, 0, 0.7), (60, 230, 120), "N")
    cyl(0.25, 0.8, (0, 0, 1.8), (120, 230, 255), "G")
    cyl(0.3, 0.15, (0, 0, 2.2), BROWN)
    for x, z in ((0.25, 2.5), (-0.1, 2.85)):
        ball(0.12, (x, 0, z), (60, 230, 120), "N")


def hud_permit():
    box((1.8, 0.1, 2.0), (0, 0, 1.1), SAND, bevel=0.03)
    for z in (0.1, 2.1):
        cyl(0.18, 2.1, (0, 0, z), (200, 150, 80), rot=(0, 90, 0))
    cyl(0.35, 0.12, (0.4, -0.08, 0.6), RED, rot=(90, 0, 0))
    for i in range(3):
        box((1.1, 0.12, 0.08), (-0.1, -0.06, 1.7 - i * 0.3), BROWN, bevel=0)


def hud_box():
    box((2.0, 1.4, 1.2), (0, 0, 0.6), BROWN, bevel=0.08)
    box((2.1, 1.5, 0.5), (0, 0, 1.4), (170, 105, 60), bevel=0.15)
    for x in (-0.85, 0.85):
        box((0.15, 1.55, 1.7), (x, 0, 0.9), GOLD, "M", bevel=0.03)
    box((0.35, 0.15, 0.35), (0, -0.75, 1.1), GOLD, "M", bevel=0.05)


def hud_gift():
    box((1.8, 1.8, 1.4), (0, 0, 0.7), RED, bevel=0.06)
    box((2.0, 2.0, 0.35), (0, 0, 1.5), (220, 40, 50), bevel=0.06)
    box((0.3, 2.05, 1.85), (0, 0, 0.93), GOLD, "M", bevel=0.02)
    box((2.05, 0.3, 1.85), (0, 0, 0.93), GOLD, "M", bevel=0.02)
    for s in (-1, 1):
        ring(0.35, 0.1, (s * 0.35, 0, 1.9), GOLD, "M", rot=(90, 0, s * 20))


def hud_elevator():
    box((1.6, 1.0, 2.2), (0, 0, 1.1), TEAL, bevel=0.1)
    prism([(-0.5, 0), (0, 0.6), (0.5, 0), (0.2, 0), (0.2, -0.6), (-0.2, -0.6), (-0.2, 0)], 0.1, (0, -0.52, 1.2), GOLD, "M", rot=(90, 0, 0), bevel=0.02)


def hud_safe():
    # Coffre-fort : caisse d'acier, porte en façade (-Y), molette, poignée, charnières et pieds dorés
    box((2.2, 1.9, 2.2), (0, 0, 1.25), (95, 105, 125), "M", bevel=0.14)
    box((1.75, 0.12, 1.75), (0, -0.98, 1.25), (130, 140, 160), "M", bevel=0.06)
    cyl(0.42, 0.16, (-0.2, -1.08, 1.35), GOLD, "M", rot=(90, 0, 0), verts=32)
    cyl(0.16, 0.2, (-0.2, -1.14, 1.35), DARK, rot=(90, 0, 0), verts=24)
    for a in range(0, 360, 45):
        r = math.radians(a)
        box((0.07, 0.06, 0.14), (-0.2 + math.cos(r) * 0.42, -1.16, 1.35 + math.sin(r) * 0.42), DARK, bevel=0, rot=(0, -a + 90, 0))
    box((0.16, 0.2, 0.75), (0.55, -1.12, 1.25), GOLD, "M", bevel=0.05)
    for z in (0.65, 1.85):
        cyl(0.11, 0.35, (-0.92, -1.04, z), GOLD, "M", verts=16)
    for x in (-0.85, 0.85):
        for y in (-0.7, 0.7):
            box((0.3, 0.3, 0.18), (x, y, 0.09), DARK, bevel=0.04)


def _crate(color):
    def f():
        box((2.0, 2.0, 1.8), (0, 0, 0.9), color, bevel=0.1)
        box((2.1, 2.1, 0.4), (0, 0, 1.75), tuple(int(c * 0.75) for c in color), bevel=0.1)
        box((0.35, 2.12, 2.0), (0, 0, 0.95), WHITE, bevel=0.03)
        box((2.12, 0.35, 2.0), (0, 0, 0.95), WHITE, bevel=0.03)
        ring(0.3, 0.1, (-0.25, 0, 2.15), WHITE, rot=(90, 0, 25))
        ring(0.3, 0.1, (0.25, 0, 2.15), WHITE, rot=(90, 0, -25))
    return f


ICONS = {
    "hud_dig": hud_dig, "hud_museum": hud_museum, "hud_research": hud_research, "hud_index": hud_index,
    "hud_map": hud_map, "hud_store": hud_store, "hud_friends": hud_friends, "hud_bag": hud_bag,
    "hud_money": hud_money, "hud_flask": hud_flask, "hud_permit": hud_permit, "hud_box": hud_box,
    "hud_gift": hud_gift, "hud_elevator": hud_elevator, "hud_safe": hud_safe,
    "box_Basic": _crate((70, 200, 70)), "box_Rare": _crate((30, 140, 255)), "box_Epic": _crate((170, 70, 255)), "box_Legendary": _crate((255, 180, 0)),
}

# SCÈNE ---------------------------------------------------------------------------------------------


def clean():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for m in list(bpy.data.meshes):
        bpy.data.meshes.remove(m)
    _counter[0] = 0


def build(name):
    clean()
    fn = ITEMS.get(name) or ICONS[name]
    fn()


def bounds():
    lo = Vector((1e9, 1e9, 1e9))
    hi = Vector((-1e9, -1e9, -1e9))
    dg = bpy.context.evaluated_depsgraph_get()
    for o in bpy.data.objects:
        if o.type != "MESH":
            continue
        ev = o.evaluated_get(dg)
        for v in ev.data.vertices:
            w = ev.matrix_world @ v.co
            lo = Vector((min(lo.x, w.x), min(lo.y, w.y), min(lo.z, w.z)))
            hi = Vector((max(hi.x, w.x), max(hi.y, w.y), max(hi.z, w.z)))
    return lo, hi


def setup_render(size=512):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x = size
    sc.render.resolution_y = size
    sc.render.film_transparent = True
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.look = "None"
    sc.view_settings.exposure = 0.15
    try:
        sc.eevee.taa_render_samples = 32
    except Exception:
        pass
    world = bpy.data.worlds.new("W") if not sc.world else sc.world
    sc.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs[0].default_value = (1, 0.97, 0.9, 1)
    bg.inputs[1].default_value = 0.9


def add_lights_and_camera():
    lo, hi = bounds()
    center = (lo + hi) / 2
    radius = (hi - lo).length / 2
    # Contour sombre (coque inversée) : les icônes se détachent sur n'importe quel fond
    outline = bpy.data.materials.get("Outline") or bpy.data.materials.new("Outline")
    outline.use_nodes = True
    ob = outline.node_tree.nodes["Principled BSDF"]
    ob.inputs["Base Color"].default_value = (0.01, 0.01, 0.02, 1)
    ob.inputs["Roughness"].default_value = 1
    outline.use_backface_culling = True
    for o in list(bpy.data.objects):
        if o.type == "MESH":
            o.data.materials.append(outline)
            s = o.modifiers.new("Outline", "SOLIDIFY")
            s.thickness = -radius * 0.025
            s.use_flip_normals = True
            s.material_offset = len(o.data.materials) - 1
            s.use_rim = False
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.lens = 70
    cam = bpy.data.objects.new("Cam", cam_data)
    bpy.context.collection.objects.link(cam)
    direction = Vector((0.55, -1.0, 0.55)).normalized()
    fov = cam_data.angle
    dist = radius / math.sin(fov / 2) * 1.02
    cam.location = center + direction * dist
    look = center - cam.location
    cam.rotation_euler = look.to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.camera = cam
    for name, rot, energy, color in (
        ("Key", (50, 10, 35), 4.5, (1, 0.97, 0.9)),
        ("Fill", (60, -10, -120), 1.6, (0.8, 0.9, 1)),
        ("Rim", (-40, 0, 180), 2.5, (1, 1, 1)),
    ):
        ld = bpy.data.lights.new(name, "SUN")
        ld.energy = energy
        ld.color = color
        ld.angle = math.radians(8)
        lo_ = bpy.data.objects.new(name, ld)
        lo_.rotation_euler = [math.radians(a) for a in rot]
        bpy.context.collection.objects.link(lo_)


def render_icon(name):
    build(name)
    setup_render()
    add_lights_and_camera()
    os.makedirs(os.path.join(OUT, "icons"), exist_ok=True)
    bpy.context.scene.render.filepath = os.path.join(OUT, "icons", name + ".png")
    bpy.ops.render.render(write_still=True)


def export_fbx(name):
    build(name)
    os.makedirs(os.path.join(OUT, "fbx"), exist_ok=True)
    for o in bpy.data.objects:
        o.select_set(o.type == "MESH")
    bpy.ops.export_scene.fbx(
        filepath=os.path.join(OUT, "fbx", name + ".fbx"), use_selection=True, apply_unit_scale=True,
        apply_scale_options="FBX_SCALE_ALL", axis_forward="-Z", axis_up="Y", use_mesh_modifiers=True,
        mesh_smooth_type="FACE", add_leaf_bones=False, bake_space_transform=True,
    )


# Les objets du musée viennent tous de import_glb.py (modèles fournis par l'auteur) : ici seulement
# les icônes du HUD et des box. Les fonctions des anciens objets restent pour mémoire.
REPLACED = set(ITEMS)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["icons"]
    mode, names = argv[0], argv[1:]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if mode == "icons":
        for n in names or [k for k in list(ITEMS) + list(ICONS) if k not in REPLACED]:
            render_icon(n)
            print("ICON", n)
    elif mode == "fbx":
        for n in names or [k for k in ITEMS if k not in REPLACED]:
            export_fbx(n)
            print("FBX", n)


if __name__ == "__main__":
    main()
