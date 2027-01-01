"""Run the real combat driver on a private copy of a Windows Release pair.

The original EXE and PCK are read-only. The temporary override selects a test
scene at boot. Never ship this directory or include the fixture in the PCK.
"""
import argparse
import csv
import hashlib
import json
import math
import os
from pathlib import Path
import re
import shutil
import statistics
import subprocess
import tempfile

GAME = Path(__file__).resolve().parents[2]
DRIVER = GAME / "tests/support/weather_combat.gd"
CASES = ("rain", "dusk", "snow", "crowd", "loot", "mixed",
         "mill_rain", "mill_dusk", "mill_snow", "web_rain", "web_dusk", "web_snow",
         "field", "road", "manor")


def digest(file):
    with file.open("rb") as src:
        sha = hashlib.sha256()
        for data in iter(lambda: src.read(1048576), b""):
            sha.update(data)
        return sha.hexdigest()


def summarize(file):
    with file.open(encoding="utf-8", newline="") as src:
        rows = list(csv.DictReader(src))
    if len(rows) < 360 or any(int(r["step"]) != i for i, r in enumerate(rows)):
        raise ValueError(f"Missing active frames in {file}")
    # Keep loading and initial pipeline submission visible, outside the combat distribution.
    elapsed = [float(r["ms"]) for r in rows]
    active = sorted(elapsed[6:])
    if not all(math.isfinite(x) and x >= 0 for x in elapsed):
        raise ValueError(f"Invalid timing in {file}")
    ticks = [int(r["physics_ticks"]) for r in rows[6:]]
    if min(ticks) < 0 or not sum(ticks):
        raise ValueError(f"Invalid physics sample in {file}")
    return {
        "start_6_ms": round(sum(elapsed[:6]), 3), "active_frames": len(active),
        "active_ticks": sum(ticks), "multi_tick_frames": sum(t > 1 for t in ticks), "max_ticks": max(ticks),
        "mean_ms": round(statistics.mean(active), 3),
        "mean_foes": round(statistics.mean(int(r["foes"]) for r in rows[6:]), 2),
        "over_16": sum(x > 1000 / 60 for x in active),
        "median_ms": statistics.median(active),
        "p95_ms": active[math.ceil(len(active) * .95) - 1],
        "p99_ms": active[math.ceil(len(active) * .99) - 1], "worst_ms": active[-1],
        "over_33": sum(x > 1000 / 30 for x in active),
        "over_50": sum(x > 50 for x in active), "over_100": sum(x > 100 for x in active),
        "casts": sum(int(r["casts"]) for r in rows),
        "dashes": max(int(r["dash"]) for r in rows),
        "boss_attack": max(int(r["attack"]) for r in rows),
        "boss_hp_min": min(float(r["boss_hp"]) for r in rows),
        "player_hp_min": min(float(r["hp"]) for r in rows),
        **{f"peak_{key}": max(int(r[key]) for r in rows) for key in ("foes", "loot", "vfx", "kills", "concurrent")},
    }


def stage(folder, exe, pck):
    for source, name in [(exe, "AlchemyGodot.exe"), (pck, "AlchemyGodot.pck"), (DRIVER, "driver.gd")]:
        copy = folder / name
        shutil.copyfile(source, copy)
        if digest(copy) != digest(source):
            raise ValueError(f"Copy error for {source}")
    scene = folder / "driver.tscn"
    scene.write_text('[gd_scene format=3]\n\n[ext_resource type="Script" path="'
                     + (folder / "driver.gd").as_posix()
                     + '" id="1"]\n\n[node name="Diagnostic" type="Node"]\nscript = ExtResource("1")\n',
                     encoding="utf-8")
    (folder / "override.cfg").write_text('[application]\nrun/main_scene="' + scene.as_posix() + '"\n',
                                         encoding="utf-8")


