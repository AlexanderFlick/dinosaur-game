class_name Vegetation
extends Node3D
## Plants and rocks. All meshes are generated in code:
##  - grass and ferns are a grid of cells that follows the player, with detail by distance
##  - trees and rocks are static MultiMeshes in chunks; trees step down in detail with distance
## Nothing here is drawn at full detail unless it is near the player and in view.
## Also owns the trunk/rock colliders and a spatial hash of obstacles for AI steering.

const TREE_CHUNK := 64.0
## Chunks of trees nearer than this are drawn in full; beyond it, in their distant form.
const TREE_NEAR := 115.0
## Half the width of the band over which the two cross-fade.
const TREE_FADE := 12.0
const ROCK_CHUNK := 128.0
## Scanned trees are heavier, so they sit in smaller chunks and step down sooner: the
## full model up close, a light model in the middle distance, then a flat card.
const SCAN_CHUNK := 32.0
const SCAN_NEAR := 46.0
const SCAN_MID := 130.0
## Saplings are small enough to drop altogether beyond this distance. They are only
## four triangles each, so they sit in big chunks and shrink away one by one in the shader.
const SAPLING_REACH := 100.0
const SAPLING_CHUNK := 96.0
const HASH_CELL := 10.0
## Height of the tallest blade in a clump before per-plant and per-patch variation.
const GRASS_HEIGHT := 0.7
## Between these distances the grass thins to half as many, wider, blades.
const GRASS_THIN_START := 30.0
const GRASS_THIN_END := 42.0

var terrain: Terrain
var grass_mat: ShaderMaterial
var fern_mat: ShaderMaterial
## cell -> PackedVector3Array of (x, z, radius)
var obstacle_hash: Dictionary = {}
## cell -> PackedFloat32Array: the world height of the top of each obstacle in that cell,
## in the same order as obstacle_hash. INF for trees and tree ferns, which are never jumped.
var obstacle_tops: Dictionary = {}

var _rng := RandomNumberGenerator.new()
var _bark_mat: StandardMaterial3D
var _rock_mat: StandardMaterial3D
var _collider_body: StaticBody3D
var _cover_mats: Array[ShaderMaterial] = []
var _layers: Array[Dictionary] = []
var _layout_pos := Vector3(INF, 0.0, INF)
var _empty := PackedVector3Array()
var _empty_tops := PackedFloat32Array()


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
	_build_saplings()
	_build_rocks()


## Call every frame with the player's position (the camera's, in the gallery).
func set_focus(pos: Vector3) -> void:
	for m in _cover_mats:
		m.set_shader_parameter("focus_pos", pos)
	# The cells only need looking at again once the player has moved a little.
	if absf(pos.x - _layout_pos.x) + absf(pos.z - _layout_pos.z) > 1.0:
		_layout_pos = pos
		_layout_cover(pos)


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


## Obstacles (x, z, radius) in one hash cell, by cell coordinates.
func obstacles_at(cell: Vector2i) -> PackedVector3Array:
	return obstacle_hash.get(cell, _empty)


## World heights of the tops of the obstacles in one hash cell, in obstacles_at() order.
func obstacle_tops_at(cell: Vector2i) -> PackedFloat32Array:
	return obstacle_tops.get(cell, _empty_tops)


## Hard separation: move a point out of any obstacle it overlaps. An animal in the air
## passes `feet_y` (its feet's height) so that it is not pushed off a rock it is clearing.
func resolve(pos: Vector3, radius: float, feet_y: float = -INF) -> Vector3:
	var cx := floori(pos.x / HASH_CELL)
	var cz := floori(pos.z / HASH_CELL)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var cell := Vector2i(cx + dx, cz + dz)
			var list: PackedVector3Array = obstacle_hash.get(cell, _empty)
			var tops: PackedFloat32Array = obstacle_tops.get(cell, _empty_tops) if feet_y > -INF else _empty_tops
			for i in list.size():
				var o := list[i]
				if i < tops.size() and tops[i] < feet_y:
					continue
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


func _cover(m: ShaderMaterial, channel: float, fade_start: float, fade_end: float) -> void:
	m.set_shader_parameter("cover", 1.0)
	m.set_shader_parameter("height_tex", terrain.height_tex)
	m.set_shader_parameter("splat_tex", terrain.splat_tex)
	m.set_shader_parameter("density_channel", channel)
	m.set_shader_parameter("fade_start", fade_start)
	m.set_shader_parameter("fade_end", fade_end)
	_cover_mats.append(m)


