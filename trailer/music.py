"""The trailer's soundtrack: original surf rock in E minor at 160 beats a minute, synthesised from scratch (no
samples): twangy tremolo-picked lead guitar, chopped rhythm guitar, bass, a surf beat, combo organ, all through a
spring reverb. It follows timeline.py's parts. Writes out/music.wav (44.1 kHz stereo).

    python music.py
"""
import os
import wave
import numpy as np
from scipy.signal import butter, sosfilt, lfilter, fftconvolve
import timeline as tl

SR = 44100
N = int(tl.TOTAL * SR)
rng = np.random.default_rng(36)
S16 = tl.BEAT / 4
S8 = tl.BEAT / 2
buses = {k: np.zeros((2, N + SR * 4)) for k in ("lead", "rhythm", "bass", "drums", "organ", "fx")}
NAMES = {"C": 0, "C#": 1, "D": 2, "D#": 3, "E": 4, "F": 5, "F#": 6, "G": 7, "G#": 8, "A": 9, "A#": 10, "B": 11}


def hz(name, up=0):
    return 440 * 2 ** ((NAMES[name[:-1]] + 12 * (int(name[-1]) + 1) + up - 69) / 12)


def filt(x, kind, f, order=2):
    return sosfilt(butter(order, f, kind, fs=SR, output="sos"), x)


def place(bus, sig, at, gain=1.0, pan=0.0):
    i = int(round(at * SR))
    n = min(len(sig), buses[bus].shape[1] - i)
    if n <= 0:
        return
    buses[bus][0, i:i + n] += sig[:n] * gain * np.cos((pan + 1) * np.pi / 4) * 1.414
    buses[bus][1, i:i + n] += sig[:n] * gain * np.sin((pan + 1) * np.pi / 4) * 1.414


# ---------------------------------------------------------------- instruments
def string(f, dur, picks, damp=0.5, ring=0.996, bright=5200, spot=0.13):
    """A plucked string (Karplus-Strong): picks is a list of (seconds, strength); it is damped at the end."""
    period = SR / f
    whole = int(period - damp)
    ratio = (whole + damp) / period          # (the loop's length is a whole number: retuned by resampling)
    n = int((dur + 0.08) * SR * ratio) + 2
    x = np.zeros(n)
    for at, power in picks:
        i, w = int(at * SR * ratio), whole
        burst = filt(rng.uniform(-1, 1, w * 2), "low", bright)[w:]
        burst = burst - np.roll(burst, int(w * spot))   # (where the pick hits the string)
        m = min(w, n - i)
        if m > 0:
            x[i:i + m] += burst[:m] * power
    a = np.zeros(whole + 2)
    a[0], a[whole], a[whole + 1] = 1, -ring * (1 - damp), -ring * damp
    y = lfilter([1.0], a, x)
    y = np.interp(np.arange(int((dur + 0.08) * SR)) * ratio, np.arange(n), y)
    tail = int(0.08 * SR)
    y[-tail:] *= np.linspace(1, 0, tail) ** 2
    return y


def lead(name, at, eighths, gain=1.0, pan=-0.12, tremolo=True, up=0, bend=0.0):
    dur = eighths * S8
    f = hz(name, up)
    picks = [(k * S16, 1.0 if k % 2 == 0 else 0.72) for k in range(int(round(dur / S16)))] if tremolo else [(0, 1.0)]
    y = string(f, dur - 0.012, picks, damp=0.32, ring=0.9965, bright=7000, spot=0.11)
    if bend:                                  # (the tremolo arm)
        t = np.arange(len(y)) / SR
        depth = bend * np.minimum(1, t / 0.35)
        y = np.interp(np.arange(len(y)) + depth * SR * np.sin(2 * np.pi * 5.4 * t) / (2 * np.pi * 5.4), np.arange(len(y)), y)
    place("lead", y, at, gain, pan)


def chop(names, at, length=0.09, gain=1.0, pan=0.35, up=0):
    """A muted chord on the rhythm guitar."""
    for k, name in enumerate(names):
        place("rhythm", string(hz(name, up), length, [(0, 1.0)], damp=0.5, ring=0.985, bright=4200), at + k * 0.004, gain, pan)


