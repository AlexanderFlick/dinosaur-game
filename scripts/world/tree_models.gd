class_name TreeModels
## Scanned trees from Poly Haven (CC0), cut down for the game.
##
## Every tree comes in three levels: a close-up model, a middle-distance model and a
## flat card. The models are made from Poly Haven's files by tools/trees/reduce_tree.py
## and the cards are baked by the gallery (--bake-cards). The small saplings are only
## ever cards: two crossed pictures of the real plant (--bake-saplings).
## assets/trees/README.md has the whole recipe.

const DIR := "res://assets/trees/"
## The window, in metres, that every baked tree card shows. It is the same for each
## tree, so the distant cards need no per-tree size.
const CARD_WIDTH := 11.52
const CARD_HEIGHT := 23.04
const CARD_BOTTOM := -0.3
## The sheet of tree cards is laid out in this many columns and rows, in TREES order.
const CARD_COLUMNS := 6
const CARD_ROWS := 2
## The same for the saplings: one column per sapling, a row for each of its two views.
const SAPLING_WIDTH := 1.0
const SAPLING_HEIGHT := 1.5
const SAPLING_BOTTOM := -0.03
const SAPLING_COLUMNS := 6

## Every scanned tree. `group` decides where it grows (firs and pines form their own
## stands); `young` trees are mixed in among the grown ones. `trunk` is the trunk's
## radius in metres, for collisions; `smin` and `smax` the range of random sizes.
const TREES := [
	{"id": "fir_a", "dir": "fir", "group": "fir", "young": false, "trunk_tex": "a", "bark": "fir", "twig": "fir", "trunk": 0.3, "smin": 0.75, "smax": 1.2},
	{"id": "fir_b", "dir": "fir", "group": "fir", "young": false, "trunk_tex": "b", "bark": "fir", "twig": "fir", "trunk": 0.3, "smin": 0.8, "smax": 1.3},
	{"id": "fir_c", "dir": "fir", "group": "fir", "young": false, "trunk_tex": "c", "bark": "fir", "twig": "fir", "trunk": 0.3, "smin": 0.8, "smax": 1.25},
	{"id": "pine_a", "dir": "pine", "group": "pine", "young": false, "trunk_tex": "a", "bark": "pine", "twig": "pine", "trunk": 0.32, "smin": 0.75, "smax": 1.15},
	{"id": "pine_b", "dir": "pine", "group": "pine", "young": false, "trunk_tex": "b", "bark": "pine", "twig": "pine", "trunk": 0.32, "smin": 0.8, "smax": 1.3},
	{"id": "pine_c", "dir": "pine", "group": "pine", "young": false, "trunk_tex": "c", "bark": "pine", "twig": "pine", "trunk": 0.32, "smin": 0.8, "smax": 1.2},
	{"id": "fir_young_a", "dir": "fir_young", "group": "fir", "young": true, "trunk_tex": "", "bark": "fir", "twig": "fir_young", "trunk": 0.13, "smin": 0.75, "smax": 1.15},
	{"id": "fir_young_b", "dir": "fir_young", "group": "fir", "young": true, "trunk_tex": "", "bark": "fir", "twig": "fir_young", "trunk": 0.12, "smin": 0.75, "smax": 1.2},
	{"id": "fir_young_c", "dir": "fir_young", "group": "fir", "young": true, "trunk_tex": "", "bark": "fir", "twig": "fir_young", "trunk": 0.1, "smin": 0.75, "smax": 1.25},
	{"id": "pine_young_a", "dir": "pine_young", "group": "pine", "young": true, "trunk_tex": "", "bark": "pine", "twig": "pine", "trunk": 0.14, "smin": 0.7, "smax": 1.1},
	{"id": "pine_young_b", "dir": "pine_young", "group": "pine", "young": true, "trunk_tex": "", "bark": "pine", "twig": "pine", "trunk": 0.13, "smin": 0.75, "smax": 1.2},
	{"id": "pine_young_c", "dir": "pine_young", "group": "pine", "young": true, "trunk_tex": "", "bark": "pine", "twig": "pine", "trunk": 0.11, "smin": 0.75, "smax": 1.25},
]

