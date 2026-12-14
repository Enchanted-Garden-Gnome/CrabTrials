#!/usr/bin/env bash
# Launches the game, waits for a UE4SS.log line, takes a screenshot, then closes the game.
# A crash during start-up is retried (up to 10 launches); a crash once the mod is running is not.
#   tools/ingame_check.sh <seconds> <grep-pattern> [flag-file ...]
# Flag files are created in the installed Mods/CrabTrials/ for this run only and are always
# removed again on exit (even on failure or Ctrl-C). Never sends mouse or keyboard input.
# CRAB_WIN64: the game's Binaries/Win64 folder (default: Steam's standard install path).
# CHECK_OUT_DIR: where screenshots go (default: .screenshots/ in this repository, ignored by git).
set -uo pipefail
SECONDS_MAX="${1:?seconds}"; PATTERN="${2:?pattern}"; shift 2
WIN64="${CRAB_WIN64:-/c/Program Files (x86)/Steam/steamapps/common/Crab Champions/CrabChampions/Binaries/Win64}"
MOD="$WIN64/ue4ss/Mods/CrabTrials"
LOGFILE="$WIN64/ue4ss/UE4SS.log"
CRASHES="$LOCALAPPDATA/CrabChampions/Saved/Crashes"
OUT_DIR="${CHECK_OUT_DIR:-$(cd "$(dirname "$0")/.." && pwd)/.screenshots}"
mkdir -p "$OUT_DIR"
SHOT="$OUT_DIR/crabtrials_check_$(date +%H%M%S).png"

FLAGS=("$@")
if tasklist | grep -qi "CrabChampions"; then echo "Crab Champions is already running - not touching it" >&2; exit 2; fi
cleanup() {
  for f in "${FLAGS[@]}"; do rm -f "$MOD/$f"; done
  taskkill //IM CrabChampions-Win64-Shipping.exe //F >/dev/null 2>&1
  taskkill //IM CrabChampions.exe //F >/dev/null 2>&1
  taskkill //IM CrashReportClient.exe //F >/dev/null 2>&1
}
trap cleanup EXIT

stopgame() { taskkill //IM CrabChampions-Win64-Shipping.exe //F >/dev/null 2>&1; taskkill //IM CrabChampions.exe //F >/dev/null 2>&1; taskkill //IM CrashReportClient.exe //F >/dev/null 2>&1; sleep 8; }

for f in "${FLAGS[@]}"; do : > "$MOD/$f"; done

result=timeout
for attempt in $(seq 1 10); do
  stopgame
  before=$(ls "$CRASHES" 2>/dev/null | wc -l)
  : > "$LOGFILE"
  cmd.exe //c start "" "steam://rungameid/774801"
  result=timeout
  for i in $(seq 1 $((SECONDS_MAX / 2))); do
    sleep 2
    if [ "$(ls "$CRASHES" 2>/dev/null | wc -l)" -gt "$before" ]; then result=crash; break; fi
    if grep -aqE "$PATTERN" "$LOGFILE" 2>/dev/null; then result=ok; break; fi
  done
  echo "attempt $attempt: $result"
  [ "$result" = crash ] || break
  # Only a crash while the game starts up (before the mod runs) is retried; one after the mod is
  # running is a real failure and ends the check.
  if grep -aq "\[CrabTrials\] watching the game state" "$LOGFILE" 2>/dev/null; then
    echo "crashed after the mod started - not retrying"
    break
  fi
done

if [ "$result" = ok ]; then
  sleep "${CHECK_DELAY:-3}"
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "$(dirname "$0")/capture_window.ps1")" -Out "$(cygpath -w "$SHOT")"
  echo "screenshot: $SHOT"
fi
echo "--- CrabTrials log lines:"
grep -a "\[CrabTrials\]" "$LOGFILE" | tail -25
[ "$result" = ok ]
