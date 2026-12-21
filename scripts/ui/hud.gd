class_name Hud
extends Control
## In-game overlay, drawn by hand so it stays minimal: health, pack, pounce charge,
## the current target, scent markers for nearby animals, and short messages.

const HINTS := [
	"WASD  move      Shift  sprint      Space  jump",
	"Hold Ctrl to stalk, then Space to pounce where you look",
	"Left mouse  bite      Right mouse  claw      Q  call the pack",
	"Pack orders at what you look at:  F  take it down      G  flank it      X  hold here",
	"M  change the mood      Tab  customize      H  hide this",
]

const HUNTER_HINTS := [
	"WASD  move      Shift  sprint      Space  jump      Ctrl  crouch",
	"Left mouse  fire      Right mouse  aim      R  reload",
	"Pack orders at what you look at:  F  take it down      G  flank it",
	"X  hold here      Q  call the pack back      The pack goes for whatever you shoot",
	"M  change the mood      Tab  menu      H  hide this",
]

## A pack raptor's name shows when the crosshair is within this many degrees of it (more
## when it is close enough to fill the view), out to this far (m).
const NAME_DEGREES := 5.0
const NAME_REACH := 34.0

var show_hints := true
## The pack raptor being looked at, and how much of its nameplate shows (0 to 1).
var _named: PackMember
var _name_fade := 0.0
var _toasts: Array = []
var _vignette: ColorRect
var _vig_mat: ShaderMaterial
var _hurt := 0.0
var _hint_time := 45.0
var _dead_fade := 0.0
var _target_time := 0.0
var _font: Font


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = get_theme_default_font()
	_vignette = ColorRect.new()
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vig_mat = ShaderMaterial.new()
	_vig_mat.shader = load("res://shaders/vignette.gdshader")
	_vignette.material = _vig_mat
	_vignette.show_behind_parent = true
	add_child(_vignette)


func connect_player(player: RaptorPlayer) -> void:
	player.hurt.connect(_on_hurt)
	player.struck.connect(_on_struck)


func toast(text: String) -> void:
	for t in _toasts:
		if t["text"] == text and float(t["time"]) > 1.5:
			return
	_toasts.append({"text": text, "time": 4.0})
	if _toasts.size() > 4:
		_toasts.pop_front()


func _on_hurt(amount: float) -> void:
	_hurt = minf(_hurt + amount / 40.0 + 0.25, 1.0)


func _on_struck(_t: DinoAgent, _kind: String, _dmg: float) -> void:
	_target_time = 6.0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).physical_keycode == KEY_H:
		show_hints = not show_hints
		_hint_time = 600.0 if show_hints else 0.0


func _process(delta: float) -> void:
	var player := Game.player
	if player == null:
		return
	_hurt = maxf(_hurt - delta * 0.9, 0.0)
	_hint_time = maxf(_hint_time - delta, 0.0)
	_target_time = maxf(_target_time - delta, 0.0)
	_dead_fade = move_toward(_dead_fade, 0.0 if player.alive else 1.0, delta * (0.6 if not player.alive else 1.5))
	var seen := _looked_at(player)
	if seen != null:
		if seen != _named:
			_name_fade = minf(_name_fade, 0.3)
		_named = seen
		_name_fade = minf(_name_fade + delta * 5.0, 1.0)
	else:
		_name_fade = maxf(_name_fade - delta * 1.6, 0.0)
		if _name_fade <= 0.0:
			_named = null
	for t in _toasts:
		t["time"] = float(t["time"]) - delta
	_toasts = _toasts.filter(func(t: Dictionary) -> bool: return float(t["time"]) > 0.0)
	var low := clampf(1.0 - player.health / maxf(player.max_health, 1.0) - 0.55, 0.0, 0.45) * 1.4
	_vig_mat.set_shader_parameter("hurt", maxf(_hurt, low * (0.8 + 0.2 * sin(Time.get_ticks_msec() * 0.006))))
	_vig_mat.set_shader_parameter("focus", player.coil * 0.8)
	queue_redraw()


## The living pack raptor nearest the middle of the view, if one is close enough to it.
func _looked_at(player: RaptorPlayer) -> PackMember:
	if Game.pack == null or player.camera == null or not player.alive:
		return null
	var from := player.camera.global_position
	var fwd := -player.camera.global_transform.basis.z
	var best: PackMember = null
	var best_off := deg_to_rad(NAME_DEGREES)
	for m in Game.pack.members:
		if not m.alive:
			continue
		var to := m.centre() - from
		var d := to.length()
		if d > NAME_REACH or d < 0.2:
			continue
		# How far off the crosshair it is, less what its own body takes up at that range.
		var off := acos(clampf(fwd.dot(to / d), -1.0, 1.0)) - atan2(0.9 * m.size, d)
		if off < best_off:
			best_off = off
			best = m
	return best


