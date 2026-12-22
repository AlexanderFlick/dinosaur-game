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


## Added to the camera's place when telling the vegetation where to grow grass: a big
## number moves the grass away, for views that need to see an animal's feet.
var _focus_off := Vector3.ZERO


func _ready() -> void:
	var args := _args()
	if args.has("quality"):
		Game.settings["quality"] = int(args["quality"])
	if args.has("bake-cards"):
		await _bake_cards(String(args["bake-cards"]))
		get_tree().quit()
		return
	if args.has("bake-saplings"):
		await _bake_saplings(String(args["bake-saplings"]))
		get_tree().quit()
		return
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
	elif args.has("grass"):
		_run_grass(String(args["grass"]), origin, int(args.get("mood", 0)), int(args.get("frames", 1)), String(args.get("at", "field")))
	elif args.has("dinos"):
		_run_dinos(String(args["dinos"]), origin, int(args.get("mood", 0)), String(args.get("view", "")))
	elif args.has("trees"):
		_run_trees(String(args["trees"]), origin, int(args.get("mood", 0)), String(args.get("view", "")))


func _exit_tree() -> void:
	TreeModels.release()
	DinoModels.release()


func _args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		var s := String(a).trim_prefix("--")
		var parts := s.split("=", true, 1)
		out[parts[0]] = parts[1] if parts.size() > 1 else "1"
	return out


func _process(delta: float) -> void:
	if cam == null:
		return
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
	veg.set_focus(cam.position + _focus_off)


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
## --bake-cards=<dir> renders the picture each distant tree is drawn with: every scanned
## tree from the side with no lighting, once in colour and once with its surface
## directions as colour, into two sheets. Copy them to assets/trees/ after checking them.
func _bake_cards(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	RenderingServer.global_shader_parameter_set("wind_gust", 0.0)
	var trees := TreeModels.trees()
	var slot := Vector2i(512, 1024)
	for pass_name: String in ["colour", "normals"]:
		for m: ShaderMaterial in TreeModels.materials():
			m.set_shader_parameter("bake_normals", 1.0 if pass_name == "normals" else 0.0)
		var sheet := Image.create(slot.x * TreeModels.CARD_COLUMNS, slot.y * TreeModels.CARD_ROWS, false, Image.FORMAT_RGBA8)
		for i in trees.size():
			var img := await _side_view(trees[i]["near"], slot, TreeModels.CARD_HEIGHT, TreeModels.CARD_BOTTOM, 0.0)
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, slot), Vector2i(slot.x * (i % TreeModels.CARD_COLUMNS), slot.y * (i / TreeModels.CARD_COLUMNS)))
		var out := dir.path_join("tree_cards.png" if pass_name == "colour" else "tree_cards_n.png")
		sheet.save_png(out)
		print("baked ", out)
	for m: ShaderMaterial in TreeModels.materials():
		m.set_shader_parameter("bake_normals", 0.0)


## --bake-saplings=<dir> renders the two pictures each sapling is made of, from Poly
## Haven's full sapling models. Those are not in the repo: put them in res://dev_bake/
## first (assets/trees/README.md says how). Copy the sheet to assets/trees/.
func _bake_saplings(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	RenderingServer.global_shader_parameter_set("wind_gust", 0.0)
	var names := ["fir_sapling_a", "fir_sapling_b", "fir_sapling_c", "pine_sapling_small_a", "pine_sapling_small_b", "pine_sapling_small_c"]
	var slot := Vector2i(768, 1152)
	var sheet := Image.create(slot.x * names.size(), slot.y * 2, false, Image.FORMAT_RGBA8)
	for i in names.size():
		var kind := "fir_sapling" if i < 3 else "pine_sapling_small"
		var mats := {
			"bark": TreeModels.bark_material(load("res://dev_bake/%s_bark.webp" % kind)),
			"twig": TreeModels.twig_material(load("res://dev_bake/%s_twig.webp" % kind)),
		}
		if i >= 3:
			# The same correction the grown pines get.
			(mats["twig"] as ShaderMaterial).set_shader_parameter("shade", TreeModels.SHADES["twig:pine"])
		var mesh := TreeModels.load_mesh("res://dev_bake/%s.glb" % names[i], mats)
		for view in 2:
			var img := await _side_view(mesh, slot, TreeModels.SAPLING_HEIGHT, TreeModels.SAPLING_BOTTOM, view * PI * 0.5)
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, slot), Vector2i(slot.x * i, slot.y * view))
	var out := dir.path_join("sapling_cards.webp")
	sheet.save_webp(out, true, 0.92)
	print("baked ", out)


