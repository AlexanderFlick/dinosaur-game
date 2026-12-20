"""Cut one of Poly Haven's "Pine Forest" trees down to game levels.

  blender -b --disable-autoexec <file>.blend --python reduce_tree.py -- <asset> <out dir>

<asset> is one of the names in ASSETS below. For each tree in the file (a, b, c) this
writes a close-up model and a middle-distance model as .glb, built from the file's own
lightest version (LOD2). assets/trees/README.md explains the choices."""
import bpy, bmesh, sys, os, random
import numpy as np
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
asset, out_dir = args[0], args[1]
os.makedirs(out_dir, exist_ok=True)

# For each asset: how to find its parts by material name, and how hard to cut.
#   stem_tris   foliage pieces with more triangles than this are bare stems and cones,
#               not needle cards, and are left out (pines only)
#   large_from  cards with at least this many triangles count as "large"
#   bough       keep branch pieces at least this long, in metres
#   near/mid    (share of small cards kept, how much they grow, the same for large cards)
ASSETS = {
    "fir": dict(objects="fir_tree_01_%s_LOD2",
        trunk=lambda n: "trunk" in n, wood=lambda n: n.endswith("_bark"), dead=lambda n: "dead" in n, twig=lambda n: "twig" in n,
        stem_tris=None, large_from=5, bough=0.0, bough_tris=40, trunk_near=2000, trunk_mid=180,
        near=(0.55, 1.28, 1.0, 1.0), near_quads=False, near_decimate=0.72, mid=(0.07, 2.4, 0.62, 1.28)),
    "pine": dict(objects="pine_tree_01_%s_LOD2",
        trunk=lambda n: "trunk" in n, wood=lambda n: n.endswith("_bark"), dead=lambda n: "dead" in n, twig=lambda n: "twig" in n,
        stem_tris=13, large_from=99, bough=0.0, bough_tris=60, trunk_near=2000, trunk_mid=180,
        near=(0.7, 1.2, 1.0, 1.0), near_quads=True, near_decimate=None, mid=(0.12, 2.6, 1.0, 1.0)),
    "fir_young": dict(objects="fir_sapling_medium_%s_LOD2",
        trunk=None, wood=lambda n: n.endswith("_branches"), dead=lambda n: "dead" in n, twig=lambda n: "twigs" in n,
        stem_tris=None, large_from=5, bough=1.0, bough_tris=40, trunk_near=1100, trunk_mid=120,
        near=(1.0, 1.0, 1.0, 1.0), near_quads=False, near_decimate=None, mid=(0.25, 1.9, 0.7, 1.2)),
    "pine_young": dict(objects="pine_sapling_medium_%s_LOD2",
        trunk=None, wood=lambda n: n.endswith("_bark"), dead=lambda n: "dead" in n, twig=lambda n: n.endswith("_twig"),
        stem_tris=13, large_from=99, bough=1.3, bough_tris=40, trunk_near=1400, trunk_mid=120,
        near=(0.7, 1.2, 1.0, 1.0), near_quads=True, near_decimate=None, mid=(0.14, 2.5, 1.0, 1.0)),
}
cfg = ASSETS[asset]
mats = {slot: bpy.data.materials.new(slot) for slot in ("trunk", "bark", "twig")}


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


def pieces(bm):
    """The separate pieces of a mesh: lists of faces."""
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
            group.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in seen:
                        seen.add(h.index)
                        stack.append(h)
        out.append(group)
    return out


def keep_pieces(me, test):
    """me with only the separate pieces for which test(triangles, length, rank) is true.
    rank is 0 for the piece with the most triangles."""
    bm = bmesh.new()
    bm.from_mesh(me)
    groups = pieces(bm)
    sizes = [sum(len(g.verts) - 2 for g in group) for group in groups]
    order = sorted(range(len(groups)), key=lambda i: -sizes[i])
    rank = {i: r for r, i in enumerate(order)}
    drop = []
    for i, group in enumerate(groups):
        pts = np.array([v.co[:] for g in group for v in g.verts])
        length = float(np.linalg.norm(pts.max(axis=0) - pts.min(axis=0)))
        if not test(sizes[i], length, rank[i]):
            drop.extend(group)
    bmesh.ops.delete(bm, geom=drop, context='FACES')
    out = bpy.data.meshes.new(me.name + "_kept")
    bm.to_mesh(out)
    bm.free()
    return out


def merged(a, b):
    bm = bmesh.new()
    bm.from_mesh(a)
    bm.from_mesh(b)
    out = bpy.data.meshes.new("merged")
    bm.to_mesh(out)
    bm.free()
    return out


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


