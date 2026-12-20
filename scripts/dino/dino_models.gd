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
	var entry := {
		"scene": load(base + ".glb"),
		"meta": meta,
		"material": mat,
		"fit": float(MODELS[id]["fit"]),
	}
	_loaded[id] = entry
	return entry


## Lets go of everything loaded here. Call when the game closes.
static func release() -> void:
	_loaded.clear()
