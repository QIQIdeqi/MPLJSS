#!/usr/bin/env python3
"""Generate clean binary-alpha 3D atlas, UV manifest, and snow mask for Greyford Warehouse3D.

Matches GreyfordReference_approved.png & Warehouse.png palette:
- Thick warm wheat-straw thatched roof (brighter than Workshop3D's dark mossy wood shingles)
- Heavy timber framing + warm cream-grey plaster walls + mossy cobblestone footing
- Heavy timber open barn doors with iron strap hinges
- Shallow CargoRecess: cool dark-brown recessed interior walls + warm cream-buff grain sacks
- West HoistArm: exposed timber beam top (snow_mask WHITE) + rope & hanging tied sack (snow_mask BLACK)
- Strict 4px edge extrusion, 0 semi-transparent pixels, NEAREST_WITH_MIPMAPS + 0.46 scissor
"""

from __future__ import annotations

import json
import math
import random
from pathlib import Path
from PIL import Image, ImageDraw

ATLAS_W = 1024
ATLAS_H = 1024
PAD_PX = 4
PIXEL_SCALE = 4


def clamp(v: int, lo: int = 0, hi: int = 255) -> int:
    return max(lo, min(hi, int(v)))


def jitter_color(base: tuple[int, int, int], rng: random.Random, spread: int = 10) -> tuple[int, int, int, int]:
    d = rng.randint(-spread, spread)
    return (
        clamp(base[0] + d + rng.randint(-3, 3)),
        clamp(base[1] + d + rng.randint(-3, 3)),
        clamp(base[2] + d + rng.randint(-3, 3)),
        255,
    )


def scale_nearest(img: Image.Image, target_w: int, target_h: int) -> Image.Image:
    return img.resize((target_w, target_h), Image.Resampling.NEAREST)


def make_thatch_roof(w: int, h: int, seed: int) -> Image.Image:
    """Thick layered warm wheat-straw thatch roof with lashed timber ridge cap."""
    gw, gh = w // PIXEL_SCALE, h // PIXEL_SCALE
    img = Image.new("RGBA", (gw, gh), (0, 0, 0, 255))
    px = img.load()
    rng = random.Random(seed)

    straw_hi = (224, 178, 92)
    straw_mid = (196, 146, 68)
    straw_dk = (154, 108, 46)
    straw_shadow = (102, 68, 30)
    outline = (58, 38, 18, 255)
    ridge_wood = (164, 114, 58)
    lash_rope = (228, 194, 124)

    tiers = 5
    tier_h = (gh - 6) // tiers

    # Top lashed timber ridge pole (y in 0..5)
    for yy in range(6):
        for xx in range(gw):
            is_lash = (xx % 11 in (4, 5))
            if yy in (0, 5):
                px[xx, yy] = outline
            elif is_lash:
                px[xx, yy] = jitter_color(lash_rope, rng, 6)
            elif yy == 1:
                px[xx, yy] = jitter_color((194, 142, 78), rng, 6)
            else:
                px[xx, yy] = jitter_color(ridge_wood, rng, 7)

    # Layered straw thatch courses with serrated shadow overhang
    for t in range(tiers):
        y0 = 6 + t * tier_h
        y1 = gh if t == tiers - 1 else y0 + tier_h
        # Generate jagged bottom lip per column
        lip = [rng.randint(0, 2) for _ in range(gw)]
        for xx in range(gw):
            col_tone = rng.choice([straw_hi, straw_mid, straw_mid, straw_dk])
            for yy in range(y0, y1):
                rel = yy - y0
                dist_bot = (y1 - 1) - yy
                if dist_bot < lip[xx]:
                    px[xx, yy] = outline
                elif dist_bot == lip[xx]:
                    px[xx, yy] = jitter_color(straw_shadow, rng, 6)
                elif rel == 0:
                    px[xx, yy] = jitter_color(straw_shadow, rng, 6)
                elif rel <= 2:
                    px[xx, yy] = jitter_color(straw_dk, rng, 7)
                elif rel == 3 or (xx % 3 == 0 and rel < tier_h - 3):
                    px[xx, yy] = jitter_color(straw_hi, rng, 8)
                else:
                    px[xx, yy] = jitter_color(col_tone, rng, 9)

    return scale_nearest(img, w, h)


