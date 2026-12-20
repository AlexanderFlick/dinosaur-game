class_name Vegetation
extends Node3D
## Plants and rocks. All meshes are generated in code:
##  - horsetail/grass tufts and ferns are "wrapped" tiles that follow the player (see foliage shader)
##  - trees and rocks are static MultiMeshes split into chunks so they cull well
## Also owns the trunk/rock colliders and a spatial hash of obstacles for AI steering.

const TREE_CHUNK := 128.0
const HASH_CELL := 10.0

var terrain: Terrain
var grass_mat: ShaderMaterial
var fern_mat: ShaderMaterial
## cell -> PackedVector3Array of (x, z, radius)
var obstacle_hash: Dictionary = {}

var _rng := RandomNumberGenerator.new()
var _bark_mat: StandardMaterial3D
var _rock_mat: StandardMaterial3D
var _collider_body: StaticBody3D
var _wrap_mats: Array[ShaderMaterial] = []
var _empty := PackedVector3Array()


func build(p_terrain: Terrain, quality: int) -> void:
	terrain = p_terrain
	_rng.seed = terrain.world_seed + 100
	_collider_body = StaticBody3D.new()
	_collider_body.name = "Obstacles"
	_collider_body.collision_layer = 1
	_collider_body.collision_mask = 0
	add_child(_collider_body)
	_make_materials()
	_build_ground_cover(quality)
	_build_trees()
	_build_rocks()


func set_focus(pos: Vector3) -> void:
	for m in _wrap_mats:
		m.set_shader_parameter("focus_pos", pos)


## Obstacles (x, z, radius) in the hash cell containing the point. Callers that need a
## wider search pass offsets of one cell.
func obstacles_in_cell(x: float, z: float) -> PackedVector3Array:
	return obstacle_hash.get(Vector2i(floori(x / HASH_CELL), floori(z / HASH_CELL)), _empty)


## Steering push away from nearby trunks and rocks for a body of the given radius.
func avoid(pos: Vector3, vel: Vector3, radius: float) -> Vector3:
	var push := Vector3.ZERO
	var cx := floori(pos.x / HASH_CELL)
	var cz := floori(pos.z / HASH_CELL)
	var look := pos + Vector3(vel.x, 0.0, vel.z) * 0.35
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var list: PackedVector3Array = obstacle_hash.get(Vector2i(cx + dx, cz + dz), _empty)
			for o in list:
				var ox := look.x - o.x
				var oz := look.z - o.y
				var reach := o.z + radius + 1.6
				var d2 := ox * ox + oz * oz
				if d2 < reach * reach and d2 > 0.0001:
					var d := sqrt(d2)
					var w := (reach - d) / reach
					push += Vector3(ox / d, 0.0, oz / d) * w * w
	return push


## Hard separation: move a point out of any obstacle it overlaps.
func resolve(pos: Vector3, radius: float) -> Vector3:
	var cx := floori(pos.x / HASH_CELL)
	var cz := floori(pos.z / HASH_CELL)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var list: PackedVector3Array = obstacle_hash.get(Vector2i(cx + dx, cz + dz), _empty)
			for o in list:
				var ox := pos.x - o.x
				var oz := pos.z - o.y
				var reach := o.z + radius
				var d2 := ox * ox + oz * oz
				if d2 < reach * reach and d2 > 0.0001:
					var d := sqrt(d2)
					pos.x = o.x + ox / d * reach
					pos.z = o.y + oz / d * reach
	return pos


# --------------------------------------------------------------------------- materials

