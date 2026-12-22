# Raptor Pack: notes for Claude

A first-person velociraptor game in Godot 4. The player leads a pack of raptors and hunts
other dinosaurs, as a raptor or as "the hunter", a person on foot with a rifle. The game
is GDScript; the hunter's rifle is C#, brought over from Alex's FPS Study lab (`gun/`). `README.md` describes the game, the controls, the
project layout and where to tune things. Read it first.

## What Alex wants

- "Hyper realistic", really satisfying movement, big jumps, fast running, a pack that
  moves around you like a school of fish, customization.
- Dramatic skylines and lots of mood lighting (done: five moods, see README).
- Grass like Ghost of Tsushima. His verdict on the first pass (21 Dec 2026): "I want
  the grass to look more realistic. That means thicket and also more motion with the
  wind" (read as thicker), and "When you're done, send me a screenshot and we can
  iterate". Second pass done and sent as a before-and-after picture and a clip: more
  and broader blades with short ones filling each clump's foot, dark ground under the
  grass, and waves, quiver and sway in the wind (README "Grass"). For grass he wants
  pictures: send one with each change (`--grass=<dir>` on the gallery, a minute).
  Then: "I think a little bit taller on the grass" (`GRASS_HEIGHT` 0.7 to 0.82) "And
  I want the wind to impact the trees too": done, sent as a picture and two clips
  (`--grass=<dir> --at=trees --frames=48` with `--fixed-fps 12`). One wind for
  everything now, `shaders/wind_field.gdshaderinc`: every material that includes it
  must be given `wind_tex` (`TreeModels.wind_texture()`), or it reads as a gust that
  never lets up. Trees are stilled when `wind_gust` is 0, which is how the card bake
  keeps them upright. His verdict on the first tree wind: "It looks a little weird,
  like trees are bending like they're grass stalks. that's not how trees would
  behave". It leaned the whole trunk over with each gust, up to a metre at the top,
  as the grass does. Now the trunk is stiff (`trunk_bend`: the top of a 20 m tree
  sways under 20 cm, nothing leans with the gust) and the wind is in the boughs and
  foliage (`tree_sway`). Do not put a gust-following lean back on anything woody,
  saplings included. Checked by tracking the trunk's pixels through a clip (they do
  not move) and sent as a clip; ask whether the boughs now move enough.
- Sound is switched off for now (`SOUND_ENABLED` in `scripts/game.gd`). Leave it off
  until he asks. Two things are heard: the hunter's rifle (asked 21 Dec 2026, he chose
  "Gun sounds only") and, since he said yes to "sound for the pack only", the raptor
  pack's own voice (see "The pack"). The other animals and the world stay silent.
- Real models instead of generated ones. Poly Haven's firs, pines, young trees and
  saplings are in (see below); he liked those trees. He bought a dinosaur pack: the
  raptor and T. rex from it are in (see "Dinosaur models").
- A pack that feels alive: "right now, the pack does exactly what you are doing. I want
  them to have different behaviors", and raptors that "jump over something if its in
  their way while we're running". First pass done (see "The pack"); he has not yet said
  how it feels.
- First person that feels fast. First pass done (see "Sense of speed").
- The rifle from his FPS Study lab, and himself on foot with the raptor pack: "Could we
  tie this into the FPS-study, bring over that gun and have me run around with a
  velociraptor pack? That could be hella fun". Done (see "The hunter"). He added "I also
  liked the enemies behaviors in that game, too": the lab's reactions to being shot at
  are on the wild animals. He has not yet said how either feels.

## Working rules

- Push straight to `main`. No feature branches. (His instruction: "always push to main".)
- He plays from `C:\code\dinosaur-game` on Windows with Godot 4.7.2 (.NET build) through
  a desktop shortcut that re-imports the project when files change. After every push,
  pull for him when the session can reach his computer; he would rather not do it
  himself. Ask for access to `C:\code\dinosaur-game` and for permission to delete
  there (git needs it, or it stops halfway and leaves lock files), then in the device
  shell run `git -c safe.directory=* pull --ff-only origin main` and check that
  `git status` is clean. If his computer cannot be reached, tell him to run
  `git pull origin main`. Ask for the delete permission again in every session, before
  the pull: it does not carry over when a session is continued. A pull without it
  writes the new files, fails on the first changed one and leaves `.git/index.lock`;
  to recover, get the permission, remove the lock, delete the untracked files that
  match the incoming commit (compare `git hash-object` with `origin/main:<path>`),
  and pull again.
