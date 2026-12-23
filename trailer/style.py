"""Styles the see-through text pictures from text.py (white text, alpha = shape) the way the trailer shows them:
a colour fill (top-to-bottom gradient), a thick dark outline, an optional coloured outer rim and a soft drop
shadow. style(name, ...) returns an RGBA PIL image; scaled and placed per frame by cards.py."""
import os
import numpy as np
from PIL import Image, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
TEXT = os.path.join(HERE, "text")

LINES = [l.split("|", 2)[2] for l in open(os.path.join(TEXT, "lines.txt"), encoding="utf-8").read().splitlines() if l.strip()]

def shape(text):
    """The alpha of a captured line (0-1 float array). A single word of a captured line works too ("CRAB" from
    "CRAB TRIALS"): the line is cut at its widest blank gaps, one per space."""
    if text not in LINES:
        for line in LINES:
            words = line.split(" ")
            if text in words:
                a = shape(line)
                cols = a.max(axis=0) > 0.02
                gaps, x = [], 0
                while x < len(cols):
                    if not cols[x]:
                        x0 = x
                        while x < len(cols) and not cols[x]: x += 1
                        if x0 > 0 and x < len(cols): gaps.append((x - x0, x0, x))
                    x += 1
                cuts = sorted(sorted(gaps, reverse=True)[:len(words) - 1], key=lambda g: g[1])
                edges = [0] + [c for g in cuts for c in (g[1], g[2])] + [len(cols)]
                k = words.index(text)
                part = a[:, edges[2 * k]:edges[2 * k + 1]]
                used = np.nonzero(part.max(axis=0) > 0.02)[0]
                return part[:, used[0]:used[-1] + 1]
        raise ValueError(f"no captured line has {text!r}")
    i = LINES.index(text) + 1
    return np.asarray(Image.open(os.path.join(TEXT, f"{i:02d}.png")).getchannel("A"), np.float32) / 255

def _dilate(a, r):
    """A round outline r pixels wide around the shape (distance from the shape, anti-aliased)."""
    if r <= 0: return a
    from scipy.ndimage import distance_transform_edt
    d = distance_transform_edt(a < 0.5)
    return np.clip(np.maximum(a, r + 0.5 - d), 0, 1).astype(np.float32)

def hexc(h): return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], np.float32)

STYLES = {
    # fill top, fill bottom, outline, outline px (at 100 px text height), rim, rim px
    "title":   ("fff6d6", "ffc93c", "160d22", 10, "9a4dff", 8),
    "section": ("ffffff", "ffe08a", "17120f", 9, None, 0),
    "red":     ("ff8a7a", "e8312a", "1a0b0b", 9, None, 0),
    "blue":    ("8fc4ff", "2f74e8", "0b0f1a", 9, None, 0),
    "sub":     ("ffffff", "e9eef7", "111318", 6, None, 0),
}

def style(text, kind="section", height=None):
    a = shape(text)
    h, w = a.shape
    if height and height != h:
        nw = max(1, round(w * height / h))
        a = np.asarray(Image.fromarray((a * 255).astype(np.uint8)).resize((nw, height), Image.LANCZOS), np.float32) / 255
        h, w = a.shape
    top, bot, line, lw, rim, rw = STYLES[kind]
    s = h / 100.0
    lw, rw = max(1, round(lw * s)), round(rw * s)
    pad = lw + rw + round(18 * s)
    A = np.zeros((h + 2 * pad, w + 2 * pad), np.float32)
    A[pad:pad + h, pad:pad + w] = a
    outline = _dilate(A, lw)
    outer = _dilate(A, lw + rw) if rim else outline
    grad = np.linspace(0, 1, A.shape[0])[:, None, None]
    fill = hexc(top)[None, None, :] * (1 - grad) + hexc(bot)[None, None, :] * grad
    rgb = np.zeros(A.shape + (3,), np.float32)
    alpha = np.zeros(A.shape, np.float32)
    def over(color, a_):
        nonlocal rgb, alpha
        c = color if color.ndim == 3 else np.broadcast_to(color, rgb.shape)
        rgb = c * a_[..., None] + rgb * (1 - a_[..., None])
        alpha = a_ + alpha * (1 - a_)
    if rim: over(hexc(rim), outer)
    over(hexc(line), outline)
    over(fill, A)
    # drop shadow: the whole shape, offset down-right and blurred
    sh = Image.fromarray((alpha * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(6 * s))
    sh = np.asarray(sh, np.float32) / 255 * 0.55
    off = round(9 * s)
    shadow = np.zeros_like(sh); shadow[off:, off:] = sh[:-off, :-off]
    out_a = alpha + shadow * (1 - alpha)
    out_rgb = (rgb * alpha[..., None]) / np.maximum(out_a[..., None], 1e-6)
    img = np.dstack([np.clip(out_rgb, 0, 255), np.clip(out_a * 255, 0, 255)]).astype(np.uint8)
    return Image.fromarray(img, "RGBA")
