"""Builds the release zip and its release notes.

    python tools/package.py

Writes dist/CrabTrials-<version>.zip and dist/release-notes.md, and prints `version=<version>`
(the GitHub workflow reads it). The version comes from CrabTrials/Scripts/version.lua, the notes
from that version's section of CHANGELOG.md.

The zip holds one ready-to-install CrabTrials/ folder (drop it into ue4ss/Mods/), with README.md,
LICENSE and CHANGELOG.md inside it, so unzipping straight into Mods/ leaves nothing else behind. Development-only scripts (the in-game self-test and the damage log)
are left out; players never use them.
"""
import pathlib
import re
import sys
import zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
MOD = ROOT / "CrabTrials"
DIST = ROOT / "dist"
DEV_ONLY = {"Scripts/game/selftest.lua", "Scripts/game/damagelog.lua"}
EXTRA_FILES = ["README.md", "LICENSE", "CHANGELOG.md"]


def read_version() -> str:
    text = (MOD / "Scripts" / "version.lua").read_text(encoding="utf-8")
    match = re.search(r'return\s+"(\d+\.\d+\.\d+)"', text)
    if not match:
        sys.exit("version.lua must contain: return \"X.Y.Z\"")
    return match.group(1)


def release_notes(version: str) -> str:
    changelog = (ROOT / "CHANGELOG.md").read_text(encoding="utf-8")
    match = re.search(rf"^## {re.escape(version)}\b.*?$(.*?)(?=^## |\Z)", changelog, re.M | re.S)
    if not match:
        sys.exit(f"CHANGELOG.md has no '## {version}' section - add one before releasing")
    body = match.group(1).strip()
    install = ("**Install:** needs UE4SS 4.0.0. Unzip into "
               "`Crab Champions/CrabChampions/Binaries/Win64/ue4ss/Mods/`, so you get `Mods/CrabTrials/`. "
               "To update, replace the whole `CrabTrials` folder: your records are kept in the game's save "
               "folder. See the README for details.")
    return f"{body}\n\n{install}\n"


def mod_files():
    for path in sorted(MOD.rglob("*")):
        if not path.is_file():
            continue
        rel = path.relative_to(MOD).as_posix()
        if rel in DEV_ONLY or rel.startswith("data/") or rel.startswith("debug_"):
            continue
        yield path, f"CrabTrials/{rel}"


def main() -> None:
    version = read_version()
    notes = release_notes(version)
    DIST.mkdir(exist_ok=True)
    zip_path = DIST / f"CrabTrials-{version}.zip"
    with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED) as zf:
        for path, arcname in mod_files():
            zf.write(path, arcname)
        for name in EXTRA_FILES:
            zf.write(ROOT / name, f"CrabTrials/{name}")
    (DIST / "release-notes.md").write_text(notes, encoding="utf-8")
    print(f"version={version}")


if __name__ == "__main__":
    main()
