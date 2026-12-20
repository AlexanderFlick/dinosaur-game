class_name DinoMesh
extends RefCounted
## Accumulates skinned geometry for a procedurally built dinosaur.
##
## Vertex colour channels are used as data by dino_skin.gdshader:
##   r = dorsal factor (1 on the back, 0 on the belly)
##   g = ambient occlusion
##   b = part mask (see MASK_* below)
## The rest-pose position is also stored in CUSTOM0 so skin patterns stay glued to
## the body while it animates.

const MASK_SKIN := 0.0
const MASK_MOUTH := 0.25
const MASK_TOOTH := 0.5
const MASK_CLAW := 0.75
const MASK_EYE := 1.0

var verts := PackedVector3Array()
var uvs := PackedVector2Array()
var colors := PackedColorArray()
var bones := PackedInt32Array()
var weights := PackedFloat32Array()
var indices := PackedInt32Array()


static func ring(c: Vector3, rx: float, top: float, bot: float, b0: int, b1: int = -1, w1: float = 0.0, v: float = 0.0) -> Dictionary:
	return {"c": c, "rx": rx, "top": top, "bot": bot, "b0": b0, "b1": (b1 if b1 >= 0 else b0), "w1": w1, "v": v}


func add_vertex(p: Vector3, uv: Vector2, col: Color, b0: int, b1: int, w1: float) -> int:
	verts.append(p)
	uvs.append(uv)
	colors.append(col)
	bones.append(b0)
	bones.append(b1)
	bones.append(0)
	bones.append(0)
	weights.append(1.0 - w1)
	weights.append(w1)
	weights.append(0.0)
	weights.append(0.0)
	return verts.size() - 1


## Skin a tube through a list of rings (see ring()).
## dorsal < 0 shades by angle (back vs belly); otherwise the whole tube uses that value.
## mouth: +1 marks the top half as mouth lining, -1 the bottom half, 0 none.
func add_loft(rings: Array, sides: int, mask: float = MASK_SKIN, cap_start: bool = true, cap_end: bool = true,
		dorsal: float = -1.0, mouth: int = 0, ao: float = 1.0) -> void:
	var n := rings.size()
	if n < 2:
		return
	var start := verts.size()
	for i in n:
		var r: Dictionary = rings[i]
		var c: Vector3 = r["c"]
		var prev: Vector3 = rings[maxi(i - 1, 0)]["c"]
		var next: Vector3 = rings[mini(i + 1, n - 1)]["c"]
		var t := (next - prev)
		if t.length_squared() < 0.0000001:
			t = Vector3.FORWARD
		t = t.normalized()
		var ref := Vector3.RIGHT if absf(t.x) < 0.9 else Vector3.UP
		var up := ref.cross(t).normalized()
		var right := t.cross(up).normalized()
		for s in sides:
			var a := TAU * float(s) / sides
			var ca := cos(a)
			var sa := sin(a)
			var vr: float = r["top"] if ca >= 0.0 else r["bot"]
			var p := c + right * (sa * float(r["rx"])) + up * (ca * vr)
			var d := dorsal if dorsal >= 0.0 else ca * 0.5 + 0.5
			var m := mask
			if mouth > 0 and ca > 0.72:
				m = MASK_MOUTH
			elif mouth < 0 and ca < -0.72:
				m = MASK_MOUTH
			add_vertex(p, Vector2(float(s) / sides, float(r["v"])), Color(d, ao, m, 1.0), int(r["b0"]), int(r["b1"]), float(r["w1"]))
	for i in n - 1:
		for s in sides:
			var a0 := start + i * sides + s
			var a1 := start + i * sides + (s + 1) % sides
			var b0 := a0 + sides
			var b1 := a1 + sides
			indices.append_array([a0, b0, a1, a1, b0, b1])
	if cap_start:
		_cap(rings[0], start, sides, true, mask, dorsal, ao)
	if cap_end:
		_cap(rings[n - 1], start + (n - 1) * sides, sides, false, mask, dorsal, ao)


