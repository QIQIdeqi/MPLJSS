"""Offline, Y-up voxel modelling and greedy surface extraction for Godot.

Coordinates refer to the lower corner of each cell. Keep the origin at
the placement anchor. +Z faces the camera. No runtime geometry rebuild.
"""
from __future__ import annotations

from math import ceil, floor
from pathlib import Path
import struct

import numpy as np


class Model:
    def __init__(self, unit=0.025):
        self.unit = float(unit)
        self.shadow_shell = False
        self.cells: dict[tuple[int, int, int], str] = {}
        self.sockets: dict[str, tuple[float, float, float]] = {}

    def socket(self, name, x, y, z):
        """Named attachment point in grid units. One point per role."""
        self.sockets[name] = (x, y, z)

    def cell(self, x, y, z, color):
        p = round(x), round(y), round(z)
        if color:
            self.cells[p] = color
        else:
            self.cells.pop(p, None)
        return self

    def box(self, x, y, z, dx, dy, dz, color):
        x, y, z, dx, dy, dz = map(round, (x, y, z, dx, dy, dz))
        for i in range(x, x + dx):
            for j in range(y, y + dy):
                for k in range(z, z + dz):
                    if color:
                        self.cells[i, j, k] = color
                    else:
                        self.cells.pop((i, j, k), None)
        return self

    def line(self, start, end, color, width=1):
        width = max(1, round(width))
        n = max(1, ceil(max(abs(a - b) for a, b in zip(start, end))))
        for i in range(n + 1):
            xyz = [round(a + (b - a) * i / n) - width // 2 for a, b in zip(start, end)]
            self.box(*xyz, width, width, width, color)
        return self

    def ellipsoid(self, cx, cy, cz, rx, ry, rz, color):
        rx, ry, rz = max(rx, .5), max(ry, .5), max(rz, .5)
        for x in range(ceil(cx - rx), floor(cx + rx) + 1):
            for y in range(ceil(cy - ry), floor(cy + ry) + 1):
                d = 1 - ((x - cx) / rx) ** 2 - ((y - cy) / ry) ** 2
                if d >= 0:
                    end = d ** .5 * rz
                    start = ceil(cz - end)
                    self.box(x, y, start, 1, 1, floor(cz + end) - start + 1, color)
        return self

    def paste(self, other, x, y, z, turns=0):
        """Place another grid, each +90° moves front toward the right."""
        for (a, b, c), color in other.cells.items():
            for _ in range(turns % 4):
                a, c = c, -a - 1
            self.cell(x + a, y + b, z + c, color)
        for name, (a, b, c) in other.sockets.items():
            # A socket is a continuous point, not the lower corner of a cell.
            for _ in range(turns % 4):
                a, c = c, -a
            self.socket(name, x + a, y + b, z + c)
        return self


def rgba(code: str):
    # Alpha is a material tag. Normal, brass, foliage, emissive.
    suffix = code[-1]
    material = {"+" : 85, "~": 170, "!": 255}.get(suffix, 0)
    rgb = bytes.fromhex(code.lstrip("#").rstrip("+~!"))
    if len(rgb) != 3:
        raise ValueError(code)
    return (*rgb, material)


def rectangles(plane):
    """Merge equal exposed faces by row, then combine identical spans."""
    row_ids, starts = np.nonzero((plane != 0) & (plane != np.roll(plane, 1, axis=1)))
    _, ends = np.nonzero((plane != 0) & (plane != np.roll(plane, -1, axis=1)))
    records = {}
    for y, x, right, tag in zip(row_ids.tolist(), starts.tolist(), ends.tolist(), plane[row_ids, starts].tolist()):
        key = x, right, tag
        if key in records:
            start, stop = records[key]
            if stop == y:
                records[key] = start, y + 1
                continue
            yield start, x, stop, right + 1, tag
        records[key] = y, y + 1
    for (x, right, tag), (start, stop) in records.items():
        yield start, x, stop, right + 1, tag


def _corners(rows, origin):
    pos = rows[:, :3] + origin
    size = rows[:, 3:6]
    axes, signs = rows[:, 6:8].T
    normals = np.eye(3, dtype=np.float32)[axes] * signs[:, None]
    # Godot uses clockwise front faces.
    first = np.roll(normals, 2, axis=1)
    first = np.where(signs[:, None] == 1, first, np.roll(-normals, 1, axis=1)) * size
    verts = np.stack([pos, pos + first, pos + size, pos + size - first], axis=1)
    return verts, normals


def _shadow_shell(filled, origin, unit, path):
    """Greedy merge the very same exposed faces without albedo or AO seams.
    Keep holes and every step in the silhouette. This is a separate shadow-only
    mesh, not an ArrayMesh.shadow_mesh, whose vertex positions must match.
    """
    faces = []
    for axis in range(3):
        u, v = (axis + 1) % 3, (axis + 2) % 3
        for sign in (1, -1):
            mask = filled & ~np.roll(filled, -sign, axis=axis)
            planes = mask.transpose(axis, u, v)
            for layer in np.flatnonzero(planes.any(axis=(1, 2))).tolist():
                for a, b, c, d, _ in rectangles(planes[layer]):
                    p, size = [0]*3, [0]*3
                    p[axis], p[u], p[v] = layer + int(sign > 0), a, b
                    size[u], size[v] = c-a, d-b
                    faces.append((*p, *size, axis, sign))
    verts, _ = _corners(np.asarray(faces, dtype=np.int32), origin)
    vertices, corners = np.unique(verts.reshape(-1, 3), axis=0, return_inverse=True)
    indices = corners.reshape(-1, 4)[:, [0, 1, 2, 0, 2, 3]]
    with path.open("wb") as f:
        f.write(struct.pack("<II", len(vertices), len(faces)))
        f.write((vertices * unit).astype("<f4").tobytes())
        f.write(indices.astype("<i4").tobytes())
    return len(faces)


def bake(model: Model, name: str, folder: Path):
    """Write a temporary numeric mesh stream consumed by bake.gd."""
    points = np.asarray(tuple(model.cells), dtype=np.int32)
    if not points.size or model.unit <= 0:
        raise ValueError(f"Empty or invalid {name}")
    origin = points.min(axis=0) - 1
    shape = points.max(axis=0) - origin + 2
    if np.prod(shape) > 24_000_000:
        raise ValueError(f"{name}: grid too sparse {shape}, split it")
    grid = np.zeros(shape, dtype=np.int32)
    tags = dict.fromkeys(model.cells.values())
    palette = np.asarray([(0, 0, 0, 0), *(rgba(t) for t in tags)], dtype=np.uint8)
    codes = {c: i + 1 for i, c in enumerate(tags)}
    grid[tuple((points - origin).T)] = np.fromiter(map(codes.get, model.cells.values()), dtype=np.int32)
    filled = grid != 0
    # Only sky-facing surfaces can catch snow. Trim under eaves stays dry.
    top = shape[1] - 1 - filled[:, ::-1, :].argmax(axis=1)
    faces = []
    rims = []
    exposed = 0
    for axis in range(3):
        u, v = (axis + 1) % 3, (axis + 2) % 3
        for sign in (1, -1):
            outside = np.roll(filled, -sign, axis=axis)
            mask = filled & ~outside
            exposed += np.count_nonzero(mask)
            # Group contiguous quads even after baking the corner contact shades.
            ao = np.zeros(shape, dtype=np.uint8)
            for across in (u, v):
                ao += np.roll(outside, 1, axis=across)
                ao += np.roll(outside, -1, axis=across)
            tags = grid * 16 + ao
            if axis == 1 and sign > 0:
                tags += (np.arange(shape[1])[None, :, None] == top[:, None, :]) * 8
            planes = np.where(mask, tags, 0).transpose(axis, u, v)
            occupied = filled.transpose(axis, u, v)
            for pos in np.flatnonzero(planes.any(axis=(1, 2))).tolist():
                solid = occupied[pos]
                for a, b, c, d, tag in rectangles(planes[pos]):
                    p = [0, 0, 0]
                    p[axis] = pos + int(sign > 0)
                    size = [0, 0, 0]
                    size[u], size[v] = c - a, d - b
                    p[u], p[v] = a, b
                    faces.append((*p, *size, axis, sign, tag))
                    # Do not bevel a colour seam, a greedy merge or a concave
                    # joint. Only a genuinely free, convex edge catches light.
                    rims.append((not solid[a-1, b:d].any(), not solid[a:c, b-1].any(),
                                 not solid[c, b:d].any(), not solid[a:c, d].any()))
    rows = np.asarray(faces, dtype=np.int32)
    count = len(rows)
    verts, normals = _corners(rows, origin)
    pos, size = rows[:, :3] + origin, rows[:, 3:6]
    axes, shade = rows[:, 6], rows[:, 8]
    # CUSTOM0 holds the four signed-axis edge distances in local metres.
    # An inactive edge uses a constant instead of ramping down to zero.
    indices_uv = (axes[:, None, None] + np.array([1, 2])) % 3
    dist_min = np.take_along_axis(verts - pos[:, None, :], indices_uv, axis=2)
    dist_max = np.take_along_axis((pos + size)[:, None, :] - verts, indices_uv, axis=2)
    edge = np.concatenate([dist_min, dist_max], axis=2) * model.unit
    edge = np.where(np.asarray(rims)[:, None, :], edge, 1.0).astype("<f2")
    colors = palette[shade >> 4]
    uv = np.stack([np.maximum(.48, 1.0 - (shade & 7) * .135), (shade & 8) / 8], axis=1)
    path = (folder / name).with_suffix(".meshdata")
    path.parent.mkdir(parents=True, exist_ok=True)
    # A compact exact ray mask prevents the first occlusion of a large tree
    # from building a 60k-triangle BVH on the main thread. Z is contiguous.
    mask_bits = np.packbits(filled[1:-1, 1:-1, 1:-1].ravel(), bitorder="little")
    path.with_suffix(".cells").write_bytes(mask_bits.tobytes())
    with path.open("wb") as f:
        f.write(struct.pack("<II", count, len(points)))
        f.write((verts * model.unit).astype("<f4").tobytes())
        f.write(normals.repeat(4, axis=0).astype("<f4").tobytes())
        f.write((colors.repeat(4, axis=0) / 255).astype("<f4").tobytes())
        f.write(uv.repeat(4, axis=0).astype("<f4").tobytes())
        f.write(edge.tobytes())
        indices = np.arange(count, dtype=np.int32)[:, None] * 4 + np.array([0, 1, 2, 0, 2, 3])
        f.write(indices.astype("<i4").tobytes())
    shadow = _shadow_shell(filled, origin, model.unit, path.with_suffix(".caster")) if model.shadow_shell else 0
    print(f"{name:38} {len(points):8} voxels  {exposed:7} faces -> {count:6} quads")
    return {"cells": len(points), "quads": count, "shadow_quads": shadow, "bounds": (shape - 2).tolist(), "unit": model.unit,
            "grid_origin": ((origin + 1) * model.unit).tolist(),
            "sockets": {k: [v * model.unit for v in p] for k, p in model.sockets.items()}}