# --------------------------------------------------------------------------- ground cover
#
# Grass and ferns are laid out in square cells that follow the player. Each cell is its
# own batch, so cells behind the camera are not drawn at all, and each cell picks a level
# of detail from how far away it is. When the player walks out of one side of the grid the
# cells on the far side are moved round to the front.

func _build_ground_cover(quality: int) -> void:
	# Clumps of grass per square metre, and ferns per cell, for each graphics preset.
	var grass_density: float = [4.0, 6.5, 8.5, 11.5][quality]
	# Extra clumps per square metre in the few metres around the player, where gaps show.
	var near_density: float = [7.0, 10.5, 14.0, 19.0][quality]
	var fern_count: int = [45, 79, 119, 161][quality]

	var wind_noise := FastNoiseLite.new()
	wind_noise.seed = 9
	wind_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	wind_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	wind_noise.fractal_octaves = 3
	wind_noise.frequency = 0.011
	var wind_tex := NoiseTexture2D.new()
	wind_tex.width = 256
	wind_tex.height = 256
	wind_tex.seamless = true
	wind_tex.noise = wind_noise

	# Grass: long blades in clumps that lie over in the wind, in the manner of the
	# fields in Ghost of Tsushima. Gusts travel across the field as bright bands.
	var grass_cell := 16.0
	var grass_cells := 8
	var grass_reach := grass_cell * grass_cells * 0.5 - grass_cell * 0.5
	grass_mat = ShaderMaterial.new()
	grass_mat.shader = load("res://shaders/grass.gdshader")
	grass_mat.set_shader_parameter("color_root", Color(0.028, 0.05, 0.012))
	grass_mat.set_shader_parameter("color_tip", Color(0.20, 0.31, 0.07))
	grass_mat.set_shader_parameter("wind_strength", 0.06)
	grass_mat.set_shader_parameter("sway_height", GRASS_HEIGHT)
	grass_mat.set_shader_parameter("bend_radius", 1.8)
	grass_mat.set_shader_parameter("up_normal", 0.45)
	grass_mat.set_shader_parameter("flow", 0.68)
	grass_mat.set_shader_parameter("patch_height", 0.25)
	grass_mat.set_shader_parameter("wind_tex", wind_tex)
	grass_mat.set_shader_parameter("thin_start", GRASS_THIN_START)
	grass_mat.set_shader_parameter("thin_end", GRASS_THIN_END)
	grass_mat.set_shader_parameter("world_size", Terrain.SIZE)
	grass_mat.set_shader_parameter("grid_n", float(Terrain.N))
	_cover(grass_mat, 1.0, grass_reach - 10.0, grass_reach)
	var blades := _make_grass_levels()
	for m in blades:
		m.surface_set_material(0, grass_mat)
	_add_cover_layer({
		"name": "Grass", "cell": grass_cell, "cells": grass_cells,
		"per_cell": int(grass_density * grass_cell * grass_cell),
		# Full blades close by, simpler ones further out, and beyond the distance where
		# the shader has thinned the field to half, single triangles at half the count.
		# (Full blades only in the cells round the player: the near layer below covers
		# the same ground, and the field's own count went up when it was thickened.)
		"levels": blades, "fractions": [1.0, 1.0, 0.5],
		"level_ends": [17.0, 1.0e9], "half_from": GRASS_THIN_END + 1.5,
		"reach": grass_reach, "top": 1.6, "shadow_within": -1.0,
		"s_min": 0.8, "s_max": 1.2,
	})
	# The same grass again in a small grid right around the player, shrinking away with
	# distance, so the field is thick where it is looked at most closely.
	var near_mat: ShaderMaterial = grass_mat.duplicate()
	near_mat.set_shader_parameter("thin_start", 100000.0)
	near_mat.set_shader_parameter("thin_end", 100001.0)
	_cover(near_mat, 1.0, 6.0, 12.0)
	var near_blades: ArrayMesh = blades[0].duplicate()
	near_blades.surface_set_material(0, near_mat)
	_add_cover_layer({
		"name": "GrassNear", "cell": 8.0, "cells": 4, "per_cell": int(near_density * 64.0),
		"levels": [near_blades], "fractions": [1.0],
		"level_ends": [], "half_from": 1.0e9,
		"reach": 12.0, "top": 1.6, "shadow_within": -1.0,
		"s_min": 0.8, "s_max": 1.2,
	})

	var fern_cell := 150.0 / 7.0
	var fern_cells := 7
	var fern_reach := fern_cell * fern_cells * 0.5 - fern_cell * 0.5
	fern_mat = _frond_material(Color(0.03, 0.08, 0.02), Color(0.22, 0.38, 0.09), 15.0, 0.07, 0.9)
	fern_mat.set_shader_parameter("bend_radius", 1.3)
	fern_mat.set_shader_parameter("up_normal", 0.35)
	_cover(fern_mat, 2.0, fern_reach - 12.0, fern_reach)
	var ferns: Array[ArrayMesh] = [_make_fern(6), _make_fern(2)]
	for m in ferns:
		m.surface_set_material(0, fern_mat)
	_add_cover_layer({
		"name": "Ferns", "cell": fern_cell, "cells": fern_cells, "per_cell": fern_count,
		"levels": ferns, "fractions": [1.0, 1.0],
		"level_ends": [34.0], "half_from": 1.0e9,
		"reach": fern_reach, "top": 2.4, "shadow_within": 30.0 if quality >= 2 else -1.0,
		"s_min": 0.6, "s_max": 1.5,
	})


