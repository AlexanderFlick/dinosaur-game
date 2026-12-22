# The rifle

This folder is the rifle from Alex's FPS Study lab (`AlexanderFlick/FPS-Study`, a private repo that studies what makes
first-person shooting satisfying), brought over so the hunter can carry it here, and with it the lab's rules for how
enemies take being shot at, which this game's wild animals now follow. It is C#; the rest of this game is GDScript. It
came from the lab at commit `4f3e4f6` (2 Dec 2026).

The lab is where the gun is tuned and studied. This is a copy that plays the same. Nothing here goes back into the
lab (its own rule: it stands alone).

## What is here

```
rules/     the lab's rules, plain C# with no Godot in them: how the gun fires and reloads, recoil, spread, damage and
           falloff, aiming in, the reload's clips, bullet impacts, the camera springs, sound synthesis, the data files,
           near misses, and Enemies: the nerve (suppression), the reactions and the brain that picks and times them
src/       the Godot side: Boot (the host, data files, keys), Players (the aim and the eye), Weapons (the gun, its view,
           its skin and the arms), Visuals (tracers, impacts, dropped magazines), Sound, Ui (crosshair, markers, ammo,
           the reaction feed), Enemies (Animals.cs: the lab's reactions carried to this game's animals)
data/      the tuning files, reloaded while the game runs: weapons.json, feel.json, player.json, sounds.json, and
           animals.json (the lab's enemies.json with this game's species in it)
models/    the rifle (built by the lab's Blender script) and third_party/rigged-fps-arms (CC BY 4.0, see its SOURCE.md)
sounds/    recordings a sound recipe can play; local/ is git-ignored (see sounds/README.md)
```

`RaptorPack.csproj` at the top of the repo builds `src/`; `rules/Rules.csproj` builds the rules, as in the lab.

## How it meets the game

- `src/Boot/Main.cs` is the host. In the lab that class is the whole program; here it builds the gun's nodes and
  stands between them and the game. The gun's other files still reach each other through `Main.I`, which is why they
  came over almost unchanged.
- `scripts/player/hunter_player.gd` is the body. It makes the host, moves on the game's ground with the numbers in
  `data/player.json`, keeps the health, and answers the gun: `gun_ray` (which animal a shot's ray meets),
  `gun_hit` (hurt it), `gun_splash`, `gun_fired`, `gun_toast`.
- The gun finds the ground, trunks and rocks itself (a physics ray on the world's layer) and the water's surface.
- The eye (`src/Players/Eye.cs`) is the game's camera while the gun is carried. The gun is drawn in its own viewport
  over the world, so none of the world's light reaches it unless it is brought over. It is lit by the game's sun and
  by the rest of the game's air: `GunView.Air()` follows the world's environment every frame, taking its sky (for
  the gun's reflections and ambient light), its ambient light, its exposure and tone curve and its colour grade, and
  tints the gun's fill light with the colour of the world's shade. Under a red dusk the rifle is red and dark, under
  the moon it is blue. In the lab, which gives no air, the gun keeps the fixed light it was tuned in.
- `src/Enemies/Animals.cs` gives every wild animal one of the lab's brains (`rules/Enemies/EnemyBrain.cs`) with its
  species' block of `data/animals.json`. The brain is held still: the animal moves, grazes and attacks by the game's
  own AI. It is used for what it does about gunfire. It hears near misses, hits and its own kind dying through its
  nerve, picks a reaction after a short delay, ranks it against what the animal is already doing, and times it.
  `Animals.cs` tells the animal (`WildDino.react_set`), which carries it out its own way: a Gallimimus leaps aside and
  the herd runs, a Triceratops turns on you or breaks, a Tyrannosaurus only staggers. Each reaction is a `[React]` line
  in the log and a line in the HUD's feed, as in the lab. When the hunt ends the log gets the lab's `[Study] Session`
  line: accuracy, near misses, reactions by kind, and time and hits to kill by species.

## What stayed in the lab

The enemies themselves (their bodies and looks, ragdolls, cover, attacks, the nodes that move and draw them, their
barks), the Range, the camera lens, the Esc menu with its tuning sliders, the proof and screenshot runs, the unit tests,
and the Blender tools that build the rifle and pose the arms. The lab's brain also walks its enemies about and attacks
with them; that part of it is here but never runs. To change the rifle's model or the arms,
rebuild them in the lab and copy `models/` over.

## What was changed on the way

| File | Change |
| --- | --- |
| `rules/Data/StudyData.cs` | loads the gun's four files and `animals.json` (the lab's `enemies.json`); no Range |
| `rules/Data/RangeConfig.cs` | only the wind is left |
| `rules/Feel/FeelConfig.cs` | one more feedback layer, `reactionFeed` (in the lab the feed is always on) |
| `src/Boot/Main.cs` | new: the host described above |
| `src/Enemies/Animals.cs` | new: the reactions' plumbing, which in the lab is part of its Director and Enemy nodes |
| `data/animals.json` | new: nerve and reactions for this game's species, in the lab's format |
| `src/Players/Pawn.cs` | new: the aim only (the body is the game's) |
| `src/World/Arena.cs` | new: holds the sun and the world's environment for the gun's light |
| `src/Weapons/GunView.cs` | `Air()`: the gun follows the world's sky, ambient light, exposure and colour grade (the lab has one fixed light) |
| `src/Boot/Support.cs` | data and sounds under `res://gun/`; settings in `user://gun_settings.json`, falling back to the lab's own settings file when it is on the machine; the lab's launch options and enemy helpers removed |
| `src/Boot/Keys.cs` | only the gun's actions (the game has its own for moving) |
| `src/Players/Eye.cs` | follows the game's body; the view sinks when the player dies; sees further |
| `src/Weapons/Arsenal.cs` | a shot's ray is traced by the host against this game's world and animals |
| `src/Visuals/Effects.cs` | the enemy-only effects removed |
| `src/Ui/Hud.cs` | the gun's part only: crosshair, hit markers, damage arcs, ammo, the reaction feed |
| `src/Sound/Sfx.cs`, `src/Weapons/GunSkins.cs` | paths under `res://gun/` |

`ArmsRig.cs`, `Impacts.cs`, `BulletTraces.cs`, `CrosshairPainter.cs`, the four gun data files and every
other rules file (`rules/Enemies` among them) are as they are in the lab.

## Bringing a newer gun over

Copy the lab's files over these, then re-apply the changes in the table (each is small; `git diff` against the last
copy shows them). The data files can be copied whole; `sounds.json` still holds the lab's enemy sounds, which nothing
here plays.
