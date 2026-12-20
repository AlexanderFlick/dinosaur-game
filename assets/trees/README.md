# Trees

## Fir (`fir/`)

Made from **Fir Tree 01** by Poly Haven (https://polyhaven.com/a/fir_tree_01),
licence CC0. The original holds three trees at about 4.2M, 2.3M and 0.5M triangles,
each with lighter versions inside the file. The game uses its own reductions of the
lightest version ("LOD2"):

| File | What | Triangles |
| --- | --- | --- |
| `fir_a_near.glb`, `fir_b_near.glb`, `fir_c_near.glb` | Close-up models | 26.6k, 16.2k, 8.3k |
| `fir_a_mid.glb`, `fir_b_mid.glb`, `fir_c_mid.glb` | Middle-distance models | 3.5k, 1.9k, 0.75k |
| `fir_cards.png`, `fir_cards_n.png` | The picture each distant tree is drawn with, and its surface directions | 2 per tree |
| `fir_twig.webp`, `fir_twig_n.webp` | Foliage colour with cut-out, and normals | |
| `fir_trunk_a/b/c.webp` and `_n` | The three scanned trunks | |
| `fir_bark.webp`, `fir_bark_n.webp` | Bark for the branches | |

The models carry three empty materials named `trunk`, `bark` and `twig`.
`scripts/world/tree_models.gd` puts the game's own materials on them.

### Making them again

The originals are not in this repo (the .blend alone is 219 MB). With Blender 4 or 5
and Python with OpenCV:

```
# 1. Download the model and its textures.
curl -o fir_tree_01.json https://api.polyhaven.com/files/fir_tree_01
python3 tools/trees/fetch.py fir_tree_01.json blend 1k src/fir_1k
python3 tools/trees/fetch.py fir_tree_01.json blend 2k src/fir_2k textures-only

# 2. Cut the three trees down to the close-up and middle-distance models.
blender -b --disable-autoexec src/fir_1k/fir_tree_01_1k.blend --python tools/trees/reduce_fir.py -- out
cp out/*.glb assets/trees/fir/

# 3. Shrink the textures.
python3 tools/trees/prep_fir_textures.py src/fir_2k/textures assets/trees/fir

# 4. Import, then bake the cards for distant trees and copy them in.
godot --headless --path . --import
godot --path . res://scenes/dev_gallery.tscn -- --bake-cards=/tmp/cards
cp /tmp/cards/fir_cards.png /tmp/cards/fir_cards_n.png assets/trees/fir/
godot --headless --path . --import
```

The `.import` files next to the assets matter and are committed: textures are set to
VRAM compression with mipmaps (and `_n` files as normal maps), and the models have
automatic LOD generation switched off because the game supplies its own levels.

What the reduction does, and why:

- **Trunk**: collapsed to 2,000 triangles (180 for the middle distance).
- **Branches**: the boughs are kept whole and the hundreds of short stems are left out;
  the foliage hides them. Collapsing branches instead leaves stray triangles.
- **Foliage**: the tree's twig cards are thinned and the ones kept are enlarged to
  cover the same area. For the middle distance each card is flattened to the single
  rectangle of texture it shows.
- **Normals**: foliage normals are replaced by smooth ones leaning out from the trunk,
  so the crown shades as one rounded shape under any of the moods.

To check a change, `godot --path . res://scenes/dev_gallery.tscn -- --trees=/tmp/trees`
renders the three firs at each level from the same three viewpoints.

## Adding another tree

Poly Haven's other "Pine Forest" models (`pine_tree_01`, the saplings, the stumps) are
built the same way, so `reduce_fir.py` is the place to start. Then add the tree in
`TreeModels` and give it a species entry in `_build_trees()` in
`scripts/world/vegetation.gd`.
