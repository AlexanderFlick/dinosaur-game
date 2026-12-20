"""Shrink one pack dinosaur's textures for the game and note where its eye is.
usage: prep_dino_textures.py <the dinosaur's Unreal folder> <Name in the pack> <game id> <out dir>

Writes <id>_albedo.webp, <id>_normal.webp and <id>_orm.webp (occlusion, roughness and
metal in red, green and blue) and adds "eye_rect" to <out dir>/<id>.json."""
import sys, os, json, cv2, numpy as np
src, name, gid, dst = sys.argv[1:5]
os.makedirs(dst, exist_ok=True)


def save(kind, img, quality):
    path = os.path.join(dst, "%s_%s.webp" % (gid, kind))
    cv2.imwrite(path, img, [cv2.IMWRITE_WEBP_QUALITY, quality])
    print("%-22s %s %5d KB" % (os.path.basename(path), img.shape, os.path.getsize(path) // 1024))


albedo = cv2.imread(os.path.join(src, "T_%s_BaseColor.png" % name))
save("albedo", albedo, 93)
# The Unreal folder's normal map has its green channel the other way up from what Godot
# (and the pack's own Unity and Sketchfab versions) expect.
normal = cv2.imread(os.path.join(src, "T_%s_Normal.png" % name))
normal[..., 1] = 255 - normal[..., 1]
save("normal", normal, 97)
save("orm", cv2.imread(os.path.join(src, "T_%s_OcclusionRoughnessMetallic.png" % name)), 92)

# The eyeball is the one strongly orange patch on the sheet. Its place lets the game
# recolour the eye and make it shine at night.
hsv = cv2.cvtColor(albedo, cv2.COLOR_BGR2HSV)
orange = ((hsv[..., 0] >= 4) & (hsv[..., 0] <= 24) & (hsv[..., 1] > 170) & (hsv[..., 2] > 130)).astype(np.uint8)
orange = cv2.morphologyEx(orange, cv2.MORPH_CLOSE, np.ones((15, 15), np.uint8))
count, labels, stats, _ = cv2.connectedComponentsWithStats(orange, connectivity=8)
best = max(range(1, count), key=lambda i: stats[i, cv2.CC_STAT_AREA])
x, y, w, h = [int(stats[best, k]) for k in (cv2.CC_STAT_LEFT, cv2.CC_STAT_TOP, cv2.CC_STAT_WIDTH, cv2.CC_STAT_HEIGHT)]
H, W = albedo.shape[:2]
pad = 6
rect = [round(max(x - pad, 0) / W, 4), round(max(y - pad, 0) / H, 4), round(min(x + w + pad, W) / W, 4), round(min(y + h + pad, H) / H, 4)]
meta_path = os.path.join(dst, gid + ".json")
meta = json.load(open(meta_path)) if os.path.exists(meta_path) else {}
meta["eye_rect"] = rect
json.dump(meta, open(meta_path, "w"), indent=1)
print("eye at", rect, "area", int(stats[best, cv2.CC_STAT_AREA]), "px; other orange patches:", sorted([int(stats[i, cv2.CC_STAT_AREA]) for i in range(1, count) if i != best], reverse=True)[:4])
