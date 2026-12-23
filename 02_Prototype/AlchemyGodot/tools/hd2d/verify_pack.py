"""Validate a local Godot 4.7.2 unencrypted Windows PCK against the HD-2D tree.

Run with Python 3.10+ and the .pck path. Does not write files or require Godot.
"""
import argparse
import hashlib
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def read_package(path, *, digests=None):
    package = path.read_bytes()
    magic, fmt, major, minor, patch, flags, base, index = struct.unpack_from("<4s5I2Q", package)
    if (magic, fmt, major, minor, patch, flags) != (b"GDPC", 4, 4, 7, 2, 2):
        raise ValueError("Expected the nonembedded, unencrypted 4.7.2 package")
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
        files.add(name)
    return files


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("pck", type=Path)
    args = cli.parse_args()
    files = read_package(args.pck)
    bad = [s for s in files if s.lower().startswith(("addons/", "tools/hd2d/", "tests/", "evidence/"))
           or "/editor_gm/" in s.lower() or "/gm/" in s.lower() or "artsource/" in s.lower()]
    expected = {"scenes/menu.tscn.remap", "scenes/levels/village_greyford.tscn.remap",
                "art/village_v2/full_restoration/layout.json", "art/village_v2/farm_crops/anchors.json",
                "art/village_hd/native_facets/north_cottage_facets.json", "levels/catalog.tres.remap",
                "art/village_hd/village_props_3d_atlas.png.import", "scenes/village.tscn.remap",
                "art/village_v2/placement_textures.tres.remap", "scripts/hd2d/world_frame.gdc",
                "scripts/hd2d/art_direction.gdc", "scripts/hd2d/voxel.gdc", "project.binary",
                "scenes/village_practice.tscn.remap", "scripts/village_practice.gdc",
                "scripts/village_practice_yard.gdc", "scripts/hd2d/village/riverside_layout.gdc",
                "scripts/hd2d/village/riverside.gdc", "scripts/hd2d/village/spring.gdc",
                "scripts/hd2d/village/straw_feedback.gdc", "shaders/hd2d/spring_falls.gdshader",
                "shaders/hd2d/river_motes.gdshader", "audio/S_GreyfordSpring.wav.import"}
    models = {p.relative_to(ROOT).as_posix() for p in (ROOT / "art/hd2d/models").rglob("*.res")}
    sheets = {p.relative_to(ROOT).as_posix() + ".import" for directory in
              ("art/hd2d", "art/village_hd/npcs/hd2d") for p in (ROOT / directory).rglob("*.png")}
    expected.update(models | sheets)
    missing = expected - files
    print(f"HD2D_PCK records={len(files)} models={len(models)} textures={len(sheets)} "
          f"forbidden={len(bad)} missing={len(missing)}")
    if bad or missing or not models or not sheets:
        for name in sorted(bad)[:8]:
            print("EXCLUDED IN BUILD", name)
        for name in sorted(missing)[:12]:
            print("MISSING", name)
        raise SystemExit(1)


if __name__ == "__main__":
    main()