## Where each kind of texture lives. Several trees share scans: the pine stands on the
## fir's three trunks, and the young trees wear their parents' bark.
const TEXTURES := {
	"bark:fir": ["fir/fir_bark.webp", "fir/fir_bark_n.webp"],
	"bark:pine": ["pine/pine_bark.webp", "pine/pine_bark_n.webp"],
	"twig:fir": ["fir/fir_twig.webp", "fir/fir_twig_n.webp"],
	"twig:fir_young": ["fir_young/fir_young_twig.webp", "fir/fir_twig_n.webp"],
	"twig:pine": ["pine/pine_twig.webp", "pine/pine_twig_n.webp"],
	"trunk:a": ["fir/fir_trunk_a.webp", "fir/fir_trunk_a_n.webp"],
	"trunk:b": ["fir/fir_trunk_b.webp", "fir/fir_trunk_b_n.webp"],
	"trunk:c": ["fir/fir_trunk_c.webp", "fir/fir_trunk_c_n.webp"],
}

## A colour each foliage texture is multiplied by. The scanned pine carries a lot of
## dead, orange needles; this brings it back to a living blue-green.
const SHADES := {
	"twig:pine": Color(0.72, 0.96, 0.92),
}

static var _trees: Array[Dictionary] = []
static var _materials: Dictionary = {}
static var _card_mesh: ArrayMesh
static var _sapling_mesh: ArrayMesh
static var _wind_tex: NoiseTexture2D


## The drifting noise that every plant takes its gusts from (shaders/wind_field.gdshaderinc):
## one texture for the grass, the ferns and the trees, so that they all feel the same gust.
static func wind_texture() -> NoiseTexture2D:
	if _wind_tex != null:
		return _wind_tex
	var noise := FastNoiseLite.new()
	noise.seed = 9
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 3
	noise.frequency = 0.011
	_wind_tex = NoiseTexture2D.new()
	_wind_tex.width = 256
	_wind_tex.height = 256
	_wind_tex.seamless = true
	_wind_tex.noise = noise
	return _wind_tex


## TREES with the meshes loaded: each entry gains "near" and "mid".
static func trees() -> Array[Dictionary]:
	if not _trees.is_empty():
		return _trees
	for spec: Dictionary in TREES:
		var mats := {"bark": _material("bark:" + spec["bark"]), "twig": _material("twig:" + spec["twig"])}
		if spec["trunk_tex"] != "":
			mats["trunk"] = _material("trunk:" + spec["trunk_tex"])
		var tree := spec.duplicate()
		var base: String = DIR + spec["dir"] + "/" + spec["id"]
		tree["near"] = load_mesh(base + "_near.glb", mats)
		tree["mid"] = load_mesh(base + "_mid.glb", mats)
		_trees.append(tree)
	return _trees


## Every material the trees use (for switching them into card-baking mode).
static func materials() -> Array:
	trees()
	return _materials.values()


## A foliage material for a texture that is not one of the game's own (used when baking).
static func twig_material(albedo: Texture2D, normal: Texture2D = null) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/tree_twig.gdshader")
	m.set_shader_parameter("wind_tex", wind_texture())
	m.set_shader_parameter("albedo_tex", albedo)
	if normal != null:
		m.set_shader_parameter("normal_tex", normal)
	return m


static func bark_material(albedo: Texture2D, normal: Texture2D = null) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/tree_bark.gdshader")
	m.set_shader_parameter("wind_tex", wind_texture())
	m.set_shader_parameter("albedo_tex", albedo)
	if normal != null:
		m.set_shader_parameter("normal_tex", normal)
	return m


## The card every distant tree is drawn with. Each instance's first custom value is the
## tree's place in TREES.
static func card_mesh() -> ArrayMesh:
	if _card_mesh != null:
		return _card_mesh
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/tree_card.gdshader")
	mat.set_shader_parameter("wind_tex", wind_texture())
	mat.set_shader_parameter("card_tex", load(DIR + "tree_cards.png"))
	mat.set_shader_parameter("card_normals", load(DIR + "tree_cards_n.png"))
	mat.set_shader_parameter("grid", Vector2(CARD_COLUMNS, CARD_ROWS))
	var half := CARD_WIDTH * 0.5
	var top := CARD_BOTTOM + CARD_HEIGHT
	_card_mesh = _quads([[Vector3(-half, CARD_BOTTOM, 0.0), Vector3(half, CARD_BOTTOM, 0.0), Vector3(half, top, 0.0), Vector3(-half, top, 0.0)]], mat)
	# The shader turns the card round, so allow for it facing any way.
	_card_mesh.custom_aabb = AABB(Vector3(-half, CARD_BOTTOM, -half), Vector3(CARD_WIDTH, CARD_HEIGHT, CARD_WIDTH))
	return _card_mesh


