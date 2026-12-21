class_name PackMember
extends DinoAgent
## One raptor of the player's pack.
##
## Following is flocking: every member holds a drifting slot in a loose formation around
## the player, matches the player's velocity, keeps clear of its neighbours and copies
## the player's leaps a beat later. The result reads like a shoal moving as one.
## Hunting: small prey is run down and cut off; big game is circled out of reach of the
## head, with a couple of members at a time leaping on to bite and dropping off again.
##
## Each raptor has a personality (Role) that it keeps all session. It decides where the
## raptor runs in the shoal, how it fidgets in it (surging ahead, dropping back, swapping
## sides), and what it does with itself when the player stands still: settling down,
## sniffing about, wandering, play-chasing a packmate, keeping a lookout, or creeping
## towards prey it has spotted. The whole pack watches a Tyrannosaurus and bunches up.
##
## Nobody runs a straight line: every raptor swings its line a few degrees to one side and
## then the other in its own rhythm, and now and then one peels away as if leaving and
## curves back (see "veering"). And the pack minds the player: running, each glances
## across at him; standing, they look at him, watch him back when he looks at them, and
## the bold ones growl at him (see "minding the player").

enum Mode { FOLLOW, HUNT, LATCH, FEED, SCATTER, HOLD, GREET }

# ---------------------------------------------------------------- personalities
## SHADOW sticks to the player's flank. FLANKER runs wide on one side. SCOUT ranges ahead
## and keeps a lookout. STRAGGLER lags, then catches up in a burst. RESTLESS weaves,
## darts and plays.
enum Role { SHADOW, FLANKER, SCOUT, STRAGGLER, RESTLESS }
## Which personality each raptor gets, by its place in the pack (1st, 2nd, ...).
const ROLE_ORDER := [Role.SHADOW, Role.FLANKER, Role.FLANKER, Role.SCOUT, Role.STRAGGLER, Role.RESTLESS,
	Role.SHADOW, Role.FLANKER, Role.SCOUT, Role.RESTLESS, Role.STRAGGLER, Role.FLANKER]
## Running slot per personality (in Role order): metres ahead of the player, metres out
## to the side, how far each of those two drifts back and forth, and how fast it drifts.
const RUN_SLOT := [
	[0.8, 2.6, 0.8, 0.4, 0.6],    # SHADOW
	[1.5, 7.0, 2.5, 1.8, 0.5],    # FLANKER
	[10.0, 3.0, 3.0, 5.0, 0.35],  # SCOUT
	[-7.0, 3.5, 2.0, 1.5, 0.45],  # STRAGGLER
	[2.0, 4.5, 3.5, 3.0, 1.1],    # RESTLESS
]
## Character per personality (in Role order), each 0 to 1: lazy (how soon it lies
## down), curious (sniffing, wandering, noticing prey), playful, bold.
const TRAITS := [
	[0.6, 0.35, 0.3, 0.5],   # SHADOW
	[0.5, 0.5, 0.45, 0.6],   # FLANKER
	[0.15, 0.95, 0.3, 0.9],  # SCOUT
	[0.9, 0.3, 0.2, 0.3],    # STRAGGLER
	[0.05, 0.7, 0.95, 0.7],  # RESTLESS
]
## Chance (in Role order) that a raptor leaps when the player leaps (+0.15 for a pounce).
const LEAP_CHANCE := [0.9, 0.65, 0.5, 0.45, 0.85]
## Extra random lag (s, in Role order) before a raptor follows the player's leap.
const LEAP_LAG := [0.05, 0.2, 0.15, 0.35, 0.08]

# ---------------------------------------------------------------- pack life tuning
## Below this player speed (m/s) the pack counts the player as standing still.
const IDLE_SPEED := 1.2
## Seconds of standing still before the pack starts doing its own thing.
const IDLE_AFTER := 0.8
## How far (m) from the player an idle raptor may wander (a scout twice as far).
const IDLE_LEASH := 14.0
## Walking pace (m/s) when ambling about.
const WANDER_SPEED := 2.2
## Running pace (m/s) of a play-chase.
const PLAY_SPEED := 7.5
## How near (m) a packmate must be to be picked for a play-chase.
const PLAY_REACH := 20.0
## Shortest gap (s) between two play-chases started by the same raptor.
const PLAY_REST := 15.0
## How far (m) a running raptor surges ahead of its slot now and then.
const SURGE_AHEAD := 6.0
## How far (m) a running raptor drops back now and then.
const SURGE_BACK := 5.0
## Longest wait (s) for a resting raptor to get up before it just goes.
const GET_UP_WAIT := 2.4
## How far (m) a raptor notices prey without being told (a scout 1.4 times as far).
const PREY_NOTICE := 60.0
## The pointer stops creeping this far (m) from the prey (prey take fright at 36 m).
const POINT_STOP := 40.0
## How far (m) the pointer creeps before it freezes and stares.
const POINT_CREEP := 8.0
## How much the pack closes up (spacing multiplier) while a Tyrannosaurus is near.
const REX_BUNCH := 0.6

# ---------------------------------------------------------------- veering at a run
## How far (degrees) a running raptor swings its line to either side of the player's.
const VEER_DEGREES := 16.0
## How much of that each personality does (in Role order).
const VEER := [0.6, 1.0, 1.1, 0.9, 1.5]
## Seconds for one swing out and back: each raptor gets its own, between these two.
const VEER_SECONDS := [2.4, 3.8]
## The swing is sized for at least this player speed (m/s), so the pack still weaves
## around someone walking.
const VEER_FLOOR := 7.0
## How much later a raptor further back starts each swing (radians of the swing per metre
## behind): the ripple that runs down the pack.
const VEER_RIPPLE := 0.25
## Now and then a raptor peels away as if it were leaving, then curves back: how far out
## (m), how long the whole arc takes (s), and the shortest and longest wait between two.
const PEEL_METRES := 4.5
const PEEL_SECONDS := 2.6
const PEEL_EVERY := [5.0, 13.0]

# ---------------------------------------------------------------- minding the player
## A running raptor glances across at the player: the wait between glances (s) and how
## long one lasts.
const GLANCE_EVERY := [2.5, 7.0]
const GLANCE_SECONDS := [0.6, 1.2]
## Standing about, the share of a raptor's glances that go to the player (in Role order).
const MIND_PLAYER := [0.7, 0.45, 0.35, 0.4, 0.5]
## The player is looking at a raptor when it is within this angle (degrees) of his line
## of sight and this near (m).
const STARE_DEGREES := 9.0
const STARE_REACH := 26.0
## Seconds of being looked at before a raptor turns and watches the player back, and
## before a bold one growls at him. A rifle aimed at it counts double.
const STARE_WATCH := 0.5
const STARE_GROWL := 2.2
## How long a growl lasts (s), and the shortest rest (s) before the same raptor growls again.
const GROWL_SECONDS := [1.6, 2.8]
const GROWL_REST := 9.0
## The player walking up this close (m) to an idle raptor makes it look up at him.
const NEAR_LOOK := 4.0

# ---------------------------------------------------------------- orders
## Flanking small prey, the raptors circle this far out (m) so as not to spook it (prey
## take fright at 36 m, or at 15 m while the player is crouched or stalking).
const FLANK_RING := 42.0
const FLANK_RING_STALK := 22.0
## Flanking big game, how far (m) outside its body they take station: near enough that it
## turns to face them (a Triceratops squares up to anything inside 26 m), too far for it
## to charge (15 m).
const FLANK_STANDOFF := 18.0
## How far apart (radians round the animal) neighbouring flankers stand.
const FLANK_SPREAD := 0.5
## Holding, how long (s) a raptor stands before it sits (the lazy ones sooner).
const HOLD_SIT_AFTER := 9.0

# ---------------------------------------------------------------- pack politics
## A squabble: how near (m) a packmate must be to be picked on, how long it lasts (s),
## and how far (m) the loser backs off.
const SQUABBLE_REACH := 7.0
const SQUABBLE_SECONDS := 2.2
const YIELD_METRES := 5.0
## The others keep this far (m) out of the lead animal's way when it is on the move.
const LEAD_ROOM := 3.4
## At a carcass the others hang back this long (s, at most) for the lead to start.
const LEAD_FIRST := 3.0

# ---------------------------------------------------------------- after a kill
## The raptor that comes over to the player: how close (m) it comes and how long it stays.
const GREET_METRES := 2.6
const GREET_SECONDS := 3.2

