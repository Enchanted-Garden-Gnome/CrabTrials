# Trailer and page pictures

The scripts that film the mod in the real game and turn the recordings into the trailer and the Nexus Mods page's
pictures. You don't need any of this to play or to add a challenge.

You need Windows, Git Bash, ffmpeg, Python with numpy, scipy and Pillow, and the game with UE4SS and Crab Trials
installed. Close the game first, and don't use the PC while it films: the game window has to stay in front.

```
trailer/record.sh one "menu easy noshooting"   # films scenes from film.lua into trailer/out/raw_one.mkv
python trailer/music.py                        # the music, synthesized: out/music.wav
python trailer/cut.py                          # out/trailer_full.mp4 and out/trailer_discord.mp4 (under 10 MB)
python trailer/nexus.py                        # out/nexus/: the page's pictures
```

`record.sh` backs up your saves, records and mod folder before it starts, and puts them back and compares them when
it's done. If it was stopped halfway, run `trailer/record.sh --restore`.

| File | What it does |
|---|---|
| `film.lua` | Plays the scenes in the game: which challenges are on, the island, the weapon, the camera |
| `timeline.py` | When each part starts, on the music's beat. Read by the three below |
| `music.py`, `cards.py`, `cut.py` | The music, the titles, and which recording is shown when |
| `text.py`, `style.py`, `text/` | The titles' letters, taken from the game's own font, and their colours |
| `sheet.py` | A contact sheet of a recording, to pick moments from |

Everything in `trailer/out/` is ignored by git.
