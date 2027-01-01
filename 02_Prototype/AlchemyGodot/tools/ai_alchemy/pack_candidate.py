"""Create an isolated desktop playtest from a checked Windows export and stock Linux template."""
import argparse
from hashlib import sha256
from pathlib import Path
import re
import sys
import zipfile

GAME = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(GAME / "tools/hd2d"))
from verify_pack import DEFAULT_ENGINE, RELEASES, verify_package  # noqa: E402

MODES = {"Play": "", "AI": "--ai-alchemy", "Original": "--original-mode", "Workshop": "--workshop-demo"}
WIN = r"""@echo off
setlocal DisableDelayedExpansion
cd /d "%~dp0" || exit /b 1
set "APPDATA=%CD%\PlayData"
set "LOCALAPPDATA=%APPDATA%"
set "TEMP=%APPDATA%\Temp"
set "TMP=%TEMP%"
if not exist "%TEMP%" mkdir "%TEMP%" || exit /b 1
start "" "%CD%\AlchemyGodot.exe" -- {args}
"""
LINUX = """#!/bin/sh
set -eu
cd "$(dirname "$0")"
export XDG_DATA_HOME="$PWD/PlayData"
export XDG_CACHE_HOME="$XDG_DATA_HOME/cache"
export XDG_CONFIG_HOME="$XDG_DATA_HOME/config"
export TMPDIR="$XDG_DATA_HOME/temp"
mkdir -p "$XDG_DATA_HOME" "$XDG_CACHE_HOME" "$XDG_CONFIG_HOME" "$TMPDIR"
exec ./AlchemyGodot.x86_64 "$@" -- {args}
"""


def package(args):
    target = args.zip.resolve()
    if target.suffix.lower() != ".zip" or target.exists() or target.with_suffix(".zip.sha256").exists():
        raise SystemExit("请选择尚不存在的 .zip 输出文件。")
    if target.is_relative_to(GAME) or not re.fullmatch(r"[a-f0-9]{40}", args.commit):
        raise SystemExit("需要完整提交号，包必须在工程外。")
    pck = args.export / "AlchemyGodot.pck"
    exe = args.export / "AlchemyGodot.exe"
    template = args.templates / "linux_release.x86_64"
    release = RELEASES[args.engine]
    if (args.templates / "version.txt").read_text().strip() != args.engine:
        raise SystemExit(f"需要 Godot {args.engine} 官方模板。")
    windows_template = args.templates / "windows_release_x86_64.exe"
    if not windows_template.is_file() or sha256(windows_template.read_bytes()).hexdigest() != release.windows_release_sha256:
        raise SystemExit("模板目录缺少匹配版本的官方 Windows x86_64 发布模板。")
    if sha256(exe.read_bytes()).hexdigest() != release.windows_release_sha256:
        raise SystemExit("Windows 程序与所选版本的官方 x86_64 发布模板不匹配。")
    if sha256(template.read_bytes()).hexdigest() != release.linux_release_sha256:
        raise SystemExit("Linux 模板与所选版本的官方 x86_64 发布模板不匹配。")
    records = verify_package(pck, engine=args.engine)
    needed = {s.relative_to(GAME).as_posix() + "c" for s in (GAME / "scripts/ai_alchemy").rglob("*.gd")}
    needed |= {s.relative_to(GAME).as_posix() + ".remap" for s in (GAME / "scenes/ai_alchemy").glob("*.tscn")}
    forbidden = [s for s in records if s.endswith((".gguf", ".env", ".key", ".py", ".pem", ".pfx", ".onnx"))
                 or "ai_alchemy_v1.json" in s or "progress.cfg" in s or "PlayData/" in s]
    print("AI_PCK", len(needed), "required", len(needed-records), "missing", len(forbidden), "forbidden")
    if not needed or needed - records or forbidden:
        raise SystemExit(str((sorted(needed - records), forbidden)))
    files = {"AlchemyGodot.exe": exe, "AlchemyGodot.x86_64": template, "AlchemyGodot.pck": pck,
             "试玩说明.txt": GAME / "Docs/AI炼金试玩.md",
             "Licenses/Godot/LICENSE.txt": args.godot_licenses / "LICENSE.txt",
             "Licenses/Godot/COPYRIGHT.txt": args.godot_licenses / "COPYRIGHT.txt"}
    for root in ("art", "audio"):
        for path in sorted((GAME / root).rglob("*")):
            if path.is_file() and re.fullmatch(r"(?:PIXELFX_)?(?:LICENSE|NOTICE|CREDITS|COPYRIGHT|OFL)(?:\.md|\.txt)?", path.name, re.I):
                files["Licenses/" + path.relative_to(GAME).as_posix()] = path
    for key, option in MODES.items():
        files[key + ".cmd"] = WIN.format(args=option).replace("\n", "\r\n").encode("ascii")
        files[key + ".sh"] = LINUX.format(args=option).encode("ascii")
    files["Build.txt"] = ("MPLJSS AI Alchemy - isolated QA candidate\nSource commit " + args.commit +
                          f"\nGodot {args.engine} x86_64\n").encode()
    target.parent.mkdir(parents=True, exist_ok=True)
    sums = []
    with zipfile.ZipFile(target, "x") as archive:
        for name, src in sorted(files.items()):
            data = src.read_bytes() if isinstance(src, Path) else src
            if not data:
                raise ValueError(name)
            sums.append(f"{sha256(data).hexdigest()}  {name}\n")
            entry = zipfile.ZipInfo("Play/" + name)
            entry.create_system = 3
            entry.external_attr = (0o100755 if name.endswith((".sh", ".x86_64")) else 0o100644) << 16
            archive.writestr(entry, data, compress_type=zipfile.ZIP_DEFLATED, compresslevel=6)
        archive.writestr(zipfile.ZipInfo("Play/SHA256SUMS"), "".join(sums).encode("utf8"))
    with zipfile.ZipFile(target) as archive:
        if archive.testzip() is not None:
            raise SystemExit("归档校验未通过。")
    digest = sha256(target.read_bytes()).hexdigest()
    target.with_suffix(".zip.sha256").write_text(f"{digest}  {target.name}\n", encoding="utf8")
    print(f"{len(files)} files + SHA256SUMS / {target.stat().st_size} bytes / {digest}")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    for name in ("export", "templates", "godot-licenses", "zip"):
        cli.add_argument("--" + name, required=True, type=Path)
    cli.add_argument("--commit", required=True)
    cli.add_argument("--engine", choices=RELEASES, default=DEFAULT_ENGINE)
    package(cli.parse_args())
