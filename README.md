# Raptor Pack

A first-person velociraptor game for Godot 4. You run, leap and pounce as a raptor at the
head of a pack that flows around you like a shoal, and hunt other dinosaurs together.

Everything in the project is generated in code: terrain, plants, dinosaurs, their
animation and the sounds. There are no imported art or audio assets yet (see
[Realism and assets](#realism-and-assets)).

## Running it

1. Install Godot **4.4 or newer** (standard build; no .NET needed). Built and tested on 4.6.3.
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
  leans into turns, widens with speed, dips on landings and shakes on hits.
- **The pack**: 2 to 12 raptors hold drifting slots around you, match your speed, weave,
  leap a beat after you leap and crouch when you stalk. They run prey down and cut it
  off, and take turns leaping onto big game while the rest circle out of reach.
- **Wildlife**: Gallimimus herds (skittish, fast), Triceratops (charges; shrugs off bites
  from the front), and a roaming Tyrannosaurus (telegraphed bite, tail sweep, a roar that
  scatters the pack). Animals respawn away from you after a while.
- **Customization**: hide, underside, marking, eye and feather colours; five patterns;
  four plumage levels; body size; twelve points across Legs, Spring, Jaws and Hide; two
  of four abilities (Rally Roar, Air Twist, Blood Rush, Ambush); pack size and whether
  packmates vary. Saved to `user://raptor_profile.json`.
- **World**: a 768 m seeded map with hills, ridges, rivers, forest, ground cover that
  follows the player, and a ring of mountains.

## Project layout

```
project.godot
scenes/main.tscn            the game (one node; everything else is built in code)
scenes/dev_gallery.tscn     developer scene: the world plus every species lined up
scripts/
  game.gd                   autoload: input map, raptor profile, settings, save data
  main.gd                   builds the world and switches between menu and hunt
  world/                    terrain, vegetation, sky/sun/fog/water and quality presets
  dino/                     species data, procedural mesh + skeleton + animation, AI base
  player/                   first-person controller and the visible snout and claws
  pack/                     pack members and the pack manager
  enemies/                  wildlife AI and spawning
  fx/                       particles and synthesised audio
  ui/                       HUD and the menu / customization screen
  dev/                      gallery and the scripted smoke test
shaders/                    terrain, ground cover, fronds, skin, feathers, water
```

### Where to tune things

- **Movement feel**: the constants at the top of `scripts/player/raptor_player.gd`
  (acceleration, turn rates, skid, air control, gravity).
- **Stats and balance**: the functions at the bottom of `scripts/game.gd`
  (`sprint_speed()`, `leap_power()`, `bite_damage()`, `max_health()`).
- **Dinosaurs**: `scripts/dino/species.gd`. Each species is one dictionary holding its
  body plan and behaviour numbers. Copy one to add a new animal.
- **Pack behaviour**: `_follow()` and `_hunt()` in `scripts/pack/pack_member.gd`.
- **Population**: `POPULATION` in `scripts/enemies/wildlife.gd`.

## Realism and assets

The request for this game was "hyper realistic". This build gets there in behaviour
(momentum, pack tactics, animals that react) and in lighting, but not yet in models: the
dinosaurs are procedural meshes with procedural animation, which reads as stylised up
close. Photoreal animals need authored models, textures and animation. The code is
arranged so those can be dropped in without touching gameplay:

- `DinoBody` is the only class that knows what a dinosaur looks like. Gameplay drives it
  through a handful of `anim_*` values, so it can be replaced by a scene with an imported
  model and an `AnimationTree` that reads the same values.
- `AudioBank.streams` maps sound names to streams. Replace any entry with a recording.
- Trees, ferns and rocks are MultiMeshes built in `vegetation.gd`; swap the generated
  meshes for scanned ones.

Graphics presets (menu, Settings tab): Low, Medium, High (volumetric fog, four shadow
cascades), Ultra (adds SDFGI and SSIL).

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

## Not built yet

- Authored models, animation and recorded sound (see above).
- Rebinding controls in the menu.
- A goal structure: this is a sandbox hunt with no progression or win state.
- Day/night and weather.
- Multiplayer.