def strum(names, at, dur, gain=1.0, pan=0.0, bend=0.0, spread=0.018):
    for k, name in enumerate(names):
        y = string(hz(name), dur, [(0, 1.0)], damp=0.35, ring=0.9985, bright=5200)
        if bend:
            t = np.arange(len(y)) / SR
            y = np.interp(np.arange(len(y)) + bend * SR * np.sin(2 * np.pi * 5 * t) / (2 * np.pi * 5), np.arange(len(y)), y)
        place("lead", y, at + k * spread, gain, pan + 0.1 * (k % 2 * 2 - 1))


def bass(name, at, eighths, gain=1.0, up=0):
    dur, f = eighths * S8 - 0.02, hz(name, up)
    t = np.arange(int((dur + 0.08) * SR)) / SR
    y = string(f, dur, [(0, 1.0)], damp=0.5, ring=0.995, bright=1500, spot=0.2)
    y = y + 0.9 * np.sin(2 * np.pi * f * t) * np.exp(-t / 0.5) * np.minimum(1, t / 0.004) * np.clip((dur + 0.08 - t) / 0.08, 0, 1)
    place("bass", y, at, gain)


def kick(at, g=1.0):
    t = np.arange(int(0.3 * SR)) / SR
    y = np.sin(2 * np.pi * np.cumsum(48 + 95 * np.exp(-t / 0.022)) / SR) * np.exp(-t / 0.1)
    place("drums", y + filt(rng.standard_normal(len(t)), "high", 2500) * np.exp(-t / 0.004) * 0.2, at, 0.95 * g)


def snare(at, g=1.0):
    t = np.arange(int(0.28 * SR)) / SR
    y = filt(rng.standard_normal(len(t)), "band", [1400, 9000]) * np.exp(-t / 0.075) * 0.75
    y += (np.sin(2 * np.pi * 205 * t) + 0.6 * np.sin(2 * np.pi * 330 * t)) * np.exp(-t / 0.045) * 0.5
    place("drums", y, at, 0.8 * g, 0.05)


def tom(at, f, g=1.0, pan=0.0):
    t = np.arange(int(0.4 * SR)) / SR
    y = np.sin(2 * np.pi * np.cumsum(f * (1 + 0.5 * np.exp(-t / 0.03))) / SR) * np.exp(-t / 0.13)
    place("drums", y + filt(rng.standard_normal(len(t)), "band", [300, 3000]) * np.exp(-t / 0.012) * 0.35, at, 0.8 * g, pan)


def ride(at, g=1.0, long=False):
    t = np.arange(int((0.35 if long else 0.09) * SR)) / SR
    y = filt(rng.standard_normal(len(t)), "high", 7000) * np.exp(-t / (0.11 if long else 0.02))
    place("drums", y, at, 0.26 * g, 0.3)


def crash(at, g=1.0):
    t = np.arange(int(2.2 * SR)) / SR
    place("drums", filt(rng.standard_normal(len(t)), "high", 3500) * np.exp(-t / 0.55) * np.minimum(1, t / 0.002), at, 0.36 * g, -0.3)


def clap(at, g=1.0):
    t = np.arange(int(0.18 * SR)) / SR
    env = sum(np.exp(-np.abs(t - d) / 0.004) * (t >= d) for d in (0, 0.011, 0.023)) + np.exp(-t / 0.05) * 0.5
    place("drums", filt(rng.standard_normal(len(t)), "band", [900, 3500]) * env, at, 0.4 * g, -0.2)


def organ(names, at, dur, gain=1.0, up=0):
    """A combo organ with a fast vibrato."""
    t = np.arange(int(dur * SR)) / SR
    y = np.zeros(len(t))
    for name in names:
        ph = 2 * np.pi * hz(name, up) * (t + 0.00022 * np.sin(2 * np.pi * 6.3 * t))
        for h, a in ((1, 1.0), (2, 0.7), (3, 0.35), (4, 0.4), (6, 0.15), (8, 0.12)):
            y += a * np.sin(ph * h)
    place("organ", y * np.minimum(1, np.minimum(t / 0.01, (dur - t) / 0.04)) / len(names), at, gain, 0.15)


def slide(at, top="E5", bottom="E2", dur=0.75, gain=1.0):
    """The pick sliding down the low string: the surf guitar's dive."""
    t = np.arange(int(dur * SR)) / SR
    f = hz(top) * (hz(bottom) / hz(top)) ** (t / dur) ** 0.8
    ph = np.cumsum(f) / SR
    y = (2 * (ph % 1) - 1) * 0.5 + 0.35 * filt(rng.standard_normal(len(t)), "band", [1200, 5000])
    trem = 0.6 + 0.4 * np.sign(np.sin(2 * np.pi * t / S16))
    place("lead", filt(y, "low", 3800) * trem * np.minimum(1, np.minimum(t / 0.01, (dur - t) / 0.05)), at, gain, 0.1)


