extends Node3D
## Developer scene: builds the world and lines up every species so models, skins and
## lighting can be inspected. Run it from the editor (open scenes/dev_gallery.tscn and
## press F6) and fly with the mouse + WASD.
##
## Command line (used for automated screenshots):
##   godot --path . res://scenes/dev_gallery.tscn -- --shots=/tmp/out --quality=1

var terrain: Terrain
var veg: Vegetation
var atmosphere: Atmosphere
var cam: Camera3D
var bodies: Array[DinoBody] = []
var _yaw := 0.0
var _pitch := -0.15
var _walk_speed := 6.0


func _ready() -> void:
	var args := _args()
	if args.has("quality"):
		Game.settings["quality"] = int(args["quality"])
	var t0 := Time.get_ticks_msec()
	terrain = Terrain.new()
	add_child(terrain)
	terrain.generate(1337)
	print("terrain ms: ", Time.get_ticks_msec() - t0)
	t0 = Time.get_ticks_msec()
	atmosphere = Atmosphere.new()
	add_child(atmosphere)
	atmosphere.build(terrain)
	veg = Vegetation.new()
	add_child(veg)
	veg.build(terrain, int(Game.settings["quality"]))
	print("vegetation ms: ", Time.get_ticks_msec() - t0)

	var origin := terrain.spawn_point
	var ids := ["raptor", "raptor", "gallimimus", "triceratops", "tyrannosaur"]
	var offsets := [Vector3(-1.5, 0, 0), Vector3(1.5, 0, -0.5), Vector3(6, 0, -2), Vector3(14, 0, -6), Vector3(26, 0, -12)]
	for i in ids.size():
		var body := DinoBody.new()
		add_child(body)
		var look := Game.profile.duplicate(true) if ids[i] == "raptor" else {}
		if i == 1:
			look["feathers"] = 3
			look["pattern"] = 3
			look["base_color"] = Color(0.2, 0.22, 0.3)
		body.build(Species.by_id(ids[i]), look)
		var p: Vector3 = origin + offsets[i]
		body.position = terrain.snap(p)
		body.rotation.y = 0.5 + i * 0.3
		bodies.append(body)

	cam = Camera3D.new()
	cam.fov = 60.0
	cam.far = 1500.0
	add_child(cam)
	cam.position = origin + Vector3(0.0, 1.6, 6.0)
	cam.make_current()
	veg.set_focus(cam.position)
	if args.has("shots"):
		_run_shots(String(args["shots"]), origin)
	elif args.has("moods"):
		_run_moods(String(args["moods"]), origin, int(args.get("only", -1)))
	elif args.has("perf"):
		_run_perf(origin, String(args["perf"]))


func _args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		var s := String(a).trim_prefix("--")
		var parts := s.split("=", true, 1)
		out[parts[0]] = parts[1] if parts.size() > 1 else "1"
	return out


func _process(delta: float) -> void:
	for i in bodies.size():
		var b := bodies[i]
		b.anim_speed = 0.0 if i == 0 else b.run_speed * 0.6
		b.anim_bite = maxf(sin(Time.get_ticks_msec() * 0.003 + i), 0.0) if i == 0 else 0.0
		b.animate(delta)
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var dir := Vector3.ZERO
		if Input.is_key_pressed(KEY_W):
			dir -= cam.basis.z
		if Input.is_key_pressed(KEY_S):
			dir += cam.basis.z
		if Input.is_key_pressed(KEY_A):
			dir -= cam.basis.x
		if Input.is_key_pressed(KEY_D):
			dir += cam.basis.x
		var boost := 4.0 if Input.is_key_pressed(KEY_SHIFT) else 1.0
		cam.position += dir * _walk_speed * boost * delta
	veg.set_focus(cam.position)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("pause"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= event.relative.x * 0.003
		_pitch = clampf(_pitch - event.relative.y * 0.003, -1.5, 1.5)
		cam.rotation = Vector3(_pitch, _yaw, 0.0)


## One wide shot and one ground-level shot per mood.
## --perf prints what the renderer draws from fixed viewpoints: triangles and draw calls
## in the main pass and in the shadow pass. The numbers do not depend on the graphics
## card, so they can be compared between versions. --perf=<dir> also saves screenshots.
func _run_perf(origin: Vector3, dir: String) -> void:
	for b in bodies:
		b.visible = false
	if dir.length() > 1:
		DirAccess.make_dir_recursive_absolute(dir)
	# The densest forest within reach of the start, so the worst case is measured too.
	var forest := origin
	var best := -1.0
	for i in 400:
		var a := float(i) * 2.399963
		var r := 20.0 + float(i) * 0.6
		var p := Vector3(cos(a) * r, 0.0, sin(a) * r)
		var f := terrain.forest_at(p.x, p.z)
		if f > best and terrain.height_at(p.x, p.z) > Terrain.WATER_LEVEL + 1.0:
			best = f
			forest = p
	# What exists in the whole map, by kind, whether or not it is drawn.
	var totals := {}
	for child in veg.get_children():
		var mmi := child as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null or mmi.multimesh.mesh == null:
			continue
		var tris := 0
		for surf in mmi.multimesh.mesh.get_surface_count():
			var arrays := mmi.multimesh.mesh.surface_get_arrays(surf)
			var index: Variant = arrays[Mesh.ARRAY_INDEX]
			tris += (index as PackedInt32Array).size() / 3 if index != null else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
		var kind := String(mmi.name).split("_")[0]
		var row: Array = totals.get(kind, [0, 0, 0])
		row[0] += 1
		row[1] += mmi.multimesh.instance_count
		row[2] += mmi.multimesh.instance_count * tris
		totals[kind] = row
	for kind: String in totals.keys():
		print("PERF map holds %-8s %4d batches  %6d instances  %9d tris" % [kind, totals[kind][0], totals[kind][1], totals[kind][2]])
	var spots := [["open", origin], ["forest", forest]]
	var total_vis := 0
	var total_shadow := 0
	var total_calls := 0
	var views := 0
	for spot: Array in spots:
		var base: Vector3 = spot[1]
		base.y = terrain.height_at(base.x, base.z) + 1.7
		for k in 4:
			var yaw := float(k) * PI * 0.5 + 0.3
			cam.position = base
			cam.look_at(base + Vector3(sin(yaw), -0.03, cos(yaw)) * 10.0, Vector3.UP)
			veg.set_focus(cam.position)
			for i in 6:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var vp := get_viewport()
			var vis := vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
			var shadow := vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
			var calls := vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME) \
				+ vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
			print("PERF %-6s view %d: visible %8d tris  shadow %8d tris  draw calls %4d" % [String(spot[0]), k, vis, shadow, calls])
			total_vis += vis
			total_shadow += shadow
			total_calls += calls
			views += 1
			if dir.length() > 1:
				vp.get_texture().get_image().save_png(dir.path_join("%s_%d.png" % [String(spot[0]), k]))
	print("PERF average: visible %d tris  shadow %d tris  draw calls %d" % [total_vis / views, total_shadow / views, total_calls / views])
	get_tree().quit()


