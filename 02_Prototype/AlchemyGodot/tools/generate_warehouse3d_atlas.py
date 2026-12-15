#!/usr/bin/env python3
"""Pack the painted Greyford Warehouse3D material sheet into the game's UV atlas."""

from __future__ import annotations

import json
from pathlib import Path
from PIL import Image, ImageDraw

ATLAS_W = ATLAS_H = 1024
PAD_PX = 4
SHEET_COLUMNS = 4
SHEET_ROWS = 3


def swatch(sheet: Image.Image, cell: int) -> Image.Image:
    row, col = divmod(cell, SHEET_COLUMNS)
    cell_px = sheet.width // SHEET_COLUMNS
    # Omit the thin divider around each swatch before adding engine UV padding.
    left, top = col * cell_px, row * cell_px
    return sheet.crop((left + 4, top + 4, left + cell_px - 4, top + cell_px - 4))


def material_patch(sheet: Image.Image, cell: int, w: int, h: int) -> Image.Image:
    patch = swatch(sheet, cell)
    if cell in (0, 1):
        # Pair the two matching sets of courses along the ridge. Individual
        # shingles then stay small across the broad slopes seen from the street.
        course = Image.new("RGB", (patch.width * 2, patch.height))
        course.paste(patch, (0, 0))
        course.paste(swatch(sheet, 1 - cell), (patch.width, 0))
        patch = course
    # Filter the source down to a consistent pixel scale before nearest upscaling.
    patch = patch.resize((w // 2, h // 2), Image.Resampling.BOX)
    return patch.resize((w, h), Image.Resampling.NEAREST)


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
    project_dir = Path(__file__).resolve().parents[1]
    out_dir = project_dir / "art" / "village_hd"
    out_dir.mkdir(parents=True, exist_ok=True)

    atlas = Image.new("RGBA", (ATLAS_W, ATLAS_H), (0, 0, 0, 0))
    snow_mask = Image.new("RGBA", (ATLAS_W, ATLAS_H), (255, 255, 255, 255))

    # Sheet order is left to right, top to bottom. Rectangles match the shipping mesh UVs.
    specs = [
        ("roof_front", (16, 16, 448, 256), "RoofFrontMesh", 255),
        ("roof_back", (480, 16, 448, 256), "RoofBackMesh", 255),
        ("front_wall", (16, 288, 320, 288), "FrontWalls", 255),
        ("side_wall", (352, 288, 320, 288), "SideWalls", 255),
        ("door_plank", (688, 288, 160, 288), "FrontWalls", 0),
        ("hoist_beam_top", (864, 288, 144, 288), "HoistArm", 255),
        ("cargo_sacks", (16, 592, 320, 192), "CargoRecess", 0),
        ("recess_wall", (352, 592, 320, 192), "CargoRecess", 0),
        ("hoist_sack", (688, 592, 160, 192), "HoistArm", 0),
        ("loft_window", (864, 592, 144, 192), "FrontLintelMesh", 0),
        ("timber_underside", (16, 800, 320, 192), "RoofUnderside", 0),
        ("stone_base", (352, 800, 320, 192), "BaseMesh", 255),
    ]
    source = project_dir.parents[1] / "05_Art/ArtSource/Greyford/Warehouse3D/warehouse_materials.png"
    with Image.open(source) as image:
        sheet = image.convert("RGB")
    if sheet.width % SHEET_COLUMNS or sheet.width // SHEET_COLUMNS * SHEET_ROWS != sheet.height:
        raise ValueError("Expected four columns by three rows of square material swatches")

    faces_manifest: dict[str, dict] = {}
    for cell, (name, (x, y, w, h), group, snow_val) in enumerate(specs):
        patch = material_patch(sheet, cell, w, h)
        extrude_patch(atlas, snow_mask, patch, x, y, snow_val)
        faces_manifest[name] = {
            "mesh_group": group,
            "cutout_alpha": False,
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
    mask_rgb = snow_mask.convert("RGB")
    write_mask = True
    if mask_path.is_file():
        with Image.open(mask_path) as existing:
            write_mask = existing.size != mask_rgb.size or existing.convert("RGB").tobytes() != mask_rgb.tobytes()
    if write_mask:
        mask_rgb.save(mask_path, "PNG")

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
    manifest_text = json.dumps(manifest, indent=2, ensure_ascii=False) + "\n"
    if not json_path.is_file() or json_path.read_text(encoding="utf-8") != manifest_text:
        json_path.write_text(manifest_text, encoding="utf-8")
    print(f"OK generated {atlas_path.name}, {mask_path.name}, {json_path.name} (semi_alpha={semi_count})")


if __name__ == "__main__":
    main()
