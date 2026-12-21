# The rifle

This folder is the rifle from Alex's FPS Study lab (`AlexanderFlick/FPS-Study`, a private repo that studies what makes
first-person shooting satisfying), brought over so the hunter can carry it here. It is C#; the rest of this game is
GDScript. It came from the lab at commit `4f3e4f6` (2 Dec 2026).

The lab is where the gun is tuned and studied. This is a copy that plays the same. Nothing here goes back into the
lab (its own rule: it stands alone).

## What is here

```
rules/     the lab's rules, plain C# with no Godot in them: how the gun fires and reloads, recoil, spread, damage and
           falloff, aiming in, the reload's clips, bullet impacts, the camera springs, sound synthesis, the data files
src/       the Godot side: Boot (the host, data files, keys), Players (the aim and the eye), Weapons (the gun, its view,
           its skin and the arms), Visuals (tracers, impacts, dropped magazines), Sound, Ui (crosshair, markers, ammo)
data/      the tuning files, reloaded while the game runs: weapons.json, feel.json, player.json, sounds.json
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
  over the world, lit by the game's sun.

## What stayed in the lab

The enemies and everything about them (archetypes, brains, nerve, cover, bodies and ragdolls, their sounds' use), the
Range, the session's statistics, the camera lens, the Esc menu with its tuning sliders, the proof and screenshot runs,
the unit tests, and the Blender tools that build the rifle and pose the arms. To change the rifle's model or the arms,
rebuild them in the lab and copy `models/` over.

## What was changed on the way

| File | Change |
| --- | --- |
| `rules/Data/StudyData.cs` | loads the gun's four files only |
| `rules/Data/RangeConfig.cs` | only the wind is left |
| `rules/Weapons/DamageModel.cs` | damage without the lab's per-enemy part multipliers |
| `src/Boot/Main.cs` | new: the host described above |
| `src/Players/Pawn.cs` | new: the aim only (the body is the game's) |
| `src/World/Arena.cs` | new: holds the sun for the gun's light |
| `src/Boot/Support.cs` | data and sounds under `res://gun/`; settings in `user://gun_settings.json`, falling back to the lab's own settings file when it is on the machine; the lab's launch options and enemy helpers removed |
| `src/Boot/Keys.cs` | only the gun's actions (the game has its own for moving) |
| `src/Players/Eye.cs` | follows the game's body; the view sinks when the player dies; sees further |
| `src/Weapons/Arsenal.cs` | a shot's ray is traced by the host against this game's world and animals |
| `src/Visuals/Effects.cs` | the enemy-only effects removed |
| `src/Ui/Hud.cs` | the gun's part only: crosshair, hit markers, damage arcs, ammo |
| `src/Sound/Sfx.cs`, `src/Weapons/GunSkins.cs` | paths under `res://gun/` |

`GunView.cs`, `ArmsRig.cs`, `Impacts.cs`, `BulletTraces.cs`, `CrosshairPainter.cs`, the data files and every other
rules file are as they are in the lab.

## Bringing a newer gun over

Copy the lab's files over these, then re-apply the changes in the table (each is small; `git diff` against the last
copy shows them). The data files can be copied whole; `sounds.json` still holds the lab's enemy sounds, which nothing
here plays.