func _add_cover_layer(cfg: Dictionary) -> void:
	var cell: float = cfg["cell"]
	var cells: int = cfg["cells"]
	var per_cell: int = cfg["per_cell"]
	var levels: Array = cfg["levels"]
	var fractions: Array = cfg["fractions"]
	var half := cell * 0.5
	# A handful of instance buffers shared by all the cells (each cell also gets one of
	# four rotations), so the grid costs little memory however large it is.
	var variants := 6
	var batches: Array = []
	# Its own random numbers, so the trees stand in the same places on every preset.
	var _rng := RandomNumberGenerator.new()
	_rng.seed = terrain.world_seed + 200 + _layers.size()
	for v in variants:
		var buf := PackedFloat32Array()
		buf.resize(per_cell * 16)
		for i in per_cell:
			var s := _rng.randf_range(cfg["s_min"], cfg["s_max"])
			var b := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.85, 1.15), s))
			var o := i * 16
			buf[o] = b.x.x
			buf[o + 1] = b.y.x
			buf[o + 2] = b.z.x
			buf[o + 3] = _rng.randf_range(-half, half)
			buf[o + 4] = b.x.y
			buf[o + 5] = b.y.y
			buf[o + 6] = b.z.y
			buf[o + 7] = 0.0
			buf[o + 8] = b.x.z
			buf[o + 9] = b.y.z
			buf[o + 10] = b.z.z
			buf[o + 11] = _rng.randf_range(-half, half)
			# Custom data: r thins by ground type, g tints, b is this instance's place
			# in the order (what distance thinning and the half-count level go by).
			buf[o + 12] = _rng.randf()
			buf[o + 13] = _rng.randf()
			buf[o + 14] = (float(i) + 0.5) / per_cell
			buf[o + 15] = _rng.randf()
		var row: Array = []
		for l in levels.size():
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = levels[l]
			mm.instance_count = per_cell
			mm.buffer = buf
			if float(fractions[l]) < 1.0:
				mm.visible_instance_count = int(per_cell * float(fractions[l]))
			row.append(mm)
		batches.append(row)

	var nodes: Array[MultiMeshInstance3D] = []
	var centres := PackedVector2Array()
	var variant_of := PackedInt32Array()
	var level_of := PackedInt32Array()
	var tile := cell * cells
	for j in cells:
		for i in cells:
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "%s_%d_%d" % [cfg["name"], i, j]
			mmi.rotation.y = float(_rng.randi() % 4) * PI * 0.5
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			add_child(mmi)
			nodes.append(mmi)
			centres.append(Vector2(-tile * 0.5 + (i + 0.5) * cell, -tile * 0.5 + (j + 0.5) * cell))
			variant_of.append(_rng.randi() % variants)
			level_of.append(-1)
	cfg["tile"] = tile
	cfg["batches"] = batches
	cfg["nodes"] = nodes
	cfg["centres"] = centres
	cfg["variant_of"] = variant_of
	cfg["level_of"] = level_of
	_layers.append(cfg)


