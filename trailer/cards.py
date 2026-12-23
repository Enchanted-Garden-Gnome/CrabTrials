"""The texts over the trailer, drawn frame by frame: the logo, the section titles, the end card, fades and flashes.
frame(t) returns an RGBA picture. The letters are the game's own font (text.py), coloured by style.py."""
import math
from PIL import Image
import timeline as tl
from style import style

W, H = tl.W, tl.H
_cache = {}
CENTERED = {"PRESS F5", "WIN MEDALS"} # (title above, line below, clear of the mod's menu in the middle)
TITLE_Y = 740                         # (the rest: low on the left, above the health bars)


def img(text, kind, height):
    key = (text, kind, height)
    if key not in _cache:
        _cache[key] = style(text, kind, height)
    return _cache[key]


def back(k):
    """Ease out with an overshoot (0 -> 1, peaking a little above 1)."""
    k = min(1.0, max(0.0, k))
    c1 = 1.9
    return 1 + (c1 + 1) * (k - 1) ** 3 + c1 * (k - 1) ** 2


def pop(t, t_in, t_out, grow=0.32, shrink=0.22, tilt=5.0):
    """(scale, alpha, angle) for an element on screen from t_in to t_out, or None when it is not shown."""
    if t < t_in or t > t_out:
        return None
    k_in = (t - t_in) / grow
    s = 0.35 + 0.65 * back(k_in)
    a = min(1.0, k_in * 3)
    ang = tilt * (1 - min(1.0, k_in)) ** 2
    if t > t_out - shrink:
        k = (t_out - t) / shrink
        s *= 0.7 + 0.3 * k
        a *= k
    return s, a, ang


def put(canvas, im, cx, cy, state, shake=0.0, t=0.0):
    """Draws im centred on (cx, cy) with (scale, alpha, angle)."""
    if not state:
        return
    s, a, ang = state
    if s <= 0.01 or a <= 0.01:
        return
    w, h = max(1, round(im.width * s)), max(1, round(im.height * s))
    out = im.resize((w, h), Image.BILINEAR) if (w, h) != im.size else im
    if abs(ang) > 0.05:
        out = out.rotate(ang, resample=Image.BICUBIC, expand=True)
    if a < 1:
        alpha = out.getchannel("A").point(lambda v: int(v * a))
        out = out.copy()
        out.putalpha(alpha)
    if shake:
        cx += shake * math.sin(t * 61) * 1.0
        cy += shake * math.cos(t * 47) * 1.0
    canvas.alpha_composite(out, (round(cx - out.width / 2), round(cy - out.height / 2)))


def frame(t):
    c = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    # darkening under the logo and the end card
    for a, b, amount in tl.DIM:
        if a <= t <= b:
            k = min(1.0, (t - a) / 0.4, (b - t) / 0.4)
            c.alpha_composite(Image.new("RGBA", (W, H), (0, 0, 0, int(255 * amount * k))))
    # an ordinary fight
    put(c, img("TOO EASY?", "section", 170), W / 2, 470, pop(t, tl.EASY + 0.75, tl.LOGO - 0.05), shake=3 if t > tl.LOGO - 0.75 else 0, t=t)
    # the logo
    if tl.LOGO <= t < tl.MENU:
        out = tl.MENU - 0.1
        put(c, img("CRAB TRIALS", "title", 190), W / 2, 300, pop(t, tl.LOGO + 0.03, out))
        put(c, img("36 CHALLENGES AND COUNTING", "sub", 60), W / 2, 465, pop(t, tl.LOGO + 0.8, out, tilt=0))
    # the sections: a title and the line under it
    for a, b, title, sub in tl.SECTIONS:
        if a <= t <= b:
            st = pop(t, a + 0.05, b - 0.05)
            su = pop(t, a + 0.4, b - 0.05, grow=0.25, tilt=0)
            if title in CENTERED:
                put(c, img(title, "section", 84), W / 2, 62, st)
                put(c, img(sub, "sub", 46), W / 2, 1012, su)
                continue
            big = title == "DEATH WISH"
            ti = img(title, "red" if big else "section", 150 if big else 104)
            put(c, ti, 80 + ti.width / 2, TITLE_Y - (20 if big else 0), st, shake=2.5 if big else 0, t=t)
            if su:
                si = img(sub, "sub", 48)
                k = min(1.0, (t - a - 0.4) / 0.25)
                put(c, si, 92 + si.width / 2 - 40 * (1 - k), TITLE_Y + 105, (1.0, su[1], 0))
    # the end card
    if t >= tl.END:
        end = tl.TOTAL + 1
        put(c, img("CRAB TRIALS", "title", 190), W / 2, 380, pop(t, tl.END + 0.05, end))
        put(c, img("A MOD FOR CRAB CHAMPIONS", "sub", 62), W / 2, 560, pop(t, tl.END + 0.8, end, tilt=0))
        put(c, img("Needs UE4SS 4.0.0", "sub", 44), W / 2, 660, pop(t, tl.END + 1.5, end, tilt=0))
    # white flashes
    for at, strength in tl.FLASHES:
        if at <= t < at + 0.35:
            k = 1 - (t - at) / 0.35
            c.alpha_composite(Image.new("RGBA", (W, H), (255, 255, 255, int(255 * strength * k * k))))
    # fades
    if t < tl.FADE_IN:
        c.alpha_composite(Image.new("RGBA", (W, H), (0, 0, 0, int(255 * (1 - t / tl.FADE_IN)))))
    if t > tl.TOTAL - tl.FADE_OUT:
        c.alpha_composite(Image.new("RGBA", (W, H), (0, 0, 0, int(255 * min(1.0, (t - (tl.TOTAL - tl.FADE_OUT)) / tl.FADE_OUT)))))
    return c