## What an idle raptor is doing (see _idle).
enum Act { SETTLE, LOOK, WANDER, SNIFF, REST, CHASE, EVADE, POINT, POST, WATCH, GROWL, SQUABBLE, YIELD }

## More counts for the pack test: squabbles started, greetings after a kill, and times a
## head snapped round to a shot.
static var squabble_count := 0
static var yield_count := 0
static var greet_count := 0
static var snap_count := 0

## How often, since the game started, any raptor has turned to watch the player, growled
## at him, and glanced across at him on the run. The pack test prints them.
static var watch_count := 0
static var growl_count := 0
static var glance_count := 0

var manager: PackManager
var index := 0
var mode := Mode.FOLLOW
var target: DinoAgent
var has_token := false

var _seed := 0.0
var _leap_in := -1.0
var _leap_up := 0.0
var _leap_speed := 0.0
var _leap_pounce := false
var _pounce_pose := 0.0
var _latch_time := 0.0
var _latch_local := Vector3.ZERO
var _latch_bite := 0.0
var _orbit := 0.0
var _orbit_dir := 1.0
var _dart_cd := 0.0
var _bite_anim := 0.0
var _crouch := 0.0
var _head_down := 0.0
var _call_in := 6.0
var _feed_time := 0.0
var _scatter_time := 0.0
var _scatter_from := Vector3.ZERO
var _glance := Vector3.ZERO
var _glance_in := 0.0
var _regen_wait := 0.0

## This raptor's personality (a Role), fixed when it joins.
var role := 0
var _lazy := 0.5
var _curious := 0.5
var _playful := 0.5
var _bold := 0.5
var _slot_ahead := 0.0
var _slot_lateral := 0.0
var _side := 1.0
var _side_goal := 1.0
var _surge := 0.0
var _surge_goal := 0.0
var _surge_in := 0.0
var _bursting := false
var _swap_in := 0.0
# Idle life.
var _idle_on := false
var _act := Act.SETTLE
var _act_left := 0.0
var _act_goal := Vector3.ZERO
var _anchor := Vector3.ZERO
var _home := Vector3.ZERO
var _rest := 0
var _settle_after := 15.0
var _wake_in := 0.0
var _wait_up := 0.0
var _mate: PackMember
var _play_cd := 0.0
var _point_from := Vector3.ZERO
var _idle_crouch := 0.0
# Awareness: what the head is turned to (prey or a Tyrannosaurus), if anything.
var _watch: DinoAgent
var _aware_in := 0.0
# Veering at a run.
var _veer_rate := 2.0
var _veer_phase := 0.0
var _peel_in := 6.0
var _peel_t := -1.0
var _peel_amp := 0.0
# Minding the player.
var _mind_in := 4.0
var _mind_left := 0.0
var _stared := 0.0
var _growl_cd := 0.0
## Who this raptor is (see PackIdentity): the number it joined under, its name, and
## the rest (marking, scars, a line of words for the nameplate).
var ident := 0
var given_name := ""
var identity: Dictionary = {}
## Its voice (see PackVoice): how high it speaks, and what it speaks through.
var voice_pitch := 1.0
var voice_player: AudioStreamPlayer3D
# Orders.
var _flanking := false
var _flank_ready := false
var _hold_spot := Vector3.ZERO
var _hold_time := 0.0
# Reactions to the player: where a shot went (and for how long to look), a greeting.
var _snap_to := Vector3.ZERO
var _snap_left := 0.0
var _greet_left := 0.0
var _greet_called := false
var _greet_then: DinoAgent
# Politics.
var _snaps: Array = []
var _yield_left := 0.0
var _feed_wait := 0.0


func init_member(p_manager: PackManager, p_index: int) -> void:
	manager = p_manager
	index = p_index
	is_pack = true
	_seed = float(p_index) * 2.399 + randf() * 3.0
	_orbit = randf() * TAU
	_orbit_dir = 1.0 if p_index % 2 == 0 else -1.0
	_call_in = randf_range(4.0, 16.0)
	# Personality, seeded from the raptor's place in the pack so it is the same raptor
	# all session (it is kept even if the pack is renumbered after a death).
	role = int(ROLE_ORDER[p_index % ROLE_ORDER.size()])
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * (p_index + 1) + 17
	var tr: Array = TRAITS[role]
	_lazy = clampf(float(tr[0]) + rng.randf_range(-0.15, 0.15), 0.0, 1.0)
	_curious = clampf(float(tr[1]) + rng.randf_range(-0.15, 0.15), 0.0, 1.0)
	_playful = clampf(float(tr[2]) + rng.randf_range(-0.15, 0.15), 0.0, 1.0)
	_bold = clampf(float(tr[3]) + rng.randf_range(-0.15, 0.15), 0.0, 1.0)
	_settle_after = lerpf(40.0, 6.0, _lazy)
	# Its running slot. Raptors sharing a personality and a side stack outwards and back.
	_side = 1.0 if p_index % 2 == 0 else -1.0
	_side_goal = _side
	var twins := 0
	for i in p_index:
		if int(ROLE_ORDER[i % ROLE_ORDER.size()]) == role and i % 2 == p_index % 2:
			twins += 1
	var slot: Array = RUN_SLOT[role]
	_slot_ahead = float(slot[0]) - float(twins) * 2.5 + rng.randf_range(-1.2, 1.2)
	_slot_lateral = (float(slot[1]) + float(twins) * 2.4) * rng.randf_range(0.85, 1.2)
	_surge_in = rng.randf_range(3.0, 10.0)
	_swap_in = rng.randf_range(6.0, 14.0)
	_aware_in = rng.randf_range(0.0, 1.0)
	_veer_rate = TAU / rng.randf_range(float(VEER_SECONDS[0]), float(VEER_SECONDS[1]))
	_veer_phase = rng.randf() * TAU
	_peel_in = rng.randf_range(2.0, float(PEEL_EVERY[1]))
	_mind_in = rng.randf_range(1.0, float(GLANCE_EVERY[1]))
	_growl_cd = rng.randf_range(0.0, GROWL_REST)


## How bold this raptor is (0 to 1): the boldest points at prey.
func boldness() -> float:
	return _bold


## Make a sound (see PackVoice for the kinds). `db` louder or softer than usual, `delay`
## seconds from now.
func say(kind: String, db: float = 0.0, delay: float = 0.0) -> void:
	if Game.voice != null:
		Game.voice.say(self, kind, db, delay)


## What it is to the pack, in a word: for the nameplate.
func role_word() -> String:
	if manager != null and manager.lead == self:
		return "the lead"
	return ["shadow", "flanker", "scout", "straggler", "restless"][clampi(role, 0, 4)]


## Its standing in the pack: boldness, with the earlier-joined ahead of an equal. The
## highest is the lead (PackManager.lead); in a squabble the higher wins.
func rank() -> float:
	return _bold - float(index) * 0.001


## True when this raptor has reached its station for a flank and is waiting there.
func flank_ready() -> bool:
	return _flanking and _flank_ready


## Called by the manager when this raptor is first to spot a Tyrannosaurus.
func alarm_call() -> void:
	if not alive:
		return
	body.act("call")
	_call_in = randf_range(5.0, 12.0)
	say("alarm")


func run_speed() -> float:
	var s := Game.sprint_speed() * 1.12 + 1.0
	if manager != null and manager.frenzy > 0.0:
		s *= 1.15
	return s


## A new quarry (or none: back to following). With `flank` the raptor does not go
## straight in: it takes station round the far side of the animal first (see _flank).
func set_target(t: DinoAgent, flank: bool = false) -> void:
	_leave_idle(true)
	if mode == Mode.LATCH:
		_end_latch(false)
	target = t
	mode = Mode.HUNT if t != null else Mode.FOLLOW
	_flanking = flank and t != null
	_flank_ready = false
	_rest = 0
	_dart_cd = randf_range(0.0, 1.2)
	_drop_token()


## The Hold order: stay at a spot of its own round `at` (by personality, as when the
## player stands still) until another order comes.
func hold(at: Vector3, facing: Vector3) -> void:
	_leave_idle(true)
	if mode == Mode.LATCH:
		_end_latch(false)
	target = null
	mode = Mode.HOLD
	_hold_time = 0.0
	_rest = 0
	_hold_spot = _pick_home_at(at, facing)
	_drop_token()


## After a kill: come over to the player, look up at him and call, and only then go and
## feed on `carcass`.
func greet(carcass: DinoAgent) -> void:
	if not alive or mode == Mode.LATCH:
		return
	_leave_idle(true)
	mode = Mode.GREET
	# Time enough to run over from wherever the kill was.
	_greet_left = GREET_SECONDS + 3.0 + global_position.distance_to(Game.player.global_position) / 9.0
	_greet_called = false
	_greet_then = carcass
	_rest = 0


