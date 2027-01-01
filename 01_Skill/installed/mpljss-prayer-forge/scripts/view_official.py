"""Offline graphical replay. Pass the successful verify_official.py output folder.
Run on Linux with a visible X11 display. Exit the game to discard the session.
The original slot path is part of the skill identity. Never rename the save.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

from verify_prayer import clean_env

DRIVER = Path(__file__).resolve().with_name("view_official.gd")


def read(root, path):
    if not path.is_file() or path.resolve() != path or not path.is_relative_to(root):
        raise SystemExit("Missing or linked QA file")
    return path.read_bytes()


def snapshot(source, home):
    report = json.loads(read(source, source / "forge/result.json"))
    skill = report["skill"]["id"]
    if (report.get("phase") != "forge" or report.get("ok") is not True or
            report.get("state") != "accepted" or not re.fullmatch(r"pr1_[0-9a-f]{32}", skill)):
        raise SystemExit("Expected a completed single forge")
    data = source / "private/prayer-qa-data"
    slots = list(data.glob("Godot/app_userdata/*/campaign_probe.cfg"))
    if len(slots) != 1:
        raise SystemExit("Expected exactly one isolated campaign slot")
    slot = slots[0]
    assets = list(slot.parent.glob("prayer_v1/*/assets/" + skill[4:] + "*.json"))
    if len(assets) != 1:
        raise SystemExit("Missing or ambiguous skill archive")
    asset = assets[0]
    content = read(source, asset)
    item = json.loads(content)
    if (hashlib.sha256(content).hexdigest() != asset.stem or item["owner"] != asset.parents[1].name
            or item["compiled"] != report["compiled"] or item["balance"] != report["balance"]
            or item["design"] != report["design"]):
        raise SystemExit("Archive does not match the forge receipt")
    env = clean_env(home)
    for path, payload in ((slot, read(source, slot)), (asset, content)):
        copy = Path(env["XDG_DATA_HOME"]) / path.relative_to(data)
        copy.parent.mkdir(parents=True, exist_ok=True)
        copy.write_bytes(payload)
    expected = dict(skill=skill, sha=asset.stem, operation=report["operation"], response=report["response"])
    (home / "expected.json").write_text(json.dumps(expected, sort_keys=True, separators=(",", ":")), encoding="utf-8")
    return env


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("source", type=Path)
    parser.add_argument("--project", type=Path, default=DRIVER.parents[4] / "02_Prototype/AlchemyGodot")
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN", "godot"))
    parser.add_argument("--check", action="store_true", help="Verify the copied slot without opening a window")
    args = parser.parse_args()
    binary = shutil.which(args.godot)
    if not binary or not (args.project / "project.godot").is_file():
        parser.error("Select Godot 4.8 and the imported game project")
    if not args.check and not os.environ.get("DISPLAY"):
        parser.error("A visible X11 display is required for interactive QA")
    os.umask(0o077)
    with tempfile.TemporaryDirectory(prefix="prayer-view-", dir="/tmp") as folder:
        env = snapshot(args.source.resolve(strict=True), Path(folder))
        flags = ["--headless"] if args.check else ["--display-driver", "x11", "--audio-driver", "Dummy"]
        if not args.check:
            env["DISPLAY"] = os.environ["DISPLAY"]
            env["XAUTHORITY"] = os.environ.get("XAUTHORITY", str(Path.home() / ".Xauthority"))
            env["LIBGL_ALWAYS_SOFTWARE"] = "1"
        cmd = [binary, *flags, "--rendering-method", "gl_compatibility", "--path", str(args.project),
               "--script", str(DRIVER), "--", "--prayer-isolated"]
        raise SystemExit(subprocess.run(cmd, env=env, stdin=subprocess.DEVNULL).returncode)


if __name__ == "__main__":
    main()
