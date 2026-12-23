"""Cuts the trailer (timeline.py) from the recordings, with the texts (cards.py) and the music (music.py).

    python trailer/cut.py     out/trailer_full.mp4 and out/trailer_discord.mp4 (under 10 MB)

EDL: (trailer time, length, recording, seconds into it, speed[, (x, y, width) to zoom in on]).
"""
import os
import subprocess
from concurrent.futures import ProcessPoolExecutor, ThreadPoolExecutor
import timeline as tl

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "out")
FFMPEG = "ffmpeg"
LIMIT_MB = 9.3 # (Discord takes 10 without Nitro)
AUDIO_KBPS = 96

EDL = [
    (0.0, 3.0, "three", 43.4, 1.0),       # an ordinary fight
    (3.0, 4.5, "four", 27.55, 0.5) ,       # a horde behind the logo
    (7.5, 4.5, "three", 6.3, 1.72),       # the menu
    (12.0, 3.0, "one", 135.3, 1.0),       # No Shooting
    (15.0, 3.0, "three", 70.9, 1.0),      # Aura Rizzler
    (18.0, 3.0, "two", 10.8, 1.0),        # Rebind Roulette
    (21.0, 3.0, "six", 21.3, 1.0),         # Teflon
    (24.0, 3.0, "four", 63.7, 1.0),       # Spin Cycle
    (27.0, 3.0, "five", 65.2, 1.0, (420, 190, 1280)),       # an item that can't be picked up
    (30.0, 6.0, "six", 62.1, 1.0),         # Death Wish
    (36.0, 2.0, "three", 24.6, 1.0),      # the popup
    (38.0, 2.5, "three", 17.0, 1.0),      # the records
    (40.5, 3.75, "four", 33.7, 0.5),      # the end card
    (44.25, 3.75, "six", 101.9, 0.5),
]


def run(args):
    subprocess.run([FFMPEG, "-hide_banner", "-loglevel", "error", "-y"] + args, check=True)


def card(k):
    import cards
    return cards.frame(k / tl.FPS).tobytes()


def build():
    seg_dir = os.path.join(OUT, "segments")
    os.makedirs(seg_dir, exist_ok=True)
    grade = "eq=contrast=1.05:saturation=1.1:gamma=0.98,vignette=PI/7"
    names, jobs, t = [], [], 0.0
    for i, (at, length, clip, offset, speed, *zoom) in enumerate(sorted(EDL)):
        assert abs(at - t) < 1e-6, f"gap or overlap at {at} (expected {t})"
        frames = round((at + length) * tl.FPS) - round(at * tl.FPS)
        video, s = os.path.join(OUT, f"raw_{clip}.mkv"), offset
        f = os.path.join(seg_dir, f"p{i:03d}.mp4")
        crop = "crop={2}:{2}*9/16:{0}:{1},".format(*zoom[0]) if zoom else ""
        jobs.append(["-ss", f"{s:.3f}", "-t", f"{length * speed + 0.3:.3f}", "-i", video,
             "-vf", f"setpts=PTS/{speed},delogo=x=1:y=1:w=70:h=18,{crop}scale={tl.W}:{tl.H}:flags=lanczos,fps={tl.FPS},{grade}",
             "-frames:v", str(frames), "-an", "-c:v", "libx264", "-crf", "12", "-pix_fmt", "yuv420p", f])
        names.append(f)
        t = at + length
    assert abs(t - tl.TOTAL) < 1e-6, f"the EDL ends at {t}, the timeline at {tl.TOTAL}"
    with ThreadPoolExecutor(4) as pool:
        list(pool.map(run, jobs))
    lst = os.path.join(seg_dir, "list.txt")
    with open(lst, "w") as fh:
        for f in names:
            fh.write(f"file '{f.replace(os.sep, '/')}'\n")
    footage = os.path.join(OUT, "footage.mp4")
    run(["-f", "concat", "-safe", "0", "-i", lst, "-c:v", "libx264", "-crf", "12", "-r", str(tl.FPS), "-pix_fmt", "yuv420p", footage])
    master = os.path.join(OUT, "master.mov")
    p = subprocess.Popen([FFMPEG, "-hide_banner", "-loglevel", "error", "-y", "-i", footage,
                          "-f", "rawvideo", "-pix_fmt", "rgba", "-s", f"{tl.W}x{tl.H}", "-r", str(tl.FPS), "-i", "-",
                          "-i", os.path.join(OUT, "music.wav"),
                          "-filter_complex", "[0:v][1:v]overlay=format=auto,format=yuv420p[v]", "-map", "[v]", "-map", "2:a",
                          "-t", f"{tl.TOTAL}", "-c:v", "libx264", "-crf", "10", "-preset", "medium", "-c:a", "pcm_s16le", master],
                         stdin=subprocess.PIPE)
    n = int(tl.TOTAL * tl.FPS)
    with ProcessPoolExecutor(6) as pool:
        for a in range(0, n, 60): # (60 frames at a time: a picture is 8 MB)
            for data in pool.map(card, range(a, min(n, a + 60)), chunksize=5):
                p.stdin.write(data)
    p.stdin.close()
    p.wait()
    # the full-quality trailer
    full = os.path.join(OUT, "trailer_full.mp4")
    run(["-i", master, "-c:v", "libx264", "-preset", "slow", "-crf", "17", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k",
         "-movflags", "+faststart", full])
    # a Discord copy under 10 MB, two passes
    kbps = int(LIMIT_MB * 8 * 1024 / tl.TOTAL - AUDIO_KBPS)
    small = os.path.join(OUT, "trailer_discord.mp4")
    passlog = os.path.join(OUT, "pass")
    common = ["-i", master, "-c:v", "libx264", "-preset", "veryslow", "-tune", "film",
              "-b:v", f"{kbps}k", "-maxrate", f"{int(kbps * 1.6)}k", "-bufsize", f"{kbps * 2}k", "-pix_fmt", "yuv420p", "-passlogfile", passlog]
    run(common + ["-pass", "1", "-an", "-f", "mp4", "NUL" if os.name == "nt" else os.devnull])
    run(common + ["-pass", "2", "-c:a", "aac", "-b:a", f"{AUDIO_KBPS}k", "-movflags", "+faststart", small])
    for f in (full, small):
        print(f"wrote {f}: {os.path.getsize(f) / 1048576:.1f} MB")


if __name__ == "__main__":
    build()
