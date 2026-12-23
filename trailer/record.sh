#!/usr/bin/env bash
# Films scenes of the trailer in the real game (film.lua plays them):
#
#   trailer/record.sh <name> "<scene> <scene> ..."     e.g.  trailer/record.sh fights "easy aura teflon"
#   trailer/record.sh --restore                        after a run that was killed before it cleaned up
#
# The game runs in a 1920x1080 window (RES="2560 1440" for another size), with every other mod that has an
# enabled.txt switched off for the time. Only the window's part of the screen is filmed, and it is blacked
# out wherever another window was in front, so leave the mouse and keyboard alone. Your saves, settings
# files, records, recordings and mod folders are backed up first and put back at the end.
# Output in trailer/out: raw_<name>.mkv and marks_<name>.txt (seconds into the film, what happened).
# Needs ffmpeg and Python with Pillow and numpy. CRAB_WIN64: the game's Binaries/Win64 folder.
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"; REPO="$(cd "$HERE/.." && pwd)"; OUT="$HERE/out"; B="$OUT/backup"
WIN64="${CRAB_WIN64:-/c/Program Files (x86)/Steam/steamapps/common/Crab Champions/CrabChampions/Binaries/Win64}"
EXE=CrabChampions-Win64-Shipping.exe; MODS="$WIN64/ue4ss/Mods"; LOG="$WIN64/ue4ss/UE4SS.log"
SAVED="$LOCALAPPDATA/CrabChampions/Saved"; MOD="$MODS/CrabTrials"
running() { tasklist //FI "IMAGENAME eq $EXE" //FO CSV //NH 2>/dev/null | grep -qi "$EXE"; }
ps1() { powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "$HERE/$1")" "${@:2}"; }
folders() { printf '%s\t%s\n' SaveGames "$SAVED/SaveGames" ini "$SAVED/Config/WindowsNoEditor" trials "$SAVED/CrabTrials" \
  demos "$SAVED/Demos" mod "$MOD"; }
restore() {
  [ -f "$B/complete" ] || { echo "no complete backup: nothing was changed back" >&2; return 1; }
  local bad=0 name dir m
  while IFS=$'\t' read -r name dir; do
    if [ -d "$B/$name" ]; then
      diff -rq "$dir" "$B/$name" >/dev/null 2>&1 && continue
      rm -rf "$dir"; cp -a "$B/$name" "$dir"; diff -rq "$dir" "$B/$name" || bad=1
    elif [ -f "$B/no_$name" ]; then rm -rf "$dir"; fi
  done < <(folders)
  while read -r m; do : > "$MODS/$m/enabled.txt"; cp -p "$B/enabled/$m.txt" "$MODS/$m/enabled.txt" || bad=1; done < "$B/enabled/list"
  cp -p "$B/UE4SS.log" "$LOG" || bad=1
  [ $bad = 0 ] && { rm -rf "$B"; echo "your files are back as they were"; } || echo "RESTORE FAILED: the backup is in $B" >&2
  return $bad
}
running && { echo "the game is open: close it first" >&2; exit 2; }
[ "${1:-}" = --restore ] && { restore; exit $?; }
[ -e "$B" ] && { echo "an earlier run did not clean up: trailer/record.sh --restore" >&2; exit 2; }
NAME="${1:?name}"; SCENES="${2:?scenes}"; read -r RX RY <<< "${RES:-1920 1080}"

mkdir -p "$B/enabled"
while IFS=$'\t' read -r name dir; do
  if [ -d "$dir" ]; then cp -a "$dir" "$B/$name" && diff -rq "$dir" "$B/$name" >/dev/null || { echo "could not back up $dir" >&2; exit 2; }
  else : > "$B/no_$name"; fi
done < <(folders)
cp -p "$LOG" "$B/UE4SS.log"
for m in "$MODS"/*/enabled.txt; do m="$(basename "$(dirname "$m")")"; [ "$m" = CrabTrials ] && continue; cp -p "$MODS/$m/enabled.txt" "$B/enabled/$m.txt"; echo "$m"; done > "$B/enabled/list"
: > "$B/complete"
finish() {
  trap - EXIT INT TERM
  taskkill //IM "$EXE" //F >/dev/null 2>&1; taskkill //IM CrashReportClient.exe //F >/dev/null 2>&1
  for _ in 1 2 3 4 5 6 7 8 9 10; do running || break; sleep 1; done
  restore
}
trap finish EXIT; trap 'exit 130' INT TERM

while read -r m; do rm -f "$MODS/$m/enabled.txt"; done < "$B/enabled/list"
rm -rf "$MOD/Scripts"; cp -r "$REPO/CrabTrials/Scripts" "$MOD/Scripts"
cp "$HERE/film.lua" "$MOD/Scripts/game/selftest.lua"
sed -i 's/polishTest = flag.polish,/popups = d.popups, popupItem = d.popupItem, &/' "$MOD/Scripts/game/devtools.lua"
: > "$MOD/debug_selftest.txt"; echo "$SCENES" > "$MOD/film.txt"; cp "$HERE/text/lines.txt" "$MOD/lines.txt" 2>/dev/null
rm -f "$MOD/hold.txt" "$SAVED/CrabTrials/run.lua" "$OUT/raw_$NAME.mkv" "$OUT/marks_$NAME.txt"
: > "$LOG"
( cd "$WIN64" && SteamAppId=774801 SteamGameId=774801 "./$EXE" -windowed "-ResX=$RX" "-ResY=$RY" >/dev/null 2>&1 & )
for _ in $(seq 1 240); do grep -aq "FILM - settle" "$LOG" && break; sleep 0.5; done
grep -aq "FILM - settle" "$LOG" || { echo "the game did not get to the lobby"; tail -5 "$LOG"; exit 1; }
read -r x y w h <<< "$(ps1 window_rect.ps1 | tr -d '\r')"; echo "filming ${w}x$h at $x,$y"
ps1 foreground.ps1 -Out "$(cygpath -w "$OUT/front_$NAME.txt")" &
ps1 keys.ps1 -File "$(cygpath -w "$MOD/hold.txt")" &
date +%s.%N > "$OUT/start_$NAME.txt"; begun=$(date +%s); shots=0
( while running && ! grep -aqE "FILM (DONE|FAILED)" "$LOG" && [ $(( $(date +%s) - begun )) -lt "${TIMEOUT:-420}" ]; do sleep 0.3
    n=$(grep -ac "FILM SHOT" "$LOG")
    if [ "$n" -gt "$shots" ]; then shots=$n; pic=$(grep -a "FILM SHOT" "$LOG" | tail -1 | tr -d '\r' | awk '{print $NF}')
      powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "$REPO/tools/capture_window.ps1")" -Out "$(cygpath -w "$OUT/$pic.png")" >/dev/null 2>&1 </dev/null; fi
  done; echo q ) | \
  ffmpeg -hide_banner -loglevel error -f gdigrab -framerate 60 -offset_x "$x" -offset_y "$y" -video_size "${w}x$h" -draw_mouse 0 \
    -i desktop -c:v h264_nvenc -preset p4 -rc constqp -qp 14 -pix_fmt yuv420p "$OUT/raw_$NAME.mkv"
cp "$LOG" "$OUT/log_$NAME.txt"
taskkill //IM "$EXE" //F >/dev/null 2>&1; sleep 1
python "$(cygpath -w "$HERE/blackout.py")" "$(cygpath -w "$OUT/raw_$NAME.mkv")" "$(cygpath -w "$OUT/start_$NAME.txt")" "$(cygpath -w "$OUT/front_$NAME.txt")"
python - "$(cygpath -w "$OUT")" "$NAME" <<'P'
import datetime, re, sys
out, name = sys.argv[1:]
start = float(open(f"{out}/start_{name}.txt").read())
with open(f"{out}/marks_{name}.txt", "w") as f:
    for line in open(f"{out}/log_{name}.txt", encoding="utf-8", errors="replace"):
        m = re.match(r"\[([\d-]+ [\d:.]+)\].*FILM (.*)", line)
        if m:
            t = datetime.datetime.strptime(m[1][:26], "%Y-%m-%d %H:%M:%S.%f").timestamp() - start
            f.write(f"{t:.2f} {m[2].strip()}\n")
P
grep -E "CLIP|DONE|FAILED|error|enemies|no scene| on: " "$OUT/marks_$NAME.txt"
grep -a "\[CrabTrials\].*error" "$LOG" | head -5; ls -la "$OUT/raw_$NAME.mkv"
grep -q DONE "$OUT/marks_$NAME.txt"