## The player has just been hurt: on its feet, and no more lazing about.
func on_player_hurt() -> void:
	if _idle_on and (_rest != 0 or _act == Act.REST or _act == Act.WANDER or _act == Act.SNIFF):
		_rest = 0
		_set_act(Act.SETTLE, 6.0)
		_home = _pick_home(Game.player)
		_act_goal = _home


## The player fired: look where the shot went. The first shot after a quiet spell makes
## an unbusy raptor start.
func on_shot(at: Vector3, startle: bool) -> void:
	if mode != Mode.FOLLOW and mode != Mode.HOLD:
		return
	_snap_to = at
	_snap_left = randf_range(0.7, 1.6)
	snap_count += 1
	if startle and speed < 3.0:
		body.anim_flinch = 0.7
		if randf() < 0.3:
			say("chirp", 0.0, randf_range(0.05, 0.3))


func feed_on(carcass: DinoAgent) -> void:
	_leave_idle(true)
	if mode == Mode.LATCH:
		_end_latch(false)
	target = carcass
	mode = Mode.FEED
	_flanking = false
	_rest = 0
	_feed_time = randf_range(8.0, 14.0)
	# The lead eats first: the others hang back a moment.
	_feed_wait = 0.0 if manager.lead == self else randf_range(LEAD_FIRST * 0.5, LEAD_FIRST)
	_drop_token()


func scatter(from: Vector3, seconds: float) -> void:
	if not alive or mode == Mode.LATCH:
		return
	_leave_idle(true)
	_scatter_from = from
	_scatter_time = seconds
	mode = Mode.SCATTER
	_drop_token()


func queue_leap(delay: float, up: float, flat_speed: float, pounce: bool) -> void:
	if not alive or mode == Mode.LATCH or mode == Mode.FEED or mode == Mode.HOLD or mode == Mode.GREET \
			or _rest != 0 or body.rest_busy() or (_flanking and _flank_ready):
		return
	_leap_in = delay
	_leap_up = up
	_leap_speed = flat_speed
	_leap_pounce = pounce


func _drop_token() -> void:
	if has_token:
		has_token = false
		if manager != null:
			manager.release_token(self)


# --------------------------------------------------------------------------- tick

func _physics_process(delta: float) -> void:
	tick_common(delta)
	if not alive:
		return
	var player := Game.player
	if player == null or manager == null:
		return
	_dart_cd = maxf(_dart_cd - delta, 0.0)
	_regen_wait = maxf(_regen_wait - delta, 0.0)
	if _regen_wait <= 0.0 and health < max_health:
		health = minf(health + 3.0 * delta, max_health)
		body.set_damage(1.0 - health / max_health)
	if mode == Mode.LATCH:
		_latch_tick(delta)
		return

	if _leap_in >= 0.0:
		_leap_in -= delta
		if _leap_in < 0.0 and grounded:
			speed = maxf(speed, _leap_speed)
			jump(_leap_up)
			_pounce_pose = 1.0 if _leap_pounce else 0.0
	if grounded:
		_pounce_pose = 0.0

	var top := run_speed()
	var desired := Vector3.ZERO
	var want_crouch := 0.0
	var want_head_down := 0.0
	match mode:
		Mode.FOLLOW:
			_aware_in -= delta
			if _aware_in <= 0.0:
				_update_awareness()
			if manager.still_time > IDLE_AFTER and not player.stalking:
				if not _idle_on:
					_start_idle(player)
				desired = _idle(player, top, delta)
				want_crouch = _idle_crouch
			else:
				if _idle_on:
					_leave_idle(false)
				if not _getting_up(delta, player):
					desired = _follow(player, top, delta)
				if player.stalking:
					want_crouch = 1.0
		Mode.HUNT:
			if target == null or not is_instance_valid(target) or not target.alive:
				mode = Mode.FOLLOW
				target = null
				_drop_token()
			else:
				desired = _hunt(top)
		Mode.FEED:
			if target == null or not is_instance_valid(target) or not target.is_carcass():
				mode = Mode.FOLLOW
				target = null
			else:
				_feed_time -= delta
				var away := player.global_position.distance_to(global_position)
				if _feed_time <= 0.0 or away > 30.0 or player.horizontal_speed() > Game.trot_speed() * 1.5:
					mode = Mode.FOLLOW
					target = null
				else:
					var gap := target.gap_to(global_position)
					var lead := manager.lead
					if _feed_wait > 0.0 and lead != null and lead != self and lead.alive and lead.mode == Mode.FEED and gap < 3.5:
						# Not yet: the lead is at it. Stand off and watch.
						_feed_wait -= delta
					elif gap > 0.9:
						var to := target.global_position - global_position
						to.y = 0.0
						desired = to.normalized() * minf(top * 0.5, 2.0 + gap * 2.0)
					else:
						want_head_down = 1.0
						var got := target.eat(2.5 * delta)
						health = minf(health + got * 3.0, max_health)
		Mode.SCATTER:
			_scatter_time -= delta
			var flee := global_position - _scatter_from
			flee.y = 0.0
			desired = flee.normalized() * top
			if _scatter_time <= 0.0:
				mode = Mode.HUNT if target != null else (Mode.HOLD if manager.holding else Mode.FOLLOW)
		Mode.HOLD:
			desired = _hold(delta)
			if player.stalking and player.global_position.distance_to(global_position) < 20.0:
				want_crouch = 1.0
		Mode.GREET:
			desired = _greet(player, delta)

	if mode == Mode.HUNT and _flanking and _flank_ready:
		want_crouch = 1.0
	if _rest == 0 and not body.rest_busy():
		# (A raptor sitting or lying stays put: no shuffling about for neighbours.)
		desired += _separation() * 5.0
		desired += veg.avoid(global_position, vel, radius) * 7.0
		desired += bounds_push(global_position) * 10.0
	desired.y = 0.0
	if want_crouch > 0.5:
		top = minf(top, 4.5)
	desired = desired.limit_length(top)
	if not grounded:
		# Keep the arc of a leap; do not steer or brake in mid-air.
		desired = forward() * speed
	_crouch = move_toward(_crouch, want_crouch, delta * 4.0)
	_head_down = move_toward(_head_down, want_head_down, delta * 3.0)
	move_step(desired, delta, float(spec["turn"]), float(spec["accel"]))

	_call_in -= delta
	if _call_in <= 0.0:
		_call_in = randf_range(7.0, 20.0)
		# Standing about, a call can be seen as well as heard.
		# (Heard less often than seen: six raptors barking every few seconds is a kennel.
		# The pack's small talk is PackManager._chatter.)
		if _idle_on and _rest == 0 and speed < 0.5 and randf() < 0.5:
			body.act("call")
			if randf() < 0.35 and not Game.player.stalking:
				say("bark", -4.0, 0.25)


