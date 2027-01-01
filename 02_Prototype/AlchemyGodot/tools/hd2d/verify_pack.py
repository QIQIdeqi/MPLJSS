"""Validate a local pinned Godot unencrypted Windows PCK against the HD-2D tree.

Run with Python 3.10+ and the .pck path. Does not write files or require Godot.
"""
import argparse
import hashlib
import re
import struct
import subprocess
from pathlib import Path
from typing import NamedTuple

ROOT = Path(__file__).resolve().parents[2]


class Release(NamedTuple):
    pck_version: tuple[int, int, int]
    official_commit: str
    windows_release_sha256: str
    linux_release_sha256: str


DEFAULT_ENGINE = "4.8.stable"
# Standard x86_64 release template digests from the official archive for each tag.
RELEASES = {
    "4.8.stable": Release(
        (4, 8, 0), "6b1d9928d",
        "582330ed96d4981bc408e6db5cf2c46033c5e46c43254f229a6ab1ee1711f9eb",
        "b82e14a8372e07ac58abf333459175bbe2c156e2c66258390dcc7adb4900a535",
    ),
    "4.7.2.stable": Release(
        (4, 7, 2), "ed1daf0bf",
        "d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562",
        "d9f79ab89b5ae369aeed11c6052d402e8218cd503bf85b4a235f9c30c46a7c63",
    ),
}


def editor_release(exe):
    version = subprocess.check_output([str(exe), "--version"], text=True).strip()
    for name, release in RELEASES.items():
        if version == f"{name}.official.{release.official_commit}":
            return name
    raise ValueError(f"Unsupported Godot editor build: {version}")


def read_package(path, *, digests=None, engine=DEFAULT_ENGINE, mappings=None, trial=False):
    package = path.read_bytes()
    magic, fmt, major, minor, patch, flags, base, index = struct.unpack_from("<4s5I2Q", package)
    if (magic, fmt, flags) != (b"GDPC", 4, 2) or (major, minor, patch) != RELEASES[engine].pck_version:
        raise ValueError(f"Expected a standalone, unencrypted {engine} PCK")
    count, = struct.unpack_from("<I", package, index)
    index += 4
    files = set()
    for _ in range(count):
        length, = struct.unpack_from("<I", package, index)
        index += 4
        name = package[index:index + length].rstrip(b"\0").decode("utf8")
        index += length
        offset, size, digest, status = struct.unpack_from("<QQ16sI", package, index)
        index += 36
        if status != 0 or name in files:
            raise ValueError(f"Unexpected entry flag or duplicate item {name}")
        body = memoryview(package)[base + offset:base + offset + size]
        if len(body) != size or hashlib.md5(body).digest() != digest:
            raise ValueError(f"Content checksum mismatch in {name}")
        if digests is not None:
            digests[name] = hashlib.sha256(body).hexdigest()
        if trial and name == "project.binary":
            # Reject a stale mainline pack even if the executable is identical.
            settings = bytes(body)
            if not all(marker in settings for marker in
                       (b"AlchemyTrial_V032a", b"V0.3.2 a", b"0.3.2a", b"res://scenes/menu.tscn")):
                raise ValueError("Not the V0.3.2 a isolated trial PCK")
        if mappings is not None and name.endswith((".remap", ".import")):
            # Export rewrites scenes, scripts and imported textures. A remap
            # by itself is not proof that the referenced payload was packed.
            target = re.search(rb'(?m)^path(?:\.s3tc)?\s*=\s*"res://([^"]+)"', body)
            if target:
                mappings[name] = target[1].decode("utf-8")
            elif trial:
                raise ValueError(f"No Windows payload mapping: {name}")
        files.add(name)
    return files


