# Raptor Pack

A first-person velociraptor game for Godot 4. You run, leap and pounce as a raptor at the
head of a pack that flows around you like a shoal, and hunt other dinosaurs together.

You can also play **the hunter**: a person on foot with a rifle, leading the same pack
(see [The hunter](#the-hunter)).

Almost everything is generated in code: terrain, sky, grass, ferns, dinosaurs and their
animation. The conifers are the exception: the firs, the pines and their saplings are
scanned trees from Poly Haven, cut down for the game (see
[Realism and assets](#realism-and-assets)). Sound is switched off
for now (see [Sound](#sound)).

## Running it

1. Install Godot **4.4 or newer** (the standard or the .NET build). Tested on 4.6.3 and 4.7.2.
2. Open `project.godot` in Godot and press **F5**.

The game opens on the customization screen. Press **Hunt** to start.

The hunter needs the **.NET edition** of Godot 4.7.2 and the .NET SDK (8 or newer), and
the game's C# built once and after any change to it: `dotnet build RaptorPack.csproj`
(on Windows, `tools\build_gun.ps1` does it only when something changed). Without that
the game still runs; you are a raptor and the hunter cannot be picked.
`tools/launcher/Raptor Pack.cmd` is a Windows desktop launcher that finds Godot, builds
the rifle, prepares the project after an update and starts the game; set its `$game` line
to where the game is.

## Controls

| Action | Keyboard / mouse | Controller |
| --- | --- | --- |
| Move | W A S D | Left stick |
| Look | Mouse | Right stick |
| Sprint | Shift | Click left stick |
| Jump | Space (hold for height; the faster you run, the further you go) | A |
| Stalk | Ctrl or C (prey notices you later) | B |
| Pounce | Hold stalk to coil, aim, then jump | B, then A |
| Bite | Left mouse (bite a carcass to feed and heal) | Right trigger |
| Claw | Right mouse (causes bleeding; a kick with a bounce in mid-air) | Left trigger |
| Call the pack / Rally Roar | Q | Y |
| Pack, go: take down what you look at (looking at nothing: come back) | F | X |
| Pack, flank: get round the far side of what you look at and wait | G | D-pad left |
| Pack, hold here (again, or Q, to follow) | X | D-pad down |
| Change the mood (sky and light) | M | |
| Customize / pause | Tab or Esc | Back / Start |
| Fullscreen | F11 | |
| Show or hide the control hints | H | |

Pounce onto a big animal to cling to its flank and bite; leap clear with jump before it
shakes you off.

As the hunter (menu, Settings, "Play as"):

| Action | Keyboard / mouse | Controller |
| --- | --- | --- |
| Move, look, sprint, jump | as above | as above |
| Crouch (prey notices you later; the pack creeps too) | Ctrl or C | B |
| Fire | Left mouse | Right trigger |
| Aim down the sight | Right mouse | Left trigger |
| Reload | R | Left shoulder |
| Sight brightness | [ and ], or the wheel while aiming | |
| Pack: go, flank, hold | F, G, X as above | X, D-pad left, D-pad down |
| Call the pack back | Q | Y |

## What is in this first build

- **Movement**: momentum-based sprinting with a fast launch, skids when you turn harder
  than a running animal can, speed kept through jumps, a little extra downhill, air
  control, coyote time and jump buffering, a scramble hop up steep banks, glancing off
  tree trunks instead of stopping, wading and swimming. The camera bobs with the stride,
  leans into turns, widens with speed, dips on landings and shakes on hits. At a sprint
  the eye drops, each footfall jolts the view, the edges of the screen smear outwards
  and the grass parts in a wider hollow.
- **The pack**: 2 to 12 raptors, each with a personality it keeps all session: a shadow
  at your shoulder, flankers out wide, a scout ranging ahead, a straggler that lags and
  catches up, a restless one that weaves and starts chases. Running, they match your
  speed but nobody runs a straight line: each swings its line out and back in its own
  rhythm, a ripple runs down the pack, now and then one peels away as if leaving and
  curves back, and they surge, drop back and swap sides, jump low rocks, cycads and
  carcasses in their way, and glance across at you. Only some follow your leaps. When
  you stand still they go to their own spots and look about, sniff, wander, sit or lie
  down, play-chase and call, and they mind you: they look at you, turn and watch you
  back when you look at one of them, and the bold ones growl at you (stare one down, or
  aim the rifle at it, and it growls sooner). They notice
  prey unasked (one creeps forward and points) and bunch up to watch a Tyrannosaurus.
  They run prey down and cut it off, and take turns leaping onto big game while the
  rest circle out of reach.
- **Orders**: go (F) sends the pack at what you are looking at. Flank (G) sends it round
  the far side instead, where it crouches and waits, out of your line of fire: round
  big game at a distance that makes it turn to face them but not charge, round prey far
  enough out not to spook it (closer if you are crouched). The HUD says "Pack: in
  position"; the fight starts when you strike the animal or press F, when it bolts or
  hurts one of them, or after 25 seconds. Hold (X) keeps the pack where you stand, each
  at its own spot, sitting down after a while, until another order.
- **The pack and you**: fire the rifle and every head turns to where the shot went (the
  first shot after a quiet spell makes them start). Get hurt and they close up round
  you, watching whatever did it, while the bolder half go for it. After a kill one of
  them runs over to you, looks up and calls before it goes to feed.
- **The pack's voice**: the pack is the one thing in the world that is heard (besides the
  rifle). Each raptor speaks from its own head at its own pitch, smaller animals higher
  and the lead a little lower. They growl at you, hiss when stared at, snarl and snap
  jaws in a squabble (the loser yelps), chirp to each other on the run and answer, make
  small noises standing about, bark when sent in, chuff when told to flank or hold,
  call the alarm when a Tyrannosaurus shows or you are hurt, trill at you after a
  kill, yelp when hurt and shriek when they die. They are silent while you stalk or
  crouch and while they wait in a flank. "Pack sounds" in Settings switches it off.
- **Individuals**: every pack raptor is somebody. Look at one and its name shows over its
  back, with what it is to the pack (the lead, shadow, flanker, scout, straggler,
  restless), what marks it out, and its health if it is hurt. Each has its own marking
  (banded, hooded, ring-tailed, stripe-backed, dappled, pale-shouldered or plain) and
  up to three old scars (snout, neck, three claw marks on a flank, hip, tail), drawn on
  the bought model and the generated body alike. The first raptor is the same animal
  every time you play. One that dies is gone: its replacement is somebody new, and the
  messages name them ("Rook has fallen", "Thistle joins the pack"). With "packmates
  vary" switched off they keep their names and scars but share one hide.
- **Pack politics**: the boldest raptor is the lead. The others step out of its way when
  it walks through and hang back at a carcass until it has started. Standing about, two
  raptors squabble now and then: they square up, the higher-ranked one snaps, the other
  flinches (snapping back once if it is nearly as bold) and backs off with its head low.
- **Wildlife**: Gallimimus herds (skittish, fast), Triceratops (charges; shrugs off bites
  from the front), and a roaming Tyrannosaurus (telegraphed bite, tail sweep, a roar that
  scatters the pack). Animals respawn away from you after a while.
- **Customization**: hide, underside, marking, eye and feather colours; five patterns;
  four plumage levels; body size; twelve points across Legs, Spring, Jaws and Hide; two
  of four abilities (Rally Roar, Air Twist, Blood Rush, Ambush); pack size and whether
  packmates vary. Saved to `user://raptor_profile.json`.
- **World**: a 768 m seeded map with hills, ridges, rivers, forest and a ring of
  snow-capped mountains. The forest is about a thousand scanned conifers: some 500
  firs and 250 pines growing in their own stands, 260 young trees among them, and 3,200
  knee-high saplings underneath (twelve different trees and six saplings, each turned
  and scaled at random), with generated tree ferns and cycads.
- **Grass**: a thick field of long blades, after the fields in Ghost of Tsushima. Each
  clump is eight tall blades with six short broad ones filling its foot, and the ground
  under it is dark thatch, so what shows between the blades reads as more grass. The
  wind is never still in it: gusts cross the field as bands of flattened, lighter
  grass, waves a few metres apart roll downwind through it as over water, and every
  blade is a beat ahead of its neighbour or behind, springs back past upright, swings
  across the wind and quivers while a gust has hold of it. Patches grow taller or drier
  than others, and it parts around the player. Storm light lays it almost flat.
- **Wind in the trees**: the gust that crosses the field is the same one in the trees
  when it reaches them, and it shows where it does in a real tree: in the boughs and
  the foliage. A trunk is stiff. Only the top of a tall fir or pine sways, slowly and
  by a hand's breadth or two. Each bough bobs and swings in its own time, more towards
  its tip and more while a gust is on the tree, and the twigs and needles shimmer.
  Saplings nod a little and shiver; fern, tree-fern and cycad fronds toss from their
  tips while their feet stay put.
- **Detail by distance**: nothing is drawn in full unless it is near the player and in
  view. See [What gets drawn](#what-gets-drawn).
- **Sky and mood lighting**: five moods (Golden hour, Ember dusk, Moonlit, Misty dawn,
  Storm light). Each sets the sun or moon, a painted sky with two cloud layers, far
  ranges and a smoking volcano, fog and light shafts, a colour grade, wind strength,
  drifting motes (dust, embers or fireflies) and, at night, eyes that shine. The sky
  drifts from one mood to the next every few minutes; press **M** to jump to the next
  one, or pick one to hold under Settings, "Sky and light". Storm light has lightning.

## The hunter

A second way to play: a person on foot with a rifle, and the raptor pack is yours. Pick
it in the menu under Settings, "Play as" (the hunt starts again), or start with
`-- --hunter`.

- **The rifle** is the one from Alex's FPS Study lab, brought over whole: automatic fire
  with recoil you pull against, a spread cone the crosshair shows, aiming down a
  holographic sight, tactical and empty reloads played by the arms, tracers and the
  wake behind each round, impacts, dropped magazines, hit markers, and its own
  synthesised sounds. `gun/README.md` says what came from the lab and what was changed.
- **Its sounds are on** even though the rest of the game's sound is off.
- **Its light is the scene's.** The rifle and your arms are drawn apart from the world,
  so they are given the world's light: its sun, its sky, its ambient light, its exposure
  and its colour grade, whatever the mood. At dusk the rifle is dark and red, by
  moonlight blue. If it is too dark to read in the dimmer moods, `fill` under
  `view.look` in `gun/data/weapons.json` is a light that only reaches the gun.
- **The pack** follows you as it follows a raptor, creeps when you crouch, and goes for
  whatever you shoot. F, G and X are the same go, flank and hold orders; Q calls it
  back. A flank suits the rifle: the pack waits beyond the animal while you line up
  the shot, and your first hit sends it in. Your shots pass through your own raptors.
- **What a shot hits**: the ground, trunks, rocks and water as they are, and animals by
  their body plan (a chain of capsules down the spine and legs, and the head where it is
  this frame). The head takes double damage, legs and tail three quarters. A Triceratops
  still shrugs off most of what hits it from the front.
- **Animals react to being shot at**, by the lab's rules for its enemies. Every shot that
  passes close to an animal is a near miss; near misses, hits and its own kind dying
  nearby wear down its nerve, and what it does depends on how close the shot was and how
  rattled it already is. A Gallimimus starts at a shot going by, leaps aside from a close
  one, and the herd runs. A Triceratops turns on you when a round all but grazes it and
  comes on through your fire, but two dozen hits in a few seconds break it and it runs
  for a while, and heavy damage from the side staggers it out of a charge. A
  Tyrannosaurus fears nothing; rounds kept on its head stagger it for a second. A hit
  while an animal winds up an attack sometimes cancels the attack. Lines at the top left
  say what just happened and why ("Gallimimus 12: leapt aside (close call 0.39 m)").
- **You** have 100 health, walk at 5.6 m/s and sprint at 8.6. Animals that suit a raptor
  are far too fast for someone on foot, so while you are the hunter every animal moves at
  seven tenths of its speed: the pack runs at 11 m/s, a Triceratops charges at 8, a
  Tyrannosaurus runs at 7.4. You can just outrun those two at a sprint, and you cannot
  shoot while you sprint. You have no body or shadow of your own yet, only the arms.

Where to tune it: `gun/data/weapons.json` (the rifle: damage, rate of fire, recoil,
spread, reload, how it sits in view), `gun/data/player.json` (how the hunter moves),
`gun/data/feel.json` (every feedback layer, each with a switch; `reactionFeed` is the
lines at the top left), `gun/data/sounds.json` (the sound recipes), and
`gun/data/animals.json` (each species' nerve and reactions; its header explains every
number). Save one while the game runs and it reloads within half a second; a mistake
shows as a message and the last good numbers stay. How fast animals move for the hunter
is `ANIMAL_PACE` in `scripts/player/hunter_player.gd`. Hit shapes are
`DinoAgent.shot_test()`; what a hit does is `HunterPlayer.gun_hit()`; how an animal
carries out a reaction is "reactions to gunfire" in `scripts/enemies/wild_dino.gd`.
When a hunt ends, the log's last `[Study] Session` line has its numbers: accuracy, near
misses, reactions by kind, and time and hits to kill for each species.

## Project layout

```
project.godot
scenes/main.tscn            the game (one node; everything else is built in code)
scenes/dev_gallery.tscn     developer scene: the world plus every species lined up
scripts/
  game.gd                   autoload: input map, raptor profile, settings, save data
  main.gd                   builds the world and switches between menu and hunt
  world/                    terrain, vegetation, scanned trees, sky/sun/fog/water, quality presets
  dino/                     species data, procedural mesh + skeleton + animation, AI base
  player/                   first-person controller and the visible snout and claws;
                            hunter_player.gd, the body that carries the rifle
  pack/                     pack members and the pack manager
  enemies/                  wildlife AI and spawning
  fx/                       particles and synthesised audio (audio is switched off)
  ui/                       HUD and the menu / customization screen
  dev/                      gallery and the scripted smoke test
shaders/                    sky, terrain, ground cover, fronds, trees, skin, feathers, water
assets/trees/               the scanned firs and pines: models, textures, and how they were made
tools/trees/                scripts that cut Poly Haven's trees down (Blender and Python)
gun/                        the hunter's rifle (C#, from the FPS Study lab): see gun/README.md
RaptorPack.csproj, .sln     build gun/src; only the hunter needs them
tools/build_gun.ps1         builds it on Windows when something changed
tools/launcher/             the Windows desktop launcher
```

### Where to tune things

- **Movement feel**: the constants at the top of `scripts/player/raptor_player.gd`
  (acceleration, turn rates, skid, air control, gravity).
- **Sense of speed**: the `RUSH_*`, `SPRINT_PUNCH` and `STEP_JOLT` constants in the same
  file (how far the view widens, how far the eye drops, the jolt of each footfall, the
  tremble at top speed) and `shaders/speed_blur.gdshader` for the smeared edges. Everything is multiplied by the
  "Sense of speed" slider in Settings; 0 switches it all off.
- **Stats and balance**: the functions at the bottom of `scripts/game.gd`
  (`sprint_speed()`, `leap_power()`, `bite_damage()`, `max_health()`).
- **Dinosaurs**: `scripts/dino/species.gd`. Each species is one dictionary holding its
  body plan and behaviour numbers. Copy one to add a new animal.
- **Pack behaviour**: the tables and constants at the top of
  `scripts/pack/pack_member.gd`. `ROLE_ORDER` is which personality each raptor gets,
  `RUN_SLOT` where each runs, `TRAITS` how lazy, curious, playful and bold it is, and
  `LEAP_CHANCE` how readily it follows your leaps. `_follow()` is travelling, `_idle()`
  is what they do when you stand still, `_hunt()` is the attack. How much they veer at
  a run is `VEER_DEGREES` (the angle each swings off your line), `VEER` (each
  personality's share of it), `VEER_SECONDS` and the `PEEL_*` numbers; how much they
  mind you is `MIND_PLAYER`, `GLANCE_*`, `STARE_*` and `GROWL_*`. Orders: `FLANK_*`
  (how far out they take station, how far apart) and `HOLD_SIT_AFTER`, with
  `FLANK_WAIT` and `GUARD_SECONDS` in `scripts/pack/pack_manager.gd`. Politics:
  `SQUABBLE_*`, `YIELD_METRES`, `LEAD_ROOM`, `LEAD_FIRST`, and `SQUABBLE_EVERY` in the
  manager. The greeting after a kill: `GREET_*`.
- **Who the raptors are**: `scripts/pack/pack_identity.gd` has the names (`NAMES`), which
  marking each gets in turn (`MARK_ORDER`) and how many scars (`SCAR_COUNTS`).
  `shaders/dino_marks.gdshaderinc` draws them: `dino_mark()` is the shape of each
  marking, `dino_scars()` where the scars sit and `mk_slash()` how wide a slash is.
  `Game.pack_look()` sets a marking's colour and strength.
- **How a raptor runs flat out**: the block headed "the sprint" at the top of
  `scripts/dino/dino_body.gd`. `STRIDE_EASE` is how much of the speed comes from faster
  legs (lower is slower legs and longer strides) and `STRIDE_REACH` how much longer a
  stride may get; `KICK_UP` the fold of the trailing foot; `BOUND` how high the hips
  bounce; `HIP_TWIST` and `HIP_ROCK` the hips' sway. The line of the body is
  `SPRINT_TALL` (how much straighter the legs are, which is how high the hips ride),
  `SPRINT_TIP` (how far the body tips forward over the hips: a little), `TAIL_CARRY`
  (how much of that tip the tail is raised by: this is what keeps the tail on the line
  of the back), `NECK_UP` (how far the neck is raised, which is how high the head is
  carried) and `SNOUT_LEVEL` (where the snout is held pointing). The head's hold is
  `HEAD_FOLLOW` (lower is steadier, and slower to go with a real change), `HEAD_REACH`
  (how far the neck may bend for it) and `SEESAW_MOST` (how far the trunk may tip to
  keep the shoulders still); `HEAD_HOLD_EASE` is how fast it lets go for a leap or a
  bite. The tail is lists
  with one number per joint from root to tip: `TAIL_LIFT` (the curl towards its tip),
  `TAIL_SWING` (side to side), `TAIL_FLICK` (up and down), `TAIL_LAG` (how late each
  joint is: bigger numbers make more of a wave), and `TAIL_TURN` for the curl into a
  turn. `SPRINT_BANK` is how hard it leans. `SPRINTERS` is which species run this way.
- **Jumping obstacles**: the `HOP_*` constants at the top of `scripts/dino/dino_agent.gd`
  (how tall a thing a raptor will jump, how fast it must be going, how keen each one is).
- **Population**: `POPULATION` in `scripts/enemies/wildlife.gd`.
- **Grass**: the grass block in `_build_ground_cover()` in `scripts/world/vegetation.gd`
  (`grass_density` and `near_density` for how thick, reach, `flow` for how far it lies
  over, colours) and `GRASS_HEIGHT` at the top of that file. How many blades a clump
  has, and how broad, is in `_make_grass_levels()`. The wind's motion is the grass
  block of `shaders/foliage_common.gdshaderinc`: `roll` is the waves (their spacing,
  speed and size), `quiver` the flutter, `swing` the sway across the wind, and `force`
  how much each mood's wind counts. The dark ground under the grass is `under` in
  `shaders/terrain.gdshader`.
- **Wind**: `shaders/wind_field.gdshaderinc` is the wind itself, shared by everything
  that grows: `wind_layers()` is where the gusts are and how fast they drift,
  `wind_force()` what each mood's wind amounts to, and `trunk_bend()` the slight sway of
  a trunk's top. `shaders/tree_wind.gdshaderinc` has the boughs (`bob`, the swing round
  the trunk, the give before a gust) and the foliage's flutter; the sapling's nod is in
  `shaders/tree_cross.gdshader`; how much fronds toss is the wind number given to
  `_frond_material()` in `scripts/world/vegetation.gd`. Each mood's wind strength is
  `wind` in `MOODS` (`scripts/world/atmosphere.gd`).
- **How far detail reaches**: `TREE_NEAR` and the `level_ends` of each ground-cover
  layer, in the same file. For the scanned trees: `SCAN_NEAR`, `SCAN_MID` and
  `SAPLING_REACH`.
- **Trees**: `_build_trees()` in the same file decides what grows where (`_stand()` is
  the map of fir country and pine country; one conifer in four is a young tree).
  `_build_saplings()` sets how many saplings there are. Tree sizes are `smin`/`smax` in
  `TREES`, and the pine's colour is `SHADES`, both in `scripts/world/tree_models.gd`.
- **Moods**: `MOODS` at the top of `scripts/world/atmosphere.gd`. Each mood is one
  dictionary of colours and numbers; copy one to add another. The sky itself is painted
  in `shaders/sky.gdshader`.

## Realism and assets

The request for this game was "hyper realistic". This build gets there in behaviour
(momentum, pack tactics, animals that react), in lighting, and now in the conifers,
which are scans of real trees (Poly Haven's "Pine Forest" set, licence CC0: grown firs
and pines, young ones, and knee-high saplings). The dinosaurs
are still procedural meshes with procedural animation, which reads as stylised up
close, and so are the tree ferns and cycads. Photoreal animals need authored models, textures and animation. The code is
arranged so those can be dropped in without touching gameplay:

- `DinoBody` is the only class that knows what a dinosaur looks like. Gameplay drives it
  through a handful of `anim_*` values, so it can be replaced by a scene with an imported
  model and an `AnimationTree` that reads the same values.
- `AudioBank.streams` maps sound names to streams. Replace any entry with a recording.
  (Sound is currently off; see [Sound](#sound).)
- The firs and pines show how a scanned model goes in (`assets/trees/README.md`). Tree
  ferns, cycads, ferns and rocks are still generated meshes in `vegetation.gd`.

The hunter's rifle is generated too (a Blender script in the lab builds the model; every
sound is synthesised). Its arms are the one thing in the repo that is not CC0 or made
for it: "Rigged FPS Arms" by RafaP, from "Fps arms" by DJMaesen, CC BY 4.0, credited in
the menu's Controls tab and in `gun/models/third_party/rigged-fps-arms/SOURCE.md`.

Graphics presets (menu, Settings tab): Low, Medium, High (volumetric fog, four shadow
cascades), Ultra (adds SDFGI and SSIL).

## Dinosaur models

The raptors and the Tyrannosaurus can wear real, animated models in place of the
generated bodies. The models are from Rifat3D's "Pack of theropods", which is a paid
pack, so **its files are not in this repo and must never be committed while the repo
is public**. They live in `local_models/`, which git ignores. Without them the game
uses the generated animals and everything else works the same.

- `scripts/dino/dino_models.gd` finds the models. `DinoBody` wears one when it is there
  and picks its clips (idle, walk, trot, run, jump, feeding, death) from the same
  `anim_*` values that pose the generated body. Agents call `body.act("attack")`,
  `act("roar")` and `act("hit")` for the things only a model has a clip for.
- On top of the clips the code adds what they cannot know: the slope underfoot, the
  lean into a turn, where the animal is looking, and the stalking crouch.
- A model is scaled so that its hips are as high as the generated animal's. `fit` in
  `DinoModels.MODELS` adjusts that per species.
- The raptor's sprint. The pack's run clip was made for about a third of the game's top
  speed, so played fast enough to keep up it was a blur of small steps. Above a canter
  the raptor model now runs the way film raptors do: the legs turn over more slowly and
  reach further instead, and the trailing foot folds up high behind. The body is
  carried like a running bird's: the legs are straighter than in the clip, so the hips
  ride high; the trunk stays close to level; the neck rises in a curve to a head held
  above the back; and the tail carries the line of the back on behind, rising gently,
  and whips from side to side, each joint a little later than the one before. The hips
  bound, twist and rock, and the head does not: at any pace, the head keeps its place
  and stays level while the body works under it (the trunk seesaws over the hips and
  the neck gives), the way a bird's does. A glance or a turn of the head still reads at
  once, because it is put on after the hold. It leans
  hard into turns. All of it is
  read off the clip's own legs, so it keeps time with the feet. It is the "the sprint"
  block at the top of `scripts/dino/dino_body.gd` and "A raptor at a sprint" in
  `_pose_model()`. The other animals and the generated raptor run as before.
- Customising: the hide colour tints the model's own skin (the species' usual colour
  leaves it untouched) and the eye colour applies. Pattern and plumage do nothing on a
  model.
- First person: with the raptor model present, the snout along the bottom of your view
  is the model's own head. A second copy of the model hangs from the camera by its
  eyes (`DinoBody.lock_head_to`), so the head turns exactly with your view while the
  clips still move the neck and body beneath it. `FP_EYE` in `scripts/dino/dino_body.gd`
  is where the eyes sit on the head and `FP_SNOUT_DROP` how far the snout is tipped up
  into view. The generated claws still do the clawing and the pounce reach, coloured to
  match, and are hidden the rest of the time. Without the model you get the generated
  snout as before.
- The pack also holds an Allosaurus, a Carnotaurus and a Giganotosaurus, not used yet.

To make the files from the pack (Blender 4 or 5, Python with OpenCV), for each animal:

```
blender -b --disable-autoexec Velociraptor/Unreal/Anim.blend --python tools/dinos/export_dino.py -- \
    local_models/raptor/raptor.glb Velociraptor/Unreal/Mesh_Velociraptor_LOD2.fbx Velociraptor/Unreal/Mesh_Velociraptor_LOD3.fbx
python3 tools/dinos/prep_dino_textures.py Velociraptor/Unreal Velociraptor raptor local_models/raptor
godot --headless --path . --import
python3 tools/trees/set_import_options.py local_models
godot --headless --path . --import
```

(The Tyrannosaurus goes to `local_models/tyrannosaur/tyrannosaur.glb` the same way.)
`CLIPS` at the top of `export_dino.py` says which of the pack's 105 animations are
taken and what the game calls them. To look at the result,
`godot --path . res://scenes/dev_gallery.tscn -- --dinos=C:/tmp/dinos` photographs each
model in every state. Add `--view=eyes` for the first-person fit: the model hung from a
camera, seen from the side, and what that camera sees.

## What gets drawn

The map is small enough to build in under a second and keep in memory whole, so nothing
is loaded from disk as you move. What costs time is drawing, so the world is drawn
according to where the player is:

- **Grass and ferns** are a grid of square cells that follows the player. Cells behind
  the camera are skipped. Cells step down in detail with distance (blades with fewer
  triangles, then half as many, wider blades), and a small extra grid thickens the grass
  in the few metres around the player. Only nearby ferns cast shadows.
- **Firs and pines** (grown and young) are grouped in 32 m chunks and have three levels:
  the full model within about 46 m, a light model out to about 130 m, and beyond that a
  flat card that turns to face the camera. Levels cross-fade. Up close the light model
  stands in for the full one's shadow, which costs far less and looks the same on the
  ground. Which of a tree's three shapes is used is chosen per chunk, so neighbours
  share a model and are drawn in one go; each tree's own turn, size and tint keep them
  from looking alike.
- **Saplings** are two crossed pictures each (four triangles), in 96 m chunks. They
  shrink into the ground at about 100 m and thin out when the camera is inside them.
- **Tree ferns and cycads** (still generated) are in 64 m chunks with a full and a
  distant level. They stop casting shadows far away and are dropped in the distance.
- **Rocks** are in chunks too, so the ones out of view or out of shadow range are skipped.
- **Animals** think four times less often when far from the player, animate at half
  rate in the middle distance, and are not animated at all when far away or behind the
  camera.

The levels are set up in `_build_trees()` in `vegetation.gd`, and the scanned models are
loaded by `scripts/world/tree_models.gd`. `assets/trees/README.md` explains how the trees
were made from Poly Haven's files and how to add another one.

To see what a change costs, the gallery prints triangles and draw calls from eight
fixed viewpoints:

```
godot --path . res://scenes/dev_gallery.tscn -- --perf --quality=2
```

## Sound

The world is silent, with two exceptions. The first build synthesised every sound in
code, and those were placeholders; that code is still there (set `SOUND_ENABLED` to
`true` near the top of `scripts/game.gd` to bring it back).

- **The hunter's rifle** plays its own sounds (the lab's, synthesised from
  `gun/data/sounds.json`).
- **The pack's voice**: 26 short sounds in `assets/voice/` (growls, snarls, jaw snaps,
  barks, alarm calls, chirps, trills, chuffs, yelps, a shriek, hisses), played by
  `scripts/pack/pack_voice.gd`. They are made here, not recorded:
  `tools/voice/make_pack_voice.py` builds each one the way a throat does, a train of
  pulses shaped by a few resonances with breath on top, and prints where each sound's
  energy sits. Change a sound's numbers there and run it again (it needs numpy and
  scipy), or replace any file with a recording of the same name. `KINDS` in
  `pack_voice.gd` sets how loud each kind is and how far it carries; `CHATTER_*` in
  `scripts/pack/pack_manager.gd` sets how often the pack talks.

The volume slider in the menu's Settings tab sets how loud both are, and "Pack sounds"
switches the voice off.

## Developer tools

- **Gallery**: open `scenes/dev_gallery.tscn` and press F6. Click to capture the mouse,
  fly with W A S D and Shift.
- **Smoke test**: a scripted 20-second hunt that sprints, leaps, pounces onto a
  Triceratops, fights it and then meets the Tyrannosaurus, and prints a summary.

  ```
  godot --headless --path . --fixed-fps 60 -- --autotest
  ```

  With a window and a folder it also saves screenshots:
  `godot --path . --fixed-fps 6 -- --autotest=C:/tmp/shots`

  Add `--hunter` (on the .NET edition, with the C# built) and it plays the hunter
  instead: walks, puts rounds just past one Gallimimus (it must react), shoots another,
  sends the pack, empties a magazine into the Triceratops and lets the rifle reload,
  then puts rounds into the Tyrannosaurus's head until it staggers. That run checks
  itself: an `AUTOTEST FAILED` line names anything that did not happen.
- **Pack test**: `godot --headless --path . --fixed-fps 60 -- --autotest --pack` stands
  still and stares at the boldest raptor (it must watch back, then growl, and two
  raptors must squabble), sprints and measures how far the raptors swing off your line,
  takes a blow (the pack must close up), tells the pack to hold and walks off, has it
  flank a Triceratops, and kills that (one raptor must come over). It prints who is in
  the pack. Add `--hunter` to do it on foot.
- **The pack's looks**: `--dinos=C:/tmp/pics --view=marks` on the gallery lines up the
  first six pack raptors, as models and as generated animals; `--view=mark --who=1,4`
  takes the named ones close up from each side.
- **The raptor's run**: `--dinos=C:/tmp/pics --view=gait` on the gallery runs one raptor
  on the spot on bare ground and takes eight pictures through the stride (`--from=back`,
  `quarter` or `front` for the other sides, `--speed=11` for another pace, `--turn=2`
  for a turn, `--fov=20` to come closer), and prints the line of the body: how steeply
  the back and the tail rise and how high the hips and head are, and how far the head
  and the hips travel through the stride. With `--measure` it prints those and takes no
  pictures, so it runs with `--headless` in a few seconds.
  `--view=chase --frames=84`, run with `--fixed-fps 24`, films three raptors sprinting
  through the grass from a camera travelling just behind them (`--from=front` from
  ahead, `--from=side` from beside them, `--bare` without the grass).
- **The rifle's light**: `-- --autotest=C:/tmp/shots --hunter --gunlight` (the .NET
  edition, with a window) photographs the rifle in the hunter's hands under each mood
  in turn and quits. It tests nothing; it is for looking.
- **Draw cost**: `--perf` on the gallery, described under
  [What gets drawn](#what-gets-drawn). `--perf=C:/tmp/perf` also saves the eight views.
- **Tree line-up**: `--trees=C:/tmp/trees` on the gallery renders every scanned tree at
  each level of detail from the same viewpoints, with close-ups of a pine, a young fir
  and a patch of saplings. Add `--mood=4` for neutral light. `--bake-cards=C:/tmp/cards`
  re-makes the pictures used for distant trees.
- **Grass and wind**: `--grass=C:/tmp/grass` on the gallery looks out over the field from
  standing height. Add `--frames=36` and run with `--fixed-fps 12` for three seconds of
  the wind, frame by frame. `--at=trees` looks up into the nearest stand of trees
  instead.
- **Mood sheet**: screenshots of every mood from the same spots, for tuning the sky.

  ```
  godot --path . res://scenes/dev_gallery.tscn -- --moods=C:/tmp/moods --quality=2
  ```

  Add `--only=2` to render a single mood (the number is its place in `MOODS`, from 0).

## Not built yet

- Models for the triceratops and gallimimus, first-person claws from the raptor model
  (the snout is; the claws are still generated), and recorded sound (the pack's voice
  is synthesised; the other animals and the world are silent).
- More scanned plants. Poly Haven also has two tree stumps that would go in the same
  way as the firs and pines. It has no tree ferns or cycads, so those stay generated.
- For the hunter: a body and a shadow, friendly fire, more guns, cover for animals to run
  to, sounds for the animals' reactions, and the lab's camera lens.
- Rebinding controls in the menu.
- A goal structure: this is a sandbox hunt with no progression or win state.
- Rain, and a true day/night clock (the moods are fixed looks, not times of day).
- Multiplayer.
