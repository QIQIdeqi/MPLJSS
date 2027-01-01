"""Use a verified capture.py run to package D3D12 shaders alongside an unchanged game.

Only for the Windows release of this project with Godot 4.7.2. Use a fresh
isolated capture from the exact input PCK. Never supply a player's profile.
"""
import argparse
import hashlib
import json
import os
import re
import shutil
import struct
import subprocess
import tempfile
from pathlib import Path

from capture import drivers
from verify_pack import editor_release, read_package

TARGET = ".godot/shader_cache/"
SHADER = re.compile(r"[a-zA-Z0-9_]+ShaderRD/[0-9a-f]{64}/[0-9a-f]{40}\.d3d12\.cache")


def shader_data(item):
    """Check the complete Godot shader container. Never pick up a driver pipeline cache."""
    data = item.read_bytes()
    magic, version, variants = struct.unpack_from("<4sII", data)
    if magic != b"GDSC" or version != 4 or not 1 <= variants <= 512:
        raise ValueError(f"Unsupported shader file {item}")
    offset = 12
    for _ in range(variants):
        size, = struct.unpack_from("<I", data, offset)
        offset += 4
        if size and (size < 16 or data[offset:offset+12] != b"GRSC\x02\0\0\0D3DC"):
            raise ValueError(f"Unexpected shader format {item}")
        offset += size
    if offset != len(data):
        raise ValueError(f"Invalid shader data length {item}")
    return data


def shaders(folder, sha):
    proof = json.loads((folder / "checks.json").read_text(encoding="utf-8-sig"))
    checks = proof["checks"]
    expected = {key for key, _, _ in drivers(folder / "frames")}
    if sha != proof.get("pck_sha256") or expected != checks.keys():
        raise ValueError("Capture must use the exact same PCK and both art modes")
    if any("failures=0" not in row["result"] or row["warnings"] for row in checks.values()):
        raise ValueError("Failed capture")
    # The nested paths can easily exceed Windows' legacy 260-character limit.
    profile = folder / "profile" / "APPDATA" / "Godot" / "app_userdata"
    if os.name == "nt" and not str(profile).startswith("\\\\?\\"):
        profile = Path("\\\\?\\" + str(profile))
    cache, = profile.glob("*/shader_cache")
    if not cache.resolve().is_relative_to(profile.resolve()) or cache.is_symlink():
        raise ValueError("Unexpected shader location")
    for file in sorted(cache.glob("*/*/*.d3d12.cache")):
        key = file.relative_to(cache).as_posix()
        if not SHADER.fullmatch(key) or file.is_symlink() or not file.resolve().is_relative_to(cache.resolve()):
            raise ValueError(f"Unexpected shader resource {key}")
        yield TARGET + key, shader_data(file)


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("godot", type=Path)
    cli.add_argument("pck", type=Path)
    cli.add_argument("capture", type=Path)
    cli.add_argument("output", type=Path)
    args = cli.parse_args()
    godot = args.godot.resolve(strict=True)
    base = args.pck.resolve(strict=True)
    source = args.capture.resolve(strict=True)
    dest = args.output.resolve()
    if dest.exists() or dest.suffix.lower() != ".pck":
        raise ValueError("Use a fresh .pck destination")
    engine = editor_release(godot)
    if engine != "4.7.2.stable":
        raise ValueError("D3D12 shader-cache packing requires the verified 4.7.2 editor and PCK")
    original = {}
    read_package(base, digests=original, engine=engine)
    if any(key.startswith(TARGET) for key in original):
        raise ValueError("Use the original export without shader baking")
    base_sha = hashlib.sha256(base.read_bytes()).hexdigest()
    manifest = {name: "res://" + name for name in original}
    driver = Path(__file__).with_name("pack_shaders.gd").resolve(strict=True)
    dest.parent.mkdir(exist_ok=True, parents=True)
    with tempfile.TemporaryDirectory(prefix="bake-", dir=dest.parent) as tmp:
        work = Path(tmp)
        assets = {}
        for key, data in shaders(source, base_sha):
            path = work / f"{len(assets)}.bin"
            path.write_bytes(data)
            manifest[key] = path.as_posix()
            assets[key] = hashlib.sha256(data).hexdigest()
        if not assets:
            raise ValueError("No D3D12 shaders in this capture")
        spec = work / "sources.json"
        spec.write_text(json.dumps(manifest, ensure_ascii=False), encoding="utf-8")
        result = work / "ready.pck"
        env = os.environ.copy()
        for key in ("APPDATA", "LOCALAPPDATA", "TEMP", "TMP"):
            (work / key).mkdir()
            env[key] = str(work / key)
        subprocess.run([str(godot), "--headless", "--main-pack", str(base), "--script", str(driver),
                        "--", "--migration-test", str(spec), str(result)], check=True, env=env, cwd=work)
        packed = {}
        read_package(result, digests=packed, engine=engine)
        if packed != original | assets:
            raise ValueError("Package does not match the original resources and shader list")
        # New output inherits the destination directory's access permissions, not the temp folder's.
        digest = hashlib.sha256(result.read_bytes()).hexdigest()
        with result.open("rb") as src, dest.open("xb") as dst:
            shutil.copyfileobj(src, dst)
        if hashlib.sha256(dest.read_bytes()).hexdigest() != digest:
            raise ValueError("Final package changed after copy")
    print("HD2D_BAKED", len(original), "original entries,", len(assets), "extra shaders,", digest)


if __name__ == "__main__":
    main()
