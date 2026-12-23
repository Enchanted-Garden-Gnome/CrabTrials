"""The Nexus Mods page's pictures, from the trailer's recordings: out/nexus/ gets 1-main.jpg (the main image), one
captioned 1920x1080 picture per feature and header-1300x372.jpg.

    python trailer/nexus.py
"""
import os
import subprocess
from PIL import Image, ImageDraw, ImageFilter
from cut import OUT, FFMPEG
from style import style

W, H = 1920, 1080
HW, HH = 1300, 372
DEST = os.path.join(OUT, "nexus")
HORDE = ("four", 27.65)

# file, recording, seconds into it, title, line, where: "low" (over a dark bottom) or "around" (above and below the menu)
SHOTS = [
    ("2-menu", "three", 14.0, "STACK THEM", "Pick one, or stack several", "around"),
    ("3-death-wish", "six", 67.4, "DEATH WISH", "Every island is a Death Wish island", "low"),
    ("4-no-shooting", "one", 137.0, "NO SHOOTING", "Your gun does nothing", "low"),
    ("5-teflon", "six", 22.2, "TEFLON", "Take 1000 damage and you die", "low"),
    ("6-spin-cycle", "four", 65.4, "SPIN CYCLE", "Spiral Shot. Chaotic Shot. Good luck.", "low"),
    ("7-no-cheating", "five", 67.0, "NO CHEATING", "Banned items can't be picked up", "low", (420, 190, 1280)),
    ("8-medals", "three", 17.6, "WIN MEDALS", "From Bronze to Prismatic", "around"),
]


def grab(clip, at, crop=None):
    path = os.path.join(DEST, "_frame.png")
    zoom = "crop={2}:{2}*9/16:{0}:{1},".format(*crop) if crop else ""
    subprocess.run([FFMPEG, "-hide_banner", "-loglevel", "error", "-y", "-ss", f"{at:.3f}", "-i", os.path.join(OUT, f"raw_{clip}.mkv"),
                    "-frames:v", "1", "-vf", f"delogo=x=1:y=1:w=70:h=18,{zoom}scale={W}:{H}:flags=lanczos,"
                    "eq=contrast=1.05:saturation=1.1", path], check=True)
    im = Image.open(path).convert("RGBA")
    os.remove(path)
    return im


def shade(im, amount):
    """Darkens the picture by amount(y) (0-1), so a text reads on it."""
    g = Image.new("L", (1, im.height))
    for y in range(im.height):
        g.putpixel((0, y), int(255 * amount(y / im.height)))
    dark = Image.new("RGBA", im.size, (0, 0, 0, 255))
    dark.putalpha(g.resize(im.size))
    im.alpha_composite(dark)


def put(im, text, cx, cy):
    im.alpha_composite(text, (round(cx - text.width / 2), round(cy - text.height / 2)))


def save(im, name):
    im.convert("RGB").save(os.path.join(DEST, name + ".jpg"), quality=93)
    print(name)


def header():
    """Nexus lays its own title and buttons over the bottom (wide page) or the left side (narrow page): the name
    goes to the top right."""
    im = grab(*HORDE)
    band = round(W / 3.5)
    im = im.crop((0, 435, W, 435 + band)).resize((HW, HH), Image.LANCZOS)
    title, line = style("CRAB TRIALS", "title", 84), style("36 CHALLENGES AND COUNTING", "sub", 27)
    cx, cy = HW - title.width / 2 - 6, 78
    glow = Image.new("L", (HW, HH), 0)
    ImageDraw.Draw(glow).ellipse((cx - 380, cy - 130, cx + 380, cy + 150), fill=165)
    dark = Image.new("RGBA", (HW, HH), (0, 0, 0, 255))
    dark.putalpha(glow.filter(ImageFilter.GaussianBlur(45)))
    im.alpha_composite(dark)
    put(im, title, cx, cy)
    put(im, line, cx, cy + 78)
    save(im, "header-1300x372")


def main():
    os.makedirs(DEST, exist_ok=True)
    im = grab(*HORDE)
    shade(im, lambda y: 0.6 * max(0.0, 1 - y / 0.5) ** 1.3)
    put(im, style("CRAB TRIALS", "title", 196), W / 2, 165)
    put(im, style("36 CHALLENGES AND COUNTING", "sub", 72), W / 2, 345)
    save(im, "1-main")
    for name, clip, at, title, line, where, *crop in SHOTS:
        im = grab(clip, at, *crop)
        if where == "around":
            put(im, style(title, "section", 84), W / 2, 62)
            put(im, style(line, "sub", 48), W / 2, 1012)
        else:
            shade(im, lambda y: 0.7 * max(0.0, (y - 0.55) / 0.45) ** 1.4)
            red = title == "DEATH WISH"
            a, b = style(title, "red" if red else "section", 130), style(line, "sub", 52)
            put(im, a, 70 + a.width / 2, 770)
            put(im, b, 82 + b.width / 2, 890)
        save(im, name)
    header()


if __name__ == "__main__":
    main()