## Moves cells round to stay under the player and picks each cell's level of detail.
func _layout_cover(pos: Vector3) -> void:
	for layer: Dictionary in _layers:
		var tile: float = layer["tile"]
		var cell: float = layer["cell"]
		var half := cell * 0.5
		var reach: float = layer["reach"]
		var level_ends: Array = layer["level_ends"]
		var half_from: float = layer["half_from"]
		var shadow_within: float = layer["shadow_within"]
		var nodes: Array[MultiMeshInstance3D] = layer["nodes"]
		var centres: PackedVector2Array = layer["centres"]
		var variant_of: PackedInt32Array = layer["variant_of"]
		var level_of: PackedInt32Array = layer["level_of"]
		var batches: Array = layer["batches"]
		for k in nodes.size():
			var mmi := nodes[k]
			var c := centres[k]
			var wx := c.x - tile * floorf((c.x - pos.x) / tile + 0.5)
			var wz := c.y - tile * floorf((c.y - pos.z) / tile + 0.5)
			var moved := level_of[k] < 0 or absf(mmi.position.x - wx) > 0.01 or absf(mmi.position.z - wz) > 0.01
			if moved:
				mmi.position = Vector3(wx, 0.0, wz)
				mmi.custom_aabb = _cell_bounds(wx, wz, half, layer["top"])
			# Distance to the nearest point of the cell, and to its centre.
			var nx := maxf(absf(wx - pos.x) - half, 0.0)
			var nz := maxf(absf(wz - pos.z) - half, 0.0)
			var nearest := sqrt(nx * nx + nz * nz)
			var centre := Vector2(wx - pos.x, wz - pos.z).length()
			var off_map := absf(wx) - half > Terrain.HALF or absf(wz) - half > Terrain.HALF
			if nearest > reach or off_map:
				mmi.visible = false
				if level_of[k] < 0:
					level_of[k] = 0
					mmi.multimesh = batches[variant_of[k]][0]
				continue
			mmi.visible = true
			var level := level_ends.size()
			for l in level_ends.size():
				if centre < float(level_ends[l]):
					level = l
					break
			if nearest >= half_from:
				level = batches[0].size() - 1
			level = mini(level, batches[0].size() - 1)
			if level != level_of[k] or mmi.multimesh == null:
				level_of[k] = level
				mmi.multimesh = batches[variant_of[k]][level]
			var shadows := shadow_within > 0.0 and centre < shadow_within
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		layer["level_of"] = level_of


## Bounds of a ground-cover cell in the cell's own space. The shader drops every plant
## onto the terrain, so the box has to span the ground heights under the cell.
func _cell_bounds(wx: float, wz: float, half: float, top: float) -> AABB:
	var lo := INF
	var hi := -INF
	for oz: float in [-half, 0.0, half]:
		for ox: float in [-half, 0.0, half]:
			var h := terrain.height_at(clampf(wx + ox, -Terrain.HALF, Terrain.HALF), clampf(wz + oz, -Terrain.HALF, Terrain.HALF))
			lo = minf(lo, h)
			hi = maxf(hi, h)
	var pad := 2.0
	return AABB(Vector3(-half - pad, lo - 1.5, -half - pad), Vector3(half * 2.0 + pad * 2.0, hi - lo + 3.0 + top, half * 2.0 + pad * 2.0))


