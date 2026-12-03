"""
Icône « design » de la foreuse (bouton Drills du menu My Museum) : le modèle 3D de la foreuse
(core_drill, comme dans le jeu), penché en train de creuser, mèche dorée, cailloux qui volent.
Sortie : out/icons/ui_drill.png (512 px, fond transparent). Les étincelles et le contour épais
sont ajoutés ensuite par finish_drill_icon.py (PIL).

Usage (depuis ce dossier) :
  "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --factory-startup --python drill_icon.py
  python -I finish_drill_icon.py
"""
import bpy
import math
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_assets as BA  # noqa: E402
import import_glb as IG  # noqa: E402


def mat(name, rgb, rough=0.35, metal=0.0, emit=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    col = (BA.lin(rgb[0]), BA.lin(rgb[1]), BA.lin(rgb[2]), 1)
    b.inputs["Base Color"].default_value = col
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emit:
        b.inputs["Emission Color"].default_value = col
        b.inputs["Emission Strength"].default_value = emit
    return m


def main():
    obj, _ = IG.load("drill")
    parts = IG.split_colors(obj, "drill")
    # Couleurs de l'icône : mèche or vif (métal brillant), poignée gris-bleu foncé (pas noire : lisible)
    gold = mat("Gold", (255, 196, 30), rough=0.3, metal=0.2, emit=0.12)
    handle = mat("Handle", (70, 78, 98), rough=0.4)
    for o in parts:
        c = o.data.materials[0].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value
        o.data.materials.clear()
        o.data.materials.append(gold if c[0] > 0.3 else handle)
    # Une seule pièce, penchée : la pointe vers le bas à gauche, comme si elle creusait
    IG.select_only(parts)
    if len(parts) > 1:
        bpy.ops.object.join()
    drill = bpy.context.view_layer.objects.active
    drill.rotation_mode = "XYZ"
    drill.rotation_euler = (math.radians(-12), math.radians(-32), math.radians(8))
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    bpy.context.view_layer.update()
    # La pointe = point le plus bas : cailloux qui volent autour
    tip = min((drill.matrix_world @ v.co for v in drill.data.vertices), key=lambda p: p.z)
    rock_m = [mat("Rock1", (150, 100, 60), rough=0.8), mat("Rock2", (115, 75, 45), rough=0.8), mat("Rock3", (185, 135, 85), rough=0.8)]
    random.seed(7)
    for i, (dx, dz, s) in enumerate(((-0.42, 0.05, 0.13), (0.38, 0.12, 0.11), (-0.22, -0.12, 0.09), (0.25, -0.1, 0.08), (-0.55, 0.28, 0.07), (0.5, 0.32, 0.06))):
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=s, location=(tip.x + dx, tip.y - 0.1, tip.z + 0.12 + dz))
        r = bpy.context.active_object
        r.rotation_euler = (random.random() * 3, random.random() * 3, random.random() * 3)
        r.scale = (1, 0.85 + random.random() * 0.3, 0.75 + random.random() * 0.3)
        r.data.materials.append(rock_m[i % 3])
        # caillou irrégulier : sommets poussés au hasard
        for v in r.data.vertices:
            v.co *= 0.8 + random.random() * 0.4
    BA.setup_render(512)
    BA.add_lights_and_camera()
    # Moins de lumière ambiante que les autres icônes : la spirale de la mèche ressort
    bpy.context.scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0.7
    # Caméra plus de face (la foreuse est déjà penchée), image un peu plus serrée
    cam = bpy.context.scene.camera
    lo, hi = BA.bounds()
    center = (lo + hi) / 2
    radius = (hi - lo).length / 2
    from mathutils import Vector
    d = Vector((0.25, -1.0, 0.3)).normalized()
    cam.location = center + d * (radius / math.sin(cam.data.angle / 2) * 0.92)
    cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
    os.makedirs(os.path.join(HERE, "out", "icons"), exist_ok=True)
    bpy.context.scene.render.filepath = os.path.join(HERE, "out", "icons", "ui_drill_raw.png")
    bpy.ops.render.render(write_still=True)
    print("DRILL ICON OK")


main()
