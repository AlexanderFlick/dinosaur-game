class_name GameMenu
extends Control
## Title / pause screen and the velociraptor customization workshop.
## Everything it edits lives in Game.profile and Game.settings.

signal play_pressed
signal quit_pressed

var preview: DinoBody
var _viewport: SubViewport
var _turntable: Node3D
var _spin := 0.6
var _dragging := false
var _play_button: Button
var _points_label: Label
var _stat_labels: Dictionary = {}
var _ability_boxes: Dictionary = {}
var _color_buttons: Dictionary = {}
var _pattern: OptionButton
var _feathers: OptionButton
var _pattern_scale: HSlider
var _size: HSlider
var _pack_size: HSlider
var _pack_size_label: Label
var _pack_varied: CheckBox
var _built_feathers := -1
var _syncing := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.02, 0.62)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 0)
	add_child(row)

	row.add_child(_build_preview())

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(760, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.07, 0.06, 0.9)
	style.content_margin_left = 36
	style.content_margin_right = 36
	style.content_margin_top = 28
	style.content_margin_bottom = 28
	panel.add_theme_stylebox_override("panel", style)
	row.add_child(panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	panel.add_child(col)

	var title := Label.new()
	title.text = "RAPTOR PACK"
	title.add_theme_font_size_override("font_size", 54)
	col.add_child(title)
	var sub := Label.new()
	sub.text = "Build your velociraptor, then lead the hunt."
	sub.add_theme_font_size_override("font_size", 20)
	sub.modulate = Color(1, 1, 1, 0.7)
	col.add_child(sub)

	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_theme_font_size_override("font_size", 22)
	col.add_child(tabs)
	tabs.add_child(_tab("Look", _build_look()))
	tabs.add_child(_tab("Build", _build_stats()))
	tabs.add_child(_tab("Pack", _build_pack()))
	tabs.add_child(_tab("Settings", _build_settings()))
	tabs.add_child(_tab("Controls", _build_controls()))

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	col.add_child(buttons)
	_play_button = _button("Hunt", func() -> void: play_pressed.emit())
	_play_button.custom_minimum_size = Vector2(220, 60)
	_play_button.add_theme_font_size_override("font_size", 28)
	buttons.add_child(_play_button)
	buttons.add_child(_button("Random look", func() -> void:
		Game.randomize_look()
		sync()))
	buttons.add_child(_button("Reset", func() -> void:
		Game.reset_profile()
		sync()))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(spacer)
	buttons.add_child(_button("Quit", func() -> void: quit_pressed.emit()))
	sync()


func set_playing(playing: bool) -> void:
	_play_button.text = "Resume" if playing else "Hunt"


# --------------------------------------------------------------------------- preview

func _build_preview() -> Control:
	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.gui_input.connect(_on_preview_input)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	holder.add_child(_viewport)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.6, 0.66)
	env.ambient_light_energy = 1.3
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	_viewport.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-38, -40, 0)
	key.light_color = Color(1.0, 0.94, 0.84)
	key.light_energy = 1.7
	key.shadow_enabled = true
	_viewport.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-15, 150, 0)
	rim.light_color = Color(0.6, 0.75, 1.0)
	rim.light_energy = 0.8
	_viewport.add_child(rim)

	var ground := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 2.3
	disc.bottom_radius = 2.3
	disc.height = 0.06
	disc.radial_segments = 48
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.10, 0.11, 0.09)
	gm.roughness = 0.95
	disc.material = gm
	ground.mesh = disc
	ground.position.y = -0.03
	_viewport.add_child(ground)

	_turntable = Node3D.new()
	_viewport.add_child(_turntable)
	preview = DinoBody.new()
	_turntable.add_child(preview)
	# Centre the turntable on the middle of the body rather than the hips.
	preview.position = Vector3(0.0, 0.0, -0.37)

	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.position = Vector3(0.0, 1.45, 8.6)
	cam.rotation_degrees = Vector3(-4.5, 0.0, 0.0)
	_viewport.add_child(cam)
	cam.make_current()
	return holder