## A raptor's name over its back, with what it is to the pack and what marks it out, and
## its health if it is hurt.
func _draw_nameplate(player: RaptorPlayer) -> void:
	if _named == null or not is_instance_valid(_named) or _name_fade <= 0.01 or player.camera == null:
		return
	var top := _named.global_position + Vector3.UP * (float(_named.spec["height"]) * _named.size + 0.35)
	if player.camera.is_position_behind(top):
		return
	var at := player.camera.unproject_position(top)
	var a := _name_fade
	_text(Vector2(at.x - 200.0, at.y), _named.given_name, 22, Color(1.0, 0.96, 0.86, a), HORIZONTAL_ALIGNMENT_CENTER, 400.0)
	var words := _named.role_word()
	var marks := String(_named.identity.get("words" if bool(Game.profile["pack_varied"]) else "scar_words", ""))
	if marks != "":
		words += "   " + marks
	_text(Vector2(at.x - 200.0, at.y + 19.0), words, 14, Color(1.0, 0.96, 0.86, a * 0.72), HORIZONTAL_ALIGNMENT_CENTER, 400.0)
	if _named.health < _named.max_health - 0.5:
		var f := _named.health / maxf(_named.max_health, 1.0)
		var bar := Rect2(at.x - 36.0, at.y + 27.0, 72.0, 4.0)
		draw_rect(bar.grow(1.0), Color(0, 0, 0, 0.45 * a))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(f, 0.0, 1.0), bar.size.y)),
			Color(0.86, 0.80, 0.62, 0.95 * a).lerp(Color(0.8, 0.25, 0.15, 0.95 * a), 1.0 - f))