## One clump of grass at three levels of detail: eight tall blades and six short, broad
## ones underneath that fill the clump's foot, which is what makes a field look thick
## instead of like stalks standing in soil. Every level has the same tall blades in the
## same places, so a clump does not visibly change when its level does. The short ones
## are only in the first level: from further off the feet of the clumps are hidden behind
## the grass in front, and they were a third of what the field cost to draw.
func _make_grass_levels() -> Array[ArrayMesh]:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var blades: Array[Dictionary] = []
	for b in 14:
		var short := b >= 8
		blades.append({
			"angle": rng.randf() * TAU,
			"base": Vector3(rng.randf_range(-0.27, 0.27), 0.0, rng.randf_range(-0.27, 0.27)),
			"height": GRASS_HEIGHT * (rng.randf_range(0.3, 0.52) if short else rng.randf_range(0.62, 1.0)),
			"width": rng.randf_range(0.022, 0.034) if short else rng.randf_range(0.017, 0.029),
			"lean": rng.randf_range(0.1, 0.24) if short else rng.randf_range(0.07, 0.24),
			"short": short,
			# For the wind (see foliage_common.gdshaderinc): a random number of its own,
			# and how freely it bends.
			"own": rng.randf(),
			"bend": 0.6 if short else 1.0,
		})
	var out: Array[ArrayMesh] = []
	# Rows of vertices up a tall blade and up a short one, at each level.
	for level: Array in [[3, 2], [2, 0], [1, 0]]:
		var verts := PackedVector3Array()
		var nrms := PackedVector3Array()
		var uvs := PackedVector2Array()
		var uv2s := PackedVector2Array()
		var cols := PackedColorArray()
		var idx := PackedInt32Array()
		for blade: Dictionary in blades:
			var rows: int = level[1] if bool(blade["short"]) else level[0]
			if rows == 0:
				continue
			var face := Vector3(cos(blade["angle"]), 0.0, sin(blade["angle"]))
			var side := Vector3(-face.z, 0.0, face.x)
			var h: float = blade["height"]
			var col := Color(float(blade["own"]), float(blade["bend"]), 0.0)
			var start := verts.size()
			for r in rows:
				var t := float(r) / rows
				var centre: Vector3 = blade["base"] + Vector3.UP * (h * t) + face * (float(blade["lean"]) * t * t)
				# Widest a little above the ground, tapering to the point.
				var hw: float = float(blade["width"]) * (1.0 - 0.9 * pow(t, 1.3)) * (0.75 + 0.25 * minf(t * 4.0, 1.0))
				for sgn: float in [-1.0, 1.0]:
					verts.append(centre + side * (hw * sgn))
					# Normals splayed outwards so the blade shades as if it were folded.
					nrms.append((face + side * (0.55 * sgn) + Vector3.UP * 0.2).normalized())
					uvs.append(Vector2(0.5 + 0.5 * sgn, t))
					# UV2 is the offset from the midrib, which lets the shader widen blades.
					uv2s.append(Vector2(side.x, side.z) * (hw * sgn))
					cols.append(col)
			verts.append(blade["base"] + Vector3.UP * h + face * float(blade["lean"]))
			nrms.append((face + Vector3.UP * 0.3).normalized())
			uvs.append(Vector2(0.5, 1.0))
			uv2s.append(Vector2.ZERO)
			cols.append(col)
			for r in rows - 1:
				var a := start + r * 2
				idx.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])
			var last := start + (rows - 1) * 2
			idx.append_array([last, last + 1, start + rows * 2])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = nrms
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_TEX_UV2] = uv2s
		arrays[Mesh.ARRAY_COLOR] = cols
		arrays[Mesh.ARRAY_INDEX] = idx
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.append(mesh)
	return out


## A fern. Fewer segments along each frond for the distant version, same fronds.
func _make_fern(segments: int) -> ArrayMesh:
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
		_add_frond(verts, nrms, uvs, idx, dir * 0.04, dir, length, length * 0.36, rng.randf_range(0.75, 1.15), rng.randf_range(0.7, 1.0), segments)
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
#
# Every kind of tree has a list of "levels": the same tree at decreasing detail. Trees
# are grouped into chunks, and each chunk shows one level depending on how far it is
# from the camera, cross-fading at the boundary. Imported tree models slot in here: give
# a species more levels (for example the full model, a reduced model and a flat card).

## Tapered trunk with a slight lean, as its own surface.
func _add_trunk(mesh: ArrayMesh, height: float, r_base: float, r_top: float, flare: float, rng: RandomNumberGenerator, sides: int = 9, rings: int = 7) -> void:
	var verts := PackedVector3Array()
	var nrms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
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


