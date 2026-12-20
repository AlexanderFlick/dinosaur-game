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
- Real models instead of generated ones. Poly Haven's firs, pines, young trees and
  saplings are in (see below); he liked those trees. Dinosaur models later.
- Pack behaviour is something he wants to work on but has not specified. Ask what he
  wants before changing it.

## Working rules

- Push straight to `main`. No feature branches. (His instruction: "always push to main".)
- He plays from `C:\code\dinosaur-game` on Windows with Godot 4.7.2 (.NET build) through
  a desktop shortcut that re-imports the project when files change. After every push,
  pull for him when the session can reach his computer; he would rather not do it
  himself. Ask for access to `C:\code\dinosaur-game` and for permission to delete
  there (git needs it, or it stops halfway and leaves lock files), then in the device
  shell run `git -c safe.directory=* pull --ff-only origin main` and check that
  `git status` is clean. If his computer cannot be reached, tell him to run
  `git pull origin main`.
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
   - `--trees=<dir> --mood=4` lines up every scanned tree at each level in neutral
     light, with close-ups (`--view=<name>` for one view).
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
- On a two-sided material Godot turns `NORMAL` round for back faces before `fragment()`
  runs. Foliage that relies on its own smooth normals has to turn it back.
- A static var holding resources is still alive at shutdown; `TreeModels.release()` is
  called from `_exit_tree`.
- The sky shader draws clouds first, then mountains and the volcano in front of them.
- Volumetric fog also covers the sky (`volumetric_fog_sky_affect`); too much hides the
  skyline.

## What the world costs (High preset, average of eight views)

About 1.81M triangles in the main view and 1.28M in the shadow pass, 867 draw calls
(1,222 in the worst view), with every scanned tree and the saplings in. Before any
distance work it was 3.4M and 7.7M with 514 draw calls; with only the firs scanned it
was 1.85M, 1.45M and 880. The map holds about 1,780 trees, of which 1,018 are scanned
(501 firs, 253 pines, 166 young firs, 98 young pines), and 3,200 saplings. Draw calls
are the number to watch now: every chunk of scanned trees is several batches. Frame
rate on a real graphics card has not been measured.

## Scanned trees

All the conifers are Poly Haven scans (CC0): `fir_tree_01`, `pine_tree_01`,
`fir_sapling_medium` and `pine_sapling_medium` as trees with a close-up model, a
middle-distance model and a baked card each (twelve trees: `TREES` in
`scripts/world/tree_models.gd`), and `fir_sapling` and `pine_sapling_small` as
crossed-card saplings. `assets/trees/README.md` has the whole recipe and the reasons
behind it; `tools/trees/` has the scripts. Read that before touching the trees. Things
that cost time the first time:

- Poly Haven's network hosts are `api.polyhaven.com` (catalogue and file lists, for
  example `https://api.polyhaven.com/files/<id>`) and `dl.polyhaven.org` (downloads). A
  session only reaches them if Alex has allowed them in his Claude network settings.
- The tree files already contain lighter versions (objects named `..._LOD1`, `..._LOD2`).
  Start from `LOD2`; even that is 30k to 70k triangles.
- Their UVs are a plain 3D attribute called `UVMap`, not a UV layer. Convert it before
  decimating or exporting.
- Do not collapse-decimate the branches (stray triangles) and do not decimate foliage
  after setting its normals (they are lost).
- Export from Blender with `export_materials='EXPORT'` or the surfaces arrive unnamed.
- After adding assets, import once, run `tools/trees/set_import_options.py assets/trees`
  (VRAM compression and mipmaps for textures, no automatic LODs for models), and import
  again. Commit the `.import` files, written by Godot 4.7 (what Alex runs): 4.6 writes
  them differently, so test 4.6 on a copy of the project, not in the repo.
- The pine's foliage texture also holds cones and bare stems as solid areas right up
  against the needle sprays. Put on plain rectangles, those show as blocks in every
  card's corners; `prep_textures.py` clears them out.
- What fills the transparent part of a foliage texture decides the tree's colour at a
  distance, because the small copies of the texture are mostly that fill. It has to be
  the average needle colour nearby. Check the colour of the baked cards against the
  close-up model, not just the close-up.
- Foliage far away is drawn from those small copies, where thin needles have blurred
  into an even haze; with a cut-out threshold a card then shows as a solid blob or not
  at all. A 960x540 software render exaggerates this next to what Alex sees. Render a
  close-up at 1920x1080 before judging foliage.
- The small saplings have no lighter versions and are individual needles (100k
  triangles and more), so they are baked to cards from the full models in `dev_bake/`
  (git-ignored). A card cannot resolve needles a millimetre wide; up close a sapling is
  soft, and the shader thins it out in the last metre.
- Draw calls: each (tree shape, chunk) pair is a batch of several draws. With the shape
  chosen per tree, and the saplings in 32 m chunks casting shadows, the count was 1,110.
  Choosing the shape per chunk, and putting the saplings in 96 m chunks without shadows,
  brought it to 867. Keep an eye on this when adding kinds.
- Still to bring in from the same set: `tree_stump_01`, `tree_stump_02`. Poly Haven has
  no tree ferns, cycads or araucarias.
- Blender runs headless: `apt install blender python3-numpy`, then
  `blender -b --disable-autoexec file.blend --python script.py -- args`.

## Later

- Dinosaur models. `DinoBody` is the only class that knows what a dinosaur looks like;
  gameplay drives it through `anim_*` values, so it can be replaced by an imported scene
  with an `AnimationTree`. Alex has to obtain the files. Candidates discussed: the free
  "PBR Velociraptor (Animated)" by Ferocious Industries on Fab as a first test, and
  Rifat3D's "Pack of theropods" on Fab for a realistic raptor and Tyrannosaurus.
- Pack behaviour, once Alex says what he wants.