func _make_materials() -> void:
	_bark_mat = StandardMaterial3D.new()
	_bark_mat.albedo_color = Color(0.36, 0.27, 0.20)
	_bark_mat.albedo_texture = terrain.noise_detail
	_bark_mat.normal_enabled = true
	_bark_mat.normal_texture = terrain.noise_normal
	_bark_mat.normal_scale = 1.6
	_bark_mat.roughness = 0.92
	_bark_mat.uv1_triplanar = true
	_bark_mat.uv1_world_triplanar = false
	_bark_mat.uv1_scale = Vector3(0.9, 0.22, 0.9)

	_rock_mat = StandardMaterial3D.new()
	_rock_mat.albedo_color = Color(0.50, 0.46, 0.41)
	_rock_mat.albedo_texture = terrain.noise_detail
	_rock_mat.normal_enabled = true
	_rock_mat.normal_texture = terrain.noise_normal
	_rock_mat.normal_scale = 1.3
	_rock_mat.roughness = 0.86
	_rock_mat.uv1_triplanar = true
	_rock_mat.uv1_scale = Vector3(0.35, 0.35, 0.35)


func _frond_material(root: Color, tip: Color, leaflets: float, wind: float, sway: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/frond.gdshader")
	m.set_shader_parameter("color_root", root)
	m.set_shader_parameter("color_tip", tip)
	m.set_shader_parameter("leaflets", leaflets)
	m.set_shader_parameter("wind_strength", wind)
	m.set_shader_parameter("sway_height", sway)
	m.set_shader_parameter("world_size", Terrain.SIZE)
	m.set_shader_parameter("grid_n", float(Terrain.N))
	return m


func _wrap(m: ShaderMaterial, tile: float, channel: float, fade_start: float, fade_end: float) -> void:
	m.set_shader_parameter("wrap_size", tile)
	m.set_shader_parameter("height_tex", terrain.height_tex)
	m.set_shader_parameter("splat_tex", terrain.splat_tex)
	m.set_shader_parameter("density_channel", channel)
	m.set_shader_parameter("fade_start", fade_start)
	m.set_shader_parameter("fade_end", fade_end)
	_wrap_mats.append(m)


# --------------------------------------------------------------------------- ground cover

func _build_ground_cover(quality: int) -> void:
	var grass_counts := [12000, 22000, 34000, 48000]
	var fern_counts := [1800, 3200, 4800, 6500]
	var grass_tile := 64.0
	var fern_tile := 136.0

	grass_mat = ShaderMaterial.new()
	grass_mat.shader = load("res://shaders/grass.gdshader")
	grass_mat.set_shader_parameter("color_root", Color(0.03, 0.05, 0.012))
	grass_mat.set_shader_parameter("color_tip", Color(0.19, 0.27, 0.07))
	grass_mat.set_shader_parameter("wind_strength", 0.16)
	grass_mat.set_shader_parameter("sway_height", 0.42)
	grass_mat.set_shader_parameter("bend_radius", 1.5)
	grass_mat.set_shader_parameter("up_normal", 0.75)
	grass_mat.set_shader_parameter("world_size", Terrain.SIZE)
	grass_mat.set_shader_parameter("grid_n", float(Terrain.N))
	_wrap(grass_mat, grass_tile, 1.0, grass_tile * 0.36, grass_tile * 0.48)
	var grass_mesh := _make_grass_tuft()
	grass_mesh.surface_set_material(0, grass_mat)
	_add_wrapped_tile("Grass", grass_mesh, grass_counts[quality], grass_tile, 0.7, 1.3, false)

	fern_mat = _frond_material(Color(0.03, 0.08, 0.02), Color(0.22, 0.38, 0.09), 15.0, 0.07, 0.9)
	fern_mat.set_shader_parameter("bend_radius", 1.3)
	fern_mat.set_shader_parameter("up_normal", 0.35)
	_wrap(fern_mat, fern_tile, 2.0, fern_tile * 0.38, fern_tile * 0.49)
	var fern_mesh := _make_fern()
	fern_mesh.surface_set_material(0, fern_mat)
	_add_wrapped_tile("Ferns", fern_mesh, fern_counts[quality], fern_tile, 0.6, 1.5, quality >= 2)


func _add_wrapped_tile(node_name: String, mesh: Mesh, count: int, tile: float, s_min: float, s_max: float, shadows: bool) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	for i in count:
		var p := Vector3(_rng.randf_range(-0.5, 0.5) * tile, 0.0, _rng.randf_range(-0.5, 0.5) * tile)
		var s := _rng.randf_range(s_min, s_max)
		var b := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.8, 1.25), s))
		mm.set_instance_transform(i, Transform3D(b, p))
		mm.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf(), _rng.randf(), _rng.randf()))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# The shader moves instances anywhere on the map, so the default bounds are useless.
	mmi.custom_aabb = AABB(Vector3(-Terrain.HALF, -40.0, -Terrain.HALF), Vector3(Terrain.SIZE, 160.0, Terrain.SIZE))
	mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mmi)