## `full` is the close-up plant. The distant version draws the same random numbers, so
## it has the same shape, but far fewer triangles.
func _make_tree_fern(seed_value: int, mat: ShaderMaterial, full: bool) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var mesh := ArrayMesh.new()
	var height := 4.6
	if full:
		_add_trunk(mesh, height, 0.2, 0.13, 0.06, rng)
	else:
		_add_trunk(mesh, height, 0.2, 0.13, 0.06, rng, 4, 1)
	var verts := PackedVector3Array()
	var nrms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var count := 12
	for f in count:
		var a := TAU * float(f) / count + rng.randf_range(-0.2, 0.2)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var length := rng.randf_range(2.3, 3.1)
		_add_frond(verts, nrms, uvs, idx, Vector3(0, height - 0.35, 0), dir, length, length * 0.34, rng.randf_range(0.55, 0.95), rng.randf_range(0.75, 1.05), 6 if full else 2)
	_commit(verts, nrms, uvs, idx, mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	return mesh


func _make_cycad(seed_value: int, mat: ShaderMaterial, full: bool) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var mesh := ArrayMesh.new()
	var height := 1.15
	if full:
		_add_trunk(mesh, height, 0.36, 0.3, 0.05, rng)
	else:
		_add_trunk(mesh, height, 0.36, 0.3, 0.05, rng, 5, 1)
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
		_add_frond(verts, nrms, uvs, idx, Vector3(0, height - 0.3, 0) + dir * 0.12, dir, length, length * 0.3, upright, upright * 0.55, 5 if full else 2)
	_commit(verts, nrms, uvs, idx, mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	return mesh


## Firs and pines grow in their own stands. Above zero is pine country; the last term
## blurs the border so that the two mix where they meet.
func _stand(x: float, z: float) -> float:
	var blur := sin(x * 12.9898 + z * 78.233) * 43758.5453
	return sin(x * 0.013 + 1.7) * cos(z * 0.011 - 0.6) + 0.35 * sin((x + z) * 0.031) + (blur - floorf(blur) - 0.5) * 0.5


func _build_trees() -> void:
	var treefern_mat := _frond_material(Color(0.03, 0.09, 0.02), Color(0.20, 0.36, 0.08), 20.0, 0.10, 5.0)
	var cycad_mat := _frond_material(Color(0.04, 0.08, 0.02), Color(0.26, 0.34, 0.10), 30.0, 0.04, 2.0)
	# The scanned trees come first, in TreeModels' order (which is also their place on
	# the sheet of cards). Two generated plants follow, each with a full and a distant
	# level; "ends" is where a chunk steps down to the next.
	var species: Array = TreeModels.trees().duplicate()
	var scanned := species.size()
	var tree_fern := scanned
	var cycad := scanned + 1
	species.append({"levels": [_make_tree_fern(21, treefern_mat, true), _make_tree_fern(21, treefern_mat, false)], "ends": [TREE_NEAR * 0.7], "trunk": 0.2, "smin": 0.7, "smax": 1.3})
	species.append({"levels": [_make_cycad(31, cycad_mat, true), _make_cycad(31, cycad_mat, false)], "ends": [TREE_NEAR * 0.55], "trunk": 0.38, "smin": 0.7, "smax": 1.5})
	# "fir:false" -> the grown firs, "pine:true" -> the young pines, and so on.
	var choices := {}
	for i in scanned:
		var label := "%s:%s" % [species[i]["group"], species[i]["young"]]
		if not choices.has(label):
			choices[label] = []
		(choices[label] as Array).append(i)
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
			# What grows here: a conifer, a tree fern, a cycad, or nothing.
			var kind := -1
			var in_open := false
			if roll < f * 0.62:
				if h < 2.0 and pick < 0.55:
					kind = tree_fern
				elif pick < 0.7:
					kind = 0
				elif pick < 0.9:
					kind = tree_fern
				else:
					kind = cycad
			elif f < 0.3 and roll > 0.972 and x * x + z * z > 30.0 * 30.0:
				in_open = true
				kind = cycad if pick < 0.7 else (0 if pick < 0.85 else tree_fern)
			if kind < 0:
				continue
			if kind == 0:
				# Which conifer: fir or pine by the stand it is in, and a young tree about one
				# time in four (half the time out in the open). Which of the three shapes is
				# decided per chunk, not per tree: neighbours then share a model and are drawn
				# together, and each one's own turn, size and tint keep them from looking alike.
				var age := sin(x * 91.7 + z * 47.3) * 9871.3
				var young := age - floorf(age) < (0.5 if in_open else 0.26)
				var pine := _stand(x, z) > 0.0
				var options: Array = choices["%s:%s" % ["pine" if pine else "fir", young]]
				var shape := sin(floorf((x + Terrain.HALF) / SCAN_CHUNK) * 13.1 + floorf((z + Terrain.HALF) / SCAN_CHUNK) * 77.7 + (3.3 if young else 0.0) + (1.9 if pine else 0.0)) * 5413.7
				kind = options[mini(int((shape - floorf(shape)) * options.size()), options.size() - 1)]
			var sp: Dictionary = species[kind]
			var s := lerpf(sp["smin"], sp["smax"], size_roll)
			var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s)), Vector3(x, h, z))
			var chunk := SCAN_CHUNK if kind < scanned else TREE_CHUNK
			var key := Vector2i(floori((x + Terrain.HALF) / chunk), floori((z + Terrain.HALF) / chunk))
			var bucket: Dictionary = buckets[kind]
			if not bucket.has(key):
				bucket[key] = []
			(bucket[key] as Array).append(xf)
			var trunk_r: float = sp["trunk"] * s
			# A cycad is a squat trunk under soft fronds: low enough for a raptor to clear.
			_add_obstacle(x, z, trunk_r, h + (1.15 + 0.25) * s if kind == cycad else INF)
			_add_cylinder(Vector3(x, h, z), trunk_r, 6.0 if kind != cycad else 1.3 * s)

	var shadows_on := GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var shadows_off := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shadows_only := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var cards := TreeModels.has_cards()
	# chunk -> [Array of transforms, Array of which tree each one is]
	var card_lists := {}
	for kind2 in species.size():
		var sp2: Dictionary = species[kind2]
		var bucket2: Dictionary = buckets[kind2]
		for key2: Vector2i in bucket2.keys():
			var list: Array = bucket2[key2]
			var tag := "%d_%d_%d" % [kind2, key2.x, key2.y]
			if kind2 < scanned:
				# Close up: the full model, with the light model standing in for its shadow.
				_add_batch("Trees_" + tag, list, sp2["near"], 0.0, SCAN_NEAR, true, shadows_off, 5.0)
				_add_batch("TreeShadows_" + tag, list, sp2["mid"], 0.0, SCAN_NEAR, true, shadows_only, 5.0)
				_add_batch("TreesMid_" + tag, list, sp2["mid"], SCAN_NEAR, SCAN_MID if cards else 0.0, true, shadows_on, 9.0 if cards else 5.0)
				if not card_lists.has(key2):
					card_lists[key2] = [[], []]
				(card_lists[key2][0] as Array).append_array(list)
				for i in list.size():
					(card_lists[key2][1] as Array).append(float(kind2))
			else:
				_add_batch("Plants_" + tag, list, sp2["levels"][0], 0.0, sp2["ends"][0], true, shadows_on, TREE_FADE)
	# Far away every scanned tree in a chunk is one batch of cards.
	if cards:
		for key3: Vector2i in card_lists.keys():
			_add_batch("TreeCards_%d_%d" % [key3.x, key3.y], card_lists[key3][0], TreeModels.card_mesh(), SCAN_MID, 0.0, true, shadows_on, 9.0, card_lists[key3][1])
	# The generated plants' distant level: no shadows, and dropped altogether further out.
	for group: Array in [[tree_fern, 280.0], [cycad, 190.0]]:
		var sp3: Dictionary = species[group[0]]
		var bucket3: Dictionary = buckets[group[0]]
		for key4: Vector2i in bucket3.keys():
			_add_batch("PlantsFar_%d_%d_%d" % [group[0], key4.x, key4.y], bucket3[key4], sp3["levels"][1], sp3["ends"][0], group[1], true, shadows_off, TREE_FADE)


