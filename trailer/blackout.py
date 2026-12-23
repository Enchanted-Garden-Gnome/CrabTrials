"""Blacks out the parts of a recording where the game was not the window in front (record.sh runs it).

    python blackout.py raw.mkv start.txt front.txt

start.txt holds when the capture began (unix seconds); front.txt has "<unix seconds> 1|0" lines from
foreground.ps1. The recording is re-encoded in place, with black wherever a 0 was seen (plus half a second
either side) and everything after the last line (the game had closed; the capture still ran on the desktop).
"""
import os
import subprocess
import sys

FFMPEG = os.environ.get("FFMPEG", "ffmpeg")
video, start_file, front_file = sys.argv[1:4]
start = float(open(start_file).read().strip())
spans, current, last = [], None, 0.0
for line in open(front_file):
    parts = line.split()
    if len(parts) != 2:
        continue
    t, front = float(parts[0]) - start, parts[1] == "1"
    last = t
    if not front and current is None:
        current = t
    elif front and current is not None:
        spans.append((current, t))
        current = None
if current is not None:
    spans.append((current, 1e9))
spans.append((last, 1e9))  # (after the game closed)
enable = "+".join(f"between(t,{max(0, a - 0.5):.2f},{b + 0.5:.2f})" for a, b in spans)
tmp = video + ".tmp.mkv"
subprocess.run([FFMPEG, "-hide_banner", "-loglevel", "error", "-y", "-i", video, "-vf",
                f"drawbox=x=0:y=0:w=iw:h=ih:color=black:t=fill:enable='{enable}'",
                "-c:v", "libx264", "-preset", "ultrafast", "-crf", "14", "-pix_fmt", "yuv420p", tmp], check=True)
os.replace(tmp, video)
print(f"blackout: {len(spans)} stretch(es) blacked out:", ", ".join(f"{a:.1f}-{b:.1f} s" for a, b in spans))