## One mesh seen square-on from the side with no lighting, on a clear background. The
## picture is `height` metres tall starting at `bottom`; `turn` spins the mesh first.
func _side_view(mesh: Mesh, slot: Vector2i, height: float, bottom: float, turn: float) -> Image:
	var vp := SubViewport.new()
	# Twice the size, then scaled down, for smooth edges.
	vp.size = slot * 2
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.debug_draw = Viewport.DEBUG_DRAW_UNSHADED
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var tree := MeshInstance3D.new()
	tree.mesh = mesh
	tree.rotation.y = turn
	vp.add_child(tree)
	var shot := Camera3D.new()
	shot.projection = Camera3D.PROJECTION_ORTHOGONAL
	shot.size = height
	shot.near = 1.0
	shot.far = 200.0
	shot.position = Vector3(0.0, bottom + height * 0.5, 80.0)
	vp.add_child(shot)
	shot.make_current()
	for f in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	img.resize(slot.x, slot.y, Image.INTERPOLATE_LANCZOS)
	vp.queue_free()
	return img


## --trees=<dir> lines the scanned trees up at each level of detail, for comparing them:
## the grown trees in one row and the young ones in another. --mood=<n> picks the light
## and --view=<grown|young|pine_close|young_close|saplings_close> takes just that view.
func _run_trees(dir: String, origin: Vector3, mood: int, only_view: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	atmosphere.set_mood(mood, 0.0)
	for i in 12:
		await get_tree().process_frame
	for b in bodies:
		b.visible = false
	var trees := TreeModels.trees()
	var spots: Array[Vector3] = []
	var grown := 0
	var young := 0
	for i in trees.size():
		if trees[i]["young"]:
			spots.append(terrain.snap(origin + Vector3(-20.0 + 8.0 * young, 0.0, 60.0)))
			young += 1
		else:
			spots.append(terrain.snap(origin + Vector3(-25.0 + 10.0 * grown, 0.0, -30.0)))
			grown += 1
	var sets := {"near": [], "mid": [], "card": []}
	for i in trees.size():
		for level: String in sets.keys():
			if level == "card" and not TreeModels.has_cards():
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = TreeModels.card_mesh() if level == "card" else trees[i][level]
			mm.instance_count = 1
			mm.set_instance_transform(0, Transform3D(Basis.IDENTITY, spots[i]))
			mm.set_instance_custom_data(0, Color(float(i), 0.5, 0.0, 1.0))
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.visible = false
			add_child(mmi)
			(sets[level] as Array).append(mmi)
	var views := [
		["grown", origin + Vector3(0.0, 8.0, 14.0), origin + Vector3(0.0, 9.0, -30.0)],
		["young", origin + Vector3(0.0, 5.0, 28.0), origin + Vector3(0.0, 4.5, 60.0)],
		["pine_close", spots[3] + Vector3(3.0, 1.6, 5.0), spots[3] + Vector3(0.0, 7.0, 0.0)],
		["young_close", spots[6] + Vector3(2.0, 1.5, 6.0), spots[6] + Vector3(0.0, 3.5, 0.0)],
	]
	# And the saplings as the game plants them: the thickest patch near the start.
	var patch := _sapling_patch(origin)
	if patch != Vector3.INF:
		views.append(["saplings_close", patch + Vector3(-2.4, 1.0, -2.6), patch + Vector3(0.0, 0.6, 0.0)])
	for level: String in sets.keys():
		if (sets[level] as Array).is_empty():
			continue
		for other: String in sets.keys():
			for node: MultiMeshInstance3D in sets[other]:
				node.visible = other == level
		for v: Array in views:
			if level != "near" and String(v[0]).ends_with("close"):
				continue
			if only_view != "" and only_view != String(v[0]):
				continue
			cam.position = v[1]
			cam.look_at(v[2], Vector3.UP)
			veg.set_focus(cam.position)
			for i in 5:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(dir.path_join("%s_%s.png" % [String(v[0]), level]))
			print("shot ", level, " ", v[0])
	get_tree().quit()


## --dinos=<dir> photographs every animal that has a bought model (see DinoModels) in
## each of the states the game can put it in, and once beside the generated animal it
## replaces, for size. --mood=<n> picks the light and --view=<pose> takes one pose.
## --view=attacks instead shows each attack clip at the moment its blow lands.
func _run_dinos(dir: String, origin: Vector3, mood: int, only_view: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	for b in bodies:
		b.visible = false
	atmosphere.set_mood(mood, 0.0)
	for i in 12:
		await get_tree().process_frame
	if only_view == "chase":
		await _shoot_chase(dir, origin)
		get_tree().quit()
		return
	# pose -> [seconds simulated before the picture, fields to set, thing to tell the body]
	var poses := {
		"idle": [1.0, {}, ""],
		"walk": [1.1, {"anim_speed": -1.0}, ""],
		"run": [0.9, {"anim_speed": -2.0}, ""],
		"turn": [0.9, {"anim_speed": -2.0, "anim_turn": 3.0}, ""],
		"air": [0.6, {"anim_air": 1.0}, ""],
		"crouch": [1.2, {"anim_speed": -1.0, "anim_crouch": 1.0}, ""],
		"eat": [1.5, {"anim_head_down": 1.0}, ""],
		"look": [1.0, {"look_yaw": 1.0, "look_pitch": 0.3}, ""],
		"jaw": [0.6, {"anim_bite": 1.0}, ""],
		"attack": [0.45, {}, "attack"],
		"roar": [1.3, {}, "roar"],
		"hit": [0.3, {}, "hit"],
		"dead": [2.6, {"anim_dead": 1.0}, ""],
	}
	var spot := terrain.snap(origin + Vector3(8.0, 0.0, -6.0))
	for id: String in ["raptor", "tyrannosaur"]:
		if not DinoModels.available(id):
			print("no model for ", id)
			continue
		var spec := Species.by_id(id)
		var reach := float(spec["height"]) * 2.2
		var wanted := poses
		if only_view == "attacks":
			wanted = {}
			var clips: Dictionary = DinoModels.load_model(id)["meta"]["clips"]
			for clip: String in clips.keys():
				if clips[clip].has("strike"):
					wanted[clip] = [float(clips[clip]["strike"]), {}, "clip"]
		for pose: String in wanted.keys():
			if only_view != "" and only_view != "attacks" and only_view != pose:
				continue
			if only_view == "eyes":
				continue
			var body := DinoBody.new()
			add_child(body)
			body.build(spec, {})
			body.position = spot
			body.rotation.y = -PI * 0.5
			var setup: Array = wanted[pose]
			var fields: Dictionary = setup[1]
			for key: String in fields.keys():
				var v := float(fields[key])
				# -1 and -2 stand for the species' own walking and running speeds.
				if key == "anim_speed":
					v = float(spec["walk"]) if v == -1.0 else float(spec["run"])
				body.set(key, v)
			if String(setup[2]) == "clip":
				body._start_shot(pose, 1.0, 0.0, 0.0)
			elif String(setup[2]) != "":
				body.act(String(setup[2]))
			var t := 0.0
			while t < float(setup[0]):
				body.animate(1.0 / 30.0)
				t += 1.0 / 30.0
			cam.position = spot + Vector3(reach * 0.75, float(spec["height"]) * 0.75, reach * 1.25)
			cam.look_at(spot + Vector3(reach * 0.12, float(spec["height"]) * 0.5, 0.0), Vector3.UP)
			veg.set_focus(cam.position)
			for i in 4:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(dir.path_join("%s_%s.png" % [id, pose]))
			print("shot ", id, " ", pose)
			body.queue_free()
		if only_view == "eyes":
			# First person, seen from outside: the body hung from a camera by its eyes
			# (DinoBody.lock_head_to). The ball is the camera, the rod its line of sight.
			var own := DinoBody.new()
			add_child(own)
			own.build(spec, {})
			own.set_first_person()
			own.position = spot
			own.rotation.y = -PI * 0.5
			var eye := Camera3D.new()
			add_child(eye)
			eye.global_position = spot + Vector3(0.0, 1.26, 0.0)
			eye.rotation = Vector3(0.0, -PI * 0.5, 0.0)
			for i in 20:
				own.animate(1.0 / 30.0)
				own.lock_head_to(eye)
			var ball := MeshInstance3D.new()
			var sphere := SphereMesh.new()
			sphere.radius = 0.03
			sphere.height = 0.06
			ball.mesh = sphere
			eye.add_child(ball)
			var rod := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.008, 0.008, 1.2)
			rod.mesh = box
			rod.position = Vector3(0.0, 0.0, -0.6)
			eye.add_child(rod)
			var red := StandardMaterial3D.new()
			red.albedo_color = Color(1.0, 0.1, 0.1)
			red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			ball.material_override = red
			rod.material_override = red
			cam.make_current()
			cam.position = spot + Vector3(0.45, 1.25, 1.5)
			cam.look_at(spot + Vector3(0.35, 1.15, 0.0), Vector3.UP)
			veg.set_focus(cam.position)
			for i in 4:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(dir.path_join("%s_eyes.png" % id))
			print("shot ", id, " eyes")
			# And what that camera itself sees, level and looking down.
			ball.visible = false
			rod.visible = false
			eye.fov = 75.0
			eye.near = 0.04
			eye.make_current()
			for tilt: float in [0.0, -0.6]:
				eye.rotation.x = tilt
				for i in 6:
					own.animate(1.0 / 30.0)
					own.lock_head_to(eye)
				for i in 4:
					await get_tree().process_frame
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(dir.path_join("%s_eyes_view_%d.png" % [id, int(absf(tilt) * 10.0)]))
			cam.make_current()
			own.queue_free()
			eye.queue_free()
			continue
		if only_view == "gait" and id == "raptor":
			await _shoot_gait(dir, spot, spec)
			continue
		if (only_view == "marks" or only_view == "mark") and id == "raptor":
			await _shoot_marks(dir, spot, spec, only_view == "mark")
			continue
		if only_view != "" and only_view != "size":
			continue
		# (Model in front, generated animal behind it.)
		# The model beside the generated animal it stands in for.
		var pair: Array[DinoBody] = []
		for generated: bool in [false, true]:
			DinoModels.enabled = not generated
			var body := DinoBody.new()
			add_child(body)
			body.build(spec, {})
			body.position = terrain.snap(spot + Vector3(-reach * 1.5 if generated else 0.0, 0.0, 0.0))
			body.rotation.y = -PI * 0.5
			for i in 20:
				body.animate(1.0 / 30.0)
			pair.append(body)
		DinoModels.enabled = true
		cam.position = spot + Vector3(-reach * 0.75, float(spec["height"]) * 0.6, reach * 2.3)
		cam.look_at(spot + Vector3(-reach * 0.75, float(spec["height"]) * 0.5, 0.0), Vector3.UP)
		veg.set_focus(cam.position)
		for i in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir.path_join("%s_size.png" % id))
		print("shot ", id, " size")
		for body in pair:
			body.queue_free()
	get_tree().quit()


