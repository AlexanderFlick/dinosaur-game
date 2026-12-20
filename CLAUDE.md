# Raptor Pack: notes for Claude

A first-person velociraptor game in Godot 4 (GDScript only). The player leads a pack of
raptors and hunts other dinosaurs. `README.md` describes the game, the controls, the
project layout and where to tune things. Read it first.

## What Alex wants

- "Hyper realistic", really satisfying movement, big jumps, fast running, a pack that
  moves around you like a school of fish, customization.
- Dramatic skylines and lots of mood lighting (done: five moods, see README).
- Grass like Ghost of Tsushima (first pass done; he has not yet said how it feels in
  motion, so ask before reworking it).
- Sound is switched off for now (`SOUND_ENABLED` in `scripts/game.gd`). Leave it off
  until he asks.
- Real models instead of generated ones: Poly Haven trees first (see below), dinosaur
  models later.
- Pack behaviour is something he wants to work on but has not specified. Ask what he
  wants before changing it.

## Working rules

- Push straight to `main`. No feature branches. (His instruction: "always push to main".)
- He plays from `C:\code\dinosaur-game` on Windows with Godot 4.7.2 (.NET build) through
  a desktop shortcut that re-imports the project when files change. After every push,
  tell him to run `git pull origin main`.
- Keep the project working on Godot 4.4 and newer. It has been tested on 4.6.3 and 4.7.2.
- The GitHub repo is public. Only commit assets that are CC0 or made here. Never commit
  bought models or textures while it is public.
- He is not a Godot expert. Explain results in plain words and send screenshots.

## Checking your work

Nothing counts as working until it has been run. In order:

1. `godot --headless --path . --import` (a fresh clone will not run without this).
2. Smoke test: `godot --headless --path . --fixed-fps 60 -- --autotest`. It must print
   `AUTOTEST DONE` with no `SCRIPT ERROR`. The health, `latched` and pack numbers vary
   from run to run because the animals' AI is not seeded; that is not a regression.
3. Look at it. With no graphics card, use software Vulkan (Mesa lavapipe) under Xvfb,
   about 1.4 s a frame on two cores:
   `xvfb-run -a -s '-screen 0 1280x720x24' godot --path . --rendering-driver vulkan --resolution 960x540 res://scenes/dev_gallery.tscn -- --moods=/tmp/moods --quality=2`
   - `--moods=<dir>` saves every mood from five viewpoints (`--only=<n>` for one mood).
   - `--perf` prints triangles and draw calls from eight fixed viewpoints
     (`--perf=<dir>` also saves the views). Use it before and after any change that
     could affect cost.
   - A real first-person playthrough with screenshots:
     `godot --path . --rendering-driver vulkan --resolution 960x540 --fixed-fps 6 -- --autotest=/tmp/shots --quality=2`
4. Read the screenshots yourself before saying a visual change works.

The smoke test writes its save to `user://autotest_profile.json`, never the real one.

## GDScript traps met so far

- `:=` cannot infer a type from a Variant. Type loop variables over untyped arrays:
  `for side: float in [-1.0, 1.0]:`.
- Do not name locals `name` or `ready`.
- A global shader uniform must be declared in `project.godot` under `[shader_globals]`
  (`eye_glow`, `wind_gust`) before `RenderingServer.global_shader_parameter_set`.
- `pow()` of a slightly negative number gives NaN pixels (bright blobs). Clamp first.
- The sky shader draws clouds first, then mountains and the volcano in front of them.
- Volumetric fog also covers the sky (`volumetric_fog_sky_affect`); too much hides the
  skyline.

## What the world costs (High preset, average of eight views)

About 1.8M triangles in the main view and 1.7M in the shadow pass, 660 draw calls.
Before the distance work it was 3.4M and 7.7M. The map holds about 1,780 trees.
Frame rate on a real graphics card has not been measured.

## Next job: Poly Haven trees

Alex chose Poly Haven's scanned trees (CC0) and likes how they look. They could not be
downloaded from the earlier session because its network was restricted.

- Catalogue: `https://api.polyhaven.com/assets?type=models&categories=trees`.
  Files for one asset: `https://api.polyhaven.com/files/<id>` (downloads come from
  `dl.polyhaven.org`). The "Pine Forest" collection is the useful one:
  `fir_tree_01` (7.9M triangles; the .blend is 219 MB, the glTF .bin 478 MB),
  `pine_tree_01` (17.4M), `fir_sapling` (433k), `fir_sapling_medium` (2.3M),
  `pine_sapling_small` (398k), `pine_sapling_medium` (9.8M), `tree_stump_01`, `tree_stump_02`.
- There are no tree ferns, cycads or araucarias on Poly Haven. Those stay generated.
- They are far too heavy to use as they are: one fir has about four times the triangles
  of every tree on the map today. Each needs three versions:
  1. close up: a reduced model, roughly 10k to 15k triangles;
  2. middle distance: roughly 1k to 2k;
  3. far: a flat card baked from the model (not built yet; needs a small card shader that
     turns to face the camera, takes the scene's light and casts a shadow).
- The assets are marked "LODs" and "Geometry Nodes" on the site, so the .blend may
  already contain lighter versions or a detail setting. Check that before decimating:
  needles are real geometry, and plain decimation ruins them.
- Blender runs headless for this (`apt install blender python3-numpy`, then
  `blender -b --python script.py`; glTF export works). Open downloaded files with
  auto-run scripts off.
- Commit only the reduced models and textures of 2K or smaller. Keep the originals out
  of the repo.
- Where they plug in: `_build_trees()` in `scripts/world/vegetation.gd`. Each species has
  `levels` (meshes, nearest first) and `ends` (distances where a chunk steps down).
  `_add_batch()` makes one batch shown between two distances and cross-fades. Today
  there are two levels; scanned trees need three, so extend the loop that builds the
  far batches. Trunk collision and AI avoidance come from `_add_cylinder()` and
  `_add_obstacle()`, which only need a trunk radius.
- Imported foliage needs wind. Reuse the `wind_gust` global and the approach in
  `shaders/foliage_common.gdshaderinc`.
- Measure with `--perf` before and after, and render the moods to check the trees in
  every light.

## Later

- Dinosaur models. `DinoBody` is the only class that knows what a dinosaur looks like;
  gameplay drives it through `anim_*` values, so it can be replaced by an imported scene
  with an `AnimationTree`. Alex has to obtain the files. Candidates discussed: the free
  "PBR Velociraptor (Animated)" by Ferocious Industries on Fab as a first test, and
  Rifat3D's "Pack of theropods" on Fab for a realistic raptor and Tyrannosaurus.
- Pack behaviour, once Alex says what he wants.
