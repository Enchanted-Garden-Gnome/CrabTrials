"""Runs every tests/test_*.lua in a fresh Lua 5.4 runtime (the version UE4SS uses).

Usage: .venv/Scripts/python tests/run.py [name-filter]
Exits 1 if any test fails or a test file errors.
"""
import pathlib
import sys

from lupa import lua54

ROOT = pathlib.Path(__file__).resolve().parent.parent
SCRIPTS = ROOT / "CrabTrials" / "Scripts"
TESTS = ROOT / "tests"


def run_file(path: pathlib.Path) -> int:
    lua = lua54.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(
        "package.path = ...",
        f"{SCRIPTS.as_posix()}/?.lua;{SCRIPTS.as_posix()}/?/init.lua;{TESTS.as_posix()}/?.lua",
    )
    lua.globals().TEST_ROOT = ROOT.as_posix()
    print(f"-- {path.name}")
    try:
        chunk = lua.eval(f"function() return dofile({str(path.as_posix())!r}) end")
        failures = chunk()
    except Exception as exc:  # a test file that cannot even load counts as a failure
        print(f"FAIL {path.name} (load): {exc}")
        return 1
    return int(failures or 0)


def main() -> int:
    pattern = sys.argv[1] if len(sys.argv) > 1 else ""
    files = sorted(p for p in TESTS.glob("test_*.lua") if pattern in p.name)
    total = sum(run_file(p) for p in files)
    print(f"== {len(files)} files, {total} failures")
    return 1 if total else 0


if __name__ == "__main__":
    sys.exit(main())