func _cap(r: Dictionary, first: int, sides: int, is_start: bool, mask: float, dorsal: float, ao: float) -> void:
	var d := dorsal if dorsal >= 0.0 else 0.5
	var centre := add_vertex(r["c"], Vector2(0.5, float(r["v"])), Color(d, ao, mask, 1.0), int(r["b0"]), int(r["b1"]), float(r["w1"]))
	for s in sides:
		var a := first + s
		var b := first + (s + 1) % sides
		if is_start:
			indices.append_array([centre, a, b])
		else:
			indices.append_array([centre, b, a])


## Tapered spike: teeth, claws, horns. `curve` bends the tip sideways.
func add_spike(base: Vector3, tip: Vector3, radius: float, bone: int, mask: float, curve: Vector3 = Vector3.ZERO, sides: int = 5, dorsal: float = 0.7) -> void:
	var mid := base.lerp(tip, 0.5) + curve * 0.5
	var end := tip + curve
	var rings := [
		ring(base, radius, radius, radius, bone),
		ring(mid, radius * 0.62, radius * 0.62, radius * 0.62, bone),
		ring(end.lerp(mid, 0.12), radius * 0.2, radius * 0.2, radius * 0.2, bone),
		ring(end, radius * 0.03, radius * 0.03, radius * 0.03, bone),
	]
	add_loft(rings, sides, mask, false, true, dorsal)


func add_ellipsoid(centre: Vector3, radii: Vector3, basis: Basis, bone: int, mask: float, dorsal: float = 0.8, lat: int = 6, lon: int = 9) -> void:
	var start := verts.size()
	for i in lat + 1:
		var phi := PI * float(i) / lat
		for j in lon:
			var th := TAU * float(j) / lon
			var local := Vector3(sin(phi) * cos(th) * radii.x, cos(phi) * radii.y, sin(phi) * sin(th) * radii.z)
			add_vertex(centre + basis * local, Vector2(float(j) / lon, float(i) / lat), Color(dorsal, 1.0, mask, 1.0), bone, bone, 0.0)
	for i in lat:
		for j in lon:
			var a0 := start + i * lon + j
			var a1 := start + i * lon + (j + 1) % lon
			var b0 := a0 + lon
			var b1 := a1 + lon
			indices.append_array([a0, a1, b0, a1, b1, b0])


func vertex_count() -> int:
	return verts.size()


## Smooth normals from the triangles (clockwise winding = front face, as Godot expects).
func _compute_normals() -> PackedVector3Array:
	var nrm := PackedVector3Array()
	nrm.resize(verts.size())
	var i := 0
	var count := indices.size()
	while i < count:
		var ia := indices[i]
		var ib := indices[i + 1]
		var ic := indices[i + 2]
		var a := verts[ia]
		var face := (verts[ic] - a).cross(verts[ib] - a)
		nrm[ia] += face
		nrm[ib] += face
		nrm[ic] += face
		i += 3
	for k in nrm.size():
		var v := nrm[k]
		nrm[k] = v.normalized() if v.length_squared() > 0.0000000001 else Vector3.UP
	return nrm


func commit(material: Material, into: ArrayMesh = null, skinned: bool = true) -> ArrayMesh:
	var mesh := into if into != null else ArrayMesh.new()
	if verts.is_empty():
		return mesh
	var rest := PackedFloat32Array()
	rest.resize(verts.size() * 3)
	for i in verts.size():
		var p := verts[i]
		rest[i * 3] = p.x
		rest[i * 3 + 1] = p.y
		rest[i * 3 + 2] = p.z
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = _compute_normals()
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_CUSTOM0] = rest
	if skinned:
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = indices
	var flags := Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
	mesh.surface_set_material(mesh.get_surface_count() - 1, material)
	return mesh
