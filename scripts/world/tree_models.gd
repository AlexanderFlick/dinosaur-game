class_name TreeModels
## Scanned trees from Poly Haven (CC0), cut down for the game.
##
## Each tree comes in three levels: a close-up model, a middle-distance model and a
## flat card. The models are made from Poly Haven's files by tools/trees/reduce_fir.py
## and the cards are baked by the gallery (--bake-cards). See assets/trees/README.md.

const FIR_DIR := "res://assets/trees/fir/"
## The window, in metres, that every baked card shows. It is the same for each tree, so
## the distant cards need no per-tree size.
const CARD_WIDTH := 10.24
const CARD_HEIGHT := 20.48
const CARD_BOTTOM := -0.2

static var _firs: Array[Dictionary] = []
static var _fir_materials: Array[ShaderMaterial] = []
static var _card_material: ShaderMaterial
static var _card_mesh: ArrayMesh


## The three firs: {"near": Mesh, "mid": Mesh, "trunk": radius of the trunk in metres}.
static func firs() -> Array[Dictionary]:
	if not _firs.is_empty():
		return _firs
	var bark := _bark(FIR_DIR + "fir_bark.webp", FIR_DIR + "fir_bark_n.webp")
	var twig := ShaderMaterial.new()
	twig.shader = load("res://shaders/tree_twig.gdshader")
	twig.set_shader_parameter("albedo_tex", load(FIR_DIR + "fir_twig.webp"))
	twig.set_shader_parameter("normal_tex", load(FIR_DIR + "fir_twig_n.webp"))
	_fir_materials = [bark, twig]
	for v: String in ["a", "b", "c"]:
		var trunk := _bark(FIR_DIR + "fir_trunk_%s.webp" % v, FIR_DIR + "fir_trunk_%s_n.webp" % v)
		_fir_materials.append(trunk)
		var mats := {"trunk": trunk, "bark": bark, "twig": twig}
		_firs.append({
			"near": _load_mesh(FIR_DIR + "fir_%s_near.glb" % v, mats),
			"mid": _load_mesh(FIR_DIR + "fir_%s_mid.glb" % v, mats),
			"trunk": 0.3,
		})
	return _firs


## Every material the firs use (for switching them into card-baking mode).
static func fir_materials() -> Array[ShaderMaterial]:
	firs()
	return _fir_materials


## The card every distant fir is drawn with, and its material.
static func card_mesh() -> ArrayMesh:
	if _card_mesh != null:
		return _card_mesh
	_card_material = ShaderMaterial.new()
	_card_material.shader = load("res://shaders/tree_card.gdshader")
	_card_material.set_shader_parameter("card_tex", load(FIR_DIR + "fir_cards.png"))
	_card_material.set_shader_parameter("card_normals", load(FIR_DIR + "fir_cards_n.png"))
	_card_material.set_shader_parameter("columns", 3.0)
	var half := CARD_WIDTH * 0.5
	var top := CARD_BOTTOM + CARD_HEIGHT
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(-half, CARD_BOTTOM, 0.0), Vector3(half, CARD_BOTTOM, 0.0),
		Vector3(half, top, 0.0), Vector3(-half, top, 0.0)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	_card_mesh = ArrayMesh.new()
	_card_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_card_mesh.surface_set_material(0, _card_material)
	# The shader turns the card round, so allow for it facing any way.
	_card_mesh.custom_aabb = AABB(Vector3(-half, CARD_BOTTOM, -half), Vector3(CARD_WIDTH, CARD_HEIGHT, CARD_WIDTH))
	return _card_mesh


## Lets go of everything loaded here. Call when the game closes, so that nothing is
## still held when the engine shuts down.
static func release() -> void:
	_firs.clear()
	_fir_materials.clear()
	_card_material = null
	_card_mesh = null


static func has_cards() -> bool:
	return ResourceLoader.exists(FIR_DIR + "fir_cards.png") and ResourceLoader.exists(FIR_DIR + "fir_cards_n.png")


static func _bark(albedo: String, normal: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/tree_bark.gdshader")
	m.set_shader_parameter("albedo_tex", load(albedo))
	m.set_shader_parameter("normal_tex", load(normal))
	return m


## The mesh inside an imported model, with the game's own materials put on its
## surfaces. The models carry only empty, named materials: trunk, bark and twig.
static func _load_mesh(path: String, mats: Dictionary) -> Mesh:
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