def run(folder, args, output, env):
    output.mkdir()
    env["HD_FRAMES"] = output.as_posix()
    log = output / "console.log"
    cmd = [folder / "AlchemyGodot.exe", "--resolution", args.resolution, "--audio-driver", "Dummy",
           "--position", "-3000,-2000" if args.offscreen else "10,10",
           "--log-file", output / "game.log", "--quit-after", str(2 * args.steps * len(args.cases) + 500)]
    if not args.realtime:
        cmd += ["--fixed-fps", "60"]
    cmd += ["--", "--migration-test", "--uncapped", f"--steps={args.steps}", "--cases=" + ",".join(args.cases)]
    if args.shots:
        cmd.append("--shots")
    with log.open("wb") as src:
        result = subprocess.run(cmd, cwd=folder, env=env, stdout=src, stderr=subprocess.STDOUT, timeout=3600)
    text = log.read_text(encoding="utf-8-sig", errors="replace")
    if result.returncode or re.search(r"^(?:SCRIPT ERROR|SHADER ERROR|ERROR:|WARNING:|FAIL)", text, re.M) \
            or not re.search(r"^COMBAT_RESULT checks=\d+ failures=0\b", text, re.M):
        raise RuntimeError(f"Failed combat replay, inspect {log}")
    loads = dict(re.findall(r"^COMBAT_LOAD (\w+) ms=([\d.]+)", text, re.M))
    expected = "(" + args.resolution.replace("x", ", ") + ")"
    viewports = re.findall(r"^COMBAT_LOAD .* viewport=(\(\d+, \d+\))", text, re.M)
    if viewports != [expected] * len(args.cases):
        raise ValueError(f"Actual 3D viewports differ from {expected}, inspect {log}")
    pools = dict(re.findall(r"^COMBAT_POOL (\w+) (.+)$", text, re.M))
    if list(loads) != args.cases or list(pools) != args.cases:
        raise ValueError(f"Incomplete replay, inspect {log}")
    samples = {}
    for name in args.cases:
        row = summarize(output / (name + ".csv"))
        row["load_ms"] = float(loads[name])
        row.update({k: int(v) for k, v in re.findall(r"(\w+)=(\d+)", pools[name])})
        samples[name] = row
        print(output.name, name, row, flush=True)
    return samples


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("exe", type=Path, help="Matching Windows x64 Release executable")
    cli.add_argument("pck", type=Path)
    cli.add_argument("output", type=Path, help="New directory outside the project")
    cli.add_argument("--cases", default=",".join(CASES), type=lambda s: s.split(","))
    cli.add_argument("--steps", type=int, default=480)
    cli.add_argument("--resolution", choices=("1280x720", "1920x1080", "2560x1440"), default="1280x720")
    cli.add_argument("--repeat", type=int, default=1, help="Launches sharing this run's isolated shader cache")
    cli.add_argument("--shots", action="store_true", help="Use a separate run for screenshots")
    cli.add_argument("--realtime", action="store_true", help="Use real delta. Paths and outcomes may diverge")
    cli.add_argument("--offscreen", action="store_true")
    args = cli.parse_args()
    out = args.output.resolve()
    if out.exists() or GAME == out or GAME in out.parents:
        cli.error("Use a new directory outside the game")
    if not 360 <= args.steps <= 3600 or not 1 <= args.repeat <= 10:
        cli.error("Use 360-3600 steps and 1-10 launches")
    if not set(args.cases) <= set(CASES) or len(set(args.cases)) != len(args.cases):
        cli.error("Use each supported case at most once")
    exe, pck = args.exe.resolve(strict=True), args.pck.resolve(strict=True)
    out.mkdir(parents=True)
    info = {"pck_sha256": digest(pck), "exe_sha256": digest(exe), "driver_sha256": digest(DRIVER),
            "realtime": args.realtime, "screenshots": args.shots, "resolution": args.resolution,
            "steps": args.steps, "runs": {}}
    env = os.environ.copy()
    for key in ("HD_LEVEL", "HD_QUALITY"):
        env.pop(key, None)
    for key in ("APPDATA", "LOCALAPPDATA", "TEMP", "TMP", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
        folder = out / "profile" / key
        folder.mkdir(parents=True)
        env[key] = str(folder)
    with tempfile.TemporaryDirectory(dir=out, prefix="private-") as tmp:
        stage(Path(tmp), exe, pck)
        for i in range(args.repeat):
            label = f"run-{i+1}"
            info["runs"][label] = run(Path(tmp), args, out / label, env)
            (out / "summary.json").write_text(json.dumps(info, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
