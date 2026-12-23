"""python sheet.py <scene> [step]: a contact sheet of out/raw_<scene>.mkv, one frame every <step> seconds (default 5),
with the time on each, to out/sheet_<scene>.png."""
import os, subprocess, sys, tempfile
from PIL import Image, ImageDraw
HERE = os.path.dirname(os.path.abspath(__file__))
scene, step = sys.argv[1], float(sys.argv[2]) if len(sys.argv) > 2 else 5
src = os.path.join(HERE, "out", f"raw_{scene}.mkv")
import re
FF = os.environ.get("FFMPEG", "ffmpeg")
info = subprocess.run([FF, "-i", src], capture_output=True, text=True).stderr
h, m, sec = re.search(r"Duration: (\d+):(\d+):([\d.]+)", info).groups()
dur = int(h) * 3600 + int(m) * 60 + float(sec)
tmp = tempfile.mkdtemp()
ims, t = [], step / 2
while t < dur:
    f = os.path.join(tmp, f"{t:.1f}.png")
    subprocess.run([FF, "-v", "error", "-ss", str(t), "-i", src, "-frames:v", "1", "-vf", "scale=400:-1", "-y", f])
    if os.path.exists(f):
        im = Image.open(f).convert("RGB"); ImageDraw.Draw(im).text((4, 4), f"{t:.0f}s", fill=(255, 255, 0)); ims.append(im)
    t += step
W, H = ims[0].size; cols = 5; rows = (len(ims) + cols - 1) // cols
out = Image.new("RGB", (W * cols, H * rows))
for i, im in enumerate(ims): out.paste(im, ((i % cols) * W, (i // cols) * H))
out.save(os.path.join(HERE, "out", f"sheet_{scene}.png")); print(len(ims), "frames")