func _make_grass_tuft() -> ArrayMesh:
	var verts := PackedVector3Array()
	var nrms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for b in 10:
		var ang := rng.randf() * TAU
		var face := Vector3(cos(ang), 0.0, sin(ang))
		var side := Vector3(-face.z, 0.0, face.x)
		var base := Vector3(rng.randf_range(-0.3, 0.3), 0.0, rng.randf_range(-0.3, 0.3))
		var h := rng.randf_range(0.18, 0.46)
		var w := rng.randf_range(0.011, 0.02)
		var lean := rng.randf_range(0.04, 0.2)
		var start := verts.size()
		var widths := [1.0, 0.8, 0.5]
		for s in 3:
			var t := float(s) / 3.0
			var c := base + Vector3.UP * (h * t) + face * (lean * t * t)
			var hw: float = w * widths[s]
			verts.append(c - side * hw)
			verts.append(c + side * hw)
			nrms.append(face)
			nrms.append(face)
			uvs.append(Vector2(0.0, t))
			uvs.append(Vector2(1.0, t))
		verts.append(base + Vector3.UP * h + face * lean)
		nrms.append(face)
		uvs.append(Vector2(0.5, 1.0))
		idx.append_array([start, start + 1, start + 2, start + 1, start + 3, start + 2,
			start + 2, start + 3, start + 4, start + 3, start + 5, start + 4,
			start + 4, start + 5, start + 6])
	return _commit(verts, nrms, uvs, idx)


func _make_fern() -> ArrayMesh:
	var verts := PackedVector3Array()
	var nrms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var count := 9
	for f in count:
		var ang := TAU * float(f) / count + rng.randf_range(-0.25, 0.25)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var length := rng.randf_range(0.85, 1.35)
		_add_frond(verts, nrms, uvs, idx, dir * 0.04, dir, length, length * 0.36, rng.randf_range(0.75, 1.15), rng.randf_range(0.7, 1.0), 6)
	return _commit(verts, nrms, uvs, idx)


## Appends one arched frond strip (three vertices across so it has a shallow V section).
static func _add_frond(verts: PackedVector3Array, nrms: PackedVector3Array, uvs: PackedVector2Array, idx: PackedInt32Array,
		base: Vector3, dir: Vector3, length: float, width: float, rise: float, droop: float, segments: int) -> void:
	var side := dir.cross(Vector3.UP).normalized()
	var start := verts.size()
	for s in segments + 1:
		var t := float(s) / segments
		var p := base + dir * (length * t) + Vector3.UP * (length * (rise * t - droop * t * t))
		var tangent := (dir + Vector3.UP * (rise - 2.0 * droop * t)).normalized()
		var n := side.cross(tangent).normalized()
		var hw := width * 0.5
		var lift := n * (hw * 0.28)
		verts.append(p - side * hw + lift)
		verts.append(p)
		verts.append(p + side * hw + lift)
		nrms.append((n + side * 0.35).normalized())
		nrms.append(n)
		nrms.append((n - side * 0.35).normalized())
		uvs.append(Vector2(0.0, t))
		uvs.append(Vector2(0.5, t))
		uvs.append(Vector2(1.0, t))
	for s in segments:
		var a := start + s * 3
		idx.append_array([a, a + 1, a + 3, a + 1, a + 4, a + 3, a + 1, a + 2, a + 4, a + 2, a + 5, a + 4])


