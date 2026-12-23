"""Makes see-through pictures of the texts film.lua drew (scene "text"): text/NN.png, white, cropped.
The transparency is the difference between the same text over black and over white."""
import os
import numpy as np
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__))
n = sum(1 for l in open(os.path.join(HERE, "text", "lines.txt"), encoding="utf-8") if l.strip())
for i in range(n):
    page, row = i // 4 + 1, i % 4
    b, w = (np.asarray(Image.open(os.path.join(HERE, "out", f"text_{page}_{c}.png")).convert("RGB"), np.float32) / 255 for c in ("black", "white"))
    s = b.shape[0] / 1080
    y = slice(int((150 + row * 200) * s), int((350 + row * 200) * s))
    a = np.clip(1 - (w[y] - b[y]).mean(axis=2), 0, 1)
    a[a < 0.04] = 0
    ys, xs = np.nonzero(a[:, 10:-10])
    a = a[ys.min():ys.max() + 1, 10 + xs.min():10 + xs.max() + 1]
    img = np.full(a.shape + (4,), 255, np.uint8)
    img[..., 3] = (a * 255).round()
    Image.fromarray(img).save(os.path.join(HERE, "text", f"{i + 1:02d}.png"))
print(n, "texts")
