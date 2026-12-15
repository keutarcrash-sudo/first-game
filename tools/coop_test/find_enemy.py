"""Prints "x y" (CSS px) of a lime goblin in a screenshot (argv[1]), or nothing when none is visible.
Used by wave_together.js: the enemies' screen positions are not readable from the console."""
import sys
import numpy as np
from PIL import Image

img = np.asarray(Image.open(sys.argv[1]).convert("RGB")).astype(int)
r, g, b = img[..., 0], img[..., 1], img[..., 2]
mask = (r > 120) & (g > 200) & (b < 90) & (g - r > 30)
ys, xs = np.nonzero(mask)
if len(xs) >= 25:
    # Densest spot: centroid of the lime pixels near the first one found, after a coarse histogram.
    cell = 40
    hist = {}
    for x, y in zip(xs, ys):
        hist.setdefault((x // cell, y // cell), []).append((x, y))
    best = max(hist.values(), key=len)
    if len(best) >= 25:
        print("%d %d" % (sum(p[0] for p in best) / len(best), sum(p[1] for p in best) / len(best)))
