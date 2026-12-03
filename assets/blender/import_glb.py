"""
Dig It! Treasure Museum — prépare les modèles 3D téléchargés (GLB, logos déjà effacés par
assets/models/clean_textures.py) pour Roblox.

Usage (depuis ce dossier) :
  blender --background --factory-startup --python import_glb.py -- [ids...]

Pour chaque objet de MODELS : import du GLB, une seule pièce, tournée (face avant vers -Y = -Z Roblox),
posée sur le sol, simplifiée (Roblox : 20 000 triangles max par MeshPart), couleurs « cuites » dans une
seule texture. Sorties :
  out/fbx/<id>.fbx           maillage seul (envoyé sur Roblox comme Model)
  out/textures/<id>.png      texture de couleur (envoyée comme Image, TextureID du MeshPart)
  out/icons/<id>.png         icône 512 px, même style que build_assets.py
"""
import bpy
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_assets as BA  # noqa: E402  (setup_render, add_lights_and_camera)

CLEAN = os.path.join(HERE, "..", "models", "clean")
OUT = os.path.join(HERE, "out")

# id de l'objet : (fichier GLB, triangles max, rotation XYZ en degrés appliquée après import, mode)
#   mode "tex"    : un seul matériau texturé → UV et texture d'origine
#   mode "bake"   : plusieurs matériaux → couleurs cuites dans une texture 1024
#   mode "colors" : pas de texture → une pièce par couleur, nommée NN_R_G_B_F (recolorée dans Roblox)
MODELS = {
    "r1_manette": ("8bitdo_gamepad", 8000, (0, 0, 0), "bake"),
    "r1_joystick": ("8bitdo_arcade_controller", 8000, (0, 0, 0), "tex"),
    "r1_poche": ("psx_-_gameboy", 8000, (0, 0, 0), "tex"),
    "r1_bois": ("atari_2600", 8000, (0, 0, 0), "bake"),
    "r1_grise": ("play_station", 8000, (0, 0, 0), "tex"),
    "r1_noire": ("beamstation_2", 8000, (0, 0, 0), "tex"),
    "r1_portable": ("ps_vita", 8000, (0, 0, -90), "bake"),
    "r1_blanche": ("play_station_4_-_white", 8000, (0, 0, 0), "bake"),
    "r1_tour": ("sony_playstation_5", 40000, (0, 0, 0), "colors"),
    # Lot 2 : manettes et consoles (région 1), ordinateurs, téléphones, matériel de PC (région 3)
    "r1_vague": ("playstation_5_dualsense", 8000, (0, 0, 180), "bake"),
    "r1_pad": ("sony_playstation_one_controller", 8000, (0, 0, 0), "tex"),
    "r1_croix": ("xbox_360_controller", 8000, (0, 0, 0), "tex"),
    "r1_pro": ("xbox_controller", 8000, (0, 0, 0), "tex"),
    "r1_boite": ("xbox_360_fat_low_poly", 8000, (0, 0, 0), "colors"),
    "r1_media": ("xbox_one_slim", 19000, (0, 0, 0), "bake"),
    "r1_monolithe": ("xbox_series_x", 20000, (0, 0, 0), "colors"),
    "r3_ordi": ("imac_g3_-_upgraded", 8000, (0, 0, 90), "colors"),
    "r3_brique": ("iphone_6_model", 8000, (0, 0, 0), "bake"),
    "r3_notch": ("iphone_x_kng", 4000, (0, 0, 0), "bake"),
    "r3_triple": ("apple_iphone_18_pro_max_burgundy_2026", 8000, (0, 0, 180), "colors"),
    "r3_portable": ("portable_computer_laptop_notebook_computer", 8000, (0, 0, -90), "bake"),
    "r3_alu": ("macbook", 8000, (0, 0, 0), "tex"),
    "r3_terminal": ("ibm_5110", 8000, (0, 0, 0), "bake"),
    "r3_clavier": ("hyperx_gaming_keyboard_low_poly", 8000, (0, 0, 0), "tex"),
    "r3_tour": ("free_gaming_pc", 10000, (0, 0, 0), "bake"),
    "r3_carte": ("rtx_3090_asus_rog_strix_white_edition_videocard", 30000, (0, 0, 0), "colors"),
    "r3_fauteuil": ("black_gaming_chair", 8000, (0, 0, 0), "tex"),
    # Lot 3
    "r1_mouvement": ("wii_console", 8000, (0, 0, 0), "tex"),
    "r1_gros": ("xbox_first_generation", 60000, (0, 0, 0), "colors"),
    "r3_tablette": ("apple_ipad_pro_2020", 10000, (-90, 0, 0), "colors"),
    "r5_vr": ("samsung_vr", 12000, (0, 0, 0), "colors"),
    "r3_ecran": ("model_curved_screen", 8000, (0, 0, -90), "colors"),
    # Lot 4 : r1_bois, r1_media, r1_monolithe, r3_notch, r3_tour remplacés (licences non commerciales) ; nouveaux objets
    "r3_clapet": ("flip_phone", 3000, (0, 0, 0), "tex"),
    "r4_souris": ("gaming_mouse", 10000, (0, 0, 0), "colors"),
    "r4_casque": ("wireless_gaming_headset", 10000, (0, 0, 0), "colors"),
    "r4_canette": ("red_bull_can", 4000, (0, 0, 0), "bake"),
    "r4_disque": ("disque_dur", 12000, (0, 0, 0), "colors"),
    "r4_micro": ("rca_44bx_microphone", 4000, (0, 0, 0), "tex"),
    "r4_tele": ("flat_tv_screen", 400, (0, 0, 0), "colors"),
    "r5_tablette": ("tablette", 2000, (0, 0, 0), "bake"),
    "r5_galaxy": ("samsung_galaxy_s21_ultra", 8000, (0, 0, 0), "bake"),
    "r5_drone": ("dji_mavic3", 12000, (0, 0, 0), "tex"),
    "r5_robot": ("humanoid_robot_ai", 15000, (0, 0, 0), "tex"),
    # Caisse des box (une seule pièce, teintée dans le jeu selon la rareté de la box)
    "box_crate": ("crate", 4000, (0, 0, 0), "colors"),
    # Foreuse de l'arrière-boutique (pointe vers le bas ; mèche teintée dans le jeu selon sa rareté)
    "drill": ("core_drill", 8000, (180, 0, 0), "colors"),
}
# Icônes des box : la caisse dans la couleur de chaque rareté (Config.Rarity, sRGB)
BOX_ICONS = {
    "box_Basic": (70, 215, 60),
    "box_Rare": (20, 160, 255),
    "box_Epic": (180, 60, 255),
    "box_Legendary": (255, 180, 0),
}
# Pièces retirées (nom du matériau) : sol du décor, logo en relief
DROP = {
    "r1_noire": ("Material",),
    "r1_blanche": ("Color_I11", "Color_008"),
    "r4_casque": ("Logo",),
    "r1_bois": ("cartridge_mat", "joystick_mat", "cable_and_connector_mat", "plugs_mat"),
    "r1_monolithe": ("Material.001", "Material.002"),
    "r3_triple": ("COLOUR_Cherry_Apple", "COLOUR_Cherry_Backpanel"),
    "r3_carte": ("ROGlogo1", "ROGSTRIX", "GEFARCERTX", "ROGlogo", "ROGtextur", "Curve"),
    "r3_tablette": ("Material.002",),
    "r1_gros": ("Gray",),
    "r3_portable": ("Niraj_01", "Niraj_02", "Niraj_03", "Niraj_04", "Niraj_Ha", "Niraj_Pa", "Niraj_Sh", "Niraj_Sk"),
}
# Couleur (linéaire) des pièces sans couleur dans le GLB, mode « colors »
DEFAULT_COLOR = {}
# Couleur (linéaire) imposée à certains matériaux, mode « colors »
COLOR_OVERRIDE = {"drill": {"DRILL_GOLD": (1.0, 0.45, 0.02), "Drill_handle": (0.03, 0.03, 0.035)}, "r1_media": {"Material": (0.75, 0.75, 0.74), "Material.007": (0.75, 0.75, 0.74)}}
# Couleur de base de chaque matériau, lue dans le GLB (plus sûr que les nœuds créés par l'import)
FACTORS = {}


