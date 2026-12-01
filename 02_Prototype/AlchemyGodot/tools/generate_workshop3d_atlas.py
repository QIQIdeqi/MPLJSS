#!/usr/bin/env python3
"""Generate clean binary-alpha 3D atlas, UV manifest, and snow mask for Greyford Workshop3D.

Matches GreyfordReference_approved.png & Workshop.png pixel art palette:
- Cold grey-blue / weathered dark cedar wood shingles with lush olive-green moss patches
- Warm oak timber posts, rafters, gable truss, workbench & bottle shelves
- Cool grey mossy cobblestone foundation & slim rear-left stone chimney
- Hanging alchemy flask wooden sign (binary alpha cutout)
- Strict 4px edge extrusion, 0 semi-transparent pixels, NEAREST_WITH_MIPMAPS + 0.46 scissor
- Aligned snow_mask_texture: white(255) on roof/chimney/exterior stone, black(0) on workbench/sign/shelves/underside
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
PIXEL_SCALE = 4  # 4x4 atlas pixels per crisp pixel-art texel (aligned to house_3d_atlas visual density)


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


def make_roof_shingles(w: int, h: int, seed: int) -> Image.Image:
    """Weathered grey-brown / cool slate cedar shingles with olive-green moss patches."""
    gw, gh = w // PIXEL_SCALE, h // PIXEL_SCALE
    img = Image.new("RGBA", (gw, gh), (0, 0, 0, 255))
    px = img.load()
    rng = random.Random(seed)

    # Palette matched to Workshop.png & GreyfordReference_approved.png
    shingle_tones = [
        (86, 76, 70),   # cool grey-brown shingle
        (98, 84, 72),   # weathered cedar
        (76, 68, 66),   # slate shadow shingle
        (110, 94, 78),  # sun-warmed shingle
        (68, 63, 62),   # dark damp shingle
    ]
    moss_tones = [
        (84, 118, 48),
        (106, 142, 54),
        (64, 96, 40),
        (126, 158, 62),
    ]
    outline = (42, 34, 30, 255)
    highlight_lip = (128, 112, 92, 255)
    ridge_wood = (122, 90, 58)

    row_h = 8
    rows = gh // row_h

    # Pre-generate moss blobs (more concentrated near lower/middle courses and corners)
    moss_centers = []
    for _ in range(18):
        cx = rng.uniform(4, gw - 5)
        cy = rng.uniform(6, gh - 5)
        rx = rng.uniform(3.5, 9.0)
        ry = rng.uniform(2.5, 6.0)
        moss_centers.append((cx, cy, rx, ry))

    for r in range(rows + 1):
        y0 = r * row_h
        y1 = min(gh, y0 + row_h)
        stagger = (r % 2) * 5
        x = -stagger
        while x < gw:
            tw = rng.randint(9, 13)
            base = rng.choice(shingle_tones)
            # Subtle vertical weathering gradient (darker near top ridge & bottom damp edge)
            if r == 0:
                base = ridge_wood
            for yy in range(y0, y1):
                local_y = yy - y0
                for xx in range(max(0, x), min(gw, x + tw)):
                    local_x = xx - x
                    if r == 0 and yy < 4:
                        # Top timber ridge cap strip
                        col = jitter_color(ridge_wood, rng, 7)
                        if yy == 0 or yy == 3:
                            col = outline
                        elif yy == 1:
                            col = (154, 118, 78, 255)
                        px[xx, yy] = col
                        continue
                    if local_y == row_h - 1:
                        px[xx, yy] = outline
                    elif local_x == 0:
                        px[xx, yy] = (48, 40, 36, 255)
                    elif local_y == 0:
                        # Shadow cast by row above
                        px[xx, yy] = (clamp(base[0] - 24), clamp(base[1] - 22), clamp(base[2] - 20), 255)
                    elif local_y == row_h - 2 and rng.random() < 0.55:
                        px[xx, yy] = highlight_lip
                    else:
                        grain = -6 if (local_x % 3 == 1) else 4
                        px[xx, yy] = (
                            clamp(base[0] + grain + rng.randint(-4, 4)),
                            clamp(base[1] + grain + rng.randint(-4, 4)),
                            clamp(base[2] + grain + rng.randint(-4, 4)),
                            255,
                        )
            x += tw

    # Paint crisp pixel-art moss clusters over shingles
    for yy in range(4, gh - 1):
        for xx in range(gw):
            best = 0.0
            for cx, cy, rx, ry in moss_centers:
                dx = (xx - cx) / rx
                dy = (yy - cy) / ry
                d2 = dx * dx + dy * dy
                if d2 < 1.0:
                    score = 1.0 - d2 + rng.uniform(-0.22, 0.22)
                    if score > best:
                        best = score
            if best > 0.38:
                if best > 0.72:
                    c = moss_tones[3]
                elif best > 0.55:
                    c = moss_tones[1]
                elif best > 0.45:
                    c = moss_tones[0]
                else:
                    c = moss_tones[2]
                px[xx, yy] = jitter_color(c, rng, 6)

    # Bottom eave shadow lip
    for xx in range(gw):
        px[xx, gh - 1] = outline

    return scale_nearest(img, w, h)


def make_plaster_timber_wall(w: int, h: int, seed: int, has_herb_window: bool = False) -> Image.Image:
    """Half-timbered plaster & dark-oak wall with lower stone band (matches house_3d_atlas palette)."""
    gw, gh = w // PIXEL_SCALE, h // PIXEL_SCALE
    img = Image.new("RGBA", (gw, gh), (0, 0, 0, 255))
    px = img.load()
    rng = random.Random(seed)

    plaster = (205, 190, 158)
    plaster_dark = (178, 162, 132)
    wood = (118, 82, 50)
    wood_hi = (144, 102, 64)
    wood_dk = (74, 50, 32)
    outline = (44, 30, 20, 255)
    stone_palette = [(128, 126, 114), (110, 109, 98), (146, 142, 128), (94, 95, 86)]
    moss_col = (94, 124, 52)

    stone_top = int(gh * 0.78)

    # Fill plaster background with subtle hand-painted cracks & damp patches
    for yy in range(stone_top):
        for xx in range(gw):
            n = math.sin(xx * 0.22 + seed) * math.cos(yy * 0.19 - seed)
            base = plaster if n > -0.15 else plaster_dark
            px[xx, yy] = jitter_color(base, rng, 6)

    # Subtle cracks on plaster
    for _ in range(4):
        cx = rng.randint(10, gw - 11)
        cy = rng.randint(10, stone_top - 12)
        for _step in range(rng.randint(8, 16)):
            if 2 <= cx < gw - 2 and 2 <= cy < stone_top - 2:
                px[cx, cy] = (132, 118, 96, 255)
            cx += rng.choice([-1, 0, 1])
            cy += rng.choice([0, 1])

    # Lower cobblestone band
    row_h = 5
    for r, yy0 in enumerate(range(stone_top, gh, row_h)):
        x = -(r % 2) * 4
        while x < gw:
            bw = rng.randint(6, 10)
            sc = rng.choice(stone_palette)
            has_moss = rng.random() < 0.28
            for yy in range(yy0, min(gh, yy0 + row_h)):
                for xx in range(max(0, x), min(gw, x + bw)):
                    if yy == yy0 or xx == x:
                        px[xx, yy] = (62, 60, 52, 255)
                    elif has_moss and yy == yy0 + 1 and rng.random() < 0.6:
                        px[xx, yy] = jitter_color(moss_col, rng, 8)
                    else:
                        px[xx, yy] = jitter_color(sc, rng, 7)
            x += bw

    # Timber framing helper
    def draw_beam_h(y0: int, y1: int) -> None:
        for yy in range(max(0, y0), min(gh, y1)):
            for xx in range(gw):
                if yy == y0 or yy == y1 - 1:
                    px[xx, yy] = outline
                elif yy == y0 + 1:
                    px[xx, yy] = jitter_color(wood_hi, rng, 5)
                elif yy == y1 - 2:
                    px[xx, yy] = jitter_color(wood_dk, rng, 5)
                else:
                    px[xx, yy] = jitter_color(wood, rng, 6)

    def draw_beam_v(x0: int, x1: int, y0: int, y1: int) -> None:
        for yy in range(max(0, y0), min(gh, y1)):
            for xx in range(max(0, x0), min(gw, x1)):
                if xx == x0 or xx == x1 - 1:
                    px[xx, yy] = outline
                elif xx == x0 + 1:
                    px[xx, yy] = jitter_color(wood_hi, rng, 5)
                elif xx == x1 - 2:
                    px[xx, yy] = jitter_color(wood_dk, rng, 5)
                else:
                    px[xx, yy] = jitter_color(wood, rng, 6)

    # Diagonal braces
    def draw_brace(x0: int, y0: int, x1: int, y1: int, thick: int = 3) -> None:
        steps = max(abs(x1 - x0), abs(y1 - y0))
        for i in range(steps + 1):
            t = i / max(1, steps)
            cx = int(round(x0 + (x1 - x0) * t))
            cy = int(round(y0 + (y1 - y0) * t))
            for dy in range(-thick // 2, thick // 2 + 1):
                for dx in range(-thick // 2, thick // 2 + 1):
                    tx, ty = cx + dx, cy + dy
                    if 0 <= tx < gw and 0 <= ty < stone_top:
                        if abs(dx) == thick // 2 and abs(dy) == thick // 2:
                            px[tx, ty] = outline
                        else:
                            px[tx, ty] = jitter_color(wood, rng, 6)

    mid_x = gw // 2
    draw_brace(5, stone_top - 4, mid_x - 3, 24, 3)
    draw_brace(gw - 6, stone_top - 4, mid_x + 3, 24, 3)

    # Vertical posts (edges + center)
    draw_beam_v(0, 5, 0, stone_top)
    draw_beam_v(gw - 5, gw, 0, stone_top)
    draw_beam_v(mid_x - 2, mid_x + 3, 0, stone_top)

    # Horizontal beams (top plate, mid rail, sill over stone)
    draw_beam_h(0, 5)
    draw_beam_h(stone_top - 4, stone_top + 1)

    if has_herb_window:
        # Small warm alchemy shelf niche / shuttered vent on left exterior wall
        wx0, wy0, wx1, wy1 = mid_x - 12, 16, mid_x + 12, 34
        for yy in range(wy0, wy1):
            for xx in range(wx0, wx1):
                if yy in (wy0, wy1 - 1) or xx in (wx0, wx1 - 1):
                    px[xx, yy] = outline
                elif yy in (wy0 + 1, wy1 - 2) or xx in (wx0 + 1, wx1 - 2):
                    px[xx, yy] = jitter_color(wood_hi, rng, 4)
                elif xx == mid_x or yy == (wy0 + wy1) // 2:
                    px[xx, yy] = jitter_color(wood_dk, rng, 4)
                else:
                    # Subtle warm amber bounce inside workshop window
                    px[xx, yy] = jitter_color((226, 166, 82), rng, 8)
    else:
        # Wooden wall planks lining interior half-wall on back wall
        draw_beam_h(int(stone_top * 0.48), int(stone_top * 0.48) + 4)

    return scale_nearest(img, w, h)


def make_stone_tile(w: int, h: int, seed: int, mossy: bool = True) -> Image.Image:
    """Cobblestone / masonry texture for foundation & slim stone chimney."""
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
            is_mossy = mossy and rng.random() < 0.30
            for yy in range(yy0, min(gh, yy0 + row_h)):
                for xx in range(max(0, x), min(gw, x + bw)):
                    if yy == yy0 or xx == x:
                        px[xx, yy] = mortar
                    elif yy == yy0 + 1 and is_mossy and rng.random() < 0.65:
                        px[xx, yy] = jitter_color(moss, rng, 8)
                    elif yy == yy0 + 1:
                        px[xx, yy] = (clamp(sc[0] + 16), clamp(sc[1] + 15), clamp(sc[2] + 13), 255)
                    elif yy == yy0 + row_h - 1:
                        px[xx, yy] = (clamp(sc[0] - 18), clamp(sc[1] - 18), clamp(sc[2] - 16), 255)
                    else:
                        px[xx, yy] = jitter_color(sc, rng, 6)
            x += bw

    return scale_nearest(img, w, h)


def make_timber_grain(w: int, h: int, seed: int, dark: bool = False) -> Image.Image:
    """Warm oak timber grain for posts, beams, ridge & underside planks."""
    gw, gh = w // PIXEL_SCALE, h // PIXEL_SCALE
    img = Image.new("RGBA", (gw, gh), (0, 0, 0, 255))
    px = img.load()
    rng = random.Random(seed)

    base = (82, 58, 38) if dark else (126, 88, 52)
    hi = (104, 74, 48) if dark else (154, 112, 68)
    seam = (44, 30, 20, 255)

    plank_w = 8
    for xx in range(gw):
        col_mod = rng.randint(-6, 6)
        is_seam = (xx % plank_w == 0)
        is_hi = (xx % plank_w == 1)
        for yy in range(gh):
            if is_seam:
                px[xx, yy] = seam
            elif is_hi:
                px[xx, yy] = jitter_color(hi, rng, 5)
            else:
                streak = int(math.sin(yy * 0.35 + xx * 0.9) * 7)
                px[xx, yy] = (
                    clamp(base[0] + col_mod + streak),
                    clamp(base[1] + col_mod + streak),
                    clamp(base[2] + col_mod + streak),
                    255,
                )
    return scale_nearest(img, w, h)


def make_workbench_top(w: int, h: int, seed: int) -> Image.Image:
    """Interior wooden workbench tabletop with open alchemy book, mortar, cloth & vials."""
    gw, gh = w // PIXEL_SCALE, h // PIXEL_SCALE
    img = Image.new("RGBA", (gw, gh), (0, 0, 0, 255))
    px = img.load()
    rng = random.Random(seed)

    wood_a = (146, 102, 62)
    wood_b = (132, 90, 54)
    seam = (54, 36, 22, 255)
    outline = (42, 28, 18, 255)

    # Horizontal tabletop planks
    plank_h = 8
    for yy in range(gh):
        p_idx = yy // plank_h
        base = wood_a if (p_idx % 2 == 0) else wood_b
        for xx in range(gw):
            if yy % plank_h == 0 or yy == gh - 1 or xx in (0, gw - 1):
                px[xx, yy] = seam
            elif yy % plank_h == 1:
                px[xx, yy] = (clamp(base[0] + 18), clamp(base[1] + 14), clamp(base[2] + 10), 255)
            else:
                px[xx, yy] = jitter_color(base, rng, 6)

    # Open parchment alchemy ledger in left-center
    bx0, by0, bx1, by1 = 14, 12, 38, 34
    for yy in range(by0, by1):
        for xx in range(bx0, bx1):
            if yy in (by0, by1 - 1) or xx in (bx0, bx1 - 1):
                px[xx, yy] = (92, 56, 32, 255)
            elif xx == (bx0 + bx1) // 2:
                px[xx, yy] = (142, 114, 82, 255)
            else:
                parch = (232, 212, 168) if (yy % 3 != 0 or xx % 5 == 0) else (164, 138, 104)
                px[xx, yy] = jitter_color(parch, rng, 4)

    # Stone mortar bowl in center-right
    mcx, mcy = 50, 24
    for yy in range(mcy - 7, mcy + 8):
        for xx in range(mcx - 7, mcx + 8):
            d = math.hypot(xx - mcx, yy - mcy)
            if 5.5 < d <= 7.0:
                px[xx, yy] = outline
            elif 3.5 < d <= 5.5:
                px[xx, yy] = (162, 158, 148, 255)
            elif d <= 3.5:
                px[xx, yy] = (112, 148, 86, 255)  # crushed green herbs

    # Scattered colorful alchemy vials & linen cloth on right side
    for (vx, vy, col) in [(64, 16, (94, 198, 124)), (69, 22, (238, 168, 64)), (63, 30, (112, 174, 232))]:
        for dy in range(-2, 3):
            for dx in range(-2, 3):
                if abs(dx) == 2 and abs(dy) == 2:
                    continue
                if abs(dx) == 2 or abs(dy) == 2:
                    px[vx + dx, vy + dy] = outline
                else:
                    px[vx + dx, vy + dy] = (*col, 255)

    return scale_nearest(img, w, h)


def make_workbench_front(w: int, h: int, seed: int) -> Image.Image:
    """Front apron & lower shelf of workbench with stored jars & wooden kegs."""
    gw, gh = w // PIXEL_SCALE, h // PIXEL_SCALE
    img = Image.new("RGBA", (gw, gh), (0, 0, 0, 255))
    px = img.load()
    rng = random.Random(seed)

    wood = (128, 88, 52)
    wood_hi = (156, 114, 70)
    shadow_cav = (52, 36, 24)
    outline = (38, 26, 18, 255)

    for yy in range(gh):
        for xx in range(gw):
            if yy < 8 or yy >= gh - 6 or xx < 6 or xx >= gw - 6 or abs(xx - gw // 2) < 3:
                if yy in (0, 7, gh - 6, gh - 1) or xx in (0, 5, gw - 6, gw - 1):
                    px[xx, yy] = outline
                elif yy == 1 or yy == gh - 5:
                    px[xx, yy] = jitter_color(wood_hi, rng, 5)
                else:
                    px[xx, yy] = jitter_color(wood, rng, 6)
            else:
                px[xx, yy] = jitter_color(shadow_cav, rng, 4)

    # Stored clay jars & small keg inside lower bay
    for (jx0, jy0, jx1, jy1, col) in [
        (12, 18, 26, gh - 6, (164, 112, 68)),
        (30, 22, 36, gh - 6, (186, 132, 76)),
        (46, 16, 60, gh - 6, (146, 98, 58)),
        (64, 24, 72, gh - 6, (118, 152, 92)),
    ]:
        for yy in range(jy0, jy1):
            for xx in range(jx0, jx1):
                if yy == jy0 or xx in (jx0, jx1 - 1):
                    px[xx, yy] = outline
                elif yy in (jy0 + 4, jy1 - 5):
                    px[xx, yy] = (74, 68, 66, 255)  # iron hoop
                else:
                    px[xx, yy] = jitter_color(col, rng, 7)

    return scale_nearest(img, w, h)


def make_shelf_bottles(w: int, h: int, seed: int) -> Image.Image:
    """Interior alchemy rack with glowing amber/emerald/cobalt bottles & dried herb bundles."""
    gw, gh = w // PIXEL_SCALE, h // PIXEL_SCALE
    img = Image.new("RGBA", (gw, gh), (0, 0, 0, 255))
    px = img.load()
    rng = random.Random(seed)

    back = (64, 44, 30)
    shelf = (132, 92, 54)
    outline = (38, 26, 18, 255)
    bottle_colors = [
        (86, 206, 118),  # emerald potion
        (238, 174, 62),  # warm amber potion
        (98, 168, 232),  # cobalt potion
        (214, 108, 142), # rose elixir
        (178, 134, 82),  # clay apothecary jar
    ]

    for yy in range(gh):
        for xx in range(gw):
            px[xx, yy] = jitter_color(back, rng, 5)

    # Outer frame & 3 horizontal shelves
    shelf_ys = [0, 16, 32, gh - 4]
    for sy in shelf_ys:
        for yy in range(sy, min(gh, sy + 4)):
            for xx in range(gw):
                px[xx, yy] = outline if yy in (sy, sy + 3) else jitter_color(shelf, rng, 5)
    for sx in [0, gw - 4]:
        for yy in range(gh):
            for xx in range(sx, sx + 4):
                px[xx, yy] = outline if xx in (sx, sx + 3) else jitter_color(shelf, rng, 5)

    # Populate bottles on shelves
    for sy in [16, 32, gh - 4]:
        x = 7
        while x < gw - 9:
            bw = rng.randint(5, 7)
            bh = rng.randint(8, 11)
            col = rng.choice(bottle_colors)
            for yy in range(sy - bh, sy):
                for xx in range(x, x + bw):
                    if yy < sy - bh + 2:
                        if abs(xx - (x + bw // 2)) <= 1:
                            px[xx, yy] = (182, 146, 98, 255)  # cork neck
                    elif yy == sy - bh + 2 or xx in (x, x + bw - 1):
                        px[xx, yy] = outline
                    elif xx == x + 1 and yy < sy - 3:
                        px[xx, yy] = (clamp(col[0] + 45), clamp(col[1] + 45), clamp(col[2] + 45), 255)
                    else:
                        px[xx, yy] = jitter_color(col, rng, 8)
            x += bw + rng.randint(2, 4)

    return scale_nearest(img, w, h)


def make_hanging_sign(w: int, h: int) -> Image.Image:
    """Interior small alchemy wooden sign with strict binary alpha cutout (0 or 255)."""
    gw, gh = w // PIXEL_SCALE, h // PIXEL_SCALE
    img = Image.new("RGBA", (gw, gh), (0, 0, 0, 0))
    px = img.load()

    outline = (42, 28, 18, 255)
    iron = (84, 88, 92, 255)
    wood_frame = (118, 80, 46, 255)
    wood_board = (188, 152, 102, 255)
    flask_gold = (242, 178, 62, 255)
    flask_hi = (255, 224, 134, 255)

    # Two hanging iron chains at top
    for cx in [11, gw - 12]:
        for yy in range(2, 10):
            px[cx, yy] = iron
            px[cx - 1, yy] = outline

    # Wooden signboard body
    x0, y0, x1, y1 = 5, 9, gw - 5, gh - 5
    for yy in range(y0, y1):
        for xx in range(x0, x1):
            if yy in (y0, y1 - 1) or xx in (x0, x1 - 1):
                px[xx, yy] = outline
            elif yy in (y0 + 1, y0 + 2, y1 - 2, y1 - 3) or xx in (x0 + 1, x0 + 2, x1 - 2, x1 - 3):
                px[xx, yy] = wood_frame
            else:
                px[xx, yy] = wood_board

    # Alchemy flask emblem in center
    fcx, fcy = gw // 2, (y0 + y1) // 2 + 2
    for yy in range(y0 + 5, y1 - 4):
        for xx in range(x0 + 5, x1 - 5):
            d = math.hypot(xx - fcx, yy - fcy)
            in_neck = abs(xx - fcx) <= 2 and (y0 + 6 <= yy <= fcy - 4)
            if d <= 6.2 or in_neck:
                if d > 5.0 or (in_neck and abs(xx - fcx) == 2):
                    px[xx, yy] = outline
                elif xx < fcx and yy < fcy:
                    px[xx, yy] = flask_hi
                else:
                    px[xx, yy] = flask_gold

    return scale_nearest(img, w, h)


def extrude_patch(atlas: Image.Image, mask: Image.Image, patch: Image.Image, x: int, y: int, snow_val: int) -> None:
    """Paste patch into atlas and snow_mask with strict 4px edge extrusion."""
    pw, ph = patch.size
    atlas.paste(patch, (x, y))

    # Build matching snow mask patch (binary alpha follows patch alpha so cutout stays clean)
    snow_patch = Image.new("RGBA", (pw, ph), (snow_val, snow_val, snow_val, 255))
    mask.paste(snow_patch, (x, y))

    # Extrude 4px border on all 4 edges + corners
    for p in range(1, PAD_PX + 1):
        # Top & bottom rows
        top_row = patch.crop((0, 0, pw, 1))
        bot_row = patch.crop((0, ph - 1, pw, ph))
        atlas.paste(top_row, (x, y - p))
        atlas.paste(bot_row, (x, y + ph - 1 + p))
        # Left & right cols
        left_col = patch.crop((0, 0, 1, ph))
        right_col = patch.crop((pw - 1, 0, pw, ph))
        atlas.paste(left_col, (x - p, y))
        atlas.paste(right_col, (x + pw - 1 + p, y))

        # Snow mask extrusion
        mask_top = snow_patch.crop((0, 0, pw, 1))
        mask_bot = snow_patch.crop((0, ph - 1, pw, ph))
        mask.paste(mask_top, (x, y - p))
        mask.paste(mask_bot, (x, y + ph - 1 + p))
        mask_left = snow_patch.crop((0, 0, 1, ph))
        mask_right = snow_patch.crop((pw - 1, 0, pw, ph))
        mask.paste(mask_left, (x - p, y))
        mask.paste(mask_right, (x + pw - 1 + p, y))

    # Extrude 4x4 corners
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
    # Snow mask defaults to white (255), with interior/exempt regions explicitly painted black (0)
    snow_mask = Image.new("RGBA", (ATLAS_W, ATLAS_H), (255, 255, 255, 255))

    specs = [
        # (name, rect_px, mesh_group, cutout_alpha, snow_val, builder)
        ("roof_front", (16, 16, 448, 256), "RoofFrontMesh", False, 255, lambda w, h: make_roof_shingles(w, h, 401)),
        ("roof_back", (480, 16, 448, 256), "RoofBackMesh", False, 255, lambda w, h: make_roof_shingles(w, h, 402)),
        ("back_wall", (16, 288, 320, 288), "BackWallMesh", False, 255, lambda w, h: make_plaster_timber_wall(w, h, 403, False)),
        ("left_wall", (352, 288, 320, 288), "LeftWallMesh", False, 255, lambda w, h: make_plaster_timber_wall(w, h, 404, True)),
        ("stone_chimney", (688, 288, 160, 288), "ChimneyMesh", False, 255, lambda w, h: make_stone_tile(w, h, 405, True)),
        ("timber_exposed", (864, 288, 144, 288), "RoofTimber", False, 255, lambda w, h: make_timber_grain(w, h, 406, False)),
        ("workbench_top", (16, 592, 320, 192), "InteriorMesh", False, 0, lambda w, h: make_workbench_top(w, h, 407)),
        ("workbench_front", (352, 592, 320, 192), "InteriorMesh", False, 0, lambda w, h: make_workbench_front(w, h, 408)),
        ("hanging_sign", (688, 592, 160, 160), "InteriorMesh", True, 0, lambda w, h: make_hanging_sign(w, h)),
        ("shelf_bottles", (16, 800, 320, 192), "InteriorMesh", False, 0, lambda w, h: make_shelf_bottles(w, h, 409)),
        ("timber_underside", (352, 800, 320, 192), "InteriorMesh", False, 0, lambda w, h: make_timber_grain(w, h, 410, True)),
        ("stone_base", (688, 800, 320, 192), "BaseMesh", False, 255, lambda w, h: make_stone_tile(w, h, 411, True)),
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
        raise RuntimeError(f"Atlas has {semi_count} semi-transparent pixels; binary alpha required")

    atlas_path = out_dir / "workshop_3d_atlas.png"
    mask_path = out_dir / "workshop_3d_snow_mask.png"
    json_path = out_dir / "workshop_3d_atlas.json"

    atlas.save(atlas_path, "PNG")
    snow_mask.convert("RGB").save(mask_path, "PNG")

    manifest = {
        "schema_version": "1.0",
        "asset_id": "workshop_3d_clean",
        "atlas_file": "workshop_3d_atlas.png",
        "snow_mask_file": "workshop_3d_snow_mask.png",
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
            "snow_slope_threshold": 0.45,
            "exempt_faces": ["workbench_top", "workbench_front", "hanging_sign", "shelf_bottles", "timber_underside"],
        },
        "faces": faces_manifest,
    }
    json_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    print(f"OK generated {atlas_path.name}, {mask_path.name}, {json_path.name} (semi_alpha={semi_count})")


if __name__ == "__main__":
    main()