## Knee-high fir and pine saplings through the forest and along its edges. Each is two
## crossed pictures of a real sapling, so a whole chunk of them is one small batch.
func _build_saplings() -> void:
	if not TreeModels.has_saplings():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain.world_seed + 300
	# chunk -> [Array of transforms, Array of which sapling each one is]
	var lists := {}
	var placed := 0
	var tries := 0
	while placed < 3200 and tries < 60000:
		tries += 1
		var x := rng.randf_range(-345.0, 345.0)
		var z := rng.randf_range(-345.0, 345.0)
		var which := rng.randi() % 3
		var s := rng.randf_range(0.75, 1.35)
		var yaw := rng.randf() * TAU
		var chance := rng.randf()
		if x * x + z * z > 345.0 * 345.0:
			continue
		var h := terrain.height_at(x, z)
		if h < Terrain.WATER_LEVEL + 0.4 or terrain.normal_at(x, z).y < 0.86:
			continue
		# Thickest in and around forest, a scattering in the open.
		if chance > clampf(terrain.forest_at(x, z) * 1.5 + 0.07, 0.0, 0.9):
			continue
		var key := Vector2i(floori((x + Terrain.HALF) / SAPLING_CHUNK), floori((z + Terrain.HALF) / SAPLING_CHUNK))
		if not lists.has(key):
			lists[key] = [[], []]
		(lists[key][0] as Array).append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s)), Vector3(x, h, z)))
		(lists[key][1] as Array).append(float(which + (3 if _stand(x, z) > 0.0 else 0)))
		placed += 1
	var mesh := TreeModels.sapling_mesh()
	(mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("reach", SAPLING_REACH)
	# A chunk is dropped once even its nearest corner is out of reach. No shadows: they
	# stand in grass that casts none either.
	for key2: Vector2i in lists.keys():
		_add_batch("Saplings_%d_%d" % [key2.x, key2.y], lists[key2][0], mesh, 0.0, SAPLING_REACH + SAPLING_CHUNK * 0.75, true, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 0.0, lists[key2][1])


## One batch of instances, shown while the camera is between `from` and `to` metres from
## the batch (0 means no limit), cross-fading with whatever shows on the other side.
## `first` optionally gives each instance's first custom value (which card it shows).
func _add_batch(batch_name: String, list: Array, mesh: Mesh, from: float, to: float, tinted: bool, shadows: int, fade: float, first: Array = []) -> void:
	var stride := 16 if tinted else 12
	var buf := PackedFloat32Array()
	buf.resize(list.size() * stride)
	for i in list.size():
		var xf: Transform3D = list[i]
		var b := xf.basis
		var o := i * stride
		buf[o] = b.x.x
		buf[o + 1] = b.y.x
		buf[o + 2] = b.z.x
		buf[o + 3] = xf.origin.x
		buf[o + 4] = b.x.y
		buf[o + 5] = b.y.y
		buf[o + 6] = b.z.y
		buf[o + 7] = xf.origin.y
		buf[o + 8] = b.x.z
		buf[o + 9] = b.y.z
		buf[o + 10] = b.z.z
		buf[o + 11] = xf.origin.z
		if tinted:
			# The tint comes from where the tree stands, so a tree keeps its colour
			# when it changes level.
			var hash_a := sin(xf.origin.x * 12.9898 + xf.origin.z * 78.233) * 43758.5453
			var hash_b := sin(xf.origin.x * 39.3468 + xf.origin.z * 11.135) * 24634.6345
			buf[o + 12] = float(first[i]) if not first.is_empty() else hash_b - floorf(hash_b)
			buf[o + 13] = hash_a - floorf(hash_a)
			buf[o + 14] = 0.5
			buf[o + 15] = 1.0
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = tinted
	mm.mesh = mesh
	mm.instance_count = list.size()
	mm.buffer = buf
	var mmi := MultiMeshInstance3D.new()
	mmi.name = batch_name
	mmi.multimesh = mm
	mmi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mmi.cast_shadow = shadows as GeometryInstance3D.ShadowCastingSetting
	if from > 0.0 or to > 0.0:
		# A shadow-only stand-in has nothing to fade; it just switches.
		if shadows != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		if from > 0.0:
			mmi.visibility_range_begin = from
			mmi.visibility_range_begin_margin = fade
		if to > 0.0:
			mmi.visibility_range_end = to
			mmi.visibility_range_end_margin = fade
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
	# mesh index -> chunk -> Array[Transform3D]
	var buckets: Array = [{}, {}, {}]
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
		var key := Vector2i(floori((x + Terrain.HALF) / ROCK_CHUNK), floori((z + Terrain.HALF) / ROCK_CHUNK))
		var bucket: Dictionary = buckets[kind]
		if not bucket.has(key):
			bucket[key] = []
		(bucket[key] as Array).append(Transform3D(b, Vector3(x, h + s * 0.1, z)))
		# Its top, for the pack's hops: where it sits plus the height of its mesh.
		_add_obstacle(x, z, s * 0.95, h + s * (0.1 + (meshes[kind] as ArrayMesh).get_aabb().end.y))
		var sph := SphereShape3D.new()
		sph.radius = s * 0.86
		var cs := CollisionShape3D.new()
		cs.shape = sph
		cs.position = Vector3(x, h + s * 0.02, z)
		_collider_body.add_child(cs)
		placed += 1
	# In chunks, so rocks that are out of view or out of shadow range are skipped.
	for kind2 in 3:
		var bucket2: Dictionary = buckets[kind2]
		for key2: Vector2i in bucket2.keys():
			_add_batch("Rocks_%d_%d_%d" % [kind2, key2.x, key2.y], bucket2[key2], meshes[kind2], 0.0, 0.0, false, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 0.0)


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


## `top` is the world height of the obstacle's top; leave it at INF for anything that
## must never be jumped (trees).
func _add_obstacle(x: float, z: float, radius: float, top: float = INF) -> void:
	var key := Vector2i(floori(x / HASH_CELL), floori(z / HASH_CELL))
	var list: PackedVector3Array = obstacle_hash.get(key, PackedVector3Array())
	list.append(Vector3(x, z, radius))
	obstacle_hash[key] = list
	var tops: PackedFloat32Array = obstacle_tops.get(key, PackedFloat32Array())
	tops.append(top)
	obstacle_tops[key] = tops