func _follow(player: RaptorPlayer, top: float, delta: float) -> Vector3:
	var pv := Vector3(player.velocity.x, 0.0, player.velocity.z)
	var ps := pv.length()
	var head := player.heading()
	var right := Vector3(-head.z, 0.0, head.x)
	var t := manager.time
	var moving := smoothstep(1.0, 6.0, ps)
	_travel_quirks(delta, moving)

	# Running formation: each personality has its own slot (shadows at the shoulder,
	# flankers wide, scouts out in front, stragglers behind). Slots drift so the pack
	# weaves, and each raptor now and then surges ahead, drops back or swaps sides.
	var slot_def: Array = RUN_SLOT[role]
	var rate := float(slot_def[4])
	var ahead := _slot_ahead + sin(t * rate + _seed) * float(slot_def[2]) + _surge
	var lateral := _slot_lateral + sin(t * rate * 0.76 + _seed * 1.7) * float(slot_def[3])
	# Closer together at a walk, spread out at a run.
	ahead *= lerpf(0.55, 1.2, moving)
	lateral *= lerpf(0.7, 1.0, moving)
	if manager.rex != null or manager.guard > 0.0:
		# A Tyrannosaurus about, or the player has just been hurt: close up round him.
		lateral *= REX_BUNCH
		ahead = clampf(ahead * REX_BUNCH, -4.0, 4.0)
	if absf(_side) < 0.7:
		# Mid-swap: cross well in front of (or behind) the player, not through him.
		ahead += signf(ahead if absf(ahead) > 0.1 else 1.0) * 4.0 * (1.0 - absf(_side) / 0.7)
	if player.stalking:
		lateral *= 0.75
		ahead = minf(ahead, 0.5)

	# Veering. The raptor's place in the pack swings from side to side, and it is pushed
	# along that swing as well as drawn to it, so its whole body turns out and back in:
	# it runs a snaking line beside the player's straight one. The swing is a fixed angle
	# off the player's line, so it is wider the faster he goes. Raptors further back
	# start each swing a little later, which sends a ripple down the pack.
	var calm := (0.35 if player.stalking else 1.0) * (0.5 if (manager.rex != null or manager.guard > 0.0) else 1.0) * moving
	var swing := deg_to_rad(VEER_DEGREES) * float(VEER[role]) * calm
	var reach := maxf(ps, VEER_FLOOR) * tan(swing) / _veer_rate
	var ph := t * _veer_rate + _veer_phase + _slot_ahead * VEER_RIPPLE
	var veer := (sin(ph) + 0.45 * sin(ph * 0.37 + 1.3)) * reach
	var veer_speed := (cos(ph) + 0.45 * 0.37 * cos(ph * 0.37 + 1.3)) * reach * _veer_rate
	# Peeling away: out from the player in one smooth arc, and back.
	_peel_in -= delta
	if _peel_t < 0.0 and _peel_in <= 0.0 and moving > 0.6 and calm > 0.6:
		_peel_t = 0.0
		_peel_amp = PEEL_METRES * randf_range(0.6, 1.2) * float(VEER[role])
		_peel_in = randf_range(float(PEEL_EVERY[0]), float(PEEL_EVERY[1])) / (1.5 if role == Role.RESTLESS else 1.0)
	var out := signf(_side if absf(_side) > 0.01 else 1.0)
	if _peel_t >= 0.0:
		_peel_t += delta
		var k := _peel_t / PEEL_SECONDS
		if k >= 1.0:
			_peel_t = -1.0
		else:
			var bump := sin(k * PI)
			veer += out * _peel_amp * bump * bump
			veer_speed += out * _peel_amp * sin(k * TAU) * PI / PEEL_SECONDS
	var across := lateral * _side + veer
	# Never through the player: a swing inwards stops short of him unless the raptor is
	# crossing over well in front of him or behind.
	if absf(ahead) < 3.5 and absf(_side) >= 0.7 and across * out < 1.6:
		across = out * 1.6
		veer_speed = 0.0
	var slot := head * ahead + right * across

	# A glance across at the player now and then (the head turns in _animate_extra).
	_mind_left -= delta
	_mind_in -= delta
	if _mind_in <= 0.0 and moving > 0.5:
		_mind_in = randf_range(float(GLANCE_EVERY[0]), float(GLANCE_EVERY[1]))
		_mind_left = randf_range(float(GLANCE_SECONDS[0]), float(GLANCE_SECONDS[1]))
		glance_count += 1

	var goal := player.global_position + pv * 0.45 + slot
	var to := goal - global_position
	to.y = 0.0
	var dist := to.length()
	if dist > 130.0:
		_teleport_behind(player)
		return Vector3.ZERO
	if moving < 0.15 and dist < 1.2:
		return Vector3.ZERO
	var desired := pv * moving + to * 1.7 + right * (veer_speed * moving)
	if dist > 25.0:
		desired = to.normalized() * top * 1.2
	return desired


## The fidgets of a running raptor: surges ahead and drops back (a straggler lags, then
## catches up in a burst), and side swaps for those not at the player's shoulder.
func _travel_quirks(delta: float, moving: float) -> void:
	_surge_in -= delta
	if _surge_in <= 0.0:
		if role == Role.STRAGGLER:
			_bursting = not _bursting
			_surge_goal = SURGE_AHEAD * 0.8 if _bursting else -SURGE_BACK * 1.4
			_surge_in = randf_range(1.5, 2.5) if _bursting else randf_range(4.0, 7.0)
		else:
			var r := randf()
			_surge_goal = 0.0
			if r < 0.25 + _playful * 0.15:
				_surge_goal = SURGE_AHEAD * randf_range(0.5, 1.0)
			elif r < 0.45 + _playful * 0.15:
				_surge_goal = -SURGE_BACK * randf_range(0.5, 1.0)
			var span := 2.0 if role == Role.RESTLESS else 1.0
			_surge_in = randf_range(5.0, 12.0) / span
	if manager.rex != null or Game.player.stalking:
		_surge_goal = 0.0
	_surge = move_toward(_surge, _surge_goal * moving, delta * 3.0)
	if role == Role.SCOUT or role == Role.RESTLESS or role == Role.STRAGGLER:
		_swap_in -= delta
		if _swap_in <= 0.0 and moving > 0.5:
			_side_goal = -_side_goal
			_swap_in = randf_range(5.0, 10.0) if role == Role.RESTLESS else randf_range(9.0, 18.0)
	_side = move_toward(_side, _side_goal, delta * 0.5)


# --------------------------------------------------------------------------- idle life

## The player has stopped: pick a spot of its own near him (by personality) and go there.
func _start_idle(player: RaptorPlayer) -> void:
	_idle_on = true
	_anchor = player.global_position
	_rest = 0
	_mate = null
	if role == Role.SCOUT and manager.rex == null:
		_set_act(Act.POST, 12.0)
		_home = _pick_lookout(player)
	else:
		_set_act(Act.SETTLE, 10.0)
		_home = _pick_home(player)
	_act_goal = _home


## The player is off again (or an order came): stand up and get going. Lazy raptors are
## a beat slower to react; `urgent` skips that.
func _leave_idle(urgent: bool) -> void:
	if not _idle_on:
		return
	_idle_on = false
	_rest = 0
	_mate = null
	_idle_crouch = 0.0
	_wait_up = 0.0
	_wake_in = 0.0 if urgent else randf_range(0.0, 0.15 + _lazy * 0.6)


## While getting up (or a beat late to react), hold still; never for longer than
## GET_UP_WAIT, and not at all once the player is getting far away.
func _getting_up(delta: float, player: RaptorPlayer) -> bool:
	if _wake_in <= 0.0 and not body.rest_busy():
		return false
	_wake_in -= delta
	_wait_up += delta
	if _wait_up > GET_UP_WAIT or global_position.distance_to(player.global_position) > 25.0:
		_wake_in = 0.0
		return false
	return true


func _set_act(a: Act, seconds: float) -> void:
	_act = a
	_act_left = seconds


## A spot near the player, by personality: shadows at his side, flankers further out,
## stragglers behind, restless ones anywhere. Never an even ring.
func _pick_home(player: RaptorPlayer) -> Vector3:
	return _pick_home_at(player.global_position, player.heading())


## The same, round any spot (the Hold order uses it), `head` being which way is forward.
func _pick_home_at(at: Vector3, head: Vector3) -> Vector3:
	var right := Vector3(-head.z, 0.0, head.x)
	var r := 5.0
	var ang := 1.5
	match role:
		Role.SHADOW:
			r = randf_range(2.8, 3.8)
			ang = randf_range(0.8, 1.9)
		Role.FLANKER:
			r = randf_range(5.0, 8.5)
			ang = randf_range(0.5, 2.4)
		Role.STRAGGLER:
			r = randf_range(6.0, 9.0)
			ang = randf_range(2.2, 3.0)
		_:
			r = randf_range(4.0, 7.5)
			ang = randf_range(0.0, PI)
	if manager.rex != null or manager.guard > 0.0:
		r *= REX_BUNCH
	var dir := head * cos(ang) + right * (sin(ang) * signf(_side if absf(_side) > 0.01 else 1.0))
	return at + dir * r


## A scout's lookout: the highest of a few spots out in front.
func _pick_lookout(player: RaptorPlayer) -> Vector3:
	var head := player.heading()
	var best := player.global_position + head * 15.0
	var best_h := -INF
	for i in 5:
		var a := randf_range(-1.3, 1.3)
		var dir := head.rotated(Vector3.UP, a)
		var p := player.global_position + dir * randf_range(13.0, 20.0)
		var h := terrain.height_at(p.x, p.z)
		if h > best_h:
			best_h = h
			best = p
	return best