- Test on Godot 4.7.2, the version he runs (the .NET edition: the hunter needs it). Testing on older versions was dropped to
  save time (agreed 20 Dec 2026; it last passed on 4.6.3 at commit `fc9e02f`).
- The GitHub repo is public. Only commit assets that are CC0 or made here. Never commit
  bought models or textures while it is public. One exception, his call (21 Dec 2026,
  asked "which do you want?" for the gun, he chose "Publish the gun": its code, the
  rifle model and the arms with their credit): the hunter's arms are CC BY 4.0, kept
  with their `SOURCE.md` and credited in the menu's Controls tab and the README. Any
  other CC BY asset needs his say-so and the same three things.
- `AlexanderFlick/FPS-Study` is private. What he agreed to publish from it here is the
  gun, and then (asked "Want me to bring the lab's enemy reaction code into the public
  dinosaur-game repo?", he said "yes, do that") the rules for how enemies react to being
  shot at. Ask before bringing anything else of it into this repo, and never copy
  anything from here into it (its own rule 6).
- He is not a Godot expert. Explain results in plain words.
- **He is the visual check** (his words: "let me be the visual check from here on
  out"). He plays on a real graphics card and says what looks off. So: run the smoke
  test, push, pull for him, and tell him what to look at. Do not send screenshots
  unless he asks, and do not run the render suites below as a matter of course.
- Work in small drops he can play, and update the docs once per feature, not per push.

## Checking your work

Before every push, in order:

1. `godot --headless --path . --import` (a fresh clone will not run without this).
2. Smoke test: `godot --headless --path . --fixed-fps 60 -- --autotest`. It must print
   `AUTOTEST DONE` with no `SCRIPT ERROR`. The health, `latched` and pack numbers vary
   from run to run because the animals' AI is not seeded; that is not a regression.
   After touching the dinosaurs or the pack, run it twice: as above, and with
   `--no-models` added after `--autotest` (the generated animals, which is what the
   public repo gives everyone else).

3. After touching `gun/`, `hunter_player.gd`, the HUD, the menu, `main.gd` or how
   animals take damage: build the C# (`dotnet build RaptorPack.csproj`) and run the
   hunter's smoke test on the .NET edition of Godot 4.7.2, with and without
   `--no-models`: `godot --headless --path . --fixed-fps 60 -- --autotest --hunter`.
   It must print `AUTOTEST DONE` with no `SCRIPT ERROR`, no `AUTOTEST FAILED` and no
   C# exception. Also run step 2 on the .NET edition once (it is what he plays on).
   A warning at the very end that a dozen ObjectDB instances leaked is the rifle's
   sounds still playing when the run quits (`--verbose` lists them as
   `AudioStreamPlaybackWAV`); it comes and goes and is not a fault.
   The plain edition must still pass step 2: it is what the public repo gives anyone
   without .NET, and there the hunter is simply not offered.

That is all, by default: Alex does the looking (see Working rules). The tools below are
for when a change cannot be made at all without seeing it (fitting a new model, baking
a texture). Take one or two targeted pictures, not the full sheets. With no graphics
card, pictures come from software Vulkan (Mesa lavapipe) under Xvfb at about 1.4 s a
frame, which is why the full sheets cost 3 to 8 minutes each:
`xvfb-run -a -s '-screen 0 1280x720x24' godot --path . --rendering-driver vulkan --resolution 960x540 res://scenes/dev_gallery.tscn -- <option> --quality=2`

- `--dinos=<dir>` photographs each bought dinosaur model in every state
  (`--view=<pose>` for one, `--view=attacks` for every attack clip, `--view=size` for
  the model beside the generated animal, `--view=eyes` for the first-person fit). `--mood=0` is the best light for it.
- `--trees=<dir> --mood=4` lines up every scanned tree at each level in neutral light,
  with close-ups (`--view=<name>` for one view).
- `--perf` prints triangles and draw calls from eight fixed viewpoints
  (`--perf=<dir>` also saves the views). This one is cheap and worth running before and
  after any change that could affect cost.
- `--moods=<dir>` saves every mood from five viewpoints (`--only=<n>` for one mood).
- A real first-person playthrough with screenshots:
  `godot --path . --rendering-driver vulkan --resolution 960x540 --fixed-fps 6 -- --autotest=/tmp/shots --quality=2`

The smoke test writes its save to `user://autotest_profile.json`, never the real one.

## The hunter

`scripts/player/hunter_player.gd` (extends `RaptorPlayer`, so the pack, wildlife and HUD
need no changes) carries the rifle in `gun/`. `gun/README.md` says what came from the
lab (commit `4f3e4f6`), what stayed there and which files were changed; README "The
hunter" says how it plays and where to tune it. Read both before touching it.

- The gun's nodes reach each other through `Main.I` (`gun/src/Boot/Main.cs`), as in the
  lab; here that class is the host between them and the game. GDScript calls its public
  methods by their C# names (`gun.SetBody(...)`); it calls `gun_ray`, `gun_hit`,
  `gun_splash`, `gun_fired` and `gun_toast` on the hunter. The aim belongs to the gun
  (the mouse turns it there, with recoil); the hunter reads it back every frame, so set
  it with `HunterPlayer.aim_at()`, not `look_yaw`.
- `HunterPlayer.available()` is false on the plain edition and when the C# is not built,
  and `main.gd` then makes a raptor and says why. Keep every use of the gun behind it.
- Building here: a session cannot reach nuget.org. The .NET edition's download holds the
  three packages the project needs (`GodotSharp/Tools/nupkgs`); point a `NuGet.Config`
  with only that folder as a source at the build (`dotnet build --configfile`). The
  .NET edition is `Godot_v4.7.2-stable_mono_linux_x86_64.zip` from the
  `godotengine/godot-builds` releases on GitHub, and needs `DOTNET_ROOT` set.
- His desktop launcher (`tools/launcher/Raptor Pack.cmd`, a copy of what is on his
  Desktop) runs `tools/build_gun.ps1` before it starts the game. PowerShell cannot be
  run in a session, so both were written without being run; they then worked on his PC
  the first time (21 Dec 2026: `.godot\mono\temp\bin\Debug\RaptorPack.dll` appeared
  when he next started the game, which is how to tell from the device shell). The step
  is wrapped so that nothing in it can stop the game starting. Keep launcher changes
  that small, and check for that file's date after he has played.
- Pictures with the rifle in view are very slow on the software renderer (its own
  viewport with 4x MSAA and occlusion): the 18-second hunter run took over seven
  minutes for four pictures. Take only the picture that is needed.
- Hit shapes (`DinoAgent.shot_test`) are the body plan in its standing pose plus the
  head where the skeleton has it. Nobody has checked them against the bought models in
  motion: ask Alex whether shots that look like hits count, on legs and tails above all.
- Reactions: `gun/src/Enemies/Animals.cs` gives each wild animal one of the lab's
  brains, held still (`Passive` and `Hold`), with its species' block of
  `gun/data/animals.json`, and calls `WildDino.react_set` when the brain's mode
  changes; "reactions to gunfire" in `wild_dino.gd` carries it out. A leap aside is a
  held sideways `knock`, not steering: animals here slow down to turn and cannot
  strafe. Prey that react hand over to the game's own herd flight. A reaction of
  "cover" becomes a duck (the world has no cover to offer a brain).
- The Triceratops's `suppressed` and `startled` are "none" on purpose. With "flinch"
  there, steady fire (hits or misses) held it flinching in place for good, because the
  lab's same-reaction cooldown only stops a repeat while the reaction is still running.
- While he is the hunter every animal moves at `HunterPlayer.ANIMAL_PACE` (0.7) of its
  species' speed, through `Game.animal_pace` in `DinoAgent.move_step`. His words: "The
  speed makes sense right now for the raptor but if we switch to a person with a gun,
  we are going to have to reconsider that speed." Raptor mode is untouched.
- He said of the raptor model: "I hope that makes the raptor animation a little bit
  smoother. It was a little rough at full speed in the game". At 16 m/s the run clip
  plays at over three times its natural speed; at the hunter's pace about twice. Ask
  whether it looks smoother there. The same easing is now in raptor mode too, as part
  of the sprint (see "Dinosaur models"): the legs turn slower than the ground speed
  asks and the strides are longer, so the feet slide a little, mostly hidden in the
  grass. Raptor mode's speed, which he said makes sense, was not changed.
- The gun's light (21 Dec 2026): "can you have my gun's lighting match that of the
  scenes?" The gun is drawn in a viewport of its own with its own environment, and
  followed only the world's sun: its sky, ambient light and tone curve were the lab's
  fixed daylight, so the rifle and arms were the same grey and tan in every mood. Now
  `GunView.Air()` follows the world's environment every frame (`HunterPlayer.set_air`
  hands over `Atmosphere.env` and its sun): the gun's environment uses the world's own
  `Sky` resource, and copies its ambient light, exposure, tone mapper and colour grade;
  the fill takes the shade's colour and falls off with the sun. Not copied: glow, fog.
  - Sharing the sky between two views only works because the gun's sun is the same as
    the world's in everything the sky shader sees (direction, colour, energy, angular
    size) and the fill is `LightOnly`: the engine redoes a sky's reflections when the
    directional lights it is drawn with differ from the last view's. Do not give the
    gun's view another sky-affecting light. This was reasoned from the engine's
    source, not measured; if the frame rate falls as the hunter, look here first.
  - A first version gave the gun a plain two-colour sky in the mood's colours: its
    lit-from-below ground made the gun brighter than anything beside it.
  - The honest result is a dark rifle in the dim moods (Ember dusk, Storm light): a
    black gun in dim light. He has seen a before-and-after picture, not played it.
    If he wants it easier to read, `view.look.fill` in `weapons.json` is the knob.
  - `--autotest=<dir> --hunter --gunlight` takes one picture per mood (four minutes).