func _text(pos: Vector2, text: String, font_size: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	draw_string(_font, pos + Vector2(1, 1), text, align, width, font_size, Color(0, 0, 0, color.a * 0.7))
	draw_string(_font, pos, text, align, width, font_size, color)


func _bar(rect: Rect2, frac: float, color: Color) -> void:
	draw_rect(rect.grow(2.0), Color(0, 0, 0, 0.45))
	draw_rect(Rect2(rect.position, Vector2(rect.size.x * clampf(frac, 0.0, 1.0), rect.size.y)), color)


func _draw() -> void:
	var player := Game.player
	if player == null:
		return
	var w := size.x
	var h := size.y
	var c := Vector2(w, h) * 0.5

	# Crosshair, pounce charge, grip. (The hunter's crosshair is the rifle's own.)
	var hunter := player is HunterPlayer
	if not hunter:
		draw_circle(c, 2.4, Color(1, 1, 1, 0.75))
	if player.coil > 0.02:
		var full := player.coil >= 0.999
		var col := Color(1.0, 0.85, 0.45, 0.95) if full else Color(1, 1, 1, 0.7)
		draw_arc(c, 18.0, -PI * 0.5, -PI * 0.5 + TAU * player.coil, 40, col, 3.0, true)
		if full:
			_text(c + Vector2(-100, 52), "POUNCE", 18, col, HORIZONTAL_ALIGNMENT_CENTER, 200.0)
	if player.latched_to != null:
		draw_arc(c, 26.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(player.grip, 0.0, 1.0), 40, Color(1.0, 0.5, 0.2, 0.95), 4.0, true)
		_text(c + Vector2(-400, 70), "HOLDING ON   bite to tear   jump to leap clear", 18, Color(1, 0.9, 0.8, 0.9), HORIZONTAL_ALIGNMENT_CENTER, 800.0)

	# Health and pack.
	var hx := 44.0
	var hy := h - 64.0
	_bar(Rect2(hx, hy, 300.0, 12.0), player.health / maxf(player.max_health, 1.0), Color(0.78, 0.16, 0.10, 0.95))
	if Game.pack != null:
		var want := int(Game.profile["pack_size"])
		var members := Game.pack.members
		for i in want:
			var r := Rect2(hx + float(i) * 22.0, hy - 20.0, 16.0, 7.0)
			draw_rect(r.grow(1.5), Color(0, 0, 0, 0.45))
			if i < members.size() and members[i].alive:
				var f := members[i].health / maxf(members[i].max_health, 1.0)
				draw_rect(r, Color(0.86, 0.80, 0.62, 0.95).lerp(Color(0.8, 0.25, 0.15, 0.95), 1.0 - f))
		if Game.pack.frenzy > 0.0:
			_text(Vector2(hx, hy - 34.0), "FRENZY %d" % ceili(Game.pack.frenzy), 18, Color(1.0, 0.6, 0.25, 0.95))

	# Abilities.
	var ay := h - 52.0
	if hunter:
		ay -= 56.0  # the rifle's round count sits in this corner
	elif Game.has_ability("rally_roar"):
		var can_roar := player.roar_cd <= 0.0
		var label := "Q  Rally Roar" if can_roar else "Q  Rally Roar  %d" % ceili(player.roar_cd)
		_text(Vector2(w - 344.0, ay), label, 20, Color(1, 1, 1, 0.9 if can_roar else 0.45), HORIZONTAL_ALIGNMENT_RIGHT, 300.0)
		ay -= 28.0
	if player._buff_time > 0.0:
		_text(Vector2(w - 344.0, ay), "Blood Rush", 20, Color(1.0, 0.55, 0.4, 0.95), HORIZONTAL_ALIGNMENT_RIGHT, 300.0)

	# Target bar: the pack's quarry, or whatever was bitten last.
	var target: DinoAgent = null
	var is_focus := false
	if Game.pack != null and Game.pack.focus != null and is_instance_valid(Game.pack.focus) and Game.pack.focus.alive:
		target = Game.pack.focus
		is_focus = true
	elif _target_time > 0.0 and player.last_target != null and is_instance_valid(player.last_target) and player.last_target.alive:
		target = player.last_target
	if target != null:
		var bw := 380.0
		var tx := c.x - bw * 0.5
		_text(Vector2(tx, 74.0), String(target.spec["name"]) + ("   pack target" if is_focus else ""), 20, Color(1, 1, 1, 0.92), HORIZONTAL_ALIGNMENT_CENTER, bw)
		_bar(Rect2(tx, 84.0, bw, 8.0), target.health / maxf(target.max_health, 1.0), Color(0.86, 0.80, 0.62, 0.95))

	_draw_scent(player, w)
	_draw_nameplate(player)

	# Messages.
	var ty := 132.0
	for t in _toasts:
		var a := clampf(float(t["time"]), 0.0, 1.0)
		_text(Vector2(c.x - 400.0, ty), String(t["text"]), 24, Color(1, 0.96, 0.88, a), HORIZONTAL_ALIGNMENT_CENTER, 800.0)
		ty += 32.0

	if _hint_time > 0.0:
		var a2 := clampf(_hint_time, 0.0, 1.0)
		var top := h - 218.0
		draw_rect(Rect2(c.x - 420.0, top - 30.0, 840.0, 156.0), Color(0, 0, 0, 0.35 * a2))
		var hints: Array = HUNTER_HINTS if hunter else HINTS
		for i in hints.size():
			_text(Vector2(c.x - 400.0, top + float(i) * 28.0), hints[i], 19, Color(1, 1, 1, 0.9 * a2), HORIZONTAL_ALIGNMENT_CENTER, 800.0)

	if _dead_fade > 0.0:
		draw_rect(Rect2(0, 0, w, h), Color(0.03, 0.0, 0.0, _dead_fade * 0.9))
		_text(Vector2(c.x - 400.0, c.y), "You fell. The pack regroups.", 34, Color(1, 0.9, 0.85, _dead_fade), HORIZONTAL_ALIGNMENT_CENTER, 800.0)


## A strip along the top with a tick for the nearest animal of each kind, like a scent
## on the wind: pale = prey, amber = horned, red = tyrant.
func _draw_scent(player: RaptorPlayer, w: float) -> void:
	if Game.wildlife == null:
		return
	var nearest := {}
	for a in Game.wildlife.agents:
		if not is_instance_valid(a) or not a.alive or not (a is WildDino):
			continue
		var k := (a as WildDino).kind
		var d := a.global_position.distance_to(player.global_position)
		if not nearest.has(k) or d < float(nearest[k]["d"]):
			nearest[k] = {"d": d, "pos": a.global_position}
	var cx := w * 0.5
	var half := 330.0
	draw_rect(Rect2(cx - half, 30.0, half * 2.0, 2.0), Color(1, 1, 1, 0.18))
	var colors := {"prey": Color(0.9, 0.88, 0.7), "charger": Color(1.0, 0.7, 0.25), "apex": Color(1.0, 0.25, 0.18)}
	for k in nearest.keys():
		var to: Vector3 = nearest[k]["pos"] - player.global_position
		var ang := angle_difference(player.look_yaw, atan2(-to.x, -to.z))
		var x := cx - clampf(ang / 1.6, -1.0, 1.0) * half
		var col: Color = colors[k]
		var off_edge := absf(ang) > 1.6
		col.a = 0.55 if off_edge else 0.95
		draw_colored_polygon(PackedVector2Array([Vector2(x - 7.0, 20.0), Vector2(x + 7.0, 20.0), Vector2(x, 32.0)]), col)
		_text(Vector2(x - 40.0, 52.0), "%dm" % int(float(nearest[k]["d"])), 15, col, HORIZONTAL_ALIGNMENT_CENTER, 80.0)
