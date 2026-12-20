"""Turn Poly Haven's fir textures into the small set the game ships.
usage: prep_fir_textures.py <source textures dir> <dest dir>"""
import sys, os, cv2, numpy as np
src, dst = sys.argv[1], sys.argv[2]
P = os.path.join(src, 'fir_tree_01_')

def save(name, img, quality):
    path = os.path.join(dst, name)
    cv2.imwrite(path, img, [cv2.IMWRITE_WEBP_QUALITY, quality])
    print('%-22s %s %5d KB' % (name, img.shape, os.path.getsize(path) // 1024))

# Twigs: colour and cut-out in one image. Colour is spread into the transparent
# surroundings first so that no dark fringe appears around needles when it is scaled down.
diff = cv2.imread(P + 'twig_diff_2k.png')
alpha = cv2.imread(P + 'twig_alpha_2k.png', 0)
solid = (alpha > 24).astype(np.uint8)
col = diff.copy()
known = solid.copy()
kernel = np.ones((3, 3), np.uint8)
for _ in range(24):
    grown = cv2.dilate(known, kernel)
    spread = cv2.dilate(col * known[..., None], kernel)
    ring = (grown == 1) & (known == 0)
    col[ring] = spread[ring]
    known = grown
col[known == 0] = col[known == 1].mean(axis=0).astype(np.uint8)
save('fir_twig.webp', np.dstack([col, alpha]), 92)
save('fir_twig_n.webp', cv2.resize(cv2.imread(P + 'twig_nor_gl_2k.png'), (1024, 1024), interpolation=cv2.INTER_AREA), 90)
for t in 'abc':
    save('fir_trunk_%s.webp' % t, cv2.imread(P + 'trunk_%s_diff_2k.png' % t), 88)
    save('fir_trunk_%s_n.webp' % t, cv2.resize(cv2.imread(P + 'trunk_%s_nor_gl_2k.png' % t), (1024, 1024), interpolation=cv2.INTER_AREA), 90)
save('fir_bark.webp', cv2.resize(cv2.imread(P + 'bark_diff_2k.png'), (1024, 1024), interpolation=cv2.INTER_AREA), 88)
save('fir_bark_n.webp', cv2.resize(cv2.imread(P + 'bark_nor_gl_2k.png'), (1024, 1024), interpolation=cv2.INTER_AREA), 90)