func _on_preview_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
	elif event is InputEventMouseMotion and _dragging:
		_spin += (event as InputEventMouseMotion).relative.x * 0.01


func _process(delta: float) -> void:
	if not visible or preview == null or preview.skeleton == null:
		return
	if not _dragging:
		_spin += delta * 0.25
	_turntable.rotation.y = _spin
	var t := Time.get_ticks_msec() * 0.001
	preview.anim_speed = 0.0
	preview.look_yaw = sin(t * 0.5) * 0.5
	preview.look_pitch = sin(t * 0.37) * 0.1
	preview.anim_bite = maxf(sin(t * 0.8) - 0.85, 0.0) * 5.0
	preview.animate(delta)


func _refresh_preview() -> void:
	var feathers := int(Game.profile["feathers"])
	if preview.skeleton == null or feathers != _built_feathers:
		_built_feathers = feathers
		preview.build(Species.RAPTOR, Game.profile)
	else:
		preview.apply_look(Game.profile)


# --------------------------------------------------------------------------- tabs

func _tab(title: String, content: Control) -> Control:
	var margin := MarginContainer.new()
	margin.name = title
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 18)
	margin.add_child(content)
	return margin


func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(130, 48)
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(action)
	return b


func _label(text: String, size_px: int = 20, alpha: float = 1.0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size_px)
	l.modulate = Color(1, 1, 1, alpha)
	return l


func _field(grid: GridContainer, text: String, control: Control) -> void:
	var l := _label(text)
	l.custom_minimum_size = Vector2(230, 40)
	grid.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.custom_minimum_size = Vector2(300, 40)
	grid.add_child(control)


func _slider(lo: float, hi: float, step: float, on_change: Callable) -> HSlider:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value_changed.connect(func(v: float) -> void:
		if not _syncing:
			on_change.call(v))
	return s


func _set_profile(key: String, value: Variant) -> void:
	Game.set_profile_value(key, value)
	_refresh_preview()


func _build_look() -> Control:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 12)
	var colors := [["base_color", "Hide"], ["belly_color", "Underside"], ["pattern_color", "Markings"], ["eye_color", "Eyes"], ["feather_color", "Feathers"]]
	for entry: Array in colors:
		var key: String = entry[0]
		var picker := ColorPickerButton.new()
		picker.edit_alpha = false
		picker.color_changed.connect(func(c: Color) -> void:
			if not _syncing:
				_set_profile(key, c))
		_color_buttons[key] = picker
		_field(grid, String(entry[1]), picker)
	_pattern = OptionButton.new()
	for p in Game.PATTERNS:
		_pattern.add_item(p)
	_pattern.item_selected.connect(func(i: int) -> void:
		if not _syncing:
			_set_profile("pattern", i))
	_field(grid, "Pattern", _pattern)
	_pattern_scale = _slider(0.4, 2.5, 0.05, func(v: float) -> void: _set_profile("pattern_scale", v))
	_field(grid, "Pattern size", _pattern_scale)
	_feathers = OptionButton.new()
	for f in Game.FEATHERS:
		_feathers.add_item(f)
	_feathers.item_selected.connect(func(i: int) -> void:
		if not _syncing:
			_set_profile("feathers", i))
	_field(grid, "Plumage", _feathers)
	_size = _slider(0.85, 1.2, 0.01, func(v: float) -> void: _set_profile("size", v))
	_field(grid, "Body size", _size)
	return grid


