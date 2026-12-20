"""Cut Poly Haven's fir_tree_01 down to game levels.
Run: blender -b --disable-autoexec fir_tree_01_1k.blend --python reduce_fir.py -- <out dir>
For each of the three trees in the file (a, b, c) this writes a close-up model and a
middle-distance model as .glb, built from the file's own lightest version (LOD2)."""
import bpy, bmesh, sys, os, random
import numpy as np
from mathutils import Vector

out_dir = sys.argv[sys.argv.index("--") + 1]
os.makedirs(out_dir, exist_ok=True)
SLOTS = ["trunk", "bark", "twig"]
mats = {}
for slot in SLOTS:
    mats[slot] = bpy.data.materials.new(slot)


def tri_count(me):
    return sum(len(p.vertices) - 2 for p in me.polygons)


def real_uvs(me):
    """The trees store UVs as a plain 3D attribute; turn it into a proper UV layer so
    that decimation respects seams and the exporter writes it."""
    if me.uv_layers:
        return
    attr = me.attributes.get("UVMap")
    if attr is None:
        raise RuntimeError("no UVs on " + me.name)
    flat = np.zeros(len(me.loops) * 3, dtype=np.float32)
    attr.data.foreach_get("vector", flat)
    uv = flat.reshape(-1, 3)[:, :2].copy()
    me.attributes.remove(attr)
    layer = me.uv_layers.new(name="UVMap")
    layer.data.foreach_set("uv", uv.reshape(-1))


def part(src, keep):
    """A copy of src's mesh holding only the faces whose material name passes keep()."""
    me = src.data.copy()
    real_uvs(me)
    names = [m.name if m else "" for m in me.materials]
    bm = bmesh.new()
    bm.from_mesh(me)
    drop = [f for f in bm.faces if not keep(names[f.material_index])]
    bmesh.ops.delete(bm, geom=drop, context='FACES')
    bm.to_mesh(me)
    bm.free()
    return me


def decimated(me, target_tris, name):
    """me collapsed to about target_tris triangles."""
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    now = max(tri_count(me), 1)
    if target_tris < now:
        mod = ob.modifiers.new("dec", 'DECIMATE')
        mod.ratio = max(target_tris / now, 0.0005)
        mod.use_collapse_triangulate = True
    dg = bpy.context.evaluated_depsgraph_get()
    out = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    bpy.data.objects.remove(ob)
    return out


def islands(me):
    """The separate pieces (twig cards) of a mesh: lists of face indices."""
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    seen = set()
    out = []
    for f in bm.faces:
        if f.index in seen:
            continue
        stack = [f]
        seen.add(f.index)
        group = []
        while stack:
            g = stack.pop()
            group.append(g.index)
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in seen:
                        seen.add(h.index)
                        stack.append(h)
        out.append(group)
    bm.free()
    return out


def soft_normal(centre, face_normal, axis_xy):
    """Foliage shades better with normals that lean outwards from the trunk."""
    outward = Vector((centre.x - axis_xy[0], centre.y - axis_xy[1], 0.0))
    if outward.length > 1e-4:
        outward.normalize()
    n = face_normal * 0.45 + outward * 0.6 + Vector((0, 0, 0.35))
    if n.length < 1e-5:
        n = Vector((0, 0, 1))
    return n.normalized()


def set_soft_normals(me, axis_xy):
    """Foliage shades better with smooth normals that lean outwards from the trunk and
    upwards, as if the crown were one rounded shape, than with each card's own."""
    out = []
    for v in me.vertices:
        d = Vector((v.co.x - axis_xy[0], v.co.y - axis_xy[1], 0.0))
        r = d.length
        if r > 1e-4:
            d /= r
        n = d * min(r / 1.5, 1.0) * 0.75 + Vector((0, 0, 0.45))
        out.append(tuple(n.normalized()))
    me.normals_split_custom_set_from_vertices(out)
    me.update()


def keep_pieces(me, test):
    """me with only the separate pieces for which test(triangles, length) is true."""
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    seen = set()
    drop = []
    for f in bm.faces:
        if f.index in seen:
            continue
        stack = [f]
        seen.add(f.index)
        group = []
        while stack:
            g = stack.pop()
            group.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in seen:
                        seen.add(h.index)
                        stack.append(h)
        tris = sum(len(g.verts) - 2 for g in group)
        pts = np.array([v.co[:] for g in group for v in g.verts])
        length = float(np.linalg.norm(pts.max(axis=0) - pts.min(axis=0)))
        if not test(tris, length):
            drop.extend(group)
    bmesh.ops.delete(bm, geom=drop, context='FACES')
    out = bpy.data.meshes.new(me.name + "_kept")
    bm.to_mesh(out)
    bm.free()
    return out