## A sapling: two crossed pictures of the real plant. Each instance's first custom value
## is which sapling it is.
static func sapling_mesh() -> ArrayMesh:
	if _sapling_mesh != null:
		return _sapling_mesh
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/tree_cross.gdshader")
	mat.set_shader_parameter("wind_tex", wind_texture())
	mat.set_shader_parameter("card_tex", load(DIR + "sapling_cards.webp"))
	mat.set_shader_parameter("grid", Vector2(SAPLING_COLUMNS, 2))
	var half := SAPLING_WIDTH * 0.5
	var top := SAPLING_BOTTOM + SAPLING_HEIGHT
	_sapling_mesh = _quads([
		[Vector3(-half, SAPLING_BOTTOM, 0.0), Vector3(half, SAPLING_BOTTOM, 0.0), Vector3(half, top, 0.0), Vector3(-half, top, 0.0)],
		[Vector3(0.0, SAPLING_BOTTOM, half), Vector3(0.0, SAPLING_BOTTOM, -half), Vector3(0.0, top, -half), Vector3(0.0, top, half)],
	], mat)
	return _sapling_mesh


static func has_cards() -> bool:
	return ResourceLoader.exists(DIR + "tree_cards.png") and ResourceLoader.exists(DIR + "tree_cards_n.png")


static func has_saplings() -> bool:
	return ResourceLoader.exists(DIR + "sapling_cards.webp")


## Lets go of everything loaded here. Call when the game closes, so that nothing is
## still held when the engine shuts down.
static func release() -> void:
	_trees.clear()
	_materials.clear()
	_card_mesh = null
	_sapling_mesh = null
	_wind_tex = null


static func _material(key: String) -> ShaderMaterial:
	if _materials.has(key):
		return _materials[key]
	var files: Array = TEXTURES[key]
	var albedo: Texture2D = load(DIR + files[0])
	var normal: Texture2D = load(DIR + files[1])
	var m := twig_material(albedo, normal) if key.begins_with("twig") else bark_material(albedo, normal)
	if SHADES.has(key):
		m.set_shader_parameter("shade", SHADES[key])
	_materials[key] = m
	return m


## Flat rectangles as one mesh. UV runs across each rectangle; UV2.x is the rectangle's
## number, which the sapling shader uses to pick the view.
static func _quads(quads: Array, mat: Material) -> ArrayMesh:
	var verts := PackedVector3Array()
	var nrms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var idx := PackedInt32Array()
	for q in quads.size():
		var corners: Array = quads[q]
		var base := verts.size()
		for c in 4:
			verts.append(corners[c])
			nrms.append(Vector3.UP)
			uv2s.append(Vector2(float(q), 0.0))
		uvs.append_array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
		idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = nrms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, mat)
	return mesh


## The mesh inside an imported model, with the game's own materials put on its
## surfaces. The models carry only empty materials named trunk, bark and twig.
static func load_mesh(path: String, mats: Dictionary) -> Mesh:
	var scene: PackedScene = load(path)
	var root := scene.instantiate()
	var found: MeshInstance3D = null
	var queue: Array[Node] = [root]
	while not queue.is_empty() and found == null:
		var n: Node = queue.pop_back()
		if n is MeshInstance3D:
			found = n
		queue.append_array(n.get_children())
	var mesh: Mesh = found.mesh
	for s in mesh.get_surface_count():
		var placeholder := mesh.surface_get_material(s)
		var key := String(placeholder.resource_name) if placeholder != null else ""
		if mats.has(key):
			mesh.surface_set_material(s, mats[key])
		else:
			push_warning("%s: surface %d has no known material name (%s)" % [path, s, key])
	root.free()
	return mesh