## --view=gait: a raptor running on the spot, side on, with the grass taken away so that
## its legs show: --frames=<n> pictures a twelfth of a second apart (run with
## --fixed-fps 12), at --speed=<m/s> (16 if not given) and turning at --turn=<rad/s>.
## --from=back looks at it from behind and a little above (the hips and the tail), and
## --from=front head on (the lean into a turn).
func _shoot_gait(dir: String, spot: Vector3, spec: Dictionary) -> void:
	var args := _args()
	var frames := int(args.get("frames", "8"))
	var pace := float(args.get("speed", "16"))
	var turn := float(args.get("turn", "0"))
	var from := String(args.get("from", "side"))
	_focus_off = Vector3(300.0, 0.0, 300.0)
	var tall := float(spec["height"])
	var body := DinoBody.new()
	add_child(body)
	body.build(spec, Game.pack_look(0))
	body.position = spot
	body.rotation.y = -PI * 0.5
	body.run_speed = 17.0
	body.anim_speed = pace
	body.anim_turn = turn
	cam.fov = float(args.get("fov", "38"))
	# (The animal faces +X here.)
	if from == "front":
		cam.position = spot + Vector3(6.0, tall * 0.75, 0.0)
	elif from == "back":
		cam.position = spot + Vector3(-6.2, tall * 1.5, 0.0)
	elif from == "quarter":
		cam.position = spot + Vector3(-4.6, tall * 1.1, 2.8)
	else:
		cam.position = spot + Vector3(0.0, tall * 0.6, 5.2)
	cam.look_at(spot + Vector3(0.0, tall * 0.5, 0.0), Vector3.UP)
	for i in 8:
		await get_tree().process_frame
	# (Two seconds of running first: the head's hold takes a moment to settle.)
	for i in 120:
		body.animate(1.0 / 60.0)
	# --measure takes no pictures (so it runs headless, in seconds) and only prints the
	# line of the body, averaged over two strides.
	var measure := args.has("measure")
	var line := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var steps := 0
	# How far the head and the hips travel (up and down, and side to side) in that time.
	var low := {"Head": Vector2(INF, INF), "Spine": Vector2(INF, INF)}
	var high := {"Head": Vector2(-INF, -INF), "Spine": Vector2(-INF, -INF)}
	for f in (44 if measure else frames):
		for i in (1 if measure else 5):
			body.animate(1.0 / 60.0)
			var got := _body_line(body)
			for k in line.size():
				line[k] += got[k]
			steps += 1
			for part: String in ["Head", "Spine"]:
				var p: Vector3 = body.skeleton.global_transform * body.skeleton.get_bone_global_pose(body.skeleton.find_bone(part)).origin
				low[part] = Vector2(minf(low[part].x, p.y), minf(low[part].y, p.z))
				high[part] = Vector2(maxf(high[part].x, p.y), maxf(high[part].y, p.z))
		if measure:
			continue
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir.path_join("gait_%03d.png" % f))
	print("shot gait x", 0 if measure else frames)
	print("gait travel: head %.1f cm up and down and %.1f cm side to side, hips %.1f cm and %.1f cm" % [
		(high["Head"].x - low["Head"].x) * 100.0, (high["Head"].y - low["Head"].y) * 100.0,
		(high["Spine"].x - low["Spine"].x) * 100.0, (high["Spine"].y - low["Spine"].y) * 100.0])
	print("gait line: back rises %.1f deg from shoulders to hips, tail %.1f deg near the hips and %.1f deg at its end, hips %.2f m and head %.2f m above the feet, neck rises %.1f deg to the head, snout %.1f deg above level" % [line[0] / steps, line[1] / steps, line[2] / steps, line[3] / steps, line[4] / steps, line[5] / steps, line[6] / steps])
	_focus_off = Vector3.ZERO
	body.queue_free()


