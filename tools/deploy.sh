#!/usr/bin/env bash
# Installs Crab Trials into the game's UE4SS Mods folder.
# Replaces Scripts/ and enabled.txt only. (Records, the saved run and settings live in
# %LOCALAPPDATA%/CrabChampions/Saved/CrabTrials/, not in the mod folder.)
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
# CRAB_WIN64: the game's Binaries/Win64 folder (default: Steam's standard install path).
GAME_MODS="${CRAB_WIN64:-/c/Program Files (x86)/Steam/steamapps/common/Crab Champions/CrabChampions/Binaries/Win64}/ue4ss/Mods"
DEST="$GAME_MODS/CrabTrials"

[ -d "$GAME_MODS" ] || { echo "game Mods folder not found: $GAME_MODS" >&2; exit 1; }
mkdir -p "$DEST"
rm -rf "$DEST/Scripts"
cp -r "$REPO/CrabTrials/Scripts" "$DEST/Scripts"
cp "$REPO/CrabTrials/enabled.txt" "$DEST/enabled.txt"
echo "deployed to $DEST"
ls "$DEST"