def verify_package(path, *, engine=DEFAULT_ENGINE, trial=False):
    mappings = {}
    files = read_package(path, engine=engine, mappings=mappings, trial=trial)
    bad = [s for s in files if s.lower().startswith(("addons/", "tools/hd2d/", "tests/", "evidence/"))
           or "/editor_gm/" in s.lower() or "/gm/" in s.lower() or "artsource/" in s.lower()]
    expected = {"scenes/menu.tscn.remap", "scenes/levels/village_greyford.tscn.remap",
                "art/village_v2/full_restoration/layout.json", "art/village_v2/farm_crops/anchors.json",
                "art/village_hd/native_facets/north_cottage_facets.json", "levels/catalog.tres.remap",
                "scripts/ui/story_dialogue.gdc", "scenes/village.tscn.remap",
                "art/village_v2/placement_textures.tres.remap", "scripts/hd2d/world_frame.gdc",
                "scripts/hd2d/title.gdc", "scripts/hd2d/voxel.gdc", "project.binary",
                "scenes/village_practice.tscn.remap", "scripts/village_practice.gdc",
                "scripts/village_practice_yard.gdc", "scripts/hd2d/village/riverside_layout.gdc",
                "scripts/hd2d/village/riverside.gdc", "scripts/hd2d/village/spring.gdc",
                "scripts/hd2d/village/straw_feedback.gdc", "shaders/hd2d/spring_falls.gdshader",
                "shaders/hd2d/river_motes.gdshader", "audio/S_GreyfordSpring.wav.import"}
    models = {p.relative_to(ROOT).as_posix() for p in (ROOT / "art/hd2d/models").rglob("*.res")}
    sheets = {p.relative_to(ROOT).as_posix() + ".import" for directory in
              ("art/hd2d", "art/village_hd/npcs/hd2d") for p in (ROOT / directory).rglob("*.png")}
    expected.update(models | sheets)
    if trial:
        expected.update(mappings.values())
        expected.update({"ui/fonts/OFL.txt", "ui/fonts/TrialFallback.res",
                         "ui/fonts/OFL-Yuan700.txt", "ui/fonts/TrialYuan700.res",
                         "scripts/run/trial_rules.gdc",
                         "art/greyford_high_gate/layout.json", "ui/theme.tres.remap",
                         "scenes/levels/greyford_01.tscn.remap", "scenes/levels/greyford_wilds.tscn.remap"})
        expected.update(f"audio/{p.name}.import" for p in (ROOT / "audio").glob("Music_*.wav"))
        # The three minion walks are looked up by role, not ordinary HD-2D sheets.
        expected.update(f"art/manor/actors/{role}_walk.png.import" for role in ("hoe", "glean", "whip"))
        bad.extend(s for s in files if s.lower().startswith(("tools/", "audio/tools/", "playdata/")) or
                   s == "picture_books/prologue/source_manifest.json" or
                   s.lower().endswith((".env", ".key", ".pem", ".pfx", "progress.cfg", "game_settings.cfg")))
    # Verify the actual resources the transition will need, not the editor's
    # unconverted filenames. Never hard-code a generated export UID or hash.
    loading = {"art/lilita_motion/lilita_loading.png.import",
               "scripts/loading/battle_art.tres.remap", "picture_books/prologue/prologue.tres.remap",
               "scenes/menu.tscn.remap", "levels/catalog.tres.remap",
               "art/village_v2/placement_textures.tres.remap", "scenes/skill_test_stage.tscn.remap"}
    loading.update(f"scripts/loading/{s}.gd.remap" for s in ("art", "cover", "field_route", "village_gate"))
    if trial:
        loading.update({"scripts/loading/village_models.tres.remap", "scripts/loading/manor_arrival.tres.remap"})
    catalog = (ROOT / "levels/catalog.tres").read_text(encoding="utf-8")
    loading.update(f"{scene}.remap" for scene in re.findall(r'(?m)^scene_path\s*=\s*"res://([^"]+)"', catalog))
    for name in sorted(loading):
        if name not in mappings:
            raise ValueError(f"Missing Loading resource remap: {name}")
        expected.add(mappings[name])
    missing = expected - files
    print(f"HD2D_PCK records={len(files)} models={len(models)} textures={len(sheets)} "
          f"forbidden={len(bad)} missing={len(missing)}")
    if bad or missing or not models or not sheets:
        for name in sorted(bad)[:8]:
            print("EXCLUDED IN BUILD", name)
        for name in sorted(missing)[:12]:
            print("MISSING", name)
        raise SystemExit(1)
    return files


def check_windows_folder(pck, engine):
    """Stock, unsigned x64 trial only. Run before signing or distributing."""
    exe = pck.with_suffix(".exe")
    if pck.suffix.lower() != ".pck" or not pck.is_file() or not exe.is_file():
        raise ValueError(f"Keep both the .pck and the matching .exe: {pck}")
    if hashlib.sha256(exe.read_bytes()).hexdigest() != RELEASES[engine].windows_release_sha256:
        raise ValueError(f"{exe.name} is not the pinned {engine} x64 release template")
    for path in pck.parent.iterdir():
        if path in (pck, exe):
            continue
        if path.name.lower() in ("override.cfg", "playdata", ".godot", "project.godot", "project.binary") \
                or path.suffix.lower() in (".pck", ".exe", ".key", ".pem", ".pfx", ".bak"):
            raise ValueError(f"Use an empty export directory. Unexpected: {path.name}")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("pck", type=Path)
    cli.add_argument("--engine", choices=RELEASES)
    cli.add_argument("--windows-trial", action="store_true", help="Check V0.3.2 a Win64 folder before signing")
    args = cli.parse_args()
    if args.windows_trial and args.engine not in (None, "4.7.2.stable"):
        cli.error("--windows-trial requires Godot 4.7.2.stable")
    engine = args.engine or ("4.7.2.stable" if args.windows_trial else DEFAULT_ENGINE)
    try:
        if args.windows_trial:
            check_windows_folder(args.pck, engine)
        verify_package(args.pck, engine=engine, trial=args.windows_trial)
    except (ValueError, OSError, struct.error) as error:
        cli.exit(1, f"FAILED: {error}\n")
    if args.windows_trial:
        print(f"WINDOWS_TRIAL V0.3.2 a {engine} x64 OK")
