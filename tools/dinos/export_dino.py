"""Turn one dinosaur of Rifat3D's "Pack of theropods" into what the game loads.

  blender -b --disable-autoexec <Dino>/Unreal/Anim.blend --python export_dino.py -- <out.glb> [more-detail-levels.fbx ...]

Writes <out.glb> (skeleton, every detail level as its own mesh, and the animations the
game uses, renamed) and <out>.json (sizes, and how fast each walk cycle really travels,
measured from the pack's root-motion versions). No textures are written; see
prep_dino_textures.py. The pack is bought, so its output must stay out of the public repo.
"""
import bpy, sys, os, json
from mathutils import Vector, Matrix

args = sys.argv[sys.argv.index("--") + 1:]
out_path = args[0]
lod_files = args[1:]
os.makedirs(os.path.dirname(out_path), exist_ok=True)

# Name in the game -> name in the pack. Looping clips first.
CLIPS = {
    "idle": "Idle_1", "idle_2": "Idle_2", "idle_3": "Idle_3",
    "walk": "Walk_F_IP", "trot": "Trot_F_IP", "run": "Run_F_IP",
    "run_left": "Run_FL_IP", "run_right": "Run_FR_IP",
    "swim": "Swim_F_IP", "swim_idle": "Swim_Idle",
    "air_up": "Jump_Up_Idle", "air_flat": "Jump_Horisontal_Idle", "air_down": "Jump_Down_Idle",
    "eat": "Eat_Idle_1", "eat_2": "Eat_Idle_2", "sit": "Sit_Idle_1", "lie": "Lie_Idle",
    # One-shots.
    "jump_start": "Jump_Start", "land": "Jump_Landing",
    "attack_1": "Attack_1", "attack_2": "Attack_2", "attack_3": "Attack_3", "attack_4": "Attack_4",
    "attack_5": "Attack_5", "attack_6": "Attack_6",
    "run_attack_1": "Run_Attack_1_IP", "run_attack_2": "Run_Attack_2_IP",
    "hit_front": "Hit_F_1", "hit_back": "Hit_B_1", "hit_side": "Hit_M_1",
    "die_front": "Hit_F_Death", "die_back": "Hit_B_Death", "die_side": "Hit_M_Death",
    "roar": "Roar_1", "roar_2": "Roar_2",
    "eat_start": "Eat_Pick_up_food_1", "sit_down": "Sit_Start", "sit_up": "Sit_End",
    "lie_down": "Lie_Start", "lie_up": "Lie_End",
}
# The root-motion twin of each travelling clip, for measuring its real speed.
TRAVEL = {"walk": "Walk_F_RM", "trot": "Trot_F_RM", "run": "Run_F_RM", "swim": "Swim_F_RM"}

scene = bpy.context.scene
fps = scene.render.fps
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
base_mesh = next(o for o in bpy.data.objects if o.type == 'MESH' and o.parent == arm)
if arm.animation_data is None:
    arm.animation_data_create()
ad = arm.animation_data
for track in list(ad.nla_tracks):
    ad.nla_tracks.remove(track)


def use(action):
    ad.action = action
    if action is not None and getattr(ad, "action_slot", 1) is None and len(action.slots):
        ad.action_slot = action.slots[0]


def root_at(frame):
    scene.frame_set(int(frame))
    bpy.context.view_layer.update()
    return (arm.matrix_world @ arm.pose.bones["Root"].matrix).translation.copy()


meta = {"fps": fps, "clips": {}}
for game_name, pack_name in CLIPS.items():
    action = bpy.data.actions.get(pack_name)
    if action is None:
        print("EXPORT missing clip", pack_name)
        continue
    a, b = action.frame_range
    info = {"from": pack_name, "length": round((b - a) / fps, 4)}
    twin = bpy.data.actions.get(TRAVEL.get(game_name, ""))
    if twin is not None:
        use(twin)
        ta, tb = twin.frame_range
        info["speed"] = round((root_at(tb) - root_at(ta)).length / ((tb - ta) / fps), 4)
    if game_name.startswith(("attack", "run_attack")):
        # When the blow lands: the moment the snout is furthest forward.
        use(action)
        reach = []
        for f in range(int(a), int(b) + 1):
            scene.frame_set(f)
            bpy.context.view_layer.update()
            head = arm.pose.bones["Head"]
            reach.append((arm.matrix_world @ head.tail).y)
        info["strike"] = round((reach.index(min(reach)) - 0) / fps, 4)
    meta["clips"][game_name] = info