def make_warehouse_wall(w: int, h: int, seed: int, side_braces: bool = False) -> Image.Image:
    """Heavy dark-oak timber framing with warm cream-grey plaster infill."""
    gw, gh = w // PIXEL_SCALE, h // PIXEL_SCALE
    img = Image.new("RGBA", (gw, gh), (0, 0, 0, 255))
    px = img.load()
    rng = random.Random(seed)

    plaster = (212, 198, 168)
    plaster_dk = (186, 172, 144)
    wood = (116, 78, 44)
    wood_hi = (146, 102, 58)
    wood_dk = (74, 48, 28)
    outline = (42, 28, 18, 255)

    for yy in range(gh):
        for xx in range(gw):
            n = math.sin(xx * 0.18 + seed) * math.cos(yy * 0.17 - seed)
            px[xx, yy] = jitter_color(plaster if n > -0.15 else plaster_dk, rng, 6)

    # Hand-painted plaster cracks
    for _ in range(5):
        cx = rng.randint(8, gw - 9)
        cy = rng.randint(8, gh - 9)
        for _step in range(rng.randint(8, 16)):
            if 2 <= cx < gw - 2 and 2 <= cy < gh - 2:
                px[cx, cy] = (142, 128, 104, 255)
            cx += rng.choice([-1, 0, 1])
            cy += rng.choice([0, 1])

    def beam_h(y0: int, y1: int) -> None:
        for yy in range(max(0, y0), min(gh, y1)):
            for xx in range(gw):
                if yy in (y0, y1 - 1):
                    px[xx, yy] = outline
                elif yy == y0 + 1:
                    px[xx, yy] = jitter_color(wood_hi, rng, 5)
                elif yy == y1 - 2:
                    px[xx, yy] = jitter_color(wood_dk, rng, 5)
                else:
                    px[xx, yy] = jitter_color(wood, rng, 6)

    def beam_v(x0: int, x1: int) -> None:
        for yy in range(gh):
            for xx in range(max(0, x0), min(gw, x1)):
                if xx in (x0, x1 - 1):
                    px[xx, yy] = outline
                elif xx == x0 + 1:
                    px[xx, yy] = jitter_color(wood_hi, rng, 5)
                elif xx == x1 - 2:
                    px[xx, yy] = jitter_color(wood_dk, rng, 5)
                else:
                    px[xx, yy] = jitter_color(wood, rng, 6)

    def brace(x0: int, y0: int, x1: int, y1: int) -> None:
        steps = max(abs(x1 - x0), abs(y1 - y0))
        for i in range(steps + 1):
            t = i / max(1, steps)
            cx = int(round(x0 + (x1 - x0) * t))
            cy = int(round(y0 + (y1 - y0) * t))
            for dy in range(-1, 2):
                for dx in range(-1, 2):
                    tx, ty = cx + dx, cy + dy
                    if 0 <= tx < gw and 0 <= ty < gh:
                        px[tx, ty] = outline if (abs(dx) == 1 and abs(dy) == 1) else jitter_color(wood, rng, 6)

    mid_x = gw // 2
    mid_y = gh // 2
    if side_braces:
        brace(5, gh - 6, mid_x - 3, mid_y + 2)
        brace(gw - 6, gh - 6, mid_x + 3, mid_y + 2)
    else:
        brace(5, mid_y - 3, mid_x - 4, 6)
        brace(gw - 6, mid_y - 3, mid_x + 4, 6)

    beam_v(0, 5)
    beam_v(gw - 5, gw)
    beam_v(mid_x - 2, mid_x + 3)
    beam_h(0, 5)
    beam_h(mid_y - 2, mid_y + 3)
    beam_h(gh - 5, gh)

    return scale_nearest(img, w, h)