## --moods=<dir> renders every mood; add --only=<index> for just one.
func _run_moods(dir: String, origin: Vector3, only: int = -1) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	Game.settings["mood"] = 0
	for i in 10:
		await get_tree().process_frame
	print("origin ", origin)
	for index in Atmosphere.MOODS.size():
		if only >= 0 and index != only:
			continue
		atmosphere.set_mood(index, 0.0)
		# The sky's contribution to ambient light and fog takes a few frames to catch up.
		for i in 12:
			await get_tree().process_frame
		var label := String(Atmosphere.MOODS[index]["name"]).to_lower().replace(" ", "_")
		var sun_back := atmosphere.sun.global_transform.basis.z
		var to_sun := Vector3(sun_back.x, 0.0, sun_back.z).normalized()
		var across := Vector3(to_sun.z, 0.0, -to_sun.x)
		var views := [
			# Low, into the light, with the raptors in frame.
			["low", origin - to_sun * 7.0 + Vector3.UP * 1.3, origin + to_sun * 40.0 + Vector3.UP * 5.0],
			# The skyline: from a rise, looking up and a little off the sun.
			["sky", origin + Vector3.UP * 9.0, origin + (to_sun * 0.8 + across * 0.6) * 100.0 + Vector3.UP * 38.0],
			["volcano", origin + Vector3.UP * 3.0, origin + Vector3(sin(Atmosphere.VOLCANO_AZIMUTH), 0.24, cos(Atmosphere.VOLCANO_AZIMUTH)) * 100.0],
			["volcano_high", origin + Vector3.UP * 32.0, origin + Vector3.UP * 32.0 + Vector3(sin(Atmosphere.VOLCANO_AZIMUTH), 0.2, cos(Atmosphere.VOLCANO_AZIMUTH)) * 100.0],
			# With the light behind the camera: what the land looks like lit.
			["lit", origin + to_sun * 9.0 + Vector3.UP * 2.2, origin - to_sun * 60.0 + across * 20.0 + Vector3.UP * 6.0],
		]
		for v: Array in views:
			var p: Vector3 = v[1]
			p.y = maxf(p.y, terrain.height_at(p.x, p.z) + 1.2)
			cam.position = p
			cam.look_at(v[2], Vector3.UP)
			veg.set_focus(cam.position)
			for i in 5:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(dir.path_join("%d_%s_%s.png" % [index, label, String(v[0])]))
			print("shot ", label, " ", v[0])
	get_tree().quit()


func _run_shots(dir: String, origin: Vector3) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var views := [
		["raptor_side", origin + Vector3(-1.5, 1.1, 0.0) + Vector3(3.2, 0.3, 1.6), origin + Vector3(-1.2, 1.0, 0.0)],
		["raptor_head", origin + Vector3(-1.5, 1.5, 0.0) + Vector3(-1.4, 0.2, -1.6), origin + Vector3(-1.9, 1.45, -0.9)],
		["raptor_feathered", origin + Vector3(1.5, 1.2, -0.5) + Vector3(2.6, 0.5, 2.4), origin + Vector3(1.5, 1.0, -0.5)],
		["lineup", origin + Vector3(8.0, 4.0, 16.0), origin + Vector3(12.0, 1.5, -4.0)],
		["tri", origin + Vector3(14, 2.0, -6) + Vector3(6.5, 0.5, 5.0), origin + Vector3(14, 1.6, -6)],
		["rex", origin + Vector3(26, 3.0, -12) + Vector3(10.0, 0.0, 9.0), origin + Vector3(26, 3.2, -12)],
		["vista", origin + Vector3(0.0, 14.0, 0.0), origin + Vector3(80.0, 2.0, -80.0)],
		["ground", origin + Vector3(-6.0, 1.25, 4.0), origin + Vector3(-60.0, 3.0, -30.0)],
	]
	for i in 12:
		await get_tree().process_frame
	for v in views:
		var p: Vector3 = v[1]
		p.y = maxf(p.y, terrain.height_at(p.x, p.z) + 0.6)
		cam.position = p
		cam.look_at(v[2], Vector3.UP)
		veg.set_focus(cam.position)
		for i in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(dir.path_join(String(v[0]) + ".png"))
		print("shot ", v[0])
	get_tree().quit()
