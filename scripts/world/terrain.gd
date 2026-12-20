class_name Terrain
extends Node3D
## Procedural terrain: height field, render chunks, collision and the lookup textures
## that the ground-cover shaders sample (height + biome "splat").
##
## World space is centred on the origin: x and z run from -HALF to +HALF.

const SIZE := 768.0
const RES := 2.0
const CELLS := 384
const N := CELLS + 1
const HALF := SIZE * 0.5
const WATER_LEVEL := 0.0
const CHUNK_CELLS := 32
## Soft limit for anything that moves; the border mountains start just past it.
const PLAY_RADIUS := 318.0

var heights := PackedFloat32Array()
var normals := PackedVector3Array()
var forest := PackedFloat32Array()
var height_tex: ImageTexture
var splat_tex: ImageTexture
var material: ShaderMaterial
var noise_detail: NoiseTexture2D
var noise_normal: NoiseTexture2D
var world_seed := 1337
var spawn_point := Vector3.ZERO

var _n_hills := FastNoiseLite.new()
var _n_ridge := FastNoiseLite.new()
var _n_mask := FastNoiseLite.new()
var _n_river := FastNoiseLite.new()
var _n_forest := FastNoiseLite.new()
var _n_patch := FastNoiseLite.new()


func generate(p_seed: int) -> void:
	world_seed = p_seed
	_setup_noise()
	_build_heights()
	_build_normals_and_biomes()
	_build_textures()
	_build_material()
	_build_meshes()
	_build_collision()
	_pick_spawn()


func _setup_noise() -> void:
	_n_hills.seed = world_seed
	_n_hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_hills.fractal_type = FastNoiseLite.FRACTAL_FBM
	_n_hills.fractal_octaves = 5
	_n_hills.frequency = 0.0032

	_n_ridge.seed = world_seed + 1
	_n_ridge.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_n_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_n_ridge.fractal_octaves = 4
	_n_ridge.frequency = 0.0058

	_n_mask.seed = world_seed + 2
	_n_mask.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_mask.fractal_type = FastNoiseLite.FRACTAL_NONE
	_n_mask.frequency = 0.0024

	_n_river.seed = world_seed + 3
	_n_river.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_river.fractal_type = FastNoiseLite.FRACTAL_FBM
	_n_river.fractal_octaves = 2
	_n_river.frequency = 0.0017

	_n_forest.seed = world_seed + 4
	_n_forest.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_forest.fractal_type = FastNoiseLite.FRACTAL_FBM
	_n_forest.fractal_octaves = 3
	_n_forest.frequency = 0.0046

	_n_patch.seed = world_seed + 5
	_n_patch.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_patch.fractal_type = FastNoiseLite.FRACTAL_FBM
	_n_patch.fractal_octaves = 2
	_n_patch.frequency = 0.021


func _raw_height(x: float, z: float) -> float:
	var r := sqrt(x * x + z * z)
	var h := _n_hills.get_noise_2d(x, z) * 15.0 + 4.5
	# Rocky ridges only where the mask allows them, so plains stay runnable.
	var mask := smoothstep(0.08, 0.55, _n_mask.get_noise_2d(x, z))
	var ridge := _n_ridge.get_noise_2d(x, z)
	h += mask * maxf(ridge + 0.25, 0.0) * 24.0
	# Rivers: flatten a broad valley, then cut a shallow channel into it.
	var rv := absf(_n_river.get_noise_2d(x, z))
	var valley := 1.0 - smoothstep(0.0, 0.17, rv)
	h = lerpf(h, h * 0.3 + 0.6, valley * 0.85)
	var channel := 1.0 - smoothstep(0.0, 0.075, rv)
	h = lerpf(h, minf(h, -1.25), channel)
	# A gentle open plain around the middle of the map, where the pack starts.
	var flat := 1.0 - smoothstep(30.0, 150.0, r)
	h = lerpf(h, 2.6 + (h - 2.6) * 0.35, flat)
	# Ring of mountains to close the map.
	var edge := minf(maxf(r - 328.0, 0.0) / 56.0, 1.0)
	h += edge * edge * 44.0
	if edge > 0.0:
		# Broad peaks and saddles, so the ring reads as foothills rather than a bowl.
		# Kept low enough that the painted ranges and the volcano stand above it.
		var crag := _n_ridge.get_noise_2d(x * 0.5 + 900.0, z * 0.5 - 400.0)
		var swell := _n_hills.get_noise_2d(x * 1.5 - 300.0, z * 1.5 + 700.0)
		h += smoothstep(0.0, 0.9, edge) * (maxf(crag + 0.3, 0.0) * 30.0 + swell * 18.0)
	return h