def twig_level(twig_me, axis_xy, rng, keep_small, grow_small, keep_large, grow_large, as_quads):
    """Rebuild the twig cards: thin them out, enlarge what is kept, and optionally
    flatten each card to the single rectangle of the texture it shows."""
    uv = twig_me.uv_layers.active.data
    verts = twig_me.vertices
    polys = twig_me.polygons
    new_v, new_f, new_uv, new_n = [], [], [], []
    kept = 0
    for group in islands(twig_me):
        tris = sum(len(polys[i].vertices) - 2 for i in group)
        large = tris >= 5
        if rng.random() > (keep_large if large else keep_small):
            continue
        grow = grow_large if large else grow_small
        kept += 1
        pts, uvs = [], []
        for i in group:
            p = polys[i]
            for li in p.loop_indices:
                pts.append(verts[twig_me.loops[li].vertex_index].co)
                uvs.append(uv[li].uv)
        P = np.array(pts)
        U = np.array(uvs)
        centre = Vector(P.mean(axis=0))
        normal = Vector((0, 0, 0))
        for i in group:
            normal += polys[i].normal * polys[i].area
        normal = normal.normalized() if normal.length > 1e-9 else Vector((0, 0, 1))
        n = soft_normal(centre, normal, axis_xy)
        if as_quads:
            # Best flat fit of the card: position as a linear function of its UV.
            A = np.column_stack([U, np.ones(len(U))])
            M, *_ = np.linalg.lstsq(A, P, rcond=None)
            u0, v0 = U.min(axis=0)
            u1, v1 = U.max(axis=0)
            corners = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
            base = len(new_v)
            for (cu, cv) in corners:
                pos = Vector(np.array([cu, cv, 1.0]) @ M)
                new_v.append(centre + (pos - centre) * grow)
                new_n.append(n)
            new_f.append((base, base + 1, base + 2, base + 3))
            new_uv.extend(corners)
        else:
            remap = {}
            for i in group:
                p = polys[i]
                face = []
                for li in p.loop_indices:
                    vi = twig_me.loops[li].vertex_index
                    key = (vi, round(uv[li].uv.x, 5), round(uv[li].uv.y, 5))
                    if key not in remap:
                        remap[key] = len(new_v)
                        new_v.append(centre + (verts[vi].co - centre) * grow)
                        new_n.append(n)
                    face.append(remap[key])
                    new_uv.append(tuple(uv[li].uv))
                new_f.append(tuple(face))
    me = bpy.data.meshes.new("twigs")
    me.from_pydata([tuple(v) for v in new_v], [], new_f)
    layer = me.uv_layers.new(name="UVMap")
    for li, t in enumerate(new_uv):
        layer.data[li].uv = t
    me.normals_split_custom_set_from_vertices([tuple(x) for x in new_n])
    me.update()
    return me, kept


def assemble(name, parts):
    """Join {slot: mesh} into one object with the three material slots, and export it."""
    obs = []
    for slot, me in parts.items():
        me.materials.clear()
        me.materials.append(mats[slot])
        for p in me.polygons:
            p.material_index = 0
        ob = bpy.data.objects.new(name + "_" + slot, me)
        bpy.context.scene.collection.objects.link(ob)
        obs.append(ob)
    for ob in bpy.context.scene.objects:
        ob.select_set(False)
    for ob in obs:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.object.join()
    joined = bpy.context.view_layer.objects.active
    joined.name = name
    per = {}
    for p in joined.data.polygons:
        s = joined.data.materials[p.material_index].name
        per[s] = per.get(s, 0) + len(p.vertices) - 2
    path = os.path.join(out_dir, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True,
        export_materials='EXPORT', export_normals=True, export_texcoords=True,
        export_yup=True, export_apply=True, export_animations=False, export_cameras=False, export_lights=False)
    print("REDUCE %-12s %6d tris %s  dims (%.1f %.1f %.1f)  %d KB" % (name, sum(per.values()), per, *joined.dimensions, os.path.getsize(path) // 1024))
    bpy.data.objects.remove(joined)


for variant in "abc":
    src = bpy.data.objects["fir_tree_01_%s_LOD2" % variant]
    rng = random.Random(100 + ord(variant))
    trunk = part(src, lambda n: "trunk" in n)
    bark = part(src, lambda n: n.endswith("_bark"))
    dead = part(src, lambda n: "dead" in n)
    twig = part(src, lambda n: "twig" in n)
    # The trunk's axis, for outward-leaning foliage normals.
    co = np.array([v.co for v in trunk.vertices])
    axis_xy = (float(np.median(co[:, 0])), float(np.median(co[:, 1])))
    print("REDUCE source %s: trunk %d bark %d dead %d twig %d, axis %.2f %.2f, base z %.2f" % (
        variant, tri_count(trunk), tri_count(bark), tri_count(dead), tri_count(twig), axis_xy[0], axis_xy[1], float(co[:, 2].min())))

    # Close up.
    near_twigs, n_near = twig_level(twig, axis_xy, rng, 0.55, 1.28, 1.0, 1.0, False)
    near_twigs = decimated(near_twigs, int(tri_count(near_twigs) * 0.72), "t")
    set_soft_normals(near_twigs, axis_xy)
    # Branches: keep the boughs and leave out the hundreds of short stems, which the
    # foliage hides. (Collapsing them instead leaves stray triangles.) Keep the longer
    # half of the dead branches on the lower trunk; they share the bark surface.
    near_bark = keep_pieces(bark, lambda tris, length: tris >= 40)
    dead_lengths = []
    keep_pieces(dead, lambda tris, length: dead_lengths.append(length) or True)
    cut = float(np.median(dead_lengths)) if dead_lengths else 0.0
    near_dead = keep_pieces(dead, lambda tris, length: length >= cut)
    bm = bmesh.new(); bm.from_mesh(near_bark); bm.from_mesh(near_dead); bm.to_mesh(near_bark); bm.free()
    assemble("fir_%s_near" % variant, {"trunk": decimated(trunk, 2000, "k"), "bark": near_bark, "twig": near_twigs})

    # Middle distance: cards flattened to single rectangles, thinned and enlarged.
    mid_twigs, n_mid = twig_level(twig, axis_xy, rng, 0.07, 2.4, 0.62, 1.28, True)
    set_soft_normals(mid_twigs, axis_xy)
    assemble("fir_%s_mid" % variant, {"trunk": decimated(trunk, 180, "k"), "twig": mid_twigs})
    print("REDUCE cards kept: near %d, mid %d" % (n_near, n_mid))