## The line of a model's body, side on: how steeply the back rises from the shoulders to
## the hips and the tail from there on (degrees, rising towards the tail), how high the
## hips and the head are above the lower foot (metres, at the game's size), how steeply
## the neck rises to the head and where the snout points (degrees).
func _body_line(body: DinoBody) -> Array:
	var sk := body.skeleton
	if sk == null or sk.find_bone("Tail_6") < 0:
		return [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var at := func(bone_name: String) -> Vector3:
		return (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone_name))).origin
	var ahead := -body.global_basis.z
	var slope := func(front: Vector3, rear: Vector3) -> float:
		return rad_to_deg(atan2(rear.y - front.y, (front - rear).dot(ahead)))
	var feet := minf(at.call("Leg_Base.L").y, at.call("Leg_Base.R").y)
	return [slope.call(at.call("Neck_1"), at.call("Spine")), slope.call(at.call("Tail"), at.call("Tail_3")),
		slope.call(at.call("Tail_3"), at.call("Tail_6")), at.call("Spine").y - feet, at.call("Head").y - feet,
		-float(slope.call(at.call("Head"), at.call("Neck_1"))), rad_to_deg(body.snout_pitch())]


## --view=chase: three raptors sprint through the grass, weaving round whatever is in
## their way, filmed by a camera travelling with them at 24 frames a second (so run it
## with --fixed-fps 24): from just behind, or with --from=front from ahead and low, or
## with --from=side from beside them. --bare takes the grass away, to see the legs.
## --frames=<n>, --speed=<m/s>, --fov=<degrees>.
func _shoot_chase(dir: String, origin: Vector3) -> void:
	var args := _args()
	var frames := int(args.get("frames", "72"))
	var pace := float(args.get("speed", "16"))
	var view := String(args.get("from", "back"))
	if args.has("bare"):
		_focus_off = Vector3(400.0, 0.0, 400.0)
	var spec := Species.by_id("raptor")
	# The clearest, most level straight line near the start.
	var far := pace * frames / 24.0 + 40.0
	var best := -INF
	var yaw0 := 0.0
	var from := origin
	for ring: float in [0.0, 35.0, 70.0]:
		for around in (1 if ring == 0.0 else 8):
			var start := origin + Vector3(cos(TAU * around / 8.0), 0.0, sin(TAU * around / 8.0)) * ring
			for k in 24:
				var score := _run_score(start, TAU * k / 24.0, far)
				if score > best:
					best = score
					yaw0 = TAU * k / 24.0
					from = start
	var ahead := Vector3(-sin(yaw0), 0.0, -cos(yaw0))
	var right := Vector3(cos(yaw0), 0.0, -sin(yaw0))
	print("chase from ", from, " heading ", yaw0, " score ", best)
	var places := [Vector2(0.2, 0.0), Vector2(-1.9, -2.6), Vector2(2.1, -1.5)]
	var runners: Array[DinoBody] = []
	var spots: Array[Vector3] = []
	var yaws: Array[float] = []
	var rates: Array[float] = []
	var pitches: Array[float] = []
	for i in places.size():
		var body := DinoBody.new()
		add_child(body)
		body.build(spec, Game.pack_look(i))
		body.run_speed = 16.0
		runners.append(body)
		spots.append(terrain.snap(from + right * places[i].x + ahead * places[i].y))
		yaws.append(yaw0)
		rates.append(0.0)
		pitches.append(0.0)
	cam.fov = float(args.get("fov", "40"))
	var cam_y := terrain.height_at(from.x, from.z) + 2.0
	var t := 0.0
	var dt := 1.0 / 48.0
	# (Two seconds of running before the first picture, so that everything has settled.)
	for f in frames + 48:
		for sub in 2:
			t += dt
			for i in runners.size():
				var want := yaw0 + 0.09 * sin(t * 1.7 + i * 2.2)
				var to := Vector3(-sin(want), 0.0, -cos(want))
				var going := Vector3(-sin(yaws[i]), 0.0, -cos(yaws[i]))
				to = (to + veg.avoid(spots[i], going * pace, 0.6) * 1.5).normalized()
				var step := clampf(angle_difference(yaws[i], atan2(-to.x, -to.z)), -2.6 * dt, 2.6 * dt)
				yaws[i] += step
				rates[i] = lerpf(rates[i], step / dt, 0.25)
				going = Vector3(-sin(yaws[i]), 0.0, -cos(yaws[i]))
				var p := veg.resolve(spots[i] + going * pace * dt, 0.5)
				p.y = terrain.height_at(p.x, p.z)
				spots[i] = p
				var rise := terrain.height_at(p.x + going.x, p.z + going.z) - terrain.height_at(p.x - going.x, p.z - going.z)
				pitches[i] = lerpf(pitches[i], clampf(atan2(rise, 2.0), -0.5, 0.5), 1.0 - exp(-8.0 * dt))
				var body := runners[i]
				body.position = p
				body.rotation.y = yaws[i]
				body.anim_speed = pace
				body.anim_turn = rates[i]
				body.anim_pitch = pitches[i]
				body.animate(dt)
		var middle := (spots[0] + spots[1] + spots[2]) / 3.0
		var along := (middle - from).dot(ahead)
		var seat := from + ahead * (along - 9.0) + right * 0.3
		var eye := 2.1
		var aim := from + ahead * (along + 4.0) + right * 0.2
		var aim_up := 1.3
		if view == "front":
			seat = from + ahead * (along + 7.0) + right * 1.8
			eye = 1.3
			aim = from + ahead * (along - 1.0)
			aim_up = 0.75
		elif view == "side":
			seat = from + ahead * (along + 0.6) + right * 9.5
			eye = 1.1
			aim = from + ahead * (along - 0.4)
			aim_up = 0.7
		cam_y = lerpf(cam_y, terrain.height_at(seat.x, seat.z) + eye, 0.12)
		cam.position = Vector3(seat.x, cam_y, seat.z)
		cam.look_at(Vector3(aim.x, lerpf(middle.y, cam_y - eye, 0.5) + aim_up, aim.z), Vector3.UP)
		if f < 48:
			if f % 8 == 0:
				await get_tree().process_frame
			continue
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir.path_join("chase_%03d.png" % (f - 48)))
	print("shot chase x", frames)
	_focus_off = Vector3.ZERO
	for body in runners:
		body.queue_free()


