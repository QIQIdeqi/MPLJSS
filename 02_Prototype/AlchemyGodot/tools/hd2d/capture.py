"""Capture the playable scenes and build an offline HD-2D gallery.

Use the matching Godot 4.7.2 editor console binary, including for a Windows PCK.
Run serially in a fresh review directory. All profiles and logs stay there.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys

from review import GAME, build


def drivers(folder):
    for name, test in (
        ("flow", "review"), ("resolution", "resolution_smoke"),
        ("regions", "regions_frames"), ("combat", "combat_review"),
        ("gathering", "gathering_smoke"), ("crowd", "crowd_review"),
        ("book", "book_smoke"), ("maps", "maps_smoke"),
        ("talents", "talents_smoke"), ("entry", "regions_entry_review"),
    ):
        yield name, test, ["--full-hd"] if name in ("flow", "regions") else []
    yield "weather", "weather_combat", ["--shots", "--steps=420"]
    yield "skills", "skill_panels_smoke", ["--panel-range", f"--panel-proof={(folder / 'skills').as_posix()}"]
    yield "forge", "alchemy_smoke", [f"--forge-proof={(folder / 'forge').as_posix()}"]


def capture(exe, folder, pack, offscreen=False):
    frames, logs = folder / "frames", folder / "logs"
    env = os.environ.copy()
    env.pop("HD_LEVEL", None)
    env.pop("HD_QUALITY", None)
    for key in ("APPDATA", "LOCALAPPDATA", "TEMP", "TMP", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
        path = folder / "profile" / key
        path.mkdir(parents=True)
        env[key] = str(path)
    logs.mkdir()
    frames.mkdir()
    args = [str(exe)]
    info = {"pck_sha256": None, "checks": {}}
    if pack:
        args += ["--main-pack", str(pack)]
        info["pck_sha256"] = hashlib.sha256(pack.read_bytes()).hexdigest()
        subprocess.run([sys.executable, "-B", str(Path(__file__).with_name("verify_pack.py")), str(pack)], check=True)
    else:
        args += ["--path", str(GAME)]
    args += ["--fixed-fps", "60", "--disable-vsync", "--audio-driver", "Dummy",
             "--position", "-3000,-2000" if offscreen else "10,10"]
    for key, test, flags in drivers(frames):
        env["HD_FRAMES"] = (frames / key).as_posix()
        log = logs / f"{key}-console.log"
        limit = "14000" if test in ("crowd_review", "weather_combat") else "6000"
        cmd = args + ["--quit-after", limit, "--log-file", str(logs / f"{key}.log"), "--script",
                      (GAME / "tests" / f"hd2d_{test}.gd").as_posix(), "--", "--migration-test", *flags]
        with log.open("wb") as file:
            result = subprocess.run(cmd, env=env, cwd=pack.parent if pack else GAME,
                                    stdout=file, stderr=subprocess.STDOUT)
        lines = log.read_text(encoding="utf-8-sig", errors="replace").splitlines()
        errors = [s for s in lines if re.match(r"^(?:SCRIPT ERROR|SHADER ERROR|ERROR:|FAIL)", s)]
        summaries = [s for s in lines if re.search(r"\bfailures=\d+", s)]
        warnings = [s for s in lines if s.startswith("WARNING:")]
        if result.returncode or errors or not summaries or not re.search(r"\bfailures=0\b", summaries[-1]):
            raise RuntimeError(f"{key} exit={result.returncode} errors={errors[:4]} see {log}")
        info["checks"][key] = {"test": test, "result": summaries[-1], "warnings": warnings}
        print(key, summaries[-1], *warnings, flush=True)
    if pack and hashlib.sha256(pack.read_bytes()).hexdigest() != info["pck_sha256"]:
        raise RuntimeError("The package changed during capture")
    build(frames, folder / "Review", {})
    (folder / "checks.json").write_text(json.dumps(info, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("godot", type=Path, help="Path to the Godot 4.7.2 editor console executable")
    cli.add_argument("output", type=Path, help="New directory outside the game")
    cli.add_argument("--pack", type=Path, help="Use an exported Windows Desktop PCK")
    cli.add_argument("--offscreen", action="store_true", help="Move the rendered window away from the primary desktop")
    args = cli.parse_args()
    out = args.output.resolve()
    if out == GAME or GAME in out.parents or out.exists():
        cli.error("Use a new directory outside the game")
    capture(args.godot.resolve(strict=True), out, args.pack.resolve(strict=True) if args.pack else None, args.offscreen)