static func _commit(verts: PackedVector3Array, nrms: PackedVector3Array, uvs: PackedVector2Array, idx: PackedInt32Array, into: ArrayMesh = null) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = nrms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := into if into != null else ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


# --------------------------------------------------------------------------- trees

## Tapered trunk with a slight lean, as its own surface.
func _add_trunk(mesh: ArrayMesh, height: float, r_base: float, r_top: float, flare: float, rng: RandomNumberGenerator) -> void:
	var verts := PackedVector3Array()
	var nrms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var sides := 9
	var rings := 7
	var lean := Vector3(rng.randf_range(-0.04, 0.04), 0.0, rng.randf_range(-0.04, 0.04))
	for r in rings + 1:
		var t := float(r) / rings
		var radius := lerpf(r_base, r_top, pow(t, 0.8)) + flare * pow(1.0 - t, 6.0)
		var centre := Vector3.UP * (height * t - 0.3) + lean * (height * t * t)
		for s in sides + 1:
			var a := TAU * float(s) / sides
			var n := Vector3(cos(a), 0.0, sin(a))
			verts.append(centre + n * radius)
			nrms.append((n + Vector3.UP * 0.1).normalized())
			uvs.append(Vector2(float(s) / sides, t))
	for r in rings:
		for s in sides:
			var a := r * (sides + 1) + s
			var b := a + sides + 1
			idx.append_array([a, b, a + 1, a + 1, b, b + 1])
	_commit(verts, nrms, uvs, idx, mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, _bark_mat)