## How good a straight line is for --view=chase: level, dry, and nothing standing on it.
func _run_score(start: Vector3, yaw: float, far: float) -> float:
	var ahead := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var score := 0.0
	var last := terrain.height_at(start.x, start.z)
	var d := -10.0
	while d < far:
		var p := start + ahead * d
		if not terrain.is_open_ground(p.x, p.z):
			score -= 6.0
		var h := terrain.height_at(p.x, p.z)
		score -= absf(h - last) * 1.5
		last = h
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				for o in veg.obstacles_at(Vector2i(floori(p.x / Vegetation.HASH_CELL) + dx, floori(p.z / Vegetation.HASH_CELL) + dz)):
					var gap := Vector2(p.x - o.x, p.z - o.y).length() - o.z
					if gap < 5.0:
						score -= (5.0 - gap) * 0.4
		d += 2.5
	return score


## --view=marks: the first six pack raptors as PackIdentity makes them, side on, once as
## models and once generated. --view=mark: one of them close up from each side
## (--who=<n> picks which; --who=1,4 takes several).
func _shoot_marks(dir: String, spot: Vector3, spec: Dictionary, close: bool) -> void:
	var tall := float(spec["height"])
	var whos: Array = String(_args().get("who", "0")).split(",") if close else ["0"]
	for who_text: String in whos:
		await _shoot_marks_of(dir, spot, spec, close, int(who_text))
	DinoModels.enabled = true


