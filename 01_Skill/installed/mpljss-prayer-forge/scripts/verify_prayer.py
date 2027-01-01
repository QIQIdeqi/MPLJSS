"""Run MPLJSS prayer tests in isolated Godot editor processes on Linux."""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile


GROUPS = {
    "core": ("capability_index", "programs", "balance", "contracts", "composition",
             "storage", "identity", "flow", "scheduling", "receipts", "recovery", "wave", "battle_matrix"),
    "workshop": ("hd2d_alchemy_smoke", "fourth_prayer_flow", "furnace", "rack"),
    "combat": ("links", "fire_routes", "drill_followup"),
    "practice": ("practice",),
    "journey": ("forge", "opening", "practice", "first", "damaged", "resume", "settled"),
}
BASE = {"hd2d_alchemy_smoke", "fourth_prayer_flow"}
BAD = ("ERROR:", "SCRIPT ERROR:", "FAIL ", "FATAL:", "TEST FAILED", "WARNING:")
SUMMARY = re.compile(r"(\bcheck(?:s|ed)=([1-9]\d*)\b|\b[1-9]\d* checks, )")


def script(group, case):
    if group == "journey":
        case = "furnace" if case == "forge" else "journey"
    return "tests/" + ("" if case in BASE else "ai_prayer/") + case + ".gd"


def clean_env(root):
    # Only temporary application/config/cache paths. Never inherit keys or proxies.
    env = {"HOME": str(root), "PATH": os.defpath, "LANG": "C.UTF-8", "MALLOC_ARENA_MAX": "1"}
    for key, name in (("XDG_DATA_HOME", "prayer-qa-data"), ("XDG_CONFIG_HOME", "config"),
                      ("XDG_CACHE_HOME", "cache"), ("XDG_RUNTIME_DIR", "runtime"),
                      ("TMPDIR", "tmp")):
        path = root / name
        path.mkdir(mode=0o700)
        env[key] = str(path)
    return env


def validate_report(path, group, case, shared, visual):
    row = json.loads(path.read_text(encoding="utf-8"))
    if (row.get("failures") != [] or not row.get("checks")
            or any(item.get("ok") is not True for item in row["checks"])
            or row.get("rendered") != visual):
        return False
    if group == "practice":
        return row.get("mode") == "controlled-loopback" and row["forge"]["requests"] == 1
    # Stock is recorded before the first departure spends the bottle.
    if (row["phase"] != case or row["new_requests"] != 0 or row["skill"]["id"] != shared["id"]
            or row["stock"] != int(case in ("opening", "practice", "first"))
            or row["quote"] != shared.setdefault("quote", row["quote"])):
        return False
    if case in ("first", "damaged", "resume", "settled"):
        return bool(row["run_digest"]) and row["run_digest"] == shared.setdefault("run", row["run_digest"])
    return True


def run_case(args, case, env, folder, shared):
    folder.mkdir(mode=0o700)
    env = dict(env, MPLJSS_PRAYER_OUT=str(folder))
    journey = args.group == "journey"
    as_player = args.group == "practice" or (journey and case != "forge")
    if journey:
        env["FIELD_CASE"] = case
    head = [args.godot, "--headless"]
    if args.visual:
        env["LIBGL_ALWAYS_SOFTWARE"] = "1"
        head = ["xvfb-run", "-a", "-s", "-screen 0 1280x720x24 -nolisten tcp",
                args.godot, "--audio-driver", "Dummy"]
    cmd = head + ["--rendering-method", "gl_compatibility", "--single-threaded-scene",
                  "--path", str(args.project)]
    if as_player or journey or args.group == "workshop":
        cmd.extend(["--fixed-fps", "60"])
    cmd.extend(["--script", "res://" + script(args.group, case), "--"])
    cmd.extend(["--prayer-isolated", "--low-render"] if as_player else ["--migration-test"])
    if journey and case == "forge":
        cmd.append("--prayer-campaign")
        if args.visual:
            cmd.append("--forge-proof=" + str(folder))
    try:
        result = subprocess.run(cmd, cwd=args.project, env=env, stdin=subprocess.DEVNULL,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                text=True, errors="replace", timeout=540)
    except subprocess.TimeoutExpired:
        print(case, "TIMEOUT", flush=True)
        return False
    (folder / "test.log").write_text(result.stdout, encoding="utf-8")
    lines = result.stdout.splitlines()
    errors = [line for line in lines if line.startswith(BAD)]
    summary = next((s for s in reversed(lines) if SUMMARY.search(s)), "")
    ok = result.returncode == 0 and not errors and bool(summary)
    try:
        if ok and as_player:
            ok = validate_report(folder / "play.json", args.group, case, shared, args.visual)
        if ok and journey and case == "forge":
            row = next(s for s in lines if s.startswith("FURNACE "))
            data, sep, tail = row[8:].rpartition(" requests=")
            shared["id"] = json.loads(data)["primary"]["id"]
            ok = bool(sep) and tail == "1 errors=0" and shared["id"].startswith("pr1_")
    except (KeyError, ValueError, StopIteration, OSError, TypeError) as error:
        ok = False
        print(case, type(error).__name__, "invalid or missing report")
    print(case, "PASS" if ok else "FAIL", f"exit={result.returncode}", summary[:210], flush=True)
    if not ok:
        print("\n".join((errors or lines[-12:])[:12])[:1500])
    return ok


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.getenv("GODOT_BIN", "godot"))
    parser.add_argument("--project", type=Path,
                        default=Path(__file__).resolve().parents[4] / "02_Prototype/AlchemyGodot")
    parser.add_argument("--group", choices=GROUPS, default="core")
    parser.add_argument("--output", type=Path, help="new output folder outside the game (logs and synthetic results only)")
    parser.add_argument("--visual", action="store_true", help="optional Xvfb software rendering for practice or journey")
    args = parser.parse_args()
    args.project = args.project.resolve()
    binary = shutil.which(args.godot)
    if sys.platform != "linux" or not binary:
        parser.error("Select a Linux Godot editor")
    args.godot = str(Path(binary).resolve())
    if args.visual and (args.group not in ("practice", "journey")
                        or not shutil.which("xvfb-run", path=os.defpath)):
        parser.error("Use --visual with practice or journey and an installed xvfb-run")
    cases = GROUPS[args.group]
    for rel in ("project.godot", ".godot/global_script_class_cache.cfg",
                "scripts/ai/prayer/draft.gd", "scripts/skills/ability_recipe.gd",
                *(script(args.group, case) for case in cases)):
        if not (args.project / rel).is_file():
            parser.error(f"Missing imported candidate file {rel}")
    if args.output:
        args.output = args.output.resolve()
        if args.output.exists() or args.project in args.output.parents:
            parser.error("Supply a fresh result directory outside the project")
        args.output.mkdir(mode=0o700, parents=True)
    with tempfile.TemporaryDirectory(prefix="mpljss-prayer-") as folder:
        root = Path(folder)
        output = args.output or root
        shared = {}
        env = clean_env(root) if args.group == "journey" else None
        for case in cases:
            if args.group != "journey":
                profile = root / ("slot-" + case)
                profile.mkdir(mode=0o700)
                env = clean_env(profile)
            if not run_case(args, case, env, output / case, shared):
                return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
