"""Set the import options the game's models and textures need (trees and dinosaurs alike).
usage: set_import_options.py <folder>, after Godot has imported the files once."""
import sys, os
root = sys.argv[1]
n = 0
for d, _, files in os.walk(root):
    for f in files:
        p = os.path.join(d, f)
        if f.endswith(('.webp.import', '.png.import')):
            s = open(p).read()
            t = s.replace('compress/mode=0', 'compress/mode=2').replace('mipmaps/generate=false', 'mipmaps/generate=true').replace('detect_3d/compress_to=1', 'detect_3d/compress_to=0')
            # "_n" files are real normal maps, except the card sheets, which the shader reads as colour.
            if f.endswith(('_n.webp.import', '_normal.webp.import')):
                t = t.replace('compress/normal_map=0', 'compress/normal_map=1')
        elif f.endswith('.glb.import'):
            s = open(p).read()
            t = s.replace('meshes/generate_lods=true', 'meshes/generate_lods=false').replace('meshes/light_baking=1', 'meshes/light_baking=0')
        else:
            continue
        if t != s:
            open(p, 'w').write(t); n += 1
print('patched', n, 'import files')
