class_name Wildlife
extends Node3D
## Spawns and tracks every wild dinosaur, answers targeting queries for the player and
## the pack, and restocks the map away from the player after kills.

const POPULATION := [
	{"species": "gallimimus", "kind": "prey", "groups": 5, "size": 5},
	{"species": "triceratops", "kind": "charger", "groups": 3, "size": 2},
	{"species": "tyrannosaur", "kind": "apex", "groups": 1, "size": 1},
]

var agents: Array[DinoAgent] = []
## Everything wildlife reacts to: the player and living pack members. Rebuilt each tick.
var threats: Array[Node3D] = []
var terrain: Terrain
var veg: Vegetation

var _alarms: Dictionary = {}
var _respawns: Array = []
var _next_herd := 1
var _rng := RandomNumberGenerator.new()


func setup(p_terrain: Terrain, p_veg: Vegetation) -> void:
	terrain = p_terrain
	veg = p_veg
	_rng.seed = terrain.world_seed + 500


func populate() -> void:
	for entry: Dictionary in POPULATION:
		for g in int(entry["groups"]):
			var min_d := 230.0 if entry["kind"] == "apex" else (70.0 if entry["kind"] == "prey" else 110.0)
			_spawn_group(entry, random_spot(min_d))


func _spawn_group(entry: Dictionary, centre: Vector3) -> void:
	var herd := _next_herd
	_next_herd += 1
	var count := int(entry["size"])
	for i in count:
		var p := centre
		if count > 1:
			for attempt in 8:
				var a := _rng.randf() * TAU
				var r := _rng.randf_range(2.5, 4.0 + float(count) * 1.6)
				p = centre + Vector3(cos(a), 0.0, sin(a)) * r
				if terrain.is_open_ground(p.x, p.z):
					break
		spawn(String(entry["species"]), String(entry["kind"]), p, centre, herd)


func spawn(species_id: String, kind: String, pos: Vector3, home: Vector3, herd: int) -> WildDino:
	var w := WildDino.new()
	w.name = "%s_%d" % [species_id, agents.size()]
	add_child(w)
	var look := {"size": _rng.randf_range(0.9, 1.08)}
	if kind == "prey":
		look["size"] = _rng.randf_range(0.72, 0.9)
	w.setup(Species.by_id(species_id), look, terrain, veg)
	w.init_wild(self, kind, home, herd)
	w.global_position = terrain.snap(pos)
	w.reset_physics_interpolation()
	w.removed.connect(_on_removed)
	agents.append(w)
	return w


func _on_removed(a: DinoAgent) -> void:
	agents.erase(a)


## A dry, level, reachable spot at least `min_from_player` metres from the player.
func random_spot(min_from_player: float) -> Vector3:
	var ref := Game.player.global_position if Game.player != null else terrain.spawn_point
	var best := terrain.spawn_point
	for attempt in 80:
		var a := _rng.randf() * TAU
		var r := sqrt(_rng.randf()) * (Terrain.PLAY_RADIUS - 30.0)
		var x := cos(a) * r
		var z := sin(a) * r
		if not terrain.is_open_ground(x, z):
			continue
		if terrain.forest_at(x, z) > 0.75:
			continue
		var p := Vector3(x, terrain.height_at(x, z), z)
		best = p
		if p.distance_to(ref) >= min_from_player:
			return p
	return best


func alarm(herd: int) -> void:
	_alarms[herd] = 6.0


func herd_alarmed(herd: int) -> bool:
	return float(_alarms.get(herd, 0.0)) > 0.0


## Panic small prey within a radius (Rally Roar).
func scare(pos: Vector3, radius: float) -> void:
	for a in agents:
		if a.alive and a is WildDino and (a as WildDino).kind == "prey" and a.global_position.distance_to(pos) < radius:
			alarm((a as WildDino).herd_id)