# ---------------------------------------------------------------- patterns
def beat(b, n=1, ride_g=1.0, fill=False, claps=False):
    """The surf beat: kick on 1 and 3, snare on 2, the "and" of 2, and 4. fill: toms on the last two beats."""
    for k in range(n):
        s = tl.bar(b + k)
        last = fill and k == n - 1
        for e in range(8):
            if not (last and e >= 4):
                ride(s + e * S8, ride_g * (1.0 if e % 2 == 0 else 0.6), long=e % 4 == 2)
        kick(s), kick(s + 4 * S8), kick(s + 5 * S8, 0.6)
        snare(s + 2 * S8), snare(s + 3 * S8, 0.75)
        if last:
            for j, f in enumerate((210, 210, 160, 160, 125, 125, 95, 95)):
                tom(s + 4 * S8 + j * S16, f, 0.8 + 0.05 * j, 0.4 - 0.1 * j)
        else:
            snare(s + 6 * S8)
        if claps:
            clap(s + 2 * S8), clap(s + 6 * S8)


def melody(b, notes, gain=1.0, up=0, pan=-0.12, bend=0.0):
    """notes: "E4:2 F#4:1 ..." (length in eighths; "-" is a rest), from bar b on."""
    at = tl.bar(b)
    for item in notes.split():
        name, n = item.split(":")
        n = float(n)
        if name != "-":
            lead(name, at, n, gain, pan, up=up, bend=bend if n >= 3 else 0.0)
        at += n * S8


CHORDS = {"Em": ("E3", "G3", "B3"), "C": ("C3", "E3", "G3"), "Am": ("A2", "C3", "E3"), "B7": ("B2", "D#3", "A3"),
          "G": ("G2", "B2", "D3"), "D": ("D3", "F#3", "A3"), "F": ("F3", "A3", "C4"), "Dm": ("D3", "F3", "A3"), "E7": ("E3", "G#3", "D4")}
WALK = {"Em": "E2 E2 G2 E2 B2 E2 D3 B2", "C": "C2 C2 E2 C2 G2 C2 A2 G2", "Am": "A1 A1 C2 A1 E2 A1 G2 E2", "B7": "B1 B1 D#2 B1 F#2 B1 A2 F#2",
        "G": "G1 G1 B1 G1 D2 G1 E2 D2", "D": "D2 D2 F#2 D2 A2 D2 B2 A2", "F": "F1 F1 A1 F1 C2 F1 D2 C2", "Dm": "D2 D2 F2 D2 A2 D2 C3 A2",
        "E7": "E2 E2 G#2 E2 B2 E2 D3 B2"}


def backing(b, chords, chops=True, keys=0.0, gain=1.0):
    for k, c in enumerate(chords):
        s = tl.bar(b + k)
        for e, name in enumerate(WALK[c].split()):
            bass(name, s + e * S8, 1, 0.8 * gain)
        if chops:
            for e in (2, 3, 6):
                chop([n[:-1] + str(int(n[-1]) + 1) for n in CHORDS[c]], s + e * S8, gain=0.55 * gain)
        if keys:
            organ([n[:-1] + str(int(n[-1]) + 1) for n in CHORDS[c]], s, tl.BAR - 0.03, keys)


# ---------------------------------------------------------------- the score
THEME = ["E4:2 F#4:1 G4:2 F#4:1 E4:1 B3:1", "C4:2 E4:1 G4:2 F#4:1 E4:2", "A4:2 G4:1 F#4:2 E4:1 D#4:1 E4:1", "F#4:2 D#4:1 B3:2 C4:1 B3:2"]
RIFF = ["E3:1 E3:1 G3:1 E3:1 A3:1 E3:1 A#3:1 A3:1", "G3:1 E3:1 D3:1 E3:2 B2:1 D3:1 E3:1"]
ANSWER = ["E3:1 E3:1 G3:1 E3:1 A3:1 E3:1 A#3:1 A3:1", "B3:1.5 E4:1.5 D4:1 B3:1 A3:1 G3:1 E3:1"]

