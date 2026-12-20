"""Turn a Poly Haven tree's textures into the small set the game ships.
usage: prep_textures.py <asset> <source textures dir> <dest dir>

<asset> is one of the names in SETS. The trees want the 2k textures. The two small
saplings want the 1k ones, and theirs go to dev_bake/ (they are only used for baking)."""
import sys, os, cv2, numpy as np
asset, src, dst = sys.argv[1], sys.argv[2], sys.argv[3]
SETS = {
    "fir": dict(prefix="fir_tree_01_", twig="twig", bark="bark", trunks="abc"),
    "pine": dict(prefix="pine_tree_01_", twig="twig", bark="bark", trunks="abc", sprays_only=True),
    "fir_young": dict(prefix="fir_sapling_medium_", twig="twigs", bark="branches", trunks=""),
    "pine_young": dict(prefix="pine_sapling_medium_", twig="twig", bark="bark", trunks=""),
    "fir_sapling": dict(prefix="fir_sapling_", twig="twigs", bark="branches", bake_only=True),
    "pine_sapling_small": dict(prefix="pine_sapling_small_", twig="twig", bark="bark", bake_only=True),
}
cfg = SETS[asset]
os.makedirs(dst, exist_ok=True)
P = os.path.join(src, cfg["prefix"])


def save(name, img, quality):
    path = os.path.join(dst, name)
    cv2.imwrite(path, img, [cv2.IMWRITE_WEBP_QUALITY, quality])
    print("%-26s %s %5d KB" % (name, img.shape, os.path.getsize(path) // 1024))


def small(path):
    return cv2.resize(cv2.imread(path), (1024, 1024), interpolation=cv2.INTER_AREA)


if cfg.get("bake_only"):
    # Only ever seen in the sapling bake, at full size: colour and cut-out as they come.
    save(asset + "_twig.webp", np.dstack([cv2.imread(P + cfg["twig"] + "_diff_1k.png"), cv2.imread(P + cfg["twig"] + "_alpha_1k.png", 0)]), 95)
    save(asset + "_bark.webp", cv2.imread(P + cfg["bark"] + "_diff_1k.png"), 92)
    sys.exit(0)

# Foliage: colour and cut-out in one image.
diff = cv2.imread(P + cfg["twig"] + "_diff_2k.png")
alpha = cv2.imread(P + cfg["twig"] + "_alpha_2k.png", 0)
if cfg.get("sprays_only"):
    # The pine's sheet also holds cones and bare stems, drawn solid right up to the edge of
    # the needle sprays. The reduced trees only use the sprays, on plain rectangles, so the
    # big solid areas have to go or they show as blocks in the corners of every card.
    count, labels, stats, _ = cv2.connectedComponentsWithStats((alpha > 24).astype(np.uint8), connectivity=8)
    for i in range(1, count):
        if stats[i, cv2.CC_STAT_AREA] > 0.04 * alpha.size:
            alpha[labels == i] = 0
# Every transparent texel takes the average colour of the needles around it (nearest
# first, then from further and further away), so the smaller copies of the texture that
# are used at a distance keep the needles' own colour.
# Only solid texels count, and only they keep their own colour: the soft edge of a needle
# holds some of the scan's pale backdrop.
weight = (alpha > 128).astype(np.float32)
src_col = diff.astype(np.float32)
col = src_col.copy()
filled = weight > 0.0
for size in (5, 13, 33, 81, 201, 501):
    near_weight = cv2.blur(weight, (size, size))
    near_col = cv2.blur(src_col * weight[..., None], (size, size))
    take = (~filled) & (near_weight > 0.004)
    col[take] = near_col[take] / near_weight[take][:, None]
    filled |= take
col[~filled] = (src_col * weight[..., None]).sum(axis=(0, 1)) / weight.sum()
col = np.clip(col + 0.5, 0, 255).astype(np.uint8)
save(asset + "_twig.webp", np.dstack([col, alpha]), 92)
save(asset + "_twig_n.webp", small(P + cfg["twig"] + "_nor_gl_2k.png"), 90)
for t in cfg["trunks"]:
    save("%s_trunk_%s.webp" % (asset, t), cv2.imread(P + "trunk_%s_diff_2k.png" % t), 88)
    save("%s_trunk_%s_n.webp" % (asset, t), small(P + "trunk_%s_nor_gl_2k.png" % t), 90)
save(asset + "_bark.webp", small(P + cfg["bark"] + "_diff_2k.png"), 88)
save(asset + "_bark_n.webp", small(P + cfg["bark"] + "_nor_gl_2k.png"), 90)