## One tick of idle life. Returns the wanted velocity and sets _idle_crouch.
func _idle(player: RaptorPlayer, top: float, delta: float) -> Vector3:
	_idle_crouch = 0.0
	var pp := player.global_position
	var to_p := pp - global_position
	to_p.y = 0.0
	var dp := to_p.length()
	if dp > 130.0:
		_teleport_behind(player)
		return Vector3.ZERO
	# The player has shuffled off a fair way: find a new spot near him.
	if Vector2(_anchor.x - pp.x, _anchor.z - pp.z).length() > 7.0:
		_start_idle(player)
	# Told to get up: let it finish standing before walking off (within reason).
	if _rest == 0 and body.rest_busy() and _wait_up < GET_UP_WAIT and dp < 25.0:
		_wait_up += delta
		return Vector3.ZERO
	# A Tyrannosaurus about, or the player just hurt: stand up, close in and watch.
	if (manager.rex != null or manager.guard > 0.0) and _act != Act.LOOK and _act != Act.SETTLE:
		_rest = 0
		_set_act(Act.SETTLE, 8.0)
		_home = _pick_home(player)
		_act_goal = _home
	# Never drift off: back towards the player at a trot.
	var leash := IDLE_LEASH * (2.0 if role == Role.SCOUT else 1.0)
	if dp > leash + 8.0 and _act != Act.POST:
		_rest = 0
		if _act == Act.CHASE or _act == Act.EVADE or _act == Act.WANDER:
			_set_act(Act.SETTLE, 10.0)
			_act_goal = _home
		if _act != Act.SETTLE:
			return to_p.normalized() * minf(top, 4.0 + dp * 0.3)
	_act_left -= delta
	_play_cd -= delta
	_growl_cd -= delta
	# Being looked at. A raptor that is up and not busy turns to watch the player back,
	# and a bold one that is stared at for long enough growls at him.
	var aimed := player is HunterPlayer and (player as HunterPlayer).aiming()
	if _looked_at_by(player, dp):
		_stared += delta * (2.0 if aimed else 1.0)
	else:
		_stared = maxf(_stared - delta * 2.0, 0.0)
	if _rest == 0 and not body.rest_busy() and manager.rex == null \
			and (_act == Act.LOOK or _act == Act.WANDER or _act == Act.SNIFF or _act == Act.WATCH):
		if _stared > STARE_GROWL and _growl_cd <= 0.0 and _bold > 0.35:
			_start_growl()
		elif _stared > STARE_WATCH and _act != Act.WATCH:
			_start_watch(randf_range(2.0, 4.0))
	_yield_left = maxf(_yield_left - delta, 0.0)
	match _act:
		Act.SQUABBLE:
			# Square up to it, close in, and snap at it (the snaps are timed in _snaps).
			if _mate == null or not is_instance_valid(_mate) or not _mate.alive or _act_left <= 0.0:
				_mate = null
				_set_act(Act.LOOK, randf_range(1.5, 3.0))
				return Vector3.ZERO
			var dm := _mate.global_position - global_position
			dm.y = 0.0
			_idle_crouch = 0.35
			while not _snaps.is_empty() and float(_snaps[0]) >= _act_left:
				_snaps.pop_front()
				_bite_anim = 1.0
				say("snap")
				if dm.length() < 3.2:
					_mate.snapped_at(self)
			if dm.length() > 2.2:
				return dm.normalized() * 3.0
			if absf(angle_difference(yaw, atan2(-dm.x, -dm.z))) > 0.4:
				return dm.normalized() * 0.7
			return Vector3.ZERO
		Act.YIELD:
			# Lost: back off from it, head low, and then find something else to do.
			if _act_left <= 0.0 or _mate == null or not is_instance_valid(_mate):
				_mate = null
				_set_act(Act.LOOK, randf_range(2.0, 4.0))
				return Vector3.ZERO
			_yield_left = 0.4
			var off := global_position - _mate.global_position
			off.y = 0.0
			if off.length() > YIELD_METRES:
				return Vector3.ZERO
			# Round the player rather than away from him.
			return (off.normalized() + to_p.normalized() * clampf((dp - 6.0) / 6.0, 0.0, 1.0)).normalized() * 3.4
		Act.WATCH, Act.GROWL:
			if _act_left <= 0.0:
				if _act == Act.GROWL:
					_growl_cd = GROWL_REST * randf_range(1.0, 2.0)
					# The boldest finish with a bark.
					if _bold > 0.7 and randf() < 0.5:
						body.act("call")
						say("bark", 0.0, 0.2)
				_set_act(Act.LOOK, randf_range(1.5, 3.5))
				return Vector3.ZERO
			if _act == Act.GROWL:
				_idle_crouch = 0.45
			# Square up to him first. (Animals here turn by stepping, not on the spot.)
			if dp > 0.5 and absf(angle_difference(yaw, atan2(-to_p.x, -to_p.z))) > 0.4:
				return to_p.normalized() * 0.7
			return Vector3.ZERO
		Act.SETTLE, Act.POST, Act.WANDER:
			var d := _act_goal - global_position
			d.y = 0.0
			if d.length() < 1.3 or _act_left <= 0.0:
				if _act == Act.POST:
					_set_act(Act.LOOK, randf_range(6.0, 12.0))
				elif _act == Act.WANDER and randf() < 0.3 + _curious * 0.5:
					_start_sniff()
				elif _act == Act.SETTLE and randf() < 0.75:
					# Just arrived: a look at the player first (what now?), or a look round.
					if randf() < float(MIND_PLAYER[role]) + 0.2 and manager.rex == null:
						_start_watch(randf_range(1.2, 2.8))
					else:
						_set_act(Act.LOOK, randf_range(1.0, 3.0))
				else:
					_pick_act()
				return Vector3.ZERO
			var pace := WANDER_SPEED if _act == Act.WANDER else clampf(d.length() * 0.8, WANDER_SPEED, 7.0)
			return d.normalized() * pace
		Act.LOOK, Act.SNIFF:
			if _act_left <= 0.0:
				_pick_act()
		Act.REST:
			if _act_left <= 0.0:
				# Now and then get up for a look round; otherwise stay down.
				if randf() < 0.2 + (1.0 - _lazy) * 0.3:
					_rest = 0
					_set_act(Act.LOOK, randf_range(3.0, 6.0))
				else:
					_act_left = randf_range(8.0, 16.0)
		Act.CHASE:
			if _mate == null or not is_instance_valid(_mate) or not _mate.alive or _act_left <= 0.0:
				_back_home()
				return Vector3.ZERO
			var d2 := _mate.global_position - global_position
			d2.y = 0.0
			if d2.length() < 2.6 and grounded:
				# Caught: a mock pounce, and that is the end of it.
				jump(4.5, 1.0)
				_pounce_pose = 0.8
				_mate.end_play()
				_back_home()
				return forward() * speed
			return d2.normalized() * PLAY_SPEED
		Act.EVADE:
			if _mate == null or not is_instance_valid(_mate) or _act_left <= 0.0:
				_back_home()
				return Vector3.ZERO
			var away := global_position - _mate.global_position
			away.y = 0.0
			var side := Vector3(-away.z, 0.0, away.x).normalized() * sin(manager.time * 2.3 + _seed) * 0.6
			# Dodge round the player rather than away from him.
			var flee := away.normalized() + side + to_p.normalized() * clampf((dp - 6.0) / 6.0, 0.0, 1.5)
			return flee.normalized() * PLAY_SPEED * 0.85
		Act.POINT:
			var prey := manager.seen_prey
			if prey == null or not is_instance_valid(prey) or not prey.alive or manager.pointer != self or _act_left <= 0.0:
				_set_act(Act.LOOK, randf_range(2.0, 4.0))
				return Vector3.ZERO
			_idle_crouch = 1.0
			var tp := prey.global_position - global_position
			tp.y = 0.0
			var crept := Vector2(global_position.x - _point_from.x, global_position.z - _point_from.z).length()
			if tp.length() > POINT_STOP and crept < POINT_CREEP and dp < leash:
				return tp.normalized() * 1.6
	return Vector3.ZERO