func _build_heights() -> void:
	heights.resize(N * N)
	for iz in N:
		var z := -HALF + iz * RES
		var row := iz * N
		for ix in N:
			heights[row + ix] = _raw_height(-HALF + ix * RES, z)


func _build_normals_and_biomes() -> void:
	normals.resize(N * N)
	forest.resize(N * N)
	for iz in N:
		var z := -HALF + iz * RES
		var row := iz * N
		var up := maxi(iz - 1, 0) * N
		var dn := mini(iz + 1, N - 1) * N
		for ix in N:
			var l := maxi(ix - 1, 0)
			var r := mini(ix + 1, N - 1)
			var nrm := Vector3(heights[row + l] - heights[row + r], 2.0 * RES, heights[up + ix] - heights[dn + ix]).normalized()
			normals[row + ix] = nrm
			var x := -HALF + ix * RES
			var h := heights[row + ix]
			var f := smoothstep(-0.22, 0.2, _n_forest.get_noise_2d(x, z))
			f *= smoothstep(0.80, 0.93, nrm.y)
			f *= smoothstep(WATER_LEVEL + 0.2, WATER_LEVEL + 1.4, h)
			f *= smoothstep(22.0, 60.0, sqrt(x * x + z * z))
			forest[row + ix] = f


func _build_textures() -> void:
	var himg := Image.create_from_data(N, N, false, Image.FORMAT_RF, heights.to_byte_array())
	height_tex = ImageTexture.create_from_image(himg)
	var bytes := PackedByteArray()
	bytes.resize(N * N * 4)
	for iz in N:
		var z := -HALF + iz * RES
		var row := iz * N
		for ix in N:
			var i := row + ix
			var x := -HALF + ix * RES
			var h := heights[i]
			var f := forest[i]
			var flatness := smoothstep(0.82, 0.94, normals[i].y)
			var dry := smoothstep(WATER_LEVEL + 0.1, WATER_LEVEL + 0.7, h)
			var patch := _n_patch.get_noise_2d(x, z) * 0.5 + 0.5
			var grass := flatness * dry * (1.0 - f * 0.8) * lerpf(0.35, 1.0, patch)
			var fern := flatness * dry * (0.12 + 0.88 * f) * lerpf(0.5, 1.0, 1.0 - patch)
			var o := i * 4
			bytes[o] = int(clampf(f, 0.0, 1.0) * 255.0)
			bytes[o + 1] = int(clampf(grass, 0.0, 1.0) * 255.0)
			bytes[o + 2] = int(clampf(fern, 0.0, 1.0) * 255.0)
			bytes[o + 3] = 255
	var simg := Image.create_from_data(N, N, false, Image.FORMAT_RGBA8, bytes)
	simg.generate_mipmaps()
	splat_tex = ImageTexture.create_from_image(simg)


func _build_material() -> void:
	var nd := FastNoiseLite.new()
	nd.seed = world_seed + 20
	nd.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	nd.fractal_type = FastNoiseLite.FRACTAL_FBM
	nd.fractal_octaves = 5
	nd.frequency = 0.012
	noise_detail = NoiseTexture2D.new()
	noise_detail.width = 512
	noise_detail.height = 512
	noise_detail.seamless = true
	noise_detail.generate_mipmaps = true
	noise_detail.noise = nd

	var nn := FastNoiseLite.new()
	nn.seed = world_seed + 21
	nn.noise_type = FastNoiseLite.TYPE_CELLULAR
	nn.fractal_type = FastNoiseLite.FRACTAL_FBM
	nn.fractal_octaves = 4
	nn.frequency = 0.02
	noise_normal = NoiseTexture2D.new()
	noise_normal.width = 512
	noise_normal.height = 512
	noise_normal.seamless = true
	noise_normal.generate_mipmaps = true
	noise_normal.as_normal_map = true
	noise_normal.bump_strength = 10.0
	noise_normal.noise = nn

	material = ShaderMaterial.new()
	material.shader = load("res://shaders/terrain.gdshader")
	material.set_shader_parameter("splat_tex", splat_tex)
	material.set_shader_parameter("noise_a", noise_detail)
	material.set_shader_parameter("noise_n", noise_normal)
	material.set_shader_parameter("world_size", SIZE)
	material.set_shader_parameter("grid_n", float(N))
	material.set_shader_parameter("water_level", WATER_LEVEL)


