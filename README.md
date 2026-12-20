# Raptor Pack

A first-person velociraptor game for Godot 4. You run, leap and pounce as a raptor at the
head of a pack that flows around you like a shoal, and hunt other dinosaurs together.

Almost everything is generated in code: terrain, sky, grass, ferns, dinosaurs and their
animation. The conifers are the exception: the firs, the pines and their saplings are
scanned trees from Poly Haven, cut down for the game (see
[Realism and assets](#realism-and-assets)). Sound is switched off
for now (see [Sound](#sound)).

## Running it

1. Install Godot **4.4 or newer** (the standard or the .NET build). Tested on 4.6.3 and 4.7.2.
2. Open `project.godot` in Godot and press **F5**.

The game opens on the customization screen. Press **Hunt** to start.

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
| Send the pack at what you look at | F | X |
| Change the mood (sky and light) | M | |
| Customize / pause | Tab or Esc | Back / Start |
| Fullscreen | F11 | |
| Show or hide the control hints | H | |

Pounce onto a big animal to cling to its flank and bite; leap clear with jump before it
shakes you off.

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
  speed but surge, drop back and swap sides, jump low rocks, cycads and carcasses in
  their way, and only some follow your leaps. When you stand still they go to their own
  spots and look about, sniff, wander, sit or lie down, play-chase and call. They notice
  prey unasked (one creeps forward and points) and bunch up to watch a Tyrannosaurus.
  They run prey down and cut it off, and take turns leaping onto big game while the
  rest circle out of reach.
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
- **Grass**: long blades in clumps, after the fields in Ghost of Tsushima. The whole
  field leans downwind, gusts cross it as moving bands of flattened, lighter grass,
  patches grow taller or drier than others, and it parts around the player. Storm light
  lays it almost flat.
- **Detail by distance**: nothing is drawn in full unless it is near the player and in
  view. See [What gets drawn](#what-gets-drawn).
- **Sky and mood lighting**: five moods (Golden hour, Ember dusk, Moonlit, Misty dawn,
  Storm light). Each sets the sun or moon, a painted sky with two cloud layers, far
  ranges and a smoking volcano, fog and light shafts, a colour grade, wind strength,
  drifting motes (dust, embers or fireflies) and, at night, eyes that shine. The sky
  drifts from one mood to the next every few minutes; press **M** to jump to the next
  one, or pick one to hold under Settings, "Sky and light". Storm light has lightning.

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
  player/                   first-person controller and the visible snout and claws
  pack/                     pack members and the pack manager
  enemies/                  wildlife AI and spawning
  fx/                       particles and synthesised audio (audio is switched off)
  ui/                       HUD and the menu / customization screen
  dev/                      gallery and the scripted smoke test
shaders/                    sky, terrain, ground cover, fronds, trees, skin, feathers, water
assets/trees/               the scanned firs and pines: models, textures, and how they were made
tools/trees/                scripts that cut Poly Haven's trees down (Blender and Python)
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
  is what they do when you stand still, `_hunt()` is the attack.
- **Jumping obstacles**: the `HOP_*` constants at the top of `scripts/dino/dino_agent.gd`
  (how tall a thing a raptor will jump, how fast it must be going, how keen each one is).
- **Population**: `POPULATION` in `scripts/enemies/wildlife.gd`.
- **Grass**: the grass block in `_build_ground_cover()` in `scripts/world/vegetation.gd`
  (density, reach, `flow` for how far it lies over, colours) and `GRASS_HEIGHT` at the
  top of that file. Blade shape is in `_make_grass_levels()`.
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

Sound is switched off. The first build synthesised every sound in code, and those were
placeholders. The code is still there: set `SOUND_ENABLED` to `true` near the top of
`scripts/game.gd` to bring it back, along with the volume slider in the menu.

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
- **Draw cost**: `--perf` on the gallery, described under
  [What gets drawn](#what-gets-drawn). `--perf=C:/tmp/perf` also saves the eight views.
- **Tree line-up**: `--trees=C:/tmp/trees` on the gallery renders every scanned tree at
  each level of detail from the same viewpoints, with close-ups of a pine, a young fir
  and a patch of saplings. Add `--mood=4` for neutral light. `--bake-cards=C:/tmp/cards`
  re-makes the pictures used for distant trees.
- **Mood sheet**: screenshots of every mood from the same spots, for tuning the sky.

  ```
  godot --path . res://scenes/dev_gallery.tscn -- --moods=C:/tmp/moods --quality=2
  ```

  Add `--only=2` to render a single mood (the number is its place in `MOODS`, from 0).

## Not built yet

- Models for the triceratops and gallimimus, first-person claws from the raptor model
  (the snout is; the claws are still generated), and recorded sound.
- More scanned plants. Poly Haven also has two tree stumps that would go in the same
  way as the firs and pines. It has no tree ferns or cycads, so those stay generated.
- Rebinding controls in the menu.
- A goal structure: this is a sandbox hunt with no progression or win state.
- Rain, and a true day/night clock (the moods are fixed looks, not times of day).
- Multiplayer.