func _build_stats() -> Control:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_points_label = _label("", 22)
	col.add_child(_points_label)
	for key: String in Game.STAT_KEYS:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		var name_label := _label(String(Game.STAT_NAMES[key]), 22)
		name_label.custom_minimum_size = Vector2(110, 0)
		line.add_child(name_label)
		var minus := _button("-", func() -> void:
			Game.bump_stat(key, -1)
			sync())
		minus.custom_minimum_size = Vector2(46, 42)
		line.add_child(minus)
		var value := _label("", 22)
		value.custom_minimum_size = Vector2(150, 0)
		_stat_labels[key] = value
		line.add_child(value)
		var plus := _button("+", func() -> void:
			Game.bump_stat(key, 1)
			sync())
		plus.custom_minimum_size = Vector2(46, 42)
		line.add_child(plus)
		line.add_child(_label(String(Game.STAT_HINTS[key]), 18, 0.65))
		col.add_child(line)
	col.add_child(HSeparator.new())
	col.add_child(_label("Abilities: choose %d" % Game.MAX_ABILITIES, 22))
	for id: String in Game.ABILITIES.keys():
		var info: Dictionary = Game.ABILITIES[id]
		var box := CheckBox.new()
		box.text = "%s   %s" % [info["name"], info["desc"]]
		box.add_theme_font_size_override("font_size", 18)
		box.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.custom_minimum_size = Vector2(640, 0)
		box.toggled.connect(func(_on: bool) -> void:
			if not _syncing:
				Game.toggle_ability(id)
				sync())
		_ability_boxes[id] = box
		col.add_child(box)
	return col


func _build_pack() -> Control:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	_pack_size_label = _label("", 22)
	col.add_child(_pack_size_label)
	_pack_size = _slider(2, 12, 1, func(v: float) -> void:
		Game.set_profile_value("pack_size", int(v))
		_pack_size_label.text = "Pack size: %d raptors" % int(v))
	col.add_child(_pack_size)
	_pack_varied = CheckBox.new()
	_pack_varied.text = "Give each packmate its own shade and size"
	_pack_varied.add_theme_font_size_override("font_size", 20)
	_pack_varied.toggled.connect(func(on: bool) -> void:
		if not _syncing:
			Game.set_profile_value("pack_varied", on))
	col.add_child(_pack_varied)
	col.add_child(_label("The pack wears your colours. They run with you, leap when you leap,\nand turn on whatever you bite.", 18, 0.65))
	return col


func _build_settings() -> Control:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 12)
	# Who you play. Changing it starts the hunt again (scripts/main.gd).
	var who := OptionButton.new()
	who.add_item("A raptor")
	who.add_item("The hunter: on foot with a rifle, leading the pack")
	who.set_meta("setting", "hunter")
	if not HunterPlayer.available():
		who.set_item_disabled(1, true)
		who.tooltip_text = "The hunter needs the .NET edition of Godot with the game's C# built (the desktop launcher does that)."
	who.item_selected.connect(func(i: int) -> void:
		if not _syncing:
			_set_setting("hunter", i == 1))
	_field(grid, "Play as", who)
	var sens := _slider(0.2, 3.0, 0.05, func(v: float) -> void: _set_setting("mouse_sensitivity", v))
	sens.set_meta("setting", "mouse_sensitivity")
	_field(grid, "Look sensitivity", sens)
	var fov := _slider(60, 100, 1, func(v: float) -> void: _set_setting("fov", v))
	fov.set_meta("setting", "fov")
	_field(grid, "Field of view", fov)
	var bob := _slider(0.0, 1.5, 0.05, func(v: float) -> void: _set_setting("camera_bob", v))
	bob.set_meta("setting", "camera_bob")
	_field(grid, "Head bob", bob)
	var rush := _slider(0.0, 1.5, 0.05, func(v: float) -> void: _set_setting("speed_feel", v))
	rush.set_meta("setting", "speed_feel")
	_field(grid, "Sense of speed", rush)
	# The game's own sound is off, but the pack and the hunter's rifle are heard.
	var vol := _slider(0.0, 1.0, 0.02, func(v: float) -> void: _set_setting("volume", v))
	vol.set_meta("setting", "volume")
	_field(grid, "Volume", vol)
	var pack_voice := CheckBox.new()
	pack_voice.text = "growls, barks and chirps"
	pack_voice.set_meta("setting", "pack_voice")
	pack_voice.toggled.connect(func(on: bool) -> void:
		if not _syncing:
			_set_setting("pack_voice", on))
	_field(grid, "Pack sounds", pack_voice)
	# Mood: the first entry lets the sky drift through all of them.
	var mood := OptionButton.new()
	mood.add_item("Drift through all")
	for mood_name in Atmosphere.mood_names():
		mood.add_item(mood_name)
	mood.set_meta("setting", "mood")
	mood.set_meta("offset", 1)
	mood.item_selected.connect(func(i: int) -> void:
		if not _syncing:
			_set_setting("mood", i - 1))
	_field(grid, "Sky and light", mood)
	var quality := OptionButton.new()
	for q in Game.QUALITY_NAMES:
		quality.add_item(q)
	quality.set_meta("setting", "quality")
	quality.item_selected.connect(func(i: int) -> void:
		if not _syncing:
			_set_setting("quality", i))
	_field(grid, "Graphics", quality)
	var invert := CheckBox.new()
	invert.text = "On"
	invert.set_meta("setting", "invert_y")
	invert.toggled.connect(func(on: bool) -> void:
		if not _syncing:
			_set_setting("invert_y", on))
	_field(grid, "Invert look up/down", invert)
	grid.add_child(_label("Ground cover density\nchanges after a restart.", 16, 0.55))
	grid.set_meta("is_settings", true)
	_settings_grid = grid
	return grid