func _build_meshes() -> void:
	var chunks := CELLS / CHUNK_CELLS
	var side := CHUNK_CELLS + 1
	# The index buffer is identical for every chunk.
	var indices := PackedInt32Array()
	indices.resize(CHUNK_CELLS * CHUNK_CELLS * 6)
	var k := 0
	for cz in CHUNK_CELLS:
		for cx in CHUNK_CELLS:
			var a := cz * side + cx
			var b := a + 1
			var c := a + side
			var d := c + 1
			indices[k] = a
			indices[k + 1] = b
			indices[k + 2] = c
			indices[k + 3] = b
			indices[k + 4] = d
			indices[k + 5] = c
			k += 6
	for chz in chunks:
		for chx in chunks:
			var verts := PackedVector3Array()
			var nrms := PackedVector3Array()
			verts.resize(side * side)
			nrms.resize(side * side)
			var v := 0
			for lz in side:
				var gz := chz * CHUNK_CELLS + lz
				var z := -HALF + gz * RES
				var row := gz * N
				for lx in side:
					var gx := chx * CHUNK_CELLS + lx
					verts[v] = Vector3(-HALF + gx * RES, heights[row + gx], z)
					nrms[v] = normals[row + gx]
					v += 1
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_NORMAL] = nrms
			arrays[Mesh.ARRAY_INDEX] = indices
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var mi := MeshInstance3D.new()
			mi.name = "Chunk_%d_%d" % [chx, chz]
			mi.mesh = mesh
			mi.material_override = material
			mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
			# The ring of mountains must not shade the map when the sun is low, or
			# dawn and dusk would leave the whole play area in shadow.
			var span := CHUNK_CELLS * RES
			var near_x := maxf(maxf(-HALF + chx * span, -(-HALF + (chx + 1) * span)), 0.0)
			var near_z := maxf(maxf(-HALF + chz * span, -(-HALF + (chz + 1) * span)), 0.0)
			if Vector2(near_x, near_z).length() > 300.0:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)


func _build_collision() -> void:
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := HeightMapShape3D.new()
	shape.map_width = N
	shape.map_depth = N
	shape.map_data = heights
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.scale = Vector3(RES, 1.0, RES)
	body.add_child(cs)
	add_child(body)


func _pick_spawn() -> void:
	# Closest dry, level spot to the centre of the map.
	var best := Vector3(0, height_at(0, 0), 0)
	var best_score := -INF
	for i in 400:
		var ang := i * 2.399963
		var rad := 4.0 + sqrt(float(i)) * 3.2
		var x := cos(ang) * rad
		var z := sin(ang) * rad
		var h := height_at(x, z)
		var score := normal_at(x, z).y * 40.0 - rad * 0.15 + minf(h - 1.2, 0.0) * 20.0 - forest_at(x, z) * 10.0
		if score > best_score:
			best_score = score
			best = Vector3(x, h, z)
	spawn_point = best


# --------------------------------------------------------------------------- queries

func height_at(x: float, z: float) -> float:
	var fx := clampf((x + HALF) / RES, 0.0, CELLS - 0.001)
	var fz := clampf((z + HALF) / RES, 0.0, CELLS - 0.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var i0 := iz * N + ix
	var top := lerpf(heights[i0], heights[i0 + 1], tx)
	var bot := lerpf(heights[i0 + N], heights[i0 + N + 1], tx)
	return lerpf(top, bot, tz)


func normal_at(x: float, z: float) -> Vector3:
	var e := 1.0
	return Vector3(height_at(x - e, z) - height_at(x + e, z), 2.0 * e, height_at(x, z - e) - height_at(x, z + e)).normalized()


func forest_at(x: float, z: float) -> float:
	var ix := clampi(int(round((x + HALF) / RES)), 0, N - 1)
	var iz := clampi(int(round((z + HALF) / RES)), 0, N - 1)
	return forest[iz * N + ix]


func water_depth_at(x: float, z: float) -> float:
	return maxf(WATER_LEVEL - height_at(x, z), 0.0)


func snap(p: Vector3) -> Vector3:
	return Vector3(p.x, height_at(p.x, p.z), p.z)


## True when a spot is good for standing wildlife: dry, fairly level, inside the map.
func is_open_ground(x: float, z: float) -> bool:
	if x * x + z * z > PLAY_RADIUS * PLAY_RADIUS:
		return false
	if height_at(x, z) < WATER_LEVEL + 0.4:
		return false
	return normal_at(x, z).y > 0.9


## UV that addresses the baked lookup textures for a world position.
func lookup_uv_scale() -> Vector2:
	return Vector2(float(N - 1) / float(N) / SIZE, 0.5 * float(N - 1) / float(N) + 0.5 / float(N))