def read_factors(path):
    import json
    import struct
    data = open(path, "rb").read()
    n = struct.unpack("<I", data[12:16])[0]
    j = json.loads(data[20:20 + n])
    FACTORS.clear()
    for m in j.get("materials", []):
        f = m.get("pbrMetallicRoughness", {}).get("baseColorFactor")
        if f and m.get("name"):
            FACTORS[m["name"]] = tuple(f[:3])


def tri_count(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def decimate(obj, max_tris):
    select_only([obj])
    t = tri_count(obj)
    if t > max_tris:
        d = obj.modifiers.new("Decimate", "DECIMATE")
        d.ratio = max_tris / t * 0.97
        d.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier="Decimate")
    obj.modifiers.new("Tri", "TRIANGULATE")
    bpy.ops.object.modifier_apply(modifier="Tri")


def select_only(objs, active=None):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = active or (objs[0] if objs else None)


def load(item):
    glb, max_tris, rot, mode = MODELS[item]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(CLEAN, glb + ".glb"))
    read_factors(os.path.join(CLEAN, glb + ".glb"))
    drop = DROP.get(item, ())
    for o in [o for o in bpy.data.objects if o.type == "MESH"]:
        mats = [m.name for m in o.data.materials if m]
        if mats and all(n in drop or n.split(".")[0] in drop for n in mats):
            bpy.data.objects.remove(o, do_unlink=True)
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    # Une seule pièce, transformations appliquées
    for o in meshes:
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = mw
    for o in [o for o in bpy.data.objects if o.type != "MESH"]:
        bpy.data.objects.remove(o, do_unlink=True)
    select_only(meshes)
    bpy.ops.object.make_single_user(object=True, obdata=True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    # UV commune : avant de joindre, chaque maillage doit avoir sa carte UV au même nom
    for o in meshes:
        if not o.data.uv_layers:
            o.data.uv_layers.new(name="UVMap")
        o.data.uv_layers[0].name = "UVMap"
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = item
    select_only([obj])
    obj.rotation_mode = "XYZ"  # l'import glTF met les objets en quaternions
    obj.rotation_euler = [math.radians(a) for a in rot]
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    # Taille : plus grande dimension = 2 ; posé au sol, centré
    dims = obj.dimensions
    s = 2 / max(dims)
    obj.scale = (s, s, s)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    off = ((min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2, min(zs))
    for v in obj.data.vertices:
        v.co.x -= off[0]
        v.co.y -= off[1]
        v.co.z -= off[2]
    # Simplification
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=0.0005)
    bpy.ops.object.mode_set(mode="OBJECT")
    if mode != "colors":  # mode « colors » : simplifié pièce par pièce (limite Roblox par MeshPart)
        decimate(obj, max_tris)
    bpy.context.view_layer.update()
    return obj, mode


def single_material(obj, item, img):
    """Matériau unique avec la texture donnée (pour l'icône)."""
    mat = bpy.data.materials.new(item)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.6
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = img
    nt.links.new(tn.outputs["Color"], bsdf.inputs["Base Color"])
    obj.data.materials.clear()
    obj.data.materials.append(mat)


def save_image(img, item, max_size=1024):
    os.makedirs(os.path.join(OUT, "textures"), exist_ok=True)
    out = img.copy()
    w, h = out.size
    if max(w, h) > max_size:
        k = max_size / max(w, h)
        out.scale(int(w * k), int(h * k))
    out.filepath_raw = os.path.join(OUT, "textures", item + ".png")
    out.file_format = "PNG"
    out.save()


def keep_texture(obj, item):
    """Mode « tex » : un seul matériau avec sa texture de couleur, gardée telle quelle."""
    img = None
    for mat in obj.data.materials:
        for n in (mat.node_tree.nodes if mat else []):
            if n.type == "BSDF_PRINCIPLED":
                link = n.inputs["Base Color"].links
                node = link[0].from_node if link else None
                while node and node.type != "TEX_IMAGE" and node.inputs:
                    ins = [i for i in node.inputs if i.is_linked]
                    node = ins[0].links[0].from_node if ins else None
                if node and node.type == "TEX_IMAGE":
                    img = node.image
    assert img, "pas de texture de couleur pour " + item
    save_image(img, item)
    single_material(obj, item, img)


def split_colors(obj, item):
    """Mode « colors » : une pièce par couleur, nommée NN_R_G_B_F pour tools/ImportItemModels.luau.
    Les matériaux de même couleur sont réunis ; MODELS[item][1] = triangles pour tout l'objet,
    partagés entre les pièces (Roblox : 20 000 max par pièce)."""
    select_only([obj])
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.separate(type="MATERIAL")
    bpy.ops.object.mode_set(mode="OBJECT")
    # Pièce trop grosse pour Roblox : coupée en morceaux détachés, regroupés plus bas
    for o in [o for o in bpy.data.objects if o.type == "MESH" and tri_count(o) > 19000]:
        select_only([o])
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.separate(type="LOOSE")
        bpy.ops.object.mode_set(mode="OBJECT")
    groups = {}
    for o in [o for o in bpy.data.objects if o.type == "MESH"]:
        mat = o.data.materials[o.data.polygons[0].material_index] if o.data.polygons else None
        col, flag = (0.8, 0.8, 0.8), "P"
        if mat:
            bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
            if bsdf:
                col = tuple(bsdf.inputs["Base Color"].default_value)[:3]
                if bsdf.inputs["Metallic"].default_value > 0.5:
                    flag = "M"
                em = bsdf.inputs.get("Emission Strength")
                ec = bsdf.inputs.get("Emission Color")
                if em and em.default_value > 0 and ec and not ec.is_linked and max(ec.default_value[:3]) > 0.1:
                    flag = "N"
            if mat.name.split(".")[0] == "Light":
                flag = "N"
            base = mat.name if mat.name in FACTORS else mat.name.rsplit(".", 1)[0]
            if base in COLOR_OVERRIDE.get(item, {}):
                col = COLOR_OVERRIDE[item][base]
            elif base in FACTORS:
                col = FACTORS[base]
            elif item in DEFAULT_COLOR:
                col = DEFAULT_COLOR[item]
        srgb = [255 * (c * 12.92 if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055) for c in col]
        srgb = tuple(max(22, min(255, round(c))) for c in srgb)  # pas de noir pur (illisible en jeu)
        key = (tuple(c // 6 for c in srgb), flag)
        groups.setdefault(key, []).append((o, srgb, flag, col))
    # Une couleur peut donner plusieurs pièces : chaque pièce ≤ 19 000 triangles avant simplification
    chunks = []
    for objs in groups.values():
        cur, n = [], 0
        for x in sorted(objs, key=lambda x: -tri_count(x[0])):
            t = tri_count(x[0])
            if cur and n + t > 19000:
                chunks.append(cur)
                cur, n = [], 0
            cur.append(x)
            n += t
        chunks.append(cur)
    parts = []
    for objs in chunks:
        o, srgb, flag, col = objs[0]
        if len(objs) > 1:
            select_only([x[0] for x in objs], o)
            bpy.ops.object.join()
        o.data.materials.clear()
        m = bpy.data.materials.new("c")
        m.diffuse_color = (*col, 1)
        m.use_nodes = True
        m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*col, 1)
        o.data.materials.append(m)
        parts.append((o, srgb, flag))
    total = sum(tri_count(o) for o, _, _ in parts) or 1
    budget = MODELS[item][1]
    for i, (o, srgb, flag) in enumerate(parts):
        decimate(o, min(19000, max(400, int(budget * tri_count(o) / total))))
        o.name = "%02d_%d_%d_%d_%s" % (i + 1, srgb[0], srgb[1], srgb[2], flag)
    return [o for o, _, _ in parts]


def bake(obj, item, tex_size=1024):
    me = obj.data
    src_uv = me.uv_layers[0]
    bake_uv = me.uv_layers.new(name="Bake")
    me.uv_layers.active = bake_uv
    src_uv.active_render = True
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004, scale_to_bounds=True)
    bpy.ops.uv.pack_islands(rotate=True, margin=0.004)
    bpy.ops.object.mode_set(mode="OBJECT")
    img = bpy.data.images.new(item + "_tex", tex_size, tex_size)
    for mat in me.materials:
        if not mat:
            continue
        mat.use_nodes = True
        nt = mat.node_tree
        for n in nt.nodes:
            if n.type == "BSDF_PRINCIPLED":
                # La passe « couleur diffuse » vaut base × (1 − métal) : on enlève le métal et la transmission
                n.inputs["Metallic"].default_value = 0
                for l in list(n.inputs["Metallic"].links):
                    nt.links.remove(l)
                if "Transmission Weight" in n.inputs:
                    n.inputs["Transmission Weight"].default_value = 0
            if n.type == "TEX_IMAGE" and not n.inputs["Vector"].is_linked:
                uvn = nt.nodes.new("ShaderNodeUVMap")
                uvn.uv_map = "UVMap"
                nt.links.new(uvn.outputs["UV"], n.inputs["Vector"])
        tgt = nt.nodes.new("ShaderNodeTexImage")
        tgt.image = img
        nt.nodes.active = tgt
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 4
    sc.cycles.device = "CPU"
    sc.render.bake.use_pass_direct = False
    sc.render.bake.use_pass_indirect = False
    sc.render.bake.use_pass_color = True
    sc.render.bake.margin = 6
    select_only([obj])
    bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, use_clear=True, margin=6)
    os.makedirs(os.path.join(OUT, "textures"), exist_ok=True)
    img.filepath_raw = os.path.join(OUT, "textures", item + ".png")
    img.file_format = "PNG"
    img.save()
    # La carte UV « Bake » devient la seule
    me.uv_layers.remove(me.uv_layers["UVMap"])
    me.uv_layers["Bake"].active_render = True
    single_material(obj, item, img)


