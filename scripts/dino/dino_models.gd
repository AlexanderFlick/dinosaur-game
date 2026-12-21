class_name DinoModels
extends RefCounted
## Bought, animated dinosaur models, used in place of the generated bodies when their
## files are on this machine.
##
## The models are from Rifat3D's "Pack of theropods". That is a paid pack, so its files
## are not in the repo: they live in res://local_models/, which git ignores. Without
## them the game falls back to the generated animals and nothing else changes.
## tools/dinos/ has the scripts that make the files from the pack; README.md says how.
##
## Each species needs, in local_models/<id>/:
##   <id>.glb            skeleton, detail levels (meshes Level0..) and the animations
##   <id>.json           sizes and timings measured from the pack (see export_dino.py)
##   <id>_albedo.webp, <id>_normal.webp, <id>_orm.webp

const DIR := "res://local_models/"

## Species id -> how its model is fitted. A model is scaled so that its hips are as
## high as the generated animal's; `fit` is an extra factor on top of that.
const MODELS := {
	"raptor": {"fit": 1.0},
	"tyrannosaur": {"fit": 1.08},
}

## Clips that repeat. Everything else plays once.
const LOOPS := ["idle", "idle_2", "idle_3", "walk", "trot", "run", "run_left", "run_right", "swim",
	"swim_idle", "air_up", "air_flat", "air_down", "eat", "eat_2", "sit", "lie"]

## Set false to force the generated animals (the gallery does, to compare the two).
static var enabled := true

static var _loaded: Dictionary = {}


static func available(id: String) -> bool:
	# "-- --no-models" on the command line plays with the generated animals, which is
	# what everyone without the bought pack gets. The smoke test is run both ways.
	if not enabled or not MODELS.has(id) or OS.get_cmdline_user_args().has("--no-models"):
		return false
	var base := DIR + id + "/" + id
	return ResourceLoader.exists(base + ".glb") and FileAccess.file_exists(base + ".json") and ResourceLoader.exists(base + "_albedo.webp")


## Everything a body needs to wear a species' model: "scene", "meta" (the .json),
## "material" (shared by every animal of the species) and "fit".
static func load_model(id: String) -> Dictionary:
	if _loaded.has(id):
		return _loaded[id]
	var base := DIR + id + "/" + id
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(base + ".json"))
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/dino_model.gdshader")
	mat.set_shader_parameter("albedo_tex", load(base + "_albedo.webp"))
	if ResourceLoader.exists(base + "_normal.webp"):
		mat.set_shader_parameter("normal_tex", load(base + "_normal.webp"))
	if ResourceLoader.exists(base + "_orm.webp"):
		mat.set_shader_parameter("orm_tex", load(base + "_orm.webp"))
	var eye: Array = meta.get("eye_rect", [0.0, 0.0, 0.0, 0.0])
	mat.set_shader_parameter("eye_rect", Vector4(eye[0], eye[1], eye[2], eye[3]))
	var scene: PackedScene = load(base + ".glb")
	var baked := _bake_rest(scene)
	var box: AABB = baked[0]
	if box.size.z > 0.0:
		# (The models face +Z: the snout tip is the far end of the box.)
		mat.set_shader_parameter("mark_box", Vector4(box.end.z, -1.0 / box.size.z, 1.0 / maxf(box.end.y, 0.01),
			clampf((box.end.z - float(baked[1])) / box.size.z, 0.2, 0.8)))
	var entry := {
		"scene": scene,
		"meta": meta,
		"material": mat,
		"fit": float(MODELS[id]["fit"]),
	}
	_loaded[id] = entry
	return entry


## Writes each vertex's place in the rest pose, and how far its surface faces up, into
## the meshes' CUSTOM0, where shaders/dino_model.gdshader reads them to keep an animal's
## markings and scars fixed to its body while it moves. (A shader is only handed
## vertices that the skeleton has already moved.) Done once: every animal of the species
## shares these meshes. Returns the box round the fullest level, in the model's own
## space (an empty box if nothing could be baked), and how far along it the hips are.
static func _bake_rest(scene: PackedScene) -> Array:
	var root: Node = scene.instantiate()
	var box := AABB()
	var hip_z := 0.0
	var skeletons := root.find_children("*", "Skeleton3D", true, false)
	if not skeletons.is_empty():
		var sk := skeletons[0] as Skeleton3D
		var base := sk.find_bone("Base")
		if base >= 0:
			hip_z = (_to_root(root, sk) * sk.get_bone_global_rest(base)).origin.z
	var found := root.find_children("Level*", "MeshInstance3D", true, false)
	found.sort_custom(func(a: Node, b: Node) -> bool: return String(a.name) < String(b.name))
	var done: Dictionary = {}
	for node in found:
		var mi := node as MeshInstance3D
		var mesh := mi.mesh as ArrayMesh
		if mesh == null or done.has(mesh) or mesh.get_blend_shape_count() > 0:
			continue
		done[mesh] = true
		var xf := _rest_space(root, mi)
		var turn := xf.basis.orthonormalized()
		var surfaces: Array = []
		# (The box is the fullest level's: the first mesh.)
		var measure := done.size() == 1
		var started := false
		for s in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
			var rest := PackedFloat32Array()
			rest.resize(verts.size() * 4)
			for i in verts.size():
				var p := xf * verts[i]
				rest[i * 4] = p.x
				rest[i * 4 + 1] = p.y
				rest[i * 4 + 2] = p.z
				rest[i * 4 + 3] = (turn * normals[i]).y * 0.5 + 0.5 if i < normals.size() else 0.5
				if measure:
					box = box.expand(p) if started else AABB(p, Vector3.ZERO)
					started = true
			arrays[Mesh.ARRAY_CUSTOM0] = rest
			var keep := mesh.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
			surfaces.append([mesh.surface_get_primitive_type(s), arrays,
				keep | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT),
				mesh.surface_get_name(s), mesh.surface_get_material(s)])
		mesh.clear_surfaces()
		for entry: Array in surfaces:
			mesh.add_surface_from_arrays(entry[0], entry[1], [], {}, entry[2])
			var at := mesh.get_surface_count() - 1
			mesh.surface_set_name(at, entry[3])
			mesh.surface_set_material(at, entry[4])
	root.free()
	return [box, hip_z]


## From a skinned mesh's own vertices to where they stand in the model's rest pose. The
## lighter levels came from separate files in other units, so this goes by how each mesh
## is bound to the skeleton, not by where its node sits.
static func _rest_space(root: Node, mi: MeshInstance3D) -> Transform3D:
	var skeleton := mi.get_node_or_null(mi.skeleton) as Skeleton3D
	if skeleton == null or mi.skin == null or mi.skin.get_bind_count() == 0:
		return _to_root(root, mi)
	var bind_name := String(mi.skin.get_bind_name(0))
	var bone_idx := skeleton.find_bone(bind_name) if bind_name != "" else mi.skin.get_bind_bone(0)
	if bone_idx < 0:
		return _to_root(root, mi)
	return _to_root(root, skeleton) * skeleton.get_bone_global_rest(bone_idx) * mi.skin.get_bind_pose(0)


static func _to_root(root: Node, node: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


## Lets go of everything loaded here. Call when the game closes.
static func release() -> void:
	_loaded.clear()
