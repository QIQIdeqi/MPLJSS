"""Rebake Greyford's crescent cauldron into a new scratch project."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import subprocess
import sys

GAME = Path(__file__).resolve().parents[4] / "02_Prototype/AlchemyGodot"
TOOLS = GAME / "tools/hd2d"
sys.path.insert(0, str(TOOLS))
from voxel import Model, bake

BRONZE, HONEY, LIGHT, SHADOW = "a35736+", "e9a64a+", "ffdb83+", "753d32+"
IRON, COOL, SOOT, LIQ = "433852", "514563", "30283d", "1abbb3!"
# Each cross section is (base, height, radius, finish), in 20 mm cells.
BODY = [
    (11, 2, 10, SHADOW), (13, 1, 13, SOOT), (14, 2, 15, SOOT),
    (16, 2, 17, IRON), (18, 1, 18.4, SHADOW), (19, 1, 18.4, HONEY),
    (20, 2, 18, IRON), (22, 7, 18.5, COOL), (29, 2, 18, IRON), (31, 2, 17, SOOT),
    (33, 1, 16.5, BRONZE), (34, 1, 16, SHADOW), (35, 1, 17, BRONZE),
    (36, 1, 18.4, SHADOW), (37, 1, 18.4, BRONZE), (38, 1, 18.4, HONEY),
    (39, 1, 18.4, HONEY), (40, 1, 17.5, LIGHT),
]


def cauldron():
    m = Model(0.02)
    for x in range(-20, 20):
        for z in range(-20, 20):
            u, v = x + 0.5, z + 0.5
            r = math.hypot(u, v)
            angle = math.atan2(u, v)

            def layer(y, height, radius, color, inside=0):
                if inside <= r < radius:
                    m.box(x, y, z, 1, height, 1, color)

            # Twelve stepped hearth stones, ember bed and four stub feet.
            t = angle * 6 / math.pi + 0.5
            seam = abs(t - round(t)) * r < 0.51
            stone = ("8d7465", "af9176", "947665", "9e8676")[math.floor(t) % 4]
            layer(0, 1, 19, "5a4843")
            layer(1, 4, 19 if seam else 20, "624842" if seam else stone)
            layer(5, 1, 18 if seam else 19, "634743" if seam else stone)
            layer(6, 1, 16.8, "8c372a")
            layer(7, 1, 16, "f86025!")
            layer(8, 2, 14.4, "b73819!")
            layer(10, 2, 12, "ff8f2a!")
            layer(12, 1, 9, SOOT)
            flame = abs(math.sin(5 * angle + 0.5))
            if 12 < r < 16 and flame > 0.44:
                layer(8, 1, 16, "fc972b!")
                layer(9, 1, 15.6, "ffcc56!")
                if flame > 0.86:
                    layer(10, 2, 15.2, "fb7922!")
            if abs(abs(u) - 10) < 3 and abs(abs(v) - 10) < 3:
                layer(6, 2, 17.5, SHADOW)
                layer(8, 7, 16.5, SOOT)

            # Turned pot, open lip and two reflected arcs on the liquid.
            for y, height, radius, finish in BODY:
                layer(y, height, radius, finish, 14 if y >= 38 else 0)
            layer(38, 1, 14, "17646b!")
            layer(38, 1, 13.2, "119798!")
            layer(38, 1, 11.2, LIQ)
            if 9 < r < 11.2 and (-2.3 < angle < -1.22 or 0.4 < angle < 1.3):
                layer(38, 1, 12, "81f9d7!")
            if 6 < r < 7.5 and -0.7 < angle < 0.08:
                layer(38, 1, 8, "44ded0!")
            layer(39, 1, 15, BRONZE, 14)

    # Square forged handles, stepped mounting lugs and rivets.
    for side in (1, -1):
        def block(x, y, z, w, h, d, color):
            m.box(x if side == 1 else -x-w, y, z, w, h, d, color)

        block(16, 29, -4, 3, 5, 8, BRONZE)
        block(18, 29, -3, 2, 5, 6, HONEY)
        block(17, 21, -3, 3, 5, 6, BRONZE)
        for x, y, w, h in [(18, 32, 5, 3), (22, 31, 3, 3), (23, 25, 3, 7),
                           (22, 24, 3, 3), (19, 22, 4, 3)]:
            block(x, y, -2, w, h, 4, BRONZE)
            block(x, y+1, -2, w, h-1, 4, HONEY)
        block(19, 34, -2, 4, 1, 4, LIGHT)
        block(23, 27, -2, 3, 2, 4, SHADOW)
        block(23, 28, -2, 3, 1, 4, LIGHT)
        for front in (True, False):
            block(11, 24, 13 if front else -16, 2, 2, 3, BRONZE)
            block(11, 25, 15 if front else -16, 2, 1, 1, LIGHT)

    # Raised crescent and inset glass drop facing +Z.
    for x in range(-7, 7):
        for y in range(19, 32):
            u, v = x + 0.5, y - 24.5
            if math.hypot(u+0.5, v) < 6.25 and math.hypot(u-2, v-1.5) > 5:
                m.box(x, y, 16, 1, 1, 3, SHADOW)
                m.cell(x, y, 19, LIGHT if y > 25 or y == 22 else HONEY)
            if 23 <= y <= 29 and abs(u-2) < (1, 2, 2, 2, 1, 1, 0.6)[y-23]:
                m.box(x, y, 17, 1, 1, 2, "165365+")
                m.cell(x, y, 19, "84f8dc!" if x == 1 and y > 24 else "26cbb8!")
    for x, z, r in [(4, -5, 2.4), (-5, 3, 1.6), (0, -7, 1.0), (6, 4, 1.2)]:
        m.ellipsoid(x, 38, z, r, r*0.85, r, "4ce5ce!")
        m.cell(x-1 if r > 1.5 else x, 38+int(r*0.85), z, "b7ffe0!")
    m.socket("liquid", 0, 39, 0)
    return m


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="New directory outside the game project")
    parser.add_argument("--godot", default="godot")
    args = parser.parse_args()
    out = args.output.resolve()
    if out.is_relative_to(GAME):
        parser.error("Choose a scratch directory outside AlchemyGodot.")
    out.mkdir(parents=True, exist_ok=False)
    # Preserve the approved resource's internal name while baking outside the checkout.
    spec = bake(cauldron(), "model", out)
    (out / "catalog.json").write_text(json.dumps({"model": spec}), encoding="utf-8")
    (out / "project.godot").write_text("config_version=5\n", encoding="utf-8")
    # Godot would otherwise allocate a random local://ArrayMesh_xxxxx on each save.
    # Reuse the approved mesh's scene-local ID in this scratch copy of the converter.
    converter = (TOOLS / "bake.gd").read_text(encoding="utf-8")
    anchor = "mesh.resource_name = id"
    if converter.count(anchor) != 1:
        raise RuntimeError("Review the local mesh ID hook against the current bake.gd")
    stable = anchor + '\n\tmesh.resource_scene_unique_id = "ArrayMesh_y662m"'
    script = out / "bake.gd"
    script.write_text(converter.replace(anchor, stable), encoding="utf-8")
    subprocess.run([args.godot, "--headless", "--path", str(out), "--script",
                    str(script), "--", str(out)], check=True)
    product = out / "moon.res"
    (out / "art/hd2d/models/model.res").rename(product)
    for path in [out / "model.meshdata", out / "model.cells", product]:
        print(hashlib.sha256(path.read_bytes()).hexdigest(), path.name)


if __name__ == "__main__":
    main()