- Not done, and not to be started unasked: a body and shadow for the hunter; friendly
  fire; cover for animals; sounds for the reactions (the animals are silent); the
  lab's camera lens; more guns.
- His reload recording (Pixabay's licence: it may not be shared) is on his PC only, in
  `C:\code\dinosaur-game\gun\sounds\local\`, copied from the lab's
  `C:\code\FPS-Study\godot\sounds\local\`. The folder is git-ignored; never commit it.
  In a session the reload plays its made stand-ins and the log says so.
- Nobody has played it. Judged from four stills and the scripted run: how it feels to
  move and shoot, whether the rifle's numbers suit animals this big (a Tyrannosaurus
  takes over a hundred rounds), the pack around someone this slow, and every number in
  `animals.json` (written from the lab's three enemies, never felt). The log's last
  `[Study] Session` line after a hunt has what happened: ask him for it, or read
  Godot's log, before retuning.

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

About 2.07M triangles in the main view and 1.28M in the shadow pass, 867 draw calls
(1,222 in the worst view), with every scanned tree and the saplings in. (1.81M before
the grass was thickened on 21 Dec 2026. Its first version cost 2.42M: a third of that
was the short blades drawn out to 43 m, where the grass in front hides them, so they
are now only in the cells round the player.) Before any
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

## Dinosaur models

Alex bought Rifat3D's "Pack of theropods" (CGTrader): Tyrannosaurus, Velociraptor,
Carnotaurus, Giganotosaurus, Allosaurus, each with four detail levels, 2K textures and
105 animations. **It is paid: nothing from it may be committed while the repo is
public.** The converted files live in `local_models/` (git-ignored) in the workspace and
in `C:\code\dinosaur-game\local_models\` on his PC; README "Dinosaur models" has the
recipe and `tools/dinos/` the scripts. The raptor and the T. rex are in.

- The pack is `pack-of-theropods.zip` (460 MB) in his Downloads folder, holding one
  inner zip. That is over the 400 MB staging limit: in the device shell, copy the
  inner zip to `$HOME/work`, zip up just the `<Dino>/Unreal/` files needed (about
  33 MB per animal without the `.blend1` backups and the `.psd`) into a temporary
  folder inside the game folder with a `.gdignore` in it, stage that, then delete it.
- Send converted models back with `device_commit_files` from `/mnt/user-data/outputs/`,
  `.import` files included. Pull the code first so that `.gitignore` covers the folder.
- Each animal's `Unreal/Anim.blend` has the skeleton, the full mesh and every action.
  The lighter levels are separate `.fbx` files in centimetres, each with its own copy
  of the skeleton; `export_dino.py` re-attaches them to the main one.
- The Unreal folder's normal maps have green the other way up from Godot's (checked
  against the pack's Unity and Sketchfab copies); `prep_dino_textures.py` flips it.
- The models are real size (the raptor is 1.4 m long), far smaller than the game's
  film-sized raptor, so they are scaled by hip height: about 2.5 times for the raptor,
  0.68 for the T. rex. The clips' own travelling speeds (from the pack's root-motion
  twins, in `<id>.json`) scale with them: the raptor's run clip covers 5 m/s at game
  size, so at the game's 16 m/s it plays three times as fast. That is the same leg
  cadence the generated raptor had.
- The jaw bone (`Mouth`) starts at the back of the skull, not at the jaw's hinge, and
  the clips open the jaw by moving it as well as turning it. Turning it by hand swings
  the whole lower jaw off the head (Alex saw this at once; in stills it passed for an
  open mouth). `_find_jaw_open()` takes the open pose from the roar clip instead.
- Bones posed by hand get their rotation only (`_turn_bone`). Godot's importer drops
  tracks that never leave the rest pose, so a place or size written by hand to such a
  bone is never put back by the next clip.
- `attack_5` twists to the side; the others bite forwards. Eating is two clips: head
  down for a mouthful (`eat_start`), head up to swallow (`eat`).
- First person uses the model too (he asked: "can we use the model for the camera
  fov?"): `RaptorPlayer.fp_model` is a second raptor hung from the camera by its eyes
  with `DinoBody.lock_head_to`, so the snout in view is the model's. The skull is a
  wedge, tall at the back: with the jaw line level its top slopes 20 degrees down and
  out of sight, so `FP_SNOUT_DROP` tips the head up until the top runs along the line
  of sight, and `FP_EYE` sits above and ahead of the real eyes. Fit it with
  `--dinos=<dir> --view=eyes` (side view with the camera marked, plus the camera's own
  view), which takes half a minute, not with playthroughs. The generated arms stay for
  clawing and the pounce reach and are hidden otherwise. He has not yet said how the
  snout looks or whether it gets in the way.
- "the first thing I see is that every animals steps are in sync. It distracts from the
  game." (21 Dec 2026.) Every model started its walk, trot or run clip from the first
  frame, so a pack that set off together stayed in step. Each body now starts from a
  point of its own in the stride (`phase`, random whenever it sets off from standing),
  starts its idle clip at a random point too, and runs its clips a few per cent fast
  or slow (`_cadence`). The generated bodies always had a random `phase`. He has not
  yet said whether it is fixed: ask.
- The sprint (21 Dec 2026). He asked: "Can you make the dinosaurs run like the
  velociraptors in the Jurassic World with Blue? I loved how they looked when they
  ran", and of a film clip seen from behind: "I like the way the backside of the
  raptors looks". YouTube cannot be opened from a session (his Chrome's site
  permissions block it for Claude, and stayed blocked after he changed them: do not
  try it another way), so he sent a screen recording. What it shows, from behind: the
  tail carried high in a curve and whipping from side to side, the rump bobbing, the
  legs close under the body with the feet flicking up behind; from the side, the head
  low, forward and steady. That recording is reference only: nothing from it goes in
  the repo or back to him, and nothing here copies the film's animals or their names.
  Built from it for the raptor model (README "Dinosaur models", `SPRINTERS`): slower
  legs with longer strides (`STRIDE_EASE`: this is the smoother full-speed run he
  hoped for, and raptor mode's speed is untouched), the foot kicked up, the bound,
  the hips' twist and rock, the low body and steady head, the lean, and the tail.
  - Everything keeps time with the feet because it is read off the run clip:
    `_measure_gait()` steps through the clip once per species (it needs the body in
    the tree) and keeps the stride as two waves, and the tail plays those back later
    and later towards the tip. A first try passed the swing from joint to joint
    through a smoothing step each: by the fourth joint nothing was left of it.
  - The tail's bones hang from `Base`, not from the pelvis (`Spine`), so they do not
    turn with the hips: the tail's own numbers are all it gets. It points backwards,
    so `_turn_bone` with a negative pitch is what raises it.
  - The clip's own hip bounce is a centimetre at the model's size. `BOUND` triples
    the rise and adds little to the fall, when a foot is down.
  - His verdict on the first clip, with a still of the film's raptor side on and a
    second recording from the front: "I feel like the spine isn't quite right from
    the jurassic park clip. the hips are higher and the tail is almost carrying that
    line that the hips create." The first version ran low (a sprint crouch on top of
    the clip's own, hips 0.61 m against 0.76 m at a walk), with a level back and the
    tail kinked up 25 degrees from the rump. Now the legs are straighter
    (`SPRINT_TALL`, hips 0.73 m), the body tips forward over the hips (`SPRINT_TIP`:
    the pelvis is tipped and the thighs turned back by as much) and the tail's root
    is raised into the same line (`TAIL_CARRY`), with only a curl towards its tip.
    Measured: the back rises 15 degrees from shoulders to hips, the tail 18 degrees
    from there and 28 at its end (since eased: see his next verdict). Do not bring
    the sprint crouch or a kinked-up tail back. The line eases in and out (`SPRINT_EASE`), because a leap or a bite ends
    the sprint at once; what keeps time with the run clip (strides, bound, the hips'
    sway, the tail's swing) still stops with the clip. Sent as a before-and-after
    picture and a clip from the side, the front and behind.
  - His verdict on that, with a studio picture of a film-style raptor in mid-stride,
    side on: "I want them to look more like this. I would say they're more bird-like
    in how the torso behaves". The picture: trunk close to level (the back rises
    about 7 degrees to the hips), the neck rising in an S to a level head carried
    above the back, the tail straight on from the hips and rising about 12 degrees,
    long legs with one foot tucked up under the body. The second version had tipped
    the body 15 degrees nose-down with the head near the ground: too far. Now
    `SPRINT_TIP` is small (the back rises 5 degrees), the neck is raised (`NECK_UP`)
    and the head is then held level whatever the body does (`SNOUT_LEVEL`, through
    `DinoBody.snout_pitch()`), the tail rises 9 degrees and 17 at its end, the legs
    are straighter still (`SPRINT_TALL` 0.7) and the trunk is steadier (`HIP_TWIST`,
    `HIP_ROCK` and `BOUND` turned down). Head 0.82 m against hips 0.72 m. The picture
    is reference only, like the recordings. The model's head is bigger and its neck
    and legs shorter than that animal's; posing cannot change that.
  - Then: "can the body move but the head stay the same position? kinda gyroscopic
    in a way? In the movie, it allowed the velociraptors to be a little expressive in
    a way." Built for the raptor model at every travelling pace (`_hold_head`): the
    head's place and attitude follow where the body carries them only slowly
    (`HEAD_FOLLOW`), the neck's two joints are turned to put the head there, roll is
    taken out altogether, and the look (a glance, a turn of the head) is put on after,
    so it is not smoothed. It lets go for a leap, a pounce, any one-shot clip and
    standing still. Measured at a sprint: the hips travel 18 cm up and down, the head
    under 2 cm; at a walk 10 cm and 3 cm. The body's bounce and sway went back up to
    what they were before the bird-like pass (`BOUND` 2, `HIP_TWIST` 0.1, `HIP_ROCK`
    0.085), since the head no longer goes with them.
    - The neck is 29 cm long at game size and could take up only half the bounce on
      its own, so the trunk seesaws over the hips to keep the shoulders where they
      were (`_hold_shoulders`): the rump bobs, the chest does not.
    - The hips' twist used to be turned back along the chest, which swung the whole
      trunk and carried the head 20 cm from side to side. It is turned back at the
      waist (`Spine_1`) now.
    - Not built: anything the head does of its own accord (cocking it, a look held
      on the player while the body turns). Offered to him as the next step.
  - The jaw: the model's rest pose has the mouth open (the roar is nearly the rest
    pose); shut is about 13 degrees from rest, which is where walk, trot and idle
    hold it, and the run clip opens it 4 degrees at most. The teeth show even when
    it is shut. Blending the jaw "towards rest" to close it opens it.
  - `--view=gait --measure` (headless, two seconds) prints the line: back, tail,
    hips, head, neck and snout. Use it to set the line before taking any picture; a
    walk reads back -13, tail 5 and 12, neck 40, snout 10.
  - Judge it with `--view=gait` (stills, a minute) and `--view=chase` (a clip from a
    camera travelling with three raptors: behind, `--from=front`, or `--from=side
    --bare`; three minutes for 60 frames). Seen from close behind, an animal a few
    metres off the camera's line looks side-on; that is the lens, not a fault. The
    grass is taller than a sprinting raptor's head, so the line only shows side on
    with `--bare`. First tail was a stick wagging 45 degrees each way; it was calmed
    before he saw it. Ask how the line, the tail and the bound read in play, and
    whether the T. rex should get a heavier version of the same.
- Not done yet: the other three theropods (could be new enemies); first-person claws
  from the model (still generated, coloured to match); the customiser's pattern and
  plumage on a model (ignored; pack raptors do get their own marking, see "The pack");
  the exported but unused clips
  (`swim`, `sit`, `lie`, `run_left`, `run_right`, with roaring-on-the-move still in the
  pack). The triceratops and gallimimus have no model: the pack is theropods only.
- Nobody has watched the models move. Everything was judged from stills: gait speeds,
  the blend between clips, the timing of attacks, the crouch and feet on slopes are the
  things to ask Alex about.

## The pack

Built by two Opus subagents he asked for, one per half, with separate files so that they
could work at once: personalities and idle life in `scripts/pack/` and `dino_body.gd`,
jumping in `dino_agent.gd` and `vegetation.gd`. The README says what the raptors do and
where the tuning tables are.

- Roles (shadow, flanker, scout, straggler, restless) and traits are seeded from a
  raptor's place in the pack. Idle life starts after the player has stood still 0.8 s.
- Resting uses the models' `sit_*` and `lie_*` clips through `DinoBody.anim_rest`; the
  generated body rests as a deeper crouch. `act("sniff")` is the `eat_start` clip and
  `act("call")` is `roar_2`.
- Obstacles now carry a top height (`Vegetation.obstacle_tops`; trees and tree ferns are
  infinitely tall). A raptor hops only at 10 m/s or more, only things up to 1.6 m above
  its take-off, and only with a clear, dry, reasonably level landing. In the agent's
  probe that was 29 of 100 low rocks (most rocks sit on broken ground) with none clipped.
- The smoke test hardly touches any of this: the player is never still in it, and it
  rarely runs a raptor at a rock (`AUTOTEST hops=` is usually 0). Both agents proved
  their half with temporary probe scenes, which were deleted. The pack test does
  cover standing and running: after touching `scripts/pack/`, run
  `-- --autotest --pack` (and once with `--hunter` on the .NET edition). It stares at
  the boldest raptor, then sprints, and fails if none watched, none growled, none
  glanced, or the pack ran straight.
- His first verdict (21 Dec 2026, after playing as the hunter): "The pack behavior felt
  okay. Definitely needs more work." Asked what, he said: "I think their behaviors
  while I'm running and then stopped. I want them to almost veer while they run. And
  then I want them to be cognizant of me while stopped. Like look and growl at me",
  and "I'm open to other ideas about how to make the raptor pack feel more alive".
  Built from that, and not yet seen by him: veering (each raptor's slot swings a fixed
  angle off the player's line, `VEER_*`, with a feed-forward push so the body really
  turns; a ripple down the pack; peeling away and back, `PEEL_*`) and minding the
  player (glances on the run, `GLANCE_*`; looking at him when idle, `MIND_PLAYER`;
  `Act.WATCH` when he looks at one, `STARE_*`; `Act.GROWL` from the bold ones,
  unprompted or after a long stare or an aimed rifle, `GROWL_*`). The growl is a pose
  (head low, jaws parted and shivering), and since the voice went in, a sound. Ask how the
  swing reads at a sprint (about 20 degrees each side in the test) before turning it
  up or down.
- He then said of five further ideas (sound for the pack only; reacting to what he
  does; pack politics; individuals with markings and names; orders): "I love those
  ideas. please implement them". Built in three drops; he has seen none of it yet.
  - Orders (`PackManager.order_attack`, `order_flank`, `order_hold`, `recall`; keys F,
    G, X, Q in `RaptorPlayer._pack_orders`). A flank is `PackMember._flank`: stations
    fan out either side of the point beyond the animal from the player, on a ring.
    For big game the ring is `FLANK_STANDOFF` (18 m) outside the body: a Triceratops
    squares up to anything within 26 m and charges anything within 15 m, and at 15 m
    out the flankers were charged again and again. The flank ends (`order_attack`)
    when he strikes the animal, when any raptor is hurt, when prey bolts, or after
    `FLANK_WAIT`. A hold ends when the pack fights.
  - Reactions: `PackManager.on_player_fired` (from `HunterPlayer.gun_fired`) turns
    heads to a shot; `RaptorPlayer.attacked` sets `PackManager.guard`, which closes
    the pack up exactly as a Tyrannosaurus does (`REX_BUNCH`) and sends the bolder
    half at the attacker; `_feast` sends one raptor (`PackMember.greet`) to the
    player before it feeds, once per carcass.
  - Politics: `PackManager.lead` is the boldest (`PackMember.rank`). Squabbles are
    idle acts (`Act.SQUABBLE`, `Act.YIELD`), one every `SQUABBLE_EVERY` seconds across
    the pack. Giving way to the lead is a push in `_separation`, only for raptors
    standing about: applied on the run it threw them 70 degrees off their lines.
  - The pack test covers all of it (guarding, holding, flanking, a squabble, the
    greeting). It measures the swing only while the player is really running: when
    a bank or thicket slows him the raptors overshoot and turn back, and that read
    as 70 to 90 degrees of swing.
  - Individuals: `scripts/pack/pack_identity.gd` makes a raptor's name, marking and
    scars from the number it joined under (`PackMember.ident`; `PackManager._spawn`
    hands out the lowest number no living or fallen raptor has had, so the first pack
    is the same animals every session and a dead one's name is not reused).
    `Game.pack_look(ident)` puts them in the look; `shaders/dino_marks.gdshaderinc`
    draws them in both dinosaur shaders; the HUD's nameplate is `_draw_nameplate`.
    A shader only gets vertices the skeleton has already moved, so for the bought
    models `DinoModels._bake_rest` writes each vertex's rest position and how far
    its surface faces up into the meshes' CUSTOM0 when a species is first loaded
    (in memory only; the files are not touched). Everything is measured along the
    body with the hips at the half-way mark (`dino_along`): by plain distance the
    "flank" landed on the thigh of the generated raptor, whose hips sit further
    forward than the model's. Judged from stills, side on: `--dinos=<dir>
    --view=mark --who=0,1,5 --mood=0` (a minute and a half for three raptors). The
    scars are thin and nobody has seen whether they read at playing distance; pale
    bands were the loudest marking and were eased off. Names avoid the film's
    raptors on purpose.
  - The voice: `scripts/pack/pack_voice.gd` (`Game.voice`, `PackMember.say(kind)`)
    plays the files in `assets/voice/`, which `tools/voice/make_pack_voice.py`
    synthesises (made here, so they may be committed; a recording put in their
    place must be CC0 or his own). Nobody has heard them: a session has no ears.
    They were checked by where their energy sits and by their spectrograms only, so
    his verdict is the first real one, and he had the first build's placeholder
    sounds taken out, so expect to retune or replace. First try put the breath
    noise in at a fixed level, which drowned the voice (a snarl was mostly hiss):
    `with_air` levels both first. The pack is silent while he stalks and while it
    waits in a flank. A sound still playing when a run quits leaves the same
    harmless "ObjectDB instances leaked" warning as the rifle's.
  - A chance event must not fail a test. Whether two raptors squabble in ten
    seconds is about nine in ten, so the pack test starts one itself if none has
    happened; a wild Tyrannosaurus broke off the flank about one run in ten, so the
    test removes the animals that pick fights (with `removed.emit`, or the gun's
    animal list is left holding freed nodes). The hunter's test failed "no raptor
    looked where a shot went" about one run in six: the first round, meant to pass a
    Gallimimus, sometimes hits it, and the pack is hunting from then on (only a
    raptor that is following or holding looks). The test now calls the pack in and
    lets one more round off before it judges.
- Known risk: the scout runs about 10 m ahead and keeps lookout 13 to 20 m out, so prey
  (which take fright at 36 m) may notice the pack earlier than before.
- Running agents side by side in one working tree works if their files do not overlap,
  they are told not to commit, and each change is tested in a clean copy before it is
  pushed (`git archive HEAD` into a folder, copy in the changed files, `.godot` and
  `local_models/`): the shared tree holds the other agent's half-finished work.

## Sense of speed

`RUSH_*`, `SPRINT_PUNCH` and `STEP_JOLT` in `raptor_player.gd`, the `rush` global shader
uniform (declared in `project.godot`), `shaders/speed_blur.gdshader`, and the "Sense of
speed" setting that multiplies all of it. He liked every idea on the list except sound,
which waits.

- Flecks streaking past were built as particles carried along with the camera and came
  out as "vertical white lines that ... don't look very good" (his words). Removed. If
  tried again: leave the flecks still in the world and stretch them in a shader by the
  camera's own motion.
- The view is not tipped down at speed: the crosshair is the screen centre, so a tilt
  would put the pounce aim off.
- Real top speed and acceleration were left alone until he has felt the effects.
- The first-person arms at a sprint were placed without seeing them.

## Later

- A small log the game writes each time it is played (frame rate, graphics card,
  settings), so that performance on his machine is known without asking. Proposed to
  him and agreed in principle; not built.
- Sound for the rest of the game, including the wind and footfalls that would sell
  speed: he wants to tinker with it later. (The pack has its voice.)
- Files sent to his PC with `device_commit_files` gain a small content-credentials
  chunk if they are images (the pixels are unchanged). Harmless, but it means a copied
  image will not match its checksum.