func _shoot_marks_of(dir: String, spot: Vector3, spec: Dictionary, close: bool, who: int) -> void:
	var tall := float(spec["height"])
	for generated: bool in [false, true]:
		DinoModels.enabled = not generated
		var kind := "generated" if generated else "model"
		var made: Array[DinoBody] = []
		if close:
			var body := DinoBody.new()
			add_child(body)
			body.build(spec, Game.pack_look(who))
			body.position = spot
			body.rotation.y = -PI * 0.5
			made.append(body)
		else:
			for i in 6:
				var body := DinoBody.new()
				add_child(body)
				body.build(spec, Game.pack_look(i))
				body.position = terrain.snap(spot + Vector3(float(i % 3) * 4.6 - 4.6, 0.0, -3.0 if i >= 3 else 0.0))
				body.position.y = spot.y + (1.9 if i >= 3 else 0.0)
				body.rotation.y = -PI * 0.5
				made.append(body)
		for body in made:
			for i in 20:
				body.animate(1.0 / 30.0)
		var views: Array = [1.0, -1.0] if close else [1.0]
		var wide := cam.fov
		for side: float in views:
			if close:
				# A long lens from just above the animal's back, clear of the grass.
				cam.fov = 38.0
				cam.position = spot + Vector3(0.2, tall * 1.05, 3.3 * side)
				cam.look_at(spot + Vector3(0.2, tall * 0.62, 0.0), Vector3.UP)
			else:
				cam.position = spot + Vector3(0.0, tall * 1.1, 9.5)
				cam.look_at(spot + Vector3(0.0, tall * 0.9, 0.0), Vector3.UP)
			veg.set_focus(cam.position)
			for i in 4:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var file := "raptor_%s_%s%s.png" % ["mark%d" % who if close else "marks", kind, ("" if not close else ("_left" if side > 0.0 else "_right"))]
			get_viewport().get_texture().get_image().save_png(dir.path_join(file))
			print("shot ", file)
		cam.fov = wide
		for body in made:
			body.queue_free()
		await get_tree().process_frame