def twig_level(twig_me, rng, keep_small, grow_small, keep_large, grow_large, as_quads):
    """Rebuild the foliage cards: thin them out, enlarge what is kept, and optionally
    flatten each card to the single rectangle of the texture it shows."""
    uv = twig_me.uv_layers.active.data
    verts = twig_me.vertices
    polys = twig_me.polygons
    bm = bmesh.new()
    bm.from_mesh(twig_me)
    groups = [[f.index for f in group] for group in pieces(bm)]
    bm.free()
    new_v, new_f, new_uv = [], [], []
    kept = 0
    for group in groups:
        tris = sum(len(polys[i].vertices) - 2 for i in group)
        if cfg["stem_tris"] is not None and tris > cfg["stem_tris"]:
            continue
        large = tris >= cfg["large_from"]
        if rng.random() > (keep_large if large else keep_small):
            continue
        grow = grow_large if large else grow_small
        kept += 1
        pts, uvs = [], []
        for i in group:
            for li in polys[i].loop_indices:
                pts.append(verts[twig_me.loops[li].vertex_index].co)
                uvs.append(uv[li].uv)
        P = np.array(pts)
        U = np.array(uvs)
        centre = Vector(P.mean(axis=0))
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
            new_f.append((base, base + 1, base + 2, base + 3))
            new_uv.extend(corners)
        else:
            remap = {}
            for i in group:
                face = []
                for li in polys[i].loop_indices:
                    vi = twig_me.loops[li].vertex_index
                    key = (vi, round(uv[li].uv.x, 5), round(uv[li].uv.y, 5))
                    if key not in remap:
                        remap[key] = len(new_v)
                        new_v.append(centre + (verts[vi].co - centre) * grow)
                    face.append(remap[key])
                    new_uv.append(tuple(uv[li].uv))
                new_f.append(tuple(face))
    me = bpy.data.meshes.new("twigs")
    me.from_pydata([tuple(v) for v in new_v], [], new_f)
    layer = me.uv_layers.new(name="UVMap")
    for li, t in enumerate(new_uv):
        layer.data[li].uv = t
    me.update()
    return me, kept


def assemble(name, parts):
    """Join {slot: mesh} into one object with named material slots, and export it."""
    obs = []
    for slot, me in parts.items():
        if me is None or len(me.polygons) == 0:
            continue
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
    if len(obs) > 1:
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
    print("REDUCE %-18s %6d tris %s  dims (%.1f %.1f %.1f)  %d KB" % (name, sum(per.values()), per, *joined.dimensions, os.path.getsize(path) // 1024))
    bpy.data.objects.remove(joined)


for variant in "abc":
    src = bpy.data.objects[cfg["objects"] % variant]
    rng = random.Random(100 + ord(variant))
    wood = part(src, lambda n: cfg["wood"](n) and not cfg["dead"](n))
    dead = part(src, cfg["dead"])
    twig = part(src, lambda n: cfg["twig"](n) and not cfg["dead"](n))
    if cfg["trunk"] is not None:
        trunk = part(src, cfg["trunk"])
        boughs = wood
    else:
        # No separate trunk: it is the biggest piece of the woody part.
        trunk = keep_pieces(wood, lambda tris, length, rank: rank == 0)
        boughs = keep_pieces(wood, lambda tris, length, rank: rank > 0)
    co = np.array([v.co for v in trunk.vertices])
    axis_xy = (float(np.median(co[:, 0])), float(np.median(co[:, 1])))
    print("REDUCE source %s %s: trunk %d boughs %d dead %d foliage %d" % (asset, variant, tri_count(trunk), tri_count(boughs), tri_count(dead), tri_count(twig)))

    # Close up. Branches: keep the boughs whole and leave out the many short stems,
    # which the foliage hides (collapsing them instead leaves stray triangles). Keep
    # the longer half of the dead branches on the lower trunk.
    k = cfg["near"]
    near_twigs, n_near = twig_level(twig, rng, k[0], k[1], k[2], k[3], cfg["near_quads"])
    if cfg["near_decimate"]:
        near_twigs = decimated(near_twigs, int(tri_count(near_twigs) * cfg["near_decimate"]), "t")
    set_soft_normals(near_twigs, axis_xy)
    near_boughs = keep_pieces(boughs, lambda tris, length, rank: tris >= cfg["bough_tris"] and length >= cfg["bough"])
    lengths = []
    keep_pieces(dead, lambda tris, length, rank: lengths.append(length) or True)
    cut = float(np.median(lengths)) if lengths else 0.0
    near_wood = merged(near_boughs, keep_pieces(dead, lambda tris, length, rank: length >= cut))
    near_trunk = decimated(trunk, cfg["trunk_near"], "k")
    if cfg["trunk"] is not None:
        assemble("%s_%s_near" % (asset, variant), {"trunk": near_trunk, "bark": near_wood, "twig": near_twigs})
    else:
        assemble("%s_%s_near" % (asset, variant), {"bark": merged(near_trunk, near_wood), "twig": near_twigs})

    # Middle distance: trunk and flattened cards only.
    k = cfg["mid"]
    mid_twigs, n_mid = twig_level(twig, rng, k[0], k[1], k[2], k[3], True)
    set_soft_normals(mid_twigs, axis_xy)
    mid_trunk = decimated(trunk, cfg["trunk_mid"], "k")
    assemble("%s_%s_mid" % (asset, variant), {("trunk" if cfg["trunk"] is not None else "bark"): mid_trunk, "twig": mid_twigs})
    print("REDUCE cards kept: near %d, mid %d" % (n_near, n_mid))