## Nearest animal inside a cone. Short reach measures to the body surface (melee);
## long reach measures to the body centre (pointing at something to order an attack).
func pick_target(origin: Vector3, dir: Vector3, reach: float, min_dot: float, include_carcass: bool) -> DinoAgent:
	var best: DinoAgent = null
	var best_score := INF
	for a in agents:
		if not is_instance_valid(a):
			continue
		if not a.alive and not (include_carcass and a.is_carcass()):
			continue
		var q: Vector3
		if reach > 10.0:
			q = a.centre()
		else:
			q = a.closest_on_spine(origin)
			q.y = clampf(origin.y, a.global_position.y + 0.2, a.top_y())
		var v := q - origin
		var dist := maxf(v.length() - (a.radius if reach <= 10.0 else 0.0), 0.0)
		if dist > reach:
			continue
		var facing := dir.dot(v.normalized()) if v.length_squared() > 0.0001 else 1.0
		if dist > 0.6 and facing < min_dot:
			continue
		var score := dist + (0.0 if a.alive else 1.5) - facing
		if score < best_score:
			best_score = score
			best = a
	return best


## The first living animal a bullet's ray meets within `max_t` metres: {"animal", "t",
## "part"} (part as DinoAgent.shot_test gives it), or an empty dictionary. The pack is
## not in this list, so shots pass through your own raptors.
func ray_hit(origin: Vector3, dir: Vector3, max_t: float) -> Dictionary:
	var best := max_t
	var out := {}
	for a in agents:
		if not is_instance_valid(a) or not a.alive:
			continue
		var hit := a.shot_test(origin, dir, best)
		if hit.x >= 0.0:
			best = hit.x
			out = {"animal": a, "t": hit.x, "part": int(hit.y)}
	return out


## Keep the player from running through large animals and their carcasses.
func push_out(player: RaptorPlayer) -> void:
	var p := player.global_position
	for a in agents:
		if not is_instance_valid(a) or int(a.spec["size_class"]) < 1:
			continue
		if a == player.latched_to:
			continue
		if p.y > a.top_y() - 0.4:
			continue
		var c := a.closest_on_spine(p)
		var off := Vector3(p.x - c.x, 0.0, p.z - c.z)
		var limit := (a.radius if a.alive else a.radius * 0.7) + 0.3
		var l := off.length()
		if l < limit and l > 0.001:
			var n := off / l
			player.global_position += n * (limit - l)
			var into := player.velocity.dot(n)
			if into < 0.0:
				player.velocity -= n * into
			p = player.global_position


func on_death(w: WildDino) -> void:
	_respawns.append({"in": _rng.randf_range(50.0, 110.0), "species": String(w.spec["id"]), "kind": w.kind, "herd": w.herd_id})


func _physics_process(delta: float) -> void:
	# Rebuild the threat list once per tick for all wildlife to share.
	threats.clear()
	var player := Game.player
	if player != null and player.alive:
		threats.append(player)
	if Game.pack != null:
		for m in Game.pack.members:
			if m.alive:
				threats.append(m)
	for i in range(agents.size() - 1, -1, -1):
		if not is_instance_valid(agents[i]):
			agents.remove_at(i)
	for herd in _alarms.keys():
		_alarms[herd] = float(_alarms[herd]) - delta
	for i in range(_respawns.size() - 1, -1, -1):
		var r: Dictionary = _respawns[i]
		r["in"] = float(r["in"]) - delta
		if float(r["in"]) <= 0.0:
			_respawns.remove_at(i)
			var spot := random_spot(170.0)
			# Prey rejoin what is left of their herd if any of it is far from the player.
			var herd_id := int(r["herd"])
			if r["kind"] == "prey":
				for a in agents:
					if a.alive and a is WildDino and (a as WildDino).herd_id == herd_id and player != null and a.global_position.distance_to(player.global_position) > 120.0:
						spot = a.global_position + Vector3(_rng.randf_range(-5.0, 5.0), 0.0, _rng.randf_range(-5.0, 5.0))
						break
			else:
				herd_id = _next_herd
				_next_herd += 1
			spawn(String(r["species"]), String(r["kind"]), spot, spot, herd_id)