## Where saplings stand closest together within 150 m of `origin` (INF if there are none).
func _sapling_patch(origin: Vector3) -> Vector3:
	var spots: Array[Vector3] = []
	for child in veg.get_children():
		var mmi := child as MultiMeshInstance3D
		if mmi == null or not String(mmi.name).begins_with("Saplings_"):
			continue
		for i in mmi.multimesh.instance_count:
			var at := mmi.multimesh.get_instance_transform(i).origin
			if at.distance_to(origin) < 150.0:
				spots.append(at)
	var best := Vector3.INF
	var most := 1
	for a in spots:
		var near := 0
		for b in spots:
			if a.distance_squared_to(b) < 36.0:
				near += 1
		if near > most:
			most = near
			best = a
	return best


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
	# How many of each scanned tree there are.
	var counts := {}
	for child in veg.get_children():
		var trees := child as MultiMeshInstance3D
		var parts := String(child.name).split("_")
		if trees == null or parts[0] != "Trees":
			continue
		var group: String = TreeModels.TREES[int(parts[1])]["dir"]
		counts[group] = int(counts.get(group, 0)) + trees.multimesh.instance_count
	print("PERF scanned trees: ", counts)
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


## --grass=<dir> looks out over the field from standing height, the view that the grass
## is judged from: one picture, or with --frames=<n> that many in a row for a clip of the
## wind (run with --fixed-fps 12 so that each frame is a twelfth of a second on).
## --mood=<n> picks the light and the wind that goes with it. --at=trees looks up into
## the nearest stand of scanned trees instead, for the wind in their crowns.
func _run_grass(dir: String, origin: Vector3, mood: int, frames: int, where: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	for b in bodies:
		b.visible = false
	atmosphere.set_mood(mood, 0.0)
	# The same spot and heading as the fourth open view of --perf.
	var base := origin
	base.y = terrain.height_at(base.x, base.z) + 1.7
	var yaw := 3.0 * PI * 0.5 + 0.3
	cam.position = base
	cam.look_at(base + Vector3(sin(yaw), -0.16, cos(yaw)) * 10.0, Vector3.UP)
	if where == "trees":
		# Stand back from the nearest grown fir or pine and look up at it and its
		# neighbours, with the sun behind the camera.
		var best := Vector3.ZERO
		var best_d := INF
		for child in veg.get_children():
			var mmi := child as MultiMeshInstance3D
			if mmi == null or not String(mmi.name).begins_with("Trees_") or mmi.multimesh == null:
				continue
			for i in mmi.multimesh.instance_count:
				var p: Vector3 = (mmi.global_transform * mmi.multimesh.get_instance_transform(i)).origin
				var d := p.distance_to(origin)
				if d < best_d and d > 20.0:
					best_d = d
					best = p
		var back := (origin - best)
		back.y = 0.0
		back = back.normalized()
		cam.position = best + back * 17.0
		cam.position.y = terrain.height_at(cam.position.x, cam.position.z) + 1.7
		cam.look_at(best + Vector3.UP * 9.0, Vector3.UP)
	veg.set_focus(cam.position)
	for i in 12:
		await get_tree().process_frame
	for f in frames:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir.path_join("grass_%03d.png" % f))
	print("shot grass x", frames)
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