# bars 0-1: toms and one muted string, then everything stops for a moment
for e in range(14):
    lead("E2", e * S8, 1, 0.55 + 0.03 * e, tremolo=True, up=12 if e % 8 in (3, 6) else 0)
    tom(e * S8, 95 if e % 8 not in (3, 6) else 170, 0.9, -0.3 if e % 2 else 0.3)
    ride(e * S8, 0.8)
for e in (0, 4, 8, 12):
    kick(e * S8)
for j in range(4):
    snare(tl.bar(1) + 4 * S8 + j * S16, 0.45 + 0.15 * j)
slide(tl.bar(1) + 4.5 * S8, dur=0.62, gain=0.75)

# bars 2-4: the theme with the name
crash(tl.bar(2)), kick(tl.bar(2), 1.2)
melody(2, " ".join(THEME[:2]), 1.0)
melody(4, THEME[3], 1.0)
backing(2, ["Em", "C", "B7"], keys=0.16)
beat(2, 3, fill=True)

# bars 5-7: the menu, lighter: the answer to the theme, low, over bass and claps
crash(tl.bar(5), 0.7)
melody(5, "B3:3 A3:1 G3:2 F#3:2 G3:3 E3:1 C3:2 E3:2 F#3:1 A3:1 B3:1 D#4:1 F#4:1 A4:1 B4:2", 0.85, bend=0.012)
backing(5, ["Em", "C", "B7"], gain=0.9)
beat(5, 3, ride_g=0.8, claps=True, fill=True)

# bars 8-17: the riff, two bars for each challenge
for b, lines, up, chords in ((8, RIFF, 0, ["Em", "Em"]), (10, ANSWER, 0, ["Em", "Em"]), (12, RIFF, 5, ["Am", "Am"]), (14, ANSWER, 0, ["Em", "Em"])):
    crash(tl.bar(b), 0.6)
    melody(b, " ".join(lines), 1.0, up=up)
    backing(b, chords, keys=0.12 if b >= 12 else 0)
    beat(b, 2, fill=b in (10, 14))
crash(tl.bar(16), 0.6)
melody(16, "C4:1 E4:1 G4:1 E4:1 C4:1 E4:1 G4:1 A4:1 B4:1 A4:1 F#4:1 D#4:1 B3:1 D#4:1 F#4:2", 1.0, bend=0.010)
backing(16, ["C", "B7"], keys=0.14)
beat(16, 2)

# bars 18-19: stop. Single notes creep down, a rim ticks, then the drums run into the climax
for bar_, name in ((18, "E3"), (18.5, "D#3"), (19, "D3")):
    lead(name, tl.bar(bar_), 1, 1.0, tremolo=False)
    lead(name, tl.bar(bar_), 1, 0.7, tremolo=False, up=-12, pan=0.2)
    kick(tl.bar(bar_)), snare(tl.bar(bar_), 0.6), chop(["E4", "A#4"], tl.bar(bar_), gain=0.5)
    bass(name[:-1] + "2", tl.bar(bar_), 1)
for e in range(1, 12):
    ride(tl.bar(18) + e * S8, 0.7 if e % 2 else 1.0)
for j in range(8):
    tom(tl.bar(19) + 4 * S8 + j * S16, 100 + j * 16, 0.6 + 0.06 * j, 0.4 - 0.1 * j), snare(tl.bar(19) + 4 * S8 + j * S16, 0.3 + 0.08 * j)
slide(tl.bar(19) + 4 * S8, "E3", "E5", dur=0.72, gain=0.6)

# bars 20-23: the theme a fourth higher, doubled in octaves
crash(tl.bar(20)), kick(tl.bar(20), 1.2)
melody(20, " ".join(THEME), 0.95, up=5)
melody(20, " ".join(THEME), 0.6, up=-7, pan=0.25)
backing(20, ["Am", "F", "Dm", "E7"], keys=0.24)
beat(20, 4, ride_g=1.2, fill=True)
crash(tl.bar(22), 0.7)

# bars 24-26: the medals, in G major
crash(tl.bar(24))
melody(24, "B4:2 D5:1 G5:2 F#5:1 D5:1 B4:1 C5:2 E5:1 G5:2 E5:1 C5:2 D5:2 F#5:1 A5:2 F#5:1 D#5:2", 0.85)
backing(24, ["G", "C", "B7"], keys=0.2)
beat(24, 3, claps=True, fill=True)