## Choose the next thing to do, weighted by personality.
func _pick_act() -> void:
	_rest = 0
	if manager.rex != null:
		_set_act(Act.LOOK, randf_range(2.0, 4.0))
		return
	var still := manager.still_time
	var w_look := 3.0
	var w_wander := 1.0 + 2.0 * _curious
	var w_sniff := 1.0 + 2.5 * _curious
	var w_rest := 6.0 * _lazy if still > _settle_after else 0.0
	var mate: PackMember = _find_mate() if (_playful > 0.4 and _play_cd <= 0.0) else null
	var w_play := 3.0 * _playful if mate != null else 0.0
	var prey := manager.seen_prey
	var w_point := 8.0 if (manager.pointer == self and prey != null and prey.global_position.distance_to(global_position) > POINT_STOP + 2.0) else 0.0
	# Minding the player: a long look at him, and from the bold ones a growl.
	var w_watch := 1.0 + 4.0 * float(MIND_PLAYER[role])
	var w_growl := 2.5 * _bold if (_growl_cd <= 0.0 and _bold > 0.35) else 0.0
	# Pack politics: now and then a squabble with whoever is standing too near.
	var rival: PackMember = _find_rival() if manager.squabble_in <= 0.0 and manager.guard <= 0.0 else null
	var w_squabble := (1.5 + 3.0 * _bold) if rival != null else 0.0
	var roll := randf() * (w_look + w_wander + w_sniff + w_rest + w_play + w_point + w_watch + w_growl + w_squabble)
	if roll < w_squabble:
		start_squabble(rival)
		return
	roll -= w_squabble
	if roll < w_growl:
		_start_growl()
		return
	roll -= w_growl
	if roll < w_watch:
		_start_watch(randf_range(2.0, 5.0))
		return
	roll -= w_watch
	if roll < w_point:
		_point_from = global_position
		_set_act(Act.POINT, randf_range(6.0, 10.0))
		return
	roll -= w_point
	if roll < w_rest:
		# The laziest lie flat; the others sit.
		_rest = 2 if (_lazy > 0.6 and randf() < 0.6) else 1
		_wait_up = 0.0
		_set_act(Act.REST, randf_range(10.0, 20.0))
		return
	roll -= w_rest
	if roll < w_play:
		_play_cd = PLAY_REST * randf_range(0.8, 1.6)
		_mate = mate
		mate.start_evade(self)
		_set_act(Act.CHASE, randf_range(2.5, 4.0))
		return
	roll -= w_play
	if roll < w_sniff:
		_start_sniff()
		return
	roll -= w_sniff
	if roll < w_wander:
		# A few steps somewhere round its own spot (shadows keep close to it).
		var a := randf() * TAU
		var goal := _home + Vector3(cos(a), 0.0, sin(a)) * randf_range(1.5, 3.0 if role == Role.SHADOW else 6.0)
		# Keep it within the leash: pull the goal back towards the player.
		var pp := Game.player.global_position
		var off := goal - pp
		off.y = 0.0
		var leash := IDLE_LEASH * (2.0 if role == Role.SCOUT else 1.0)
		if off.length() > leash:
			goal = pp + off.normalized() * leash * 0.8
		_act_goal = goal
		_set_act(Act.WANDER, 6.0)
		return
	_set_act(Act.LOOK, randf_range(2.5, 6.0) * (1.6 if role == Role.SCOUT else 1.0))


func _start_sniff() -> void:
	body.act("sniff")
	_set_act(Act.SNIFF, randf_range(1.8, 3.0))


## A packmate close by that is up and doing nothing much, to pick a quarrel with.
func _find_rival() -> PackMember:
	for m in manager.members:
		if m == self or not m.alive or not m.is_free_to_play():
			continue
		if m.global_position.distance_squared_to(global_position) < SQUABBLE_REACH * SQUABBLE_REACH:
			return m
	return null


## A squabble with `other`. Whoever ranks higher does the snapping; the other gives way.
func start_squabble(other: PackMember) -> void:
	manager.squabble_in = randf_range(float(PackManager.SQUABBLE_EVERY[0]), float(PackManager.SQUABBLE_EVERY[1]))
	squabble_count += 1
	var winner := self if rank() >= other.rank() else other
	var loser := other if winner == self else self
	winner.squabble_with(loser)
	loser.yield_to(winner)


## This raptor's side of a squabble it will win: square up and snap, twice.
func squabble_with(loser: PackMember) -> void:
	_rest = 0
	_mate = loser
	_set_act(Act.SQUABBLE, SQUABBLE_SECONDS)
	say("snarl")
	# When the snaps come, as seconds left on the squabble.
	_snaps = [SQUABBLE_SECONDS - 0.6, SQUABBLE_SECONDS - 1.3]


## And the side it will lose: stand its ground for a moment, then back off.
func yield_to(winner: PackMember) -> void:
	yield_count += 1
	_rest = 0
	_mate = winner
	_set_act(Act.YIELD, SQUABBLE_SECONDS + 1.2)


## The winner's jaws came together a hand's breadth away: flinch, and if it is nearly as
## bold as the winner, snap back once before it gives way.
func snapped_at(by: PackMember) -> void:
	body.anim_flinch = 1.0
	if by.rank() - rank() < 0.2 and randf() < 0.6:
		_bite_anim = 0.9
		say("snarl", -3.0, 0.12)
	else:
		say("yelp", -7.0, 0.08)


## Turn to the player and watch him for a while.
func _start_watch(seconds: float) -> void:
	_set_act(Act.WATCH, seconds)
	watch_count += 1
	# Being stared at, the less bold ones hiss instead of growling.
	if _stared > 0.0 and _bold < 0.6 and randf() < 0.4:
		say("hiss", 0.0, 0.3)


## Turn to the player and growl at him: head low, hackles down, jaws parted.
func _start_growl() -> void:
	_stared = 0.0
	_set_act(Act.GROWL, randf_range(float(GROWL_SECONDS[0]), float(GROWL_SECONDS[1])))
	growl_count += 1
	say("growl", 0.0, 0.2)


## True when the player is looking straight at this raptor from close enough to matter.
func _looked_at_by(player: RaptorPlayer, dp: float) -> bool:
	if dp > STARE_REACH or player.camera == null:
		return false
	var to_me := centre() - player.camera.global_position
	return to_me.length() > 0.5 and player.look_dir().dot(to_me.normalized()) > cos(deg_to_rad(STARE_DEGREES))


## Where the player's eyes are, for looking at him.
func _player_eyes(player: RaptorPlayer) -> Vector3:
	return player.camera.global_position if player.camera != null else player.global_position + Vector3.UP * 1.2


## A playful packmate nearby that is up and doing nothing much.
func _find_mate() -> PackMember:
	for m in manager.members:
		if m == self or not m.alive or not m.is_free_to_play():
			continue
		if m.global_position.distance_squared_to(global_position) < PLAY_REACH * PLAY_REACH:
			return m
	return null


func is_free_to_play() -> bool:
	return _idle_on and mode == Mode.FOLLOW and _rest == 0 and not body.rest_busy() \
		and (_act == Act.LOOK or _act == Act.WANDER or _act == Act.SNIFF or _act == Act.WATCH)


## A packmate has started a play-chase with this raptor: dodge it for a few seconds.
func start_evade(chaser: PackMember) -> void:
	_mate = chaser
	_set_act(Act.EVADE, randf_range(2.5, 4.0))


func end_play() -> void:
	if _act == Act.EVADE:
		_back_home()


## Play over: trot back to its own spot near the player.
func _back_home() -> void:
	_mate = null
	_set_act(Act.SETTLE, 10.0)
	_act_goal = _home


## What catches this raptor's eye by itself: a Tyrannosaurus first, then prey (the more
## curious, the likelier). Re-thought every second or two so heads do not flick about.
func _update_awareness() -> void:
	_aware_in = randf_range(1.0, 2.5)
	_watch = null
	var hurt_by := manager.guard_from as DinoAgent
	if manager.guard > 0.0 and hurt_by != null and is_instance_valid(hurt_by) and hurt_by.alive:
		# Whatever hurt the player has every eye.
		_watch = hurt_by
		_aware_in = 0.5
		return
	var rex := manager.rex
	if rex != null and is_instance_valid(rex) and rex.global_position.distance_to(global_position) < PackManager.REX_RANGE * 1.2:
		_watch = rex
		_aware_in = randf_range(0.4, 0.8)
		return
	var prey := manager.seen_prey
	if prey == null or not is_instance_valid(prey):
		return
	var reach := PREY_NOTICE * (1.4 if role == Role.SCOUT else 1.0)
	if prey.global_position.distance_to(global_position) < reach and randf() < 0.25 + _curious * 0.65:
		_watch = prey


## Holding: trot to its spot and stay there. After a while it sits (the lazy ones sooner).
func _hold(delta: float) -> Vector3:
	var d := _hold_spot - global_position
	d.y = 0.0
	if d.length() > 1.5 and _rest == 0:
		_hold_time = 0.0
		return d.normalized() * clampf(d.length() * 0.8, WANDER_SPEED, 7.0)
	_hold_time += delta
	if manager.rex != null or manager.guard > 0.0:
		# Trouble about: on its feet.
		_rest = 0
		_hold_time = 0.0
	elif _rest == 0 and _hold_time > HOLD_SIT_AFTER * lerpf(1.6, 0.5, _lazy):
		_rest = 1
	return Vector3.ZERO


