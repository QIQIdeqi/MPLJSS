"""Linux / Godot 4.8 editor. No requests by default. Keep the output directory private.

Run with --godot /path/to/godot --output /new/check. A funded run additionally
requires --send-once and its own fresh directory. Never retry an uncertain run.
Only the original workbench can request a generation. No model or URL override.
"""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

from verify_prayer import BAD, clean_env

GATEWAY = ("MPLJSS_PRAYER_OPENAI_API_KEY", "MPLJSS_PRAYER_CONNECTION_ID",
           "HTTPS_PROXY", "SSL_CERT_FILE")
DRIVER = Path(__file__).resolve().with_name("official.gd")


def run(binary, project, folder, env, phase):
    target = folder / phase
    target.mkdir(mode=0o700)
    child = dict(env, MPLJSS_PRAYER_PHASE=phase, MPLJSS_PRAYER_OUT=str(target))
    if phase in ("check", "forge"):
        child.update({k: os.environ[k] for k in GATEWAY if k in os.environ})
    flag = {"check": "--prayer-check", "forge": "--single-official"}.get(phase, "--prayer-isolated")
    cmd = [binary, "--headless", "--rendering-method", "gl_compatibility",
           "--single-threaded-scene", "--fixed-fps", "60", "--path", str(project),
           "--script", str(DRIVER), "--", flag]
    # No stdout transcript. Only the game's explicitly selected report fields survive.
    try:
        result = subprocess.run(cmd, env=child, cwd=project, stdin=subprocess.DEVNULL,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                text=True, errors="replace", timeout=480)
    except subprocess.TimeoutExpired:
        raise SystemExit(f"{phase} timed out. Preserve the directory. Do not resend.") from None
    report = target / "result.json"
    errors = sum(s.startswith(BAD) for s in result.stdout.splitlines())
    print(f"{phase} exit={result.returncode} diagnostics={errors}", flush=True)
    if errors:
        # Only locations within the reviewed files, never raw engine/provider text.
        sites = re.findall(r"\b(?:official|workbench_ui|gateway|responses|draft|archive)\.gd:\d+\b",
                           result.stdout)
        print("Check source locations", list(dict.fromkeys(sites))[:8], flush=True)
    if not report.is_file():
        raise SystemExit("No completion report. Preserve the directory. Do not resend.")
    data = json.loads(report.read_text(encoding="utf-8"))
    print("Report", report, "connection", data.get("connected"), "state", data.get("state"),
          "stop", data.get("failure"), flush=True)
    if errors or result.returncode or data.get("phase") != phase or data.get("ok") is not True:
        raise SystemExit("Verification stopped. Do not repeat the paid step.")
    return data


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN", "godot"))
    parser.add_argument("--project", type=Path,
                        default=DRIVER.parents[4] / "02_Prototype/AlchemyGodot")
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--send-once", action="store_true", help="Authorize ONE billable official text request")
    args = parser.parse_args()
    project = args.project.resolve()
    folder = args.output.absolute()
    binary = shutil.which(args.godot)
    if sys.platform != "linux" or not binary or not DRIVER.is_file():
        parser.error("Select a Linux Godot editor and the accompanying official.gd")
    for req in ("project.godot", ".godot/global_script_class_cache.cfg", "tests/fourth_prayer_flow.gd",
                "scripts/ai/gateway.gd", "scenes/workbench_ui.tscn", "scenes/skill_test_stage.tscn"):
        if not (project / req).is_file():
            parser.error(f"Missing imported project file {req}")
    if folder.exists() or folder.is_symlink() or folder.resolve().is_relative_to(project):
        parser.error("Use a new directory outside the project. Never reuse a past attempt.")
    if args.send_once and "MPLJSS_PRAYER_OPENAI_API_KEY" not in os.environ:
        parser.error("Dedicated prayer connection missing. Nothing sent.")
    os.umask(0o077)
    folder.mkdir(mode=0o700, parents=True)
    folder = folder.resolve()
    home = folder / "private"
    home.mkdir(mode=0o700)
    env = clean_env(home)
    path = str(Path(binary).resolve())
    if not args.send_once:
        result = run(path, project, folder, env, "check")
        if result.get("no_dispatch") is not True or result.get("events") != []:
            raise SystemExit("Unexpected queue activity")
        print("UI and assets checked. No dispatch. Connection configured:", result["connected"])
        return
    forge = run(path, project, folder, env, "forge")
    for phase in ("practice", "battle"):
        outcome = run(path, project, folder, env, phase)
        if (forge["skill"] != outcome["skill"] or outcome["events"] or not outcome.get("hit")):
            raise SystemExit("Offline evidence mismatch. Do not resend.")
    print("One accepted response, same skill after reload, practice and campaign hits.",
          "Automatic slow:", forge["automatic_slow"], "Warm palette:", forge["warm"])


if __name__ == "__main__":
    main()