def export(objs, item):
    os.makedirs(os.path.join(OUT, "fbx"), exist_ok=True)
    select_only(objs)
    bpy.ops.export_scene.fbx(
        filepath=os.path.join(OUT, "fbx", item + ".fbx"), use_selection=True, apply_unit_scale=True,
        apply_scale_options="FBX_SCALE_ALL", axis_forward="-Z", axis_up="Y", use_mesh_modifiers=True,
        mesh_smooth_type="FACE", add_leaf_bones=False, bake_space_transform=True, path_mode="STRIP",
    )


def icon(item):
    BA.setup_render()
    BA.add_lights_and_camera()
    os.makedirs(os.path.join(OUT, "icons"), exist_ok=True)
    bpy.context.scene.render.filepath = os.path.join(OUT, "icons", item + ".png")
    bpy.ops.render.render(write_still=True)


def box_icons(parts):
    """Une icône par rareté de box : même caisse, teintée."""
    BA.setup_render()
    BA.add_lights_and_camera()
    os.makedirs(os.path.join(OUT, "icons"), exist_ok=True)
    for name, rgb in BOX_ICONS.items():
        lin = tuple(((c / 255 + 0.055) / 1.055) ** 2.4 for c in rgb)
        for o in parts:
            m = o.data.materials[0]
            m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*lin, 1)
        bpy.context.scene.render.filepath = os.path.join(OUT, "icons", name + ".png")
        bpy.ops.render.render(write_still=True)
        print("BOXICON", name)