## Coming over to the player after a kill: up to a couple of strides in front of him,
## a look up at him and a call, and then off to the carcass.
func _greet(player: RaptorPlayer, delta: float) -> Vector3:
	_greet_left -= delta
	var to_p := player.global_position - global_position
	to_p.y = 0.0
	var gone := _greet_left <= 0.0 or not player.alive or player.horizontal_speed() > 7.0 or to_p.length() > 120.0
	if gone:
		if _greet_then != null and is_instance_valid(_greet_then) and _greet_then.is_carcass():
			feed_on(_greet_then)
		else:
			mode = Mode.FOLLOW
		_greet_then = null
		return Vector3.ZERO
	var spot := player.global_position + player.flat_look() * GREET_METRES
	var d := spot - global_position
	d.y = 0.0
	if d.length() > 1.3 and not _greet_called:
		return d.normalized() * clampf(d.length() * 1.2, WANDER_SPEED, run_speed())
	if not _greet_called:
		_greet_called = true
		_greet_left = minf(_greet_left, GREET_SECONDS)
		greet_count += 1
		body.act("call")
		say("trill")
		say("chirp", 2.0, 0.95)
	# Square up to him.
	if to_p.length() > 0.5 and absf(angle_difference(yaw, atan2(-to_p.x, -to_p.z))) > 0.4:
		return to_p.normalized() * 0.7
	return Vector3.ZERO


func _teleport_behind(player: RaptorPlayer) -> void:
	var back := -player.heading()
	var p := player.global_position + back * randf_range(14.0, 22.0) + Vector3(randf_range(-6.0, 6.0), 0.0, randf_range(-6.0, 6.0))
	global_position = terrain.snap(p)
	speed = 0.0
	reset_physics_interpolation()


## Taking station for a flank: round the far side of the animal from the player, along a
## ring that keeps clear of it, each raptor a little further round than the last. Once
## there it crouches and waits (PackManager ends the flank; then _hunt takes over).
func _flank(tgt: DinoAgent, top: float) -> Vector3:
	var player := Game.player
	var small := int(tgt.spec["size_class"]) == 0
	var seg: Array = tgt.spec["seg"]
	var ring := tgt.radius + (float(seg[1]) - float(seg[0])) * tgt.size * 0.5 + FLANK_STANDOFF
	if small:
		ring = FLANK_RING_STALK if player.stalking else FLANK_RING
	var from_player := tgt.global_position - player.global_position
	var far := atan2(from_player.z, from_player.x)
	# Stations fan out either side of the far point: 0, +1, -1, +2, -2 ... spreads.
	var step := float((index + 1) / 2) * (1.0 if index % 2 == 1 else -1.0)
	var want := far + step * FLANK_SPREAD
	var me := global_position - tgt.global_position
	me.y = 0.0
	var here := atan2(me.z, me.x)
	var diff := angle_difference(here, want)
	var slack := 5.0 if small else 2.5
	var off_ring := me.length() - ring
	_flank_ready = absf(diff) < 0.3 and absf(off_ring) < (slack * 1.4 if _flank_ready else slack)
	if _flank_ready:
		# Face it and keep still.
		if absf(angle_difference(yaw, atan2(me.x, me.z))) > 0.4:
			return -me.normalized() * 0.7
		return Vector3.ZERO
	# A point a little further round the ring, so the way there curves round the animal
	# and not through it; quicker through the arc in front of its horns or jaws.
	var along := here + clampf(diff, -0.5, 0.5)
	var point := tgt.global_position + Vector3(cos(along), 0.0, sin(along)) * ring
	var d := point - global_position
	d.y = 0.0
	# Flat out to get there, then round the ring at a lope (a creep if the player is
	# stalking), a little quicker through the arc in front of its horns or jaws.
	var pace := 1.0
	if off_ring < 8.0:
		pace = 0.5 if player.stalking else 0.7
		if not small and tgt.frontness(global_position) > 0.4:
			pace += 0.15
	return d.normalized() * minf(top * pace, maxf(d.length() * 2.0, 3.0))


func _hunt(top: float) -> Vector3:
	var tgt := target
	if _flanking:
		if manager.flanking and manager.focus == tgt:
			return _flank(tgt, top)
		_flanking = false
		_flank_ready = false
	var to := tgt.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	var gap := tgt.gap_to(global_position)
	if int(tgt.spec["size_class"]) == 0:
		# Run it down. Alternate members swing wide to cut it off.
		var lead := clampf(dist / maxf(top, 1.0), 0.0, 1.5)
		var aim := tgt.global_position + Vector3(tgt.vel.x, 0.0, tgt.vel.z) * lead
		if dist > 7.0:
			var tf := tgt.forward()
			var cut := Vector3(-tf.z, 0.0, tf.x) * ((1.0 if index % 2 == 0 else -1.0) * minf(dist * 0.3, 6.0))
			aim += cut + tf * minf(dist * 0.25, 5.0)
		var d := aim - global_position
		d.y = 0.0
		if gap < float(spec["attack_range"]) and attack_cd <= 0.0:
			_bite(tgt)
		elif gap < 3.5 and gap > 1.5 and grounded and attack_cd <= 0.0 and randf() < 0.04:
			jump(5.0, 2.0)
			_pounce_pose = 1.0
		return d.normalized() * top
	# Big game.
	var dodge: bool = tgt.has_method("is_threatening") and tgt.call("is_threatening", self)
	if dodge:
		var side_step := Vector3(-to.z, 0.0, to.x).normalized() * _orbit_dir
		return (side_step * 0.8 - to.normalized() * 0.6) * top * 1.15
	if has_token:
		var tf2 := tgt.forward()
		var seg: Array = tgt.spec["seg"]
		var flank := tgt.global_position + tf2 * (float(seg[0]) * tgt.size * 0.5)
		var d2 := flank - global_position
		d2.y = 0.0
		if gap < 1.7 and grounded:
			jump(6.0, 1.0)
			_start_latch(tgt)
			return Vector3.ZERO
		return d2.normalized() * top
	_orbit += _orbit_dir * 0.6 * get_physics_process_delta_time()
	var seg2: Array = tgt.spec["seg"]
	var ring_r := tgt.radius + (float(seg2[1]) - float(seg2[0])) * tgt.size * 0.5 + 4.5
	var point := tgt.global_position + Vector3(cos(_orbit), 0.0, sin(_orbit)) * ring_r
	if tgt.frontness(point) > 0.5:
		# Hurry through the arc in front of the horns or jaws.
		_orbit += _orbit_dir * 1.8 * get_physics_process_delta_time()
	if _dart_cd <= 0.0 and manager.request_token(self):
		has_token = true
	var d3 := point - global_position
	d3.y = 0.0
	return d3.limit_length(1.0) * top * 0.85 if d3.length() < 4.0 else d3.normalized() * top


func _bite(tgt: DinoAgent) -> void:
	attack_cd = float(spec["attack_cd"])
	_bite_anim = 1.0
	body.act("attack")
	tgt.take_damage(float(spec["damage"]) * size * manager.damage_mult(), self, "bite")
	if Game.fx != null:
		Game.fx.blood(tgt.closest_on_spine(global_position), Vector3.UP, 0.6)
	say("snarl" if randf() < 0.3 else "snap", -3.0)


func _start_latch(tgt: DinoAgent) -> void:
	say("snarl")
	mode = Mode.LATCH
	_latch_time = randf_range(1.6, 2.6)
	_latch_bite = 0.3
	tgt.add_latcher(self)
	var c := tgt.closest_on_spine(global_position)
	var out := global_position - c
	out.y = 0.0
	out = out.normalized() if out.length_squared() > 0.001 else tgt.forward().cross(Vector3.UP)
	var anchor := c + out * (tgt.radius * 0.9) - Vector3.UP * (float(spec["height"]) * size * 0.35)
	_latch_local = tgt.global_transform.affine_inverse() * anchor
	grounded = false
	vel = Vector3.ZERO
	speed = 0.0