def make_barn_door(w: int, h: int, seed: int) -> Image.Image:
    """Heavy planked barn door leaf with black iron strap hinges & pull ring."""
    gw, gh = w // PIXEL_SCALE, h // PIXEL_SCALE
    img = Image.new("RGBA", (gw, gh), (0, 0, 0, 255))
    px = img.load()
    rng = random.Random(seed)

    wood = (132, 86, 48)
    wood_hi = (162, 110, 62)
    wood_dk = (92, 58, 32)
    outline = (40, 26, 16, 255)
    iron = (62, 64, 68)
    iron_hi = (98, 102, 108)

    plank_w = 8
    for xx in range(gw):
        is_seam = (xx % plank_w == 0)
        is_hi = (xx % plank_w == 1)
        for yy in range(gh):
            if xx in (0, gw - 1) or yy in (0, gh - 1):
                px[xx, yy] = outline
            elif is_seam:
                px[xx, yy] = outline
            elif is_hi:
                px[xx, yy] = jitter_color(wood_hi, rng, 5)
            else:
                px[xx, yy] = jitter_color(wood if (xx // plank_w) % 2 == 0 else wood_dk, rng, 6)

    # Top & bottom cross battens + iron hinge straps
    for sy in [10, gh - 16]:
        for yy in range(sy, sy + 5):
            for xx in range(2, gw - 10):
                if yy in (sy, sy + 4) or xx in (2, gw - 11):
                    px[xx, yy] = outline
                elif yy == sy + 1:
                    px[xx, yy] = jitter_color(iron_hi, rng, 4)
                else:
                    px[xx, yy] = jitter_color(iron, rng, 4)

    # Iron pull ring near inner edge
    rcx, rcy = gw - 9, gh // 2
    for yy in range(rcy - 4, rcy + 5):
        for xx in range(rcx - 4, rcx + 5):
            d = math.hypot(xx - rcx, yy - rcy)
            if 2.2 <= d <= 4.0:
                px[xx, yy] = (*iron_hi, 255) if yy < rcy else (*iron, 255)

    return scale_nearest(img, w, h)


def make_grain_sacks(w: int, h: int, seed: int) -> Image.Image:
    """Warm cream-buff burlap grain sacks (high albedo luma for pure-night readability)."""
    gw, gh = w // PIXEL_SCALE, h // PIXEL_SCALE
    img = Image.new("RGBA", (gw, gh), (0, 0, 0, 255))
    px = img.load()
    rng = random.Random(seed)

    burlap_hi = (232, 206, 152)
    burlap_mid = (206, 178, 124)
    burlap_dk = (162, 134, 88)
    crease = (96, 74, 46, 255)
    tie_rope = (132, 92, 52, 255)

    for yy in range(gh):
        for xx in range(gw):
            # Subtle woven burlap cross-hatch + rounded plump shading
            nx = (xx / max(1, gw - 1)) * 2.0 - 1.0
            ny = (yy / max(1, gh - 1)) * 2.0 - 1.0
            roundness = 1.0 - 0.35 * (nx * nx + ny * ny)
            weave = 5 if ((xx + yy) % 2 == 0) else -4
            if roundness > 0.78:
                base = burlap_hi
            elif roundness > 0.56:
                base = burlap_mid
            else:
                base = burlap_dk
            px[xx, yy] = (
                clamp(base[0] + weave + rng.randint(-4, 4)),
                clamp(base[1] + weave + rng.randint(-4, 4)),
                clamp(base[2] + weave + rng.randint(-4, 4)),
                255,
            )

    # Diagonal plump folds & stitched seam borders
    for xx in range(gw):
        px[xx, 0] = crease
        px[xx, gh - 1] = crease
    for yy in range(gh):
        px[0, yy] = crease
        px[gw - 1, yy] = crease
    # Burlap tie band near top
    for yy in range(6, 9):
        for xx in range(4, gw - 4):
            px[xx, yy] = tie_rope if yy == 7 else crease

    return scale_nearest(img, w, h)


def make_recess_wall(w: int, h: int, seed: int) -> Image.Image:
    """Cool dark-brown recessed interior timber wall for CargoRecess depth contrast."""
    gw, gh = w // PIXEL_SCALE, h // PIXEL_SCALE
    img = Image.new("RGBA", (gw, gh), (0, 0, 0, 255))
    px = img.load()
    rng = random.Random(seed)

    base = (62, 50, 44)
    dk = (44, 36, 32)
    seam = (28, 22, 20, 255)

    for yy in range(gh):
        for xx in range(gw):
            if xx % 10 == 0 or yy in (0, gh - 1):
                px[xx, yy] = seam
            else:
                px[xx, yy] = jitter_color(base if (xx // 10) % 2 == 0 else dk, rng, 5)
    return scale_nearest(img, w, h)


def make_hoist_sack(w: int, h: int, seed: int) -> Image.Image:
    """Hanging tied burlap sack + thick braided rope texture (snow_mask BLACK)."""
    gw, gh = w // PIXEL_SCALE, h // PIXEL_SCALE
    img = Image.new("RGBA", (gw, gh), (0, 0, 0, 255))
    px = img.load()
    rng = random.Random(seed)

    sack_hi = (224, 194, 138)
    sack_mid = (192, 160, 108)
    sack_dk = (142, 114, 74)
    rope = (138, 102, 58)
    outline = (48, 34, 22, 255)

    for yy in range(gh):
        for xx in range(gw):
            if yy < 10:
                # Top neck / rope lashing region
                px[xx, yy] = outline if yy in (0, 9) else jitter_color(rope, rng, 7)
            else:
                nx = (xx / max(1, gw - 1)) * 2.0 - 1.0
                shade = 1.0 - 0.45 * nx * nx
                base = sack_hi if shade > 0.80 else (sack_mid if shade > 0.62 else sack_dk)
                if (xx % 7 == 0 and yy > 12 and yy < gh - 6):
                    px[xx, yy] = jitter_color(sack_dk, rng, 5)
                else:
                    px[xx, yy] = jitter_color(base, rng, 6)
    return scale_nearest(img, w, h)


def make_loft_window(w: int, h: int, seed: int) -> Image.Image:
    """Upper gable loft timber shutter window."""
    gw, gh = w // PIXEL_SCALE, h // PIXEL_SCALE
    img = Image.new("RGBA", (gw, gh), (0, 0, 0, 255))
    px = img.load()
    rng = random.Random(seed)

    frame = (98, 66, 38)
    shutter = (134, 92, 52)
    outline = (40, 26, 16, 255)

    for yy in range(gh):
        for xx in range(gw):
            if xx in (0, gw - 1) or yy in (0, gh - 1):
                px[xx, yy] = outline
            elif xx < 4 or xx >= gw - 4 or yy < 4 or yy >= gh - 4:
                px[xx, yy] = jitter_color(frame, rng, 5)
            elif xx == gw // 2 or yy == gh // 2 or yy % 6 == 0:
                px[xx, yy] = outline
            else:
                px[xx, yy] = jitter_color(shutter, rng, 6)
    return scale_nearest(img, w, h)


def make_timber_grain(w: int, h: int, seed: int, dark: bool = False) -> Image.Image:
    gw, gh = w // PIXEL_SCALE, h // PIXEL_SCALE
    img = Image.new("RGBA", (gw, gh), (0, 0, 0, 255))
    px = img.load()
    rng = random.Random(seed)

    base = (82, 56, 36) if dark else (128, 88, 50)
    hi = (104, 72, 46) if dark else (158, 114, 68)
    seam = (42, 28, 18, 255)

    for xx in range(gw):
        col_mod = rng.randint(-5, 5)
        for yy in range(gh):
            if xx % 8 == 0:
                px[xx, yy] = seam
            elif xx % 8 == 1:
                px[xx, yy] = jitter_color(hi, rng, 5)
            else:
                streak = int(math.sin(yy * 0.35 + xx * 0.8) * 6)
                px[xx, yy] = (
                    clamp(base[0] + col_mod + streak),
                    clamp(base[1] + col_mod + streak),
                    clamp(base[2] + col_mod + streak),
                    255,
                )
    return scale_nearest(img, w, h)


def make_stone_tile(w: int, h: int, seed: int) -> Image.Image:
    gw, gh = w // PIXEL_SCALE, h // PIXEL_SCALE
    img = Image.new("RGBA", (gw, gh), (0, 0, 0, 255))
    px = img.load()
    rng = random.Random(seed)

    palette = [(134, 130, 118), (114, 112, 102), (148, 144, 130), (98, 98, 90)]
    moss = (92, 124, 50)
    mortar = (58, 56, 50, 255)

    row_h = 6
    for r, yy0 in enumerate(range(0, gh, row_h)):
        x = -(r % 2) * 4
        while x < gw:
            bw = rng.randint(7, 11)
            sc = rng.choice(palette)
            is_mossy = rng.random() < 0.25
            for yy in range(yy0, min(gh, yy0 + row_h)):
                for xx in range(max(0, x), min(gw, x + bw)):
                    if yy == yy0 or xx == x:
                        px[xx, yy] = mortar
                    elif yy == yy0 + 1 and is_mossy and rng.random() < 0.6:
                        px[xx, yy] = jitter_color(moss, rng, 8)
                    elif yy == yy0 + 1:
                        px[xx, yy] = (clamp(sc[0] + 16), clamp(sc[1] + 15), clamp(sc[2] + 13), 255)
                    else:
                        px[xx, yy] = jitter_color(sc, rng, 6)
            x += bw
    return scale_nearest(img, w, h)


def extrude_patch(atlas: Image.Image, mask: Image.Image, patch: Image.Image, x: int, y: int, snow_val: int) -> None:
    pw, ph = patch.size
    atlas.paste(patch, (x, y))
    snow_patch = Image.new("RGBA", (pw, ph), (snow_val, snow_val, snow_val, 255))
    mask.paste(snow_patch, (x, y))

    for p in range(1, PAD_PX + 1):
        atlas.paste(patch.crop((0, 0, pw, 1)), (x, y - p))
        atlas.paste(patch.crop((0, ph - 1, pw, ph)), (x, y + ph - 1 + p))
        atlas.paste(patch.crop((0, 0, 1, ph)), (x - p, y))
        atlas.paste(patch.crop((pw - 1, 0, pw, ph)), (x + pw - 1 + p, y))

        mask.paste(snow_patch.crop((0, 0, pw, 1)), (x, y - p))
        mask.paste(snow_patch.crop((0, ph - 1, pw, ph)), (x, y + ph - 1 + p))
        mask.paste(snow_patch.crop((0, 0, 1, ph)), (x - p, y))
        mask.paste(snow_patch.crop((pw - 1, 0, pw, ph)), (x + pw - 1 + p, y))

    corners = [
        (patch.getpixel((0, 0)), x - PAD_PX, y - PAD_PX),
        (patch.getpixel((pw - 1, 0)), x + pw, y - PAD_PX),
        (patch.getpixel((0, ph - 1)), x - PAD_PX, y + ph),
        (patch.getpixel((pw - 1, ph - 1)), x + pw, y + ph),
    ]
    adraw = ImageDraw.Draw(atlas)
    mdraw = ImageDraw.Draw(mask)
    for col, cx, cy in corners:
        adraw.rectangle([cx, cy, cx + PAD_PX - 1, cy + PAD_PX - 1], fill=col)
        mdraw.rectangle([cx, cy, cx + PAD_PX - 1, cy + PAD_PX - 1], fill=(snow_val, snow_val, snow_val, 255))


def verify_binary_alpha(img: Image.Image) -> int:
    semi = 0
    pixels = img.get_flattened_data() if hasattr(img, "get_flattened_data") else img.getdata()
    for _r, _g, _b, a in pixels:
        if a not in (0, 255):
            semi += 1
    return semi


def uv_quad(x: int, y: int, w: int, h: int) -> list[list[float]]:
    u0, v0 = x / ATLAS_W, y / ATLAS_H
    u1, v1 = (x + w) / ATLAS_W, (y + h) / ATLAS_H
    return [
        [round(u0, 6), round(v0, 6)],
        [round(u1, 6), round(v0, 6)],
        [round(u1, 6), round(v1, 6)],
        [round(u0, 6), round(v1, 6)],
    ]


def main() -> None:
    repo_root = Path(__file__).resolve().parents[1]
    out_dir = repo_root / "art" / "village_hd"
    out_dir.mkdir(parents=True, exist_ok=True)

    atlas = Image.new("RGBA", (ATLAS_W, ATLAS_H), (0, 0, 0, 0))
    snow_mask = Image.new("RGBA", (ATLAS_W, ATLAS_H), (255, 255, 255, 255))

    specs = [
        ("roof_front", (16, 16, 448, 256), "RoofFrontMesh", False, 255, lambda w, h: make_thatch_roof(w, h, 501)),
        ("roof_back", (480, 16, 448, 256), "RoofBackMesh", False, 255, lambda w, h: make_thatch_roof(w, h, 502)),
        ("front_wall", (16, 288, 320, 288), "FrontWalls", False, 255, lambda w, h: make_warehouse_wall(w, h, 503, False)),
        ("side_wall", (352, 288, 320, 288), "SideWalls", False, 255, lambda w, h: make_warehouse_wall(w, h, 504, True)),
        ("door_plank", (688, 288, 160, 288), "FrontWalls", False, 0, lambda w, h: make_barn_door(w, h, 505)),
        ("hoist_beam_top", (864, 288, 144, 288), "HoistArm", False, 255, lambda w, h: make_timber_grain(w, h, 506, False)),
        ("cargo_sacks", (16, 592, 320, 192), "CargoRecess", False, 0, lambda w, h: make_grain_sacks(w, h, 507)),
        ("recess_wall", (352, 592, 320, 192), "CargoRecess", False, 0, lambda w, h: make_recess_wall(w, h, 508)),
        ("hoist_sack", (688, 592, 160, 192), "HoistArm", False, 0, lambda w, h: make_hoist_sack(w, h, 509)),
        ("loft_window", (864, 592, 144, 192), "FrontLintelMesh", False, 0, lambda w, h: make_loft_window(w, h, 510)),
        ("timber_underside", (16, 800, 320, 192), "RoofUnderside", False, 0, lambda w, h: make_timber_grain(w, h, 511, True)),
        ("stone_base", (352, 800, 320, 192), "BaseMesh", False, 255, lambda w, h: make_stone_tile(w, h, 512)),
    ]

    faces_manifest: dict[str, dict] = {}
    for name, (x, y, w, h), group, cutout, snow_val, builder in specs:
        patch = builder(w, h)
        extrude_patch(atlas, snow_mask, patch, x, y, snow_val)
        faces_manifest[name] = {
            "mesh_group": group,
            "cutout_alpha": cutout,
            "snow_allowed": snow_val > 127,
            "rect_px": [x, y, w, h],
            "uv_quad_tl_tr_br_bl": uv_quad(x, y, w, h),
            "uv_center": [round((x + w * 0.5) / ATLAS_W, 6), round((y + h * 0.5) / ATLAS_H, 6)],
        }

    semi_count = verify_binary_alpha(atlas)
    if semi_count != 0:
        raise RuntimeError(f"Atlas has {semi_count} semi-transparent pixels")

    atlas_path = out_dir / "warehouse_3d_atlas.png"
    mask_path = out_dir / "warehouse_3d_snow_mask.png"
    json_path = out_dir / "warehouse_3d_atlas.json"

    atlas.save(atlas_path, "PNG")
    snow_mask.convert("RGB").save(mask_path, "PNG")

    manifest = {
        "schema_version": "1.0",
        "asset_id": "warehouse_3d_clean",
        "atlas_file": "warehouse_3d_atlas.png",
        "snow_mask_file": "warehouse_3d_snow_mask.png",
        "atlas_size_px": [ATLAS_W, ATLAS_H],
        "extrude_padding_px": PAD_PX,
        "pixels_per_unit": 128,
        "sampling_spec": {
            "texture_filter": "NEAREST_WITH_MIPMAPS",
            "alpha_scissor_threshold": 0.46,
            "semi_transparent_edge_pixels": semi_count,
        },
        "snow_spec": {
            "surface_kind": 7,
            "snow_slope_threshold": 0.38,
            "exempt_faces": ["door_plank", "cargo_sacks", "recess_wall", "hoist_sack", "loft_window", "timber_underside"],
        },
        "faces": faces_manifest,
    }
    json_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"OK generated {atlas_path.name}, {mask_path.name}, {json_path.name} (semi_alpha={semi_count})")


if __name__ == "__main__":
    main()
