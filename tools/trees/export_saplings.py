"""Export Poly Haven's small saplings whole, for baking their cards in the game engine.
  blender -b --disable-autoexec <fir_sapling or pine_sapling_small>.blend --python export_saplings.py -- <out dir>"""
import bpy, sys, os
import numpy as np
out_dir = sys.argv[sys.argv.index("--") + 1]
os.makedirs(out_dir, exist_ok=True)
names = {"bark": bpy.data.materials.new("bark"), "twig": bpy.data.materials.new("twig")}
for ob in list(bpy.data.objects):
    if ob.type != 'MESH' or "sapling" not in ob.name:
        continue
    me = ob.data
    if not me.uv_layers:
        attr = me.attributes.get("UVMap")
        flat = np.zeros(len(me.loops) * 3, dtype=np.float32)
        attr.data.foreach_get("vector", flat)
        uv = flat.reshape(-1, 3)[:, :2].copy()
        me.attributes.remove(attr)
        me.uv_layers.new(name="UVMap").data.foreach_set("uv", uv.reshape(-1))
    for i, m in enumerate(me.materials):
        me.materials[i] = names["twig"] if "twig" in m.name else names["bark"]
    for o in bpy.context.scene.objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    loc = ob.location.copy()
    ob.location = (0, 0, 0)
    path = os.path.join(out_dir, ob.name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_materials='EXPORT',
        export_normals=True, export_texcoords=True, export_yup=True, export_apply=True, export_animations=False)
    ob.location = loc
    print("EXPORT %s dims (%.2f %.2f %.2f) %d KB" % (ob.name, *ob.dimensions, os.path.getsize(path) // 1024))