func _latch_tick(delta: float) -> void:
	var tgt := target
	if tgt == null or not is_instance_valid(tgt) or not tgt.alive:
		_end_latch(false)
		return
	var anchor := tgt.global_transform * _latch_local
	global_position = global_position.lerp(anchor, 1.0 - exp(-18.0 * delta))
	var c := tgt.closest_on_spine(global_position)
	var inward := c - global_position
	yaw = atan2(-inward.x, -inward.z)
	rotation.y = yaw
	_pounce_pose = 0.7
	_latch_bite -= delta
	if _latch_bite <= 0.0:
		_latch_bite = 0.6
		_bite_anim = 1.0
		tgt.take_damage(float(spec["damage"]) * 0.7 * size * manager.damage_mult(), self, "bite")
		if Game.fx != null:
			Game.fx.blood(c.lerp(global_position, 0.6), (global_position - c).normalized(), 0.5)
	_latch_time -= delta
	if _latch_time <= 0.0:
		_end_latch(true)


func _end_latch(hop_off: bool) -> void:
	var tgt := target
	if tgt != null and is_instance_valid(tgt):
		tgt.remove_latcher(self)
		if hop_off:
			var out := global_position - tgt.global_position
			out.y = 0.0
			knockback(out.normalized() * 7.0)
	mode = Mode.HUNT if (tgt != null and is_instance_valid(tgt) and tgt.alive) else Mode.FOLLOW
	_dart_cd = randf_range(1.8, 3.4)
	_drop_token()
	grounded = false
	vel.y = 2.5
	_pounce_pose = 0.0


## Called by a large dinosaur when it bucks.
func on_thrown_off(agent: DinoAgent) -> void:
	if mode != Mode.LATCH:
		return
	var out := global_position - agent.global_position
	out.y = 0.0
	_end_latch(false)
	knockback(out.normalized() * 10.0 + Vector3.UP * 6.0)
	take_damage(9.0, agent, "throw")


func _separation() -> Vector3:
	var push := Vector3.ZERO
	var p := global_position
	for other in manager.members:
		if other == self or not other.alive:
			continue
		var d := p - other.global_position
		d.y = 0.0
		var l2 := d.length_squared()
		if l2 < 6.25 and l2 > 0.0001:
			var l := sqrt(l2)
			push += d / l * (1.0 - l / 2.5)
	var player := Game.player
	if player != null:
		var dp := p - player.global_position
		dp.y = 0.0
		var l3 := dp.length()
		if l3 < 2.2 and l3 > 0.001:
			push += dp / l3 * (1.0 - l3 / 2.2) * 2.0
	# Out of the lead's way when it walks through (it does not step round anybody). Only
	# among raptors standing about: on the run each keeps its own line.
	var lead := manager.lead
	if lead != null and lead != self and lead.alive and lead.speed > 0.8 and speed < 4.0 \
			and (_idle_on or mode == Mode.HOLD or mode == Mode.FEED):
		var dl := p - lead.global_position
		dl.y = 0.0
		var l4 := dl.length()
		if l4 < LEAD_ROOM and l4 > 0.001:
			push += dl / l4 * (1.0 - l4 / LEAD_ROOM) * 2.5
			if _idle_on:
				_yield_left = maxf(_yield_left, 0.5)
	return push


func _on_hurt(_amount: float, attacker: Node3D, kind: String) -> void:
	_regen_wait = 8.0
	if kind != "bleed" and manager != null:
		manager.on_member_hurt(self, attacker)
	if kind != "bleed" and health > 0.0:
		say("yelp")


func _on_death(_killer: Node3D) -> void:
	say("shriek")
	meat = 0.0
	_drop_token()
	if manager != null:
		manager.on_member_died(self)


func _on_land() -> void:
	if Game.fx != null and speed > 6.0:
		Game.fx.dust(global_position, 0.6)


func _animate_extra(delta: float) -> void:
	_bite_anim = maxf(_bite_anim - delta * 3.5, 0.0)
	body.anim_bite = _bite_anim
	body.anim_lunge = _bite_anim * 0.6
	body.anim_crouch = _crouch
	body.anim_head_down = _head_down
	body.anim_pounce = move_toward(body.anim_pounce, _pounce_pose, delta * 7.0)
	body.anim_rest = _rest if alive else 0
	body.run_speed = run_speed()
	if not alive:
		return
	if _yield_left > 0.0:
		# Giving way: head down.
		body.anim_head_down = maxf(body.anim_head_down, 0.45)
	if mode == Mode.HUNT and target != null and is_instance_valid(target):
		look_at_point(target.centre())
		return
	_snap_left = maxf(_snap_left - delta, 0.0)
	if _snap_left > 0.0 and (mode == Mode.FOLLOW or mode == Mode.HOLD):
		# A shot: every head turns to where it went.
		look_at_point(_snap_to)
		return
	if mode == Mode.GREET and Game.player != null:
		look_at_point(_player_eyes(Game.player))
		return
	if mode == Mode.FOLLOW and _idle_on and (_act == Act.SQUABBLE or _act == Act.YIELD) and _mate != null and is_instance_valid(_mate):
		look_at_point(_mate.centre())
		if _act == Act.SQUABBLE:
			# Between snaps: the same face as a growl.
			body.anim_bite = maxf(body.anim_bite, 0.3 + 0.1 * sin(manager.time * 23.0 + _seed))
			body.anim_lunge = maxf(body.anim_lunge, 0.3)
		return
	if mode == Mode.FOLLOW and _idle_on and _act == Act.SNIFF:
		look_ahead()
		return
	if mode == Mode.FOLLOW and _idle_on and _act == Act.POINT and manager.seen_prey != null and is_instance_valid(manager.seen_prey):
		look_at_point(manager.seen_prey.centre())
		return
	if mode == Mode.FOLLOW and _idle_on and (_act == Act.CHASE or _act == Act.EVADE) and _mate != null and is_instance_valid(_mate):
		look_at_point(_mate.centre())
		return
	var player := Game.player
	if mode == Mode.FOLLOW and _idle_on and (_act == Act.WATCH or _act == Act.GROWL) and player != null:
		look_at_point(_player_eyes(player))
		if _act == Act.GROWL:
			# The growl: head low and thrust out, jaws parted and shivering.
			body.anim_bite = maxf(body.anim_bite, 0.32 + 0.1 * sin(manager.time * 23.0 + _seed))
			body.anim_head_down = maxf(body.anim_head_down, 0.3)
			body.anim_lunge = maxf(body.anim_lunge, 0.25)
			body.look_pitch = clampf(body.look_pitch, -0.6, 0.15)
		return
	if mode == Mode.FOLLOW and _watch != null and is_instance_valid(_watch) and _watch.alive:
		# Something caught its eye: prey, or the Tyrannosaurus.
		look_at_point(_watch.centre())
		return
	if speed > 6.0 or (mode == Mode.FOLLOW and not _idle_on and speed > 1.5):
		# Running: eyes ahead, with a glance across at the player now and then.
		if mode == Mode.FOLLOW and _mind_left > 0.0 and player != null:
			look_at_point(_player_eyes(player))
		else:
			look_ahead()
		return
	# Standing about with the player right beside it, or being looked at: it looks at him.
	if mode == Mode.FOLLOW and _idle_on and player != null \
			and (_stared > 0.25 or global_position.distance_to(player.global_position) < NEAR_LOOK):
		look_at_point(_player_eyes(player))
		return
	# Holding: mostly it watches the player, wherever he has got to.
	if mode == Mode.HOLD and player != null and fmod(manager.time * 0.13 + _seed, 1.0) < 0.7:
		look_at_point(_player_eyes(player))
		return
	# At rest: glances of its own. Shadows keep an eye on the player; the others mostly
	# look out, at the country or at whatever animals are about.
	_glance_in -= delta
	if _glance_in <= 0.0:
		_glance_in = randf_range(1.5, 4.5) * (1.6 if _rest != 0 else 1.0)
		var r := randf()
		var at_player := float(MIND_PLAYER[role])
		var prey := manager.seen_prey
		if r < at_player and player != null:
			_glance = _player_eyes(player)
		elif r < at_player + 0.2 and prey != null and is_instance_valid(prey):
			_glance = prey.centre()
		elif player != null and r < 0.92:
			# Out across the country, away from the player.
			var out := global_position - player.global_position
			out.y = 0.0
			out = out.normalized() if out.length_squared() > 0.01 else forward()
			out = out.rotated(Vector3.UP, randf_range(-0.9, 0.9))
			_glance = global_position + out * randf_range(20.0, 45.0) + Vector3.UP * randf_range(0.5, 4.0)
		else:
			_glance = global_position + Vector3(randf_range(-10.0, 10.0), randf_range(0.5, 2.5), randf_range(-10.0, 10.0))
	look_at_point(_glance)
