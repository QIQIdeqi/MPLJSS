"""Generate Well3D's pixel atlas and snow mask. Cell order matches hd_village_well3d.gd."""

from pathlib import Path
from random import Random

from PIL import Image, ImageDraw

SIZE = 256
TILE = 64
PAD = 4
STEP = TILE + 2 * PAD


def make_tile(kind):
    rng = Random(kind)
    tile = Image.new("RGB", (32, 32))
    pixels = tile.load()
    for y in range(32):
        for x in range(32):
            if kind == "shingles":
                row, course = divmod(y, 8)
                plank, edge = divmod(x + 4 * (row % 2), 8)
                base = (72, 49, 31) if edge == 0 or course == 7 else (
                    (169, 126, 76) if course == 6 else (129 + 6 * (plank % 3), 91, 54)
                )
            elif kind in ("stone", "coping", "inner"):
                course = y % 11
                edge = x in (0, 31) if y // 11 % 2 == 0 else x == 16
                base = {
                    "stone": (130, 123, 104),
                    "coping": (167, 154, 122),
                    "inner": (81, 83, 74),
                }[kind]
                if kind == "coping":
                    if x == 0:
                        base = (108, 103, 85)
                    elif y in (0, 1) or x == 1:
                        base = (181, 168, 138)
                elif course == 10 or edge:
                    base = (71, 72, 62) if kind == "stone" else (48, 57, 53)
                elif kind == "stone" and y > 23 and (x + y * 2) % 17 < 7:
                    base = (102, 105, 66)
            elif kind == "water":
                ripple = (y + (x // 6) % 2) % 7 == 0 and (x + 3 * y) % 19 < 12
                base = (56, 116, 114) if ripple else (29, 71, 77)
            elif kind == "hoops":
                base = (77, 64, 48) if y in (5, 6, 24, 25) else (149, 102, 54)
                if x in (0, 31):
                    base = (83, 55, 32)
            else:
                base = (88, 58, 35) if x % 9 in (0, 1) else (120, 83, 49)
            shade = rng.randint(-7, 7)
            pixels[x, y] = tuple(channel + shade for channel in base)
    return tile.resize((TILE, TILE), Image.Resampling.NEAREST).convert("RGBA")


def main():
    atlas = Image.new("RGBA", (SIZE, SIZE))
    mask = Image.new("L", (SIZE, SIZE))
    mask_draw = ImageDraw.Draw(mask)
    cells = ("shingles", "wood", "stone", "coping", "inner", "water", "hoops")
    for index, kind in enumerate(cells):
        x, y = (index % 3) * STEP, (index // 3) * STEP
        tile = make_tile(kind)
        atlas.paste(tile, (x + PAD, y + PAD))
        for bounds, pos, size in (
            ((0, 0, 1, TILE), (x, y + PAD), (PAD, TILE)),
            ((TILE - 1, 0, TILE, TILE), (x + PAD + TILE, y + PAD), (PAD, TILE)),
        ):
            atlas.paste(tile.crop(bounds).resize(size, Image.Resampling.NEAREST), pos)
        row = atlas.crop((x, y + PAD, x + STEP, y + PAD + 1))
        atlas.paste(row.resize((STEP, PAD), Image.Resampling.NEAREST), (x, y))
        row = atlas.crop((x, y + PAD + TILE - 1, x + STEP, y + PAD + TILE))
        atlas.paste(row.resize((STEP, PAD), Image.Resampling.NEAREST), (x, y + PAD + TILE))
        if kind in ("shingles", "coping"):
            mask_draw.rectangle((x, y, x + STEP - 1, y + STEP - 1), fill=255)
    art = Path(__file__).resolve().parents[1] / "art" / "village_hd"
    atlas.save(art / "well_3d_atlas.png")
    mask.save(art / "well_3d_snow_mask.png")


if __name__ == "__main__":
    main()