var _settings_grid: GridContainer


func _set_setting(key: String, value: Variant) -> void:
	Game.settings[key] = value
	Game.settings_changed.emit()


func _build_controls() -> Control:
	var text := """Move                          W A S D
Sprint                         Shift
Jump                           Space  (hold for height; faster = further)
Stalk                           Ctrl  (prey notices you later)
Pounce                        hold Ctrl to coil, aim, press Space
Bite                             Left mouse  (bite a carcass to feed and heal)
Claw                            Right mouse  (causes bleeding; kicks in mid-air)
Call the pack              Q  (Rally Roar if you chose it)
Pack, go                      F while looking at an animal
Pack, flank                 G while looking at an animal: they get round
                                   the far side and wait for you to start it
Pack, hold                   X: they stay here (X again, or Q, to follow)
Change the mood          M  (or pick one under Settings)
Customize / pause       Tab or Esc
Fullscreen                    F11

Pounce onto big animals to cling on and bite. Leap clear with Space
before they shake you off. Controllers work too.

As the hunter (Settings, Play as): fire Left mouse, aim Right mouse,
reload R, crouch Ctrl, sight brightness [ and ]. Q calls the pack back,
F, G and X are the same orders, and the pack goes for whatever you shoot.

The hunter's arms: "Rigged FPS Arms" by RafaP, from "Fps arms" by
DJMaesen (CC BY 4.0)."""
	return _label(text, 19, 0.9)


# --------------------------------------------------------------------------- sync

## Push the current profile and settings into every widget.
func sync() -> void:
	_syncing = true
	for key: String in _color_buttons.keys():
		(_color_buttons[key] as ColorPickerButton).color = Game.profile[key]
	_pattern.selected = int(Game.profile["pattern"])
	_feathers.selected = int(Game.profile["feathers"])
	_pattern_scale.value = float(Game.profile["pattern_scale"])
	_size.value = float(Game.profile["size"])
	_points_label.text = "Points left: %d of %d" % [Game.points_left(), Game.STAT_POINTS]
	for key: String in _stat_labels.keys():
		var v := int(Game.profile[key])
		(_stat_labels[key] as Label).text = "■".repeat(v) + "□".repeat(Game.STAT_MAX - v)
	for id: String in _ability_boxes.keys():
		(_ability_boxes[id] as CheckBox).button_pressed = Game.has_ability(id)
	_pack_size.value = int(Game.profile["pack_size"])
	_pack_size_label.text = "Pack size: %d raptors" % int(Game.profile["pack_size"])
	_pack_varied.button_pressed = bool(Game.profile["pack_varied"])
	if _settings_grid != null:
		for c in _settings_grid.get_children():
			if not c.has_meta("setting"):
				continue
			var k: String = c.get_meta("setting")
			if c is HSlider:
				(c as HSlider).value = float(Game.settings[k])
			elif c is OptionButton:
				(c as OptionButton).selected = int(Game.settings[k]) + int(c.get_meta("offset", 0))
			elif c is CheckBox:
				(c as CheckBox).button_pressed = bool(Game.settings[k])
	_syncing = false
	_refresh_preview()