func _make_conifer(seed_value: int, mat: ShaderMaterial) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var mesh := ArrayMesh.new()
	var height := 19.0
	_add_trunk(mesh, height, 0.46, 0.07, 0.22, rng)
	var verts := PackedVector3Array()
	var nrms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var whorls := 13
	for w in whorls:
		var hf := float(w) / (whorls - 1)
		var y := lerpf(height * 0.34, height * 0.97, hf)
		var boughs := 6 if w < 8 else 5
		var length := lerpf(5.2, 1.1, pow(hf, 0.85)) * rng.randf_range(0.85, 1.1)
		var twist := rng.randf() * TAU
		for b in boughs:
			var a := twist + TAU * float(b) / boughs + rng.randf_range(-0.2, 0.2)
			var dir := Vector3(cos(a), 0.0, sin(a))
			var rise := lerpf(0.12, 0.55, hf) + rng.randf_range(-0.08, 0.08)
			var droop := lerpf(0.55, 0.3, hf)
			_add_frond(verts, nrms, uvs, idx, Vector3(0, y, 0) + dir * 0.1, dir, length, length * 0.42, rise, droop, 5)
	# Leader tuft at the very top.
	for b in 4:
		var a2 := TAU * float(b) / 4.0 + 0.4
		var dir2 := Vector3(cos(a2), 0.0, sin(a2))
		_add_frond(verts, nrms, uvs, idx, Vector3(0, height * 0.98, 0), dir2, 1.1, 0.5, 1.6, 0.6, 4)
	_commit(verts, nrms, uvs, idx, mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	return mesh


func _make_tree_fern(seed_value: int, mat: ShaderMaterial) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var mesh := ArrayMesh.new()
	var height := 4.6
	_add_trunk(mesh, height, 0.2, 0.13, 0.06, rng)
	var verts := PackedVector3Array()
	var nrms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var count := 12
	for f in count:
		var a := TAU * float(f) / count + rng.randf_range(-0.2, 0.2)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var length := rng.randf_range(2.3, 3.1)
		_add_frond(verts, nrms, uvs, idx, Vector3(0, height - 0.35, 0), dir, length, length * 0.34, rng.randf_range(0.55, 0.95), rng.randf_range(0.75, 1.05), 6)
	_commit(verts, nrms, uvs, idx, mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	return mesh


func _make_cycad(seed_value: int, mat: ShaderMaterial) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var mesh := ArrayMesh.new()
	var height := 1.15
	_add_trunk(mesh, height, 0.36, 0.3, 0.05, rng)
	var verts := PackedVector3Array()
	var nrms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var count := 17
	for f in count:
		var a := TAU * float(f) / count + rng.randf_range(-0.15, 0.15)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var length := rng.randf_range(1.5, 2.0)
		var upright := rng.randf_range(0.6, 1.5)
		_add_frond(verts, nrms, uvs, idx, Vector3(0, height - 0.3, 0) + dir * 0.12, dir, length, length * 0.3, upright, upright * 0.55, 5)
	_commit(verts, nrms, uvs, idx, mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	return mesh


func _build_trees() -> void:
	var conifer_mat := _frond_material(Color(0.025, 0.06, 0.03), Color(0.12, 0.24, 0.10), 26.0, 0.05, 14.0)
	var treefern_mat := _frond_material(Color(0.03, 0.09, 0.02), Color(0.20, 0.36, 0.08), 20.0, 0.10, 5.0)
	var cycad_mat := _frond_material(Color(0.04, 0.08, 0.02), Color(0.26, 0.34, 0.10), 30.0, 0.04, 2.0)
	var species := [
		{"mesh": _make_conifer(11, conifer_mat), "trunk": 0.46, "smin": 0.7, "smax": 1.35},
		{"mesh": _make_conifer(12, conifer_mat), "trunk": 0.46, "smin": 0.55, "smax": 1.1},
		{"mesh": _make_tree_fern(21, treefern_mat), "trunk": 0.2, "smin": 0.7, "smax": 1.3},
		{"mesh": _make_cycad(31, cycad_mat), "trunk": 0.38, "smin": 0.7, "smax": 1.5},
	]
	# species index -> chunk -> Array[Transform3D]
	var buckets: Array = []
	for s in species.size():
		buckets.append({})
	var step := 6.5
	var cells := int(Terrain.SIZE / step)
	for gz in cells:
		for gx in cells:
			var x := -Terrain.HALF + (gx + _rng.randf()) * step
			var z := -Terrain.HALF + (gz + _rng.randf()) * step
			var roll := _rng.randf()
			var pick := _rng.randf()
			var size_roll := _rng.randf()
			var yaw := _rng.randf() * TAU
			if x * x + z * z > 350.0 * 350.0:
				continue
			var h := terrain.height_at(x, z)
			if h < Terrain.WATER_LEVEL + 0.35:
				continue
			var nrm := terrain.normal_at(x, z)
			if nrm.y < 0.84:
				continue
			var f := terrain.forest_at(x, z)
			var kind := -1
			if roll < f * 0.62:
				if h < 2.0 and pick < 0.55:
					kind = 2
				elif pick < 0.45:
					kind = 0
				elif pick < 0.7:
					kind = 1
				elif pick < 0.9:
					kind = 2
				else:
					kind = 3
			elif f < 0.3 and roll > 0.972 and x * x + z * z > 30.0 * 30.0:
				kind = 3 if pick < 0.7 else (0 if pick < 0.85 else 2)
			if kind < 0:
				continue
			var sp: Dictionary = species[kind]
			var s := lerpf(sp["smin"], sp["smax"], size_roll)
			var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s)), Vector3(x, h, z))
			var key := Vector2i(floori((x + Terrain.HALF) / TREE_CHUNK), floori((z + Terrain.HALF) / TREE_CHUNK))
			var bucket: Dictionary = buckets[kind]
			if not bucket.has(key):
				bucket[key] = []
			(bucket[key] as Array).append(xf)
			var trunk_r: float = sp["trunk"] * s
			_add_obstacle(x, z, trunk_r)
			_add_cylinder(Vector3(x, h, z), trunk_r, 6.0 if kind != 3 else 1.3 * s)
	for kind2 in species.size():
		var bucket2: Dictionary = buckets[kind2]
		for key2 in bucket2.keys():
			var list: Array = bucket2[key2]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = species[kind2]["mesh"]
			mm.instance_count = list.size()
			for i in list.size():
				mm.set_instance_transform(i, list[i])
				mm.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf(), _rng.randf(), 1.0))
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "Trees_%d_%d_%d" % [kind2, key2.x, key2.y]
			mmi.multimesh = mm
			mmi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
			mmi.visibility_range_end = 520.0
			mmi.visibility_range_end_margin = 40.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			add_child(mmi)