# Rest-pose sizes, for scaling the model to the game's animal.
use(None)
for pb in arm.pose.bones:
    pb.matrix_basis.identity()
scene.frame_set(0)
bpy.context.view_layer.update()
rest = lambda n: (arm.matrix_world @ arm.data.bones[n].head_local)
corners = [base_mesh.matrix_world @ Vector(c) for c in base_mesh.bound_box]
meta["hip_height"] = round(rest("Leg_1.L").z, 4)
meta["length"] = round(max(c.y for c in corners) - min(c.y for c in corners), 4)
meta["height"] = round(max(c.z for c in corners), 4)
meta["front"] = round(-min(c.y for c in corners), 4)
meta["head"] = [round(v, 4) for v in rest("Head")]

def world_length(ob):
    ys = [(ob.matrix_world @ Vector(c)).y for c in ob.bound_box]
    return max(ys) - min(ys)


# More detail levels: each comes as its own file with its own copy of the skeleton.
levels = [base_mesh]
for path in lod_files:
    before = set(bpy.data.objects)
    (bpy.ops.wm.fbx_import if hasattr(bpy.ops.wm, "fbx_import") else bpy.ops.import_scene.fbx)(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    mesh = next(o for o in new if o.type == 'MESH')
    # The loose files are in centimetres; bring each one to the size of the main mesh.
    world = mesh.matrix_world.copy()
    mesh.parent = arm
    mesh.matrix_world = world
    bpy.context.view_layer.update()
    ratio = world_length(base_mesh) / world_length(mesh)
    if abs(ratio - 0.01) < 0.0008:
        ratio = 0.01
    mesh.matrix_world = Matrix.Scale(ratio, 4) @ mesh.matrix_world
    for o in bpy.context.scene.objects:
        o.select_set(False)
    mesh.select_set(True)
    bpy.context.view_layer.objects.active = mesh
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for mod in mesh.modifiers:
        if mod.type == 'ARMATURE':
            mod.object = arm
    for o in new:
        if o is not mesh:
            bpy.data.objects.remove(o, do_unlink=True)
    missing = [g.name for g in mesh.vertex_groups if g.name not in arm.data.bones]
    bpy.context.view_layer.update()
    lo = [round(min((mesh.matrix_world @ Vector(c))[i] for c in mesh.bound_box), 3) for i in range(3)]
    lo0 = [round(min((base_mesh.matrix_world @ Vector(c))[i] for c in base_mesh.bound_box), 3) for i in range(3)]
    print("EXPORT level", os.path.basename(path), "tris", sum(len(p.vertices) - 2 for p in mesh.data.polygons), "scaled by %.4f" % ratio, "corner", lo, "main mesh corner", lo0, "unknown bones", missing)
    levels.append(mesh)
skin = bpy.data.materials.new("skin")
meta["levels"] = []
for i, mesh in enumerate(levels):
    mesh.name = "Level%d" % i
    mesh.data.name = "Level%d" % i
    mesh.data.materials.clear()
    mesh.data.materials.append(skin)
    meta["levels"].append(sum(len(p.vertices) - 2 for p in mesh.data.polygons))

# One NLA track per clip, named as the game names it; the exporter writes one animation per track.
for game_name, pack_name in CLIPS.items():
    action = bpy.data.actions.get(pack_name)
    if action is None:
        continue
    track = ad.nla_tracks.new()
    track.name = game_name
    strip = track.strips.new(game_name, 0, action)
    if getattr(strip, "action_slot", 1) is None and len(action.slots):
        strip.action_slot = action.slots[0]
    track.mute = True
use(None)

for o in bpy.context.scene.objects:
    o.select_set(o is arm or o in levels)
bpy.context.view_layer.objects.active = arm
bpy.ops.export_scene.gltf(filepath=out_path, export_format='GLB', use_selection=True, export_yup=True,
    export_apply=False, export_skins=True, export_def_bones=False, export_materials='EXPORT', export_image_format='NONE',
    export_animations=True, export_animation_mode='NLA_TRACKS', export_force_sampling=True, export_optimize_animation_size=True,
    export_anim_slide_to_zero=True, export_normals=True, export_texcoords=True, export_tangents=False, export_morph=False)
json.dump(meta, open(os.path.splitext(out_path)[0] + ".json", "w"), indent=1)
print("EXPORT wrote", out_path, os.path.getsize(out_path) // 1024, "KB;", len(meta["clips"]), "clips; hip", meta["hip_height"], "length", meta["length"], "height", meta["height"], "levels", meta["levels"])
print("EXPORT speeds", {k: v["speed"] for k, v in meta["clips"].items() if "speed" in v})
