"""The trailer's structure, read by music.py, cards.py and cut.py. Seconds, on a grid of 160 beats a minute
(a beat is 0.375 s, a bar 1.5 s = 45 frames)."""
FPS, W, H = 30, 1920, 1080
BEAT = 0.375
BAR = 4 * BEAT


def bar(n):
    return n * BAR


EASY = bar(0)       # an ordinary fight: "TOO EASY?"
LOGO = bar(2)       # the name
MENU = bar(5)       # the menu
TRIALS = bar(8)     # one challenge after another, two bars each
LOCKED = bar(18)    # a banned item
DEATH = bar(20)     # Death Wish, the climax
MEDALS = bar(24)    # popup and records
END = bar(27)       # the end card
TOTAL = bar(32)

# start, end, title, line under it
SECTIONS = [
    (bar(5), bar(8), "PRESS F5", "Pick one, or stack several"),
    (bar(8), bar(10), "NO SHOOTING", "Your gun does nothing"),
    (bar(10), bar(12), "AURA RIZZLER", "Only perks and relics do damage"),
    (bar(12), bar(14), "REBIND ROULETTE", "New movement keys on every island"),
    (bar(14), bar(16), "TEFLON", "Take 1000 damage and you die"),
    (bar(16), bar(18), "SPIN CYCLE", "Spiral Shot. Chaotic Shot. Good luck."),
    (bar(18), bar(20), "NO CHEATING", "Banned items can't be picked up"),
    (bar(20), bar(24), "DEATH WISH", "Every island is a Death Wish island"),
    (bar(24), bar(27), "WIN MEDALS", "From Bronze to Prismatic"),
]
FADE_IN, FADE_OUT = 0.25, 1.2
FLASHES = [(LOGO, 0.6), (DEATH, 0.5), (END, 0.5)] + [(s[0], 0.2) for s in SECTIONS]
DIM = [(LOGO, MENU, 0.25), (END, TOTAL, 0.4)]