# --------------------------------------------------------------------------- rocks

func _make_rock(seed_value: int) -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 20
	sphere.rings = 10
	var src := sphere.get_mesh_arrays()
	var verts: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = src[Mesh.ARRAY_INDEX]
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.frequency = 0.75
	var noise2 := FastNoiseLite.new()
	noise2.seed = seed_value + 7
	noise2.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise2.frequency = 1.6
	var out := PackedVector3Array()
	out.resize(verts.size())
	for i in verts.size():
		var d := verts[i].normalized()
		var r := 1.0 + noise.get_noise_3dv(d * 1.3) * 0.34 + noise2.get_noise_3dv(d) * 0.12
		var p := d * r
		p.y *= 0.72
		# Flatten the buried underside.
		p.y = maxf(p.y, -0.32)
		out[i] = p
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in out.size():
		st.set_smooth_group(0)
		st.add_vertex(out[i])
	for i in idx:
		st.add_index(i)
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, _rock_mat)
	return mesh


func _build_rocks() -> void:
	var meshes := [_make_rock(1), _make_rock(2), _make_rock(3)]
	var lists: Array = [[], [], []]
	var placed := 0
	var tries := 0
	while placed < 300 and tries < 6000:
		tries += 1
		var x := _rng.randf_range(-340.0, 340.0)
		var z := _rng.randf_range(-340.0, 340.0)
		if x * x + z * z < 18.0 * 18.0:
			continue
		var h := terrain.height_at(x, z)
		var nrm := terrain.normal_at(x, z)
		var slope := 1.0 - nrm.y
		# Favour broken ground and river banks, keep the plains mostly clear.
		var chance := 0.06 + slope * 4.0 + (0.25 if h < 0.8 else 0.0)
		if _rng.randf() > chance:
			continue
		var s := _rng.randf_range(0.5, 2.2)
		if _rng.randf() < 0.12:
			s = _rng.randf_range(2.6, 5.0)
		var b := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s, s))
		var kind := _rng.randi() % 3
		(lists[kind] as Array).append(Transform3D(b, Vector3(x, h + s * 0.1, z)))
		_add_obstacle(x, z, s * 0.95)
		var sph := SphereShape3D.new()
		sph.radius = s * 0.86
		var cs := CollisionShape3D.new()
		cs.shape = sph
		cs.position = Vector3(x, h + s * 0.02, z)
		_collider_body.add_child(cs)
		placed += 1
	for kind2 in 3:
		var list: Array = lists[kind2]
		if list.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[kind2]
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Rocks_%d" % kind2
		mmi.multimesh = mm
		mmi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
		mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(mmi)


# --------------------------------------------------------------------------- obstacles

var _cyl_cache: Dictionary = {}

func _add_cylinder(pos: Vector3, radius: float, height: float) -> void:
	var key := Vector2i(int(round(radius * 10.0)), int(round(height * 2.0)))
	var shape: CylinderShape3D = _cyl_cache.get(key)
	if shape == null:
		shape = CylinderShape3D.new()
		shape.radius = maxf(key.x / 10.0, 0.1)
		shape.height = maxf(key.y / 2.0, 0.5)
		_cyl_cache[key] = shape
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = pos + Vector3.UP * (shape.height * 0.5 - 0.3)
	_collider_body.add_child(cs)


func _add_obstacle(x: float, z: float, radius: float) -> void:
	var key := Vector2i(floori(x / HASH_CELL), floori(z / HASH_CELL))
	var list: PackedVector3Array = obstacle_hash.get(key, PackedVector3Array())
	list.append(Vector3(x, z, radius))
	obstacle_hash[key] = list