# bars 27-31: the theme once more, and the last chord
crash(tl.bar(27)), kick(tl.bar(27), 1.2)
melody(27, " ".join(THEME[:2]), 1.0)
melody(27, " ".join(THEME[:2]), 0.45, up=12, pan=0.25)
melody(29, "B3:1 C4:1 D#4:1 E4:1 F#4:1 G4:1 A4:1 B4:1", 1.0)
backing(27, ["Em", "C", "B7"], keys=0.18)
beat(27, 3, fill=True)
crash(tl.bar(30)), kick(tl.bar(30), 1.2), snare(tl.bar(30))
strum(["E2", "B2", "E3", "G#3", "C#4", "F#4", "B4"], tl.bar(30), 2.8, 0.75, bend=0.007)
bass("E2", tl.bar(30), 14, 1.0)
organ(["E3", "G#3", "C#4"], tl.bar(30), 1.4, 0.12)


# ---------------------------------------------------------------- amplifiers, spring reverb, mix
def drive(x, k):
    return np.tanh(x * k) / np.tanh(k)


def spring(seconds=2.0, seed=1):
    """A spring tank's answer: the same click over and over, each time more smeared (the high tones arrive later)."""
    r = np.random.default_rng(seed)
    n = int(seconds * SR)
    freq = np.fft.rfftfreq(n, 1 / SR)
    spec = np.zeros(len(freq), complex)
    for k in range(1, 26):
        gap = 0.037 * k * (1 + 0.004 * r.standard_normal())
        lag = gap + 0.010 * k * np.minimum(freq / 4500, 1.0) ** 2
        spec += (0.86 ** k) * np.exp(-2j * np.pi * np.cumsum(lag) * (freq[1] - freq[0])) * (1 if k % 2 else -1)
    spec *= 1 / (1 + (freq / 4200) ** 6)
    ir = np.fft.irfft(spec, n) * np.linspace(1, 0, n)
    ir += filt(r.standard_normal(n), "band", [250, 3500]) * np.exp(-np.arange(n) / SR / 0.35) * 0.05 * np.abs(ir).max()
    return ir / np.sqrt((ir ** 2).sum())


def level(bus, rms):
    x = buses[bus]
    busy = x[:, np.abs(x).max(axis=0) > 1e-4]
    return x * rms / (np.sqrt((busy ** 2).mean()) + 1e-9)


gtr = level("lead", 0.2)
gtr = drive(gtr + 0.0, 1.5)
gtr = filt(filt(gtr, "high", 110), "low", 6500)
gtr = filt(gtr, "low", 1700, order=1) + 0.10 * filt(gtr, "band", [2000, 4000]) # (warm, with some twang left)
rhy = filt(drive(level("rhythm", 0.16), 1.3), "high", 220)
org = filt(drive(level("organ", 0.12), 1.4), "high", 200)
bas = filt(drive(level("bass", 0.2), 1.4), "low", 2600)
drm = level("drums", 0.17)
irs = np.vstack([spring(seed=1), spring(seed=2)])
wet_in = gtr + 0.8 * rhy + 0.3 * org + 0.10 * drm
wet = np.vstack([fftconvolve(wet_in[c], irs[c])[:wet_in.shape[1]] for c in (0, 1)])
wet = filt(filt(wet, "high", 200), "low", 2600, order=1)
mix = 1.0 * gtr + 1.25 * rhy + 1.1 * org + 0.85 * bas + 1.7 * drm + 0.27 * wet
mix = mix[:, :N]
mix = filt(mix, "high", 32)
# a gentle compressor over everything, then a soft limit
env = np.sqrt(filt((mix ** 2).mean(axis=0), "low", 6, order=1).clip(1e-9))
mix = mix * (np.maximum(env / 0.3, 1) ** -0.25)
mix = np.tanh(mix / np.sqrt((mix ** 2).mean()) * 0.15) # (about -14 LUFS, only the peaks are rounded)
mix *= min(1.0, 0.89 / np.abs(mix).max())
fade = int(1.0 * SR)
mix[:, -fade:] *= np.linspace(1, 0, fade) ** 1.5
os.makedirs(os.path.join(os.path.dirname(os.path.abspath(__file__)), "out"), exist_ok=True)
path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "out", "music.wav")
with wave.open(path, "wb") as w:
    w.setnchannels(2), w.setsampwidth(2), w.setframerate(SR)
    w.writeframes((mix.T * 32767).astype("<i2").tobytes())
if __name__ == "__main__":
    print("wrote", path, f"{N / SR:.1f} s")
    for k in buses:
        print(k, "rms", round(float(np.sqrt((buses[k] ** 2).mean())), 3))
