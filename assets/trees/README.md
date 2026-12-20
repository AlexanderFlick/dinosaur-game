# Trees

Every conifer in the game is a scanned tree from Poly Haven's "Pine Forest" set, cut
down for the game. All of Poly Haven's models are licence CC0.

| Folder | Made from | In the game |
| --- | --- | --- |
| `fir/` | Fir Tree 01 (https://polyhaven.com/a/fir_tree_01) | three grown firs, 14 to 19 m |
| `pine/` | Pine Tree 01 (https://polyhaven.com/a/pine_tree_01) | three grown pines, 15 to 20 m |
| `fir_young/` | Fir Sapling Medium (https://polyhaven.com/a/fir_sapling_medium) | three young firs, 6 to 9 m |
| `pine_young/` | Pine Sapling Medium (https://polyhaven.com/a/pine_sapling_medium) | three young pines, 7 to 11 m |
| `sapling_cards.webp` | Fir Sapling (https://polyhaven.com/a/fir_sapling) and Pine Sapling Small (https://polyhaven.com/a/pine_sapling_small) | six knee-high saplings |

The originals are far too heavy to draw by the hundred (the grown fir is 4.2M triangles,
the pine 17.4M), and they are not in this repo. Each file does hold lighter versions of
its trees, and the game's models are its own reductions of the lightest ("LOD2").

## What each tree is made of

Every tree has three levels, and `scripts/world/vegetation.gd` swaps them by distance:

| | Close-up model (`_near.glb`) | Middle-distance model (`_mid.glb`) |
| --- | --- | --- |
| `fir_a`, `fir_b`, `fir_c` | 26.6k, 16.2k, 8.3k triangles | 3.5k, 1.9k, 0.75k |
| `pine_a`, `pine_b`, `pine_c` | 24.9k, 16.7k, 22.1k | 2.6k, 1.6k, 2.3k |
| `fir_young_a`, `_b`, `_c` | 12.0k, 6.7k, 6.3k | 1.0k, 0.7k, 0.6k |
| `pine_young_a`, `_b`, `_c` | 9.9k, 8.5k, 5.8k | 1.2k, 0.9k, 0.7k |

Far away each tree is one flat card that turns to face the camera. `tree_cards.png`
holds the twelve pictures (six across, two down, in the order of `TREES` in
`scripts/world/tree_models.gd`) and `tree_cards_n.png` the direction each part of the
picture faces, so the cards take the light like the models do.

The models carry empty materials named `trunk`, `bark` and `twig`; `tree_models.gd` puts
the game's own materials on them. Textures are shared where the scans allow it:

- `fir/fir_trunk_a/b/c.webp` (and `_n`): the three scanned trunks. The pine stands on the
  same three: Poly Haven's pine and fir files contain identical trunk textures.
- `fir/fir_bark.webp`, `pine/pine_bark.webp` (and `_n`): bark for branches, and for the
  whole of a young tree.
- `fir/fir_twig.webp`, `fir_young/fir_young_twig.webp`, `pine/pine_twig.webp`: foliage,
  colour with the cut-out in the alpha channel. `fir_twig_n` and `pine_twig_n` are their
  normals (the young fir uses the grown fir's; the young pine uses the pine's foliage
  outright).

The pine is recoloured in the game: the scan carries a lot of dead, orange needles, and
`SHADES` in `tree_models.gd` multiplies it back to a living blue-green. Change it there.

## Saplings

The two small saplings are about a metre tall and made of individual needles: 100k
triangles and more each, with no lighter version. So in the game a sapling is two
crossed pictures of the real plant, taken from the front and from the side. That is
four triangles. `sapling_cards.webp` holds them: one column per sapling (three firs,
then three pines), front views on the top row and side views below.

A flat picture does not survive the camera being right inside it, so
`shaders/tree_cross.gdshader` thins a sapling out over the last metre or so.

## Making them again

You need Blender 4 or 5, and Python with OpenCV and numpy. Shown for the pine; the
other trees differ only in the names (the table below).

```
# 1. Download the model (1k is enough: only the mesh is used) and its 2k textures.
curl -o pine_tree_01.json https://api.polyhaven.com/files/pine_tree_01
python3 tools/trees/fetch.py pine_tree_01.json blend 1k src/pine_1k
python3 tools/trees/fetch.py pine_tree_01.json blend 2k src/pine_2k textures-only

# 2. Cut the three trees down to the close-up and middle-distance models.
blender -b --disable-autoexec src/pine_1k/pine_tree_01_1k.blend --python tools/trees/reduce_tree.py -- pine out
cp out/*.glb assets/trees/pine/

# 3. Shrink the textures. (Then delete any that another tree already provides; see above.)
python3 tools/trees/prep_textures.py pine src/pine_2k/textures assets/trees/pine

# 4. Import, set the import options, and import again.
godot --headless --path . --import
python3 tools/trees/set_import_options.py assets/trees
godot --headless --path . --import

# 5. Bake the cards for distant trees, copy them in, and repeat step 4.
godot --path . res://scenes/dev_gallery.tscn -- --bake-cards=/tmp/cards
cp /tmp/cards/tree_cards.png /tmp/cards/tree_cards_n.png assets/trees/
```

| Name for `reduce_tree.py` and `prep_textures.py` | Poly Haven's id |
| --- | --- |
| `fir` | `fir_tree_01` |
| `pine` | `pine_tree_01` |
| `fir_young` | `fir_sapling_medium` |
| `pine_young` | `pine_sapling_medium` |

The `.import` files next to the assets matter and are committed. Textures are set to
VRAM compression with mipmaps, `_n.webp` files as normal maps, and the models have
automatic LOD generation switched off because the game supplies its own levels.
(`tree_cards_n.png` is deliberately not imported as a normal map: the card shader reads
it as plain colour.)

The saplings are baked from the full models, which go in a folder git ignores:

```
curl -o fir_sapling.json https://api.polyhaven.com/files/fir_sapling
python3 tools/trees/fetch.py fir_sapling.json blend 1k src/fir_sapling
blender -b --disable-autoexec src/fir_sapling/fir_sapling_1k.blend --python tools/trees/export_saplings.py -- dev_bake
python3 tools/trees/prep_textures.py fir_sapling src/fir_sapling/textures dev_bake
#   ... the same for pine_sapling_small ...
godot --headless --path . --import
godot --path . res://scenes/dev_gallery.tscn -- --bake-saplings=/tmp/cards
cp /tmp/cards/sapling_cards.webp assets/trees/
```

## What the reduction does, and why

`ASSETS` at the top of `reduce_tree.py` holds the numbers for each tree.

- **Trunk**: collapsed to 2,000 triangles (180 for the middle distance).
- **Branches**: the boughs are kept whole and the hundreds of short stems are left out;
  the foliage hides them. Collapsing branches instead leaves stray triangles.
- **Foliage**: a share of the tree's foliage cards is kept and the ones kept are
  enlarged to cover the same area. For the middle distance each card is flattened to
  the single rectangle of texture it shows.
- **Pines** are built differently from firs: their foliage is thousands of small needle
  sprays, with bare stems and cones as solid shapes on the same texture. Only the sprays
  are kept, each as one rectangle. `prep_textures.py` therefore clears the solid cone and
  stem areas out of the pine's texture: left in, they show as blocks in the corners of
  every spray.
- **Normals**: foliage normals are replaced by smooth ones leaning out from the trunk,
  so the crown shades as one rounded shape under any of the moods.
- **Foliage colour**: every transparent texel is given the average colour of the needles
  near it. Far away the game reads shrunken copies of the texture, in which each texel
  is mostly its transparent surroundings; with any other fill the tree changes colour
  with distance. (The first attempt at the pine turned khaki for exactly this reason.)

To check a change:

```
godot --path . res://scenes/dev_gallery.tscn -- --trees=/tmp/trees --mood=4
```

renders every tree at each level from the same viewpoints, plus close-ups of a pine, a
young fir and a patch of saplings. `--mood` picks the light (4, storm light, is the most
neutral) and `--view=<name>` takes a single view.

## Adding another tree

1. Give it an entry in `ASSETS` (`reduce_tree.py`) and `SETS` (`prep_textures.py`) and
   make its files as above.
2. Add its trees to `TREES` and its textures to `TEXTURES` in `tree_models.gd`. The
   sheet of cards is six across; a thirteenth tree needs `CARD_ROWS` raised to 3.
3. Re-bake the cards.

Where it grows is decided in `_build_trees()` in `scripts/world/vegetation.gd`: `group`
puts a tree in the fir or pine stands and `young` mixes it in as a young one. Poly
Haven's Pine Forest set also has two stumps (`tree_stump_01`, `tree_stump_02`) that are
not in yet. It has no tree ferns, cycads or araucarias, so those are still generated.
