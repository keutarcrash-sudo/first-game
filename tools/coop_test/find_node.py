"""Prints "x y" (CSS px, canvas scale 2) of a node of the first column of the world map (the ones next to the
start) of the given kind in a canvas capture: argv[1] = image, argv[2] = chest | moon | house, optional argv[3] =
CSS x of the column (default 249, the first one). Prints one "x y" line per node of that kind in the column
(top to bottom), nothing when there is none. Used by between_waves.js: the map is drawn anew in every game."""
import sys
import numpy as np
from PIL import Image

img = np.asarray(Image.open(sys.argv[1]).convert("RGB")).astype(int)
r, g, b = img[..., 0], img[..., 1], img[..., 2]
masks = {
    "chest": (r > 200) & (g < 120) & (b > 140),
    "moon": (g > 200) & (r < 120) & (b > 90) & (b < 190),
    "house": (r > 220) & (g > 170) & (b < 100),
}
mask = masks[sys.argv[2]]
cx = int(sys.argv[3]) if len(sys.argv) > 3 else 249
x0, x1 = cx * 2 - 70, cx * 2 + 70
sub = mask[:, x0:x1]
rows = sub.sum(axis=1).astype(float)
smooth = np.convolve(rows, np.ones(100), mode="same")
found = []
while True:
    peak = int(np.argmax(smooth))
    if smooth[peak] < 400:
        break
    lo, hi = max(peak - 70, 0), peak + 70
    ys, xs = np.nonzero(sub[lo:hi])
    found.append(((xs.mean() + x0) / 2, (ys.mean() + lo) / 2))
    smooth[max(peak - 110, 0):peak + 110] = 0
for x, y in sorted(found, key=lambda p: p[1]):
    print("%d %d" % (x, y))