def front_view(item):
    """Vue de face (caméra côté -Y = devant dans Roblox) pour vérifier l'orientation."""
    cam_data = bpy.data.cameras.new("Front")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 2.4
    cam = bpy.data.objects.new("Front", cam_data)
    bpy.context.collection.objects.link(cam)
    cam.location = (0, -6, 1)
    cam.rotation_euler = (math.radians(90), 0, 0)
    old = bpy.context.scene.camera
    bpy.context.scene.camera = cam
    os.makedirs(os.path.join(OUT, "check"), exist_ok=True)
    bpy.context.scene.render.resolution_x = bpy.context.scene.render.resolution_y = 256
    bpy.context.scene.render.filepath = os.path.join(OUT, "check", item + "_front.png")
    bpy.ops.render.render(write_still=True)
    bpy.context.scene.camera = old


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for item in argv or list(MODELS):
        obj, mode = load(item)
        tris = tri_count(obj)
        dims = tuple(round(d, 2) for d in obj.dimensions)
        parts = [obj]
        if mode == "tex":
            keep_texture(obj, item)
        elif mode == "bake":
            bake(obj, item)
        else:
            parts = split_colors(obj, item)
        export(parts, item)
        if item == "box_crate":
            box_icons(parts)
            continue
        icon(item)
        front_view(item)
        print("MODEL", item, mode, "tris", tris, "dims", dims, "parts", len(parts))


if __name__ == "__main__":  # (importé par drill_icon.py : ne rien lancer)
    main()
