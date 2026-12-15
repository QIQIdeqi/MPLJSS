"""Greyford native props. Reused by town, procedural battlefields and title.

Recipes use local seeded random streams; no two placements mutate a resource.
The broad shadow shapes are designed for a 40–80 pixel tall player.
"""
from math import ceil, cos, sin, pi, sqrt
from random import Random
from voxel import Model

BARK = ("#392837", "#583136", "#7d4631", "#a56039", "#c88245", "#e4a957")
PINE = ("#102c36~", "#133c3d~", "#1a5146~", "#2e6a46~", "#4f813b~", "#819b3c~", "#afba48~")
OAK = ("#1b3a3d~", "#1d5045~", "#2e6f46~", "#53803a~", "#7f9e31~", "#a8b933~", "#ded050~")
MOSS = ("#1c4842~", "#385e3b~", "#5b7b32~", "#8a9c30~", "#c7c643~")
ROCK = ("#403b50", "#625569", "#766b7a", "#978584", "#bba193", "#dac29c")
BRONZE = ("#6f3a28+", "#ab5928+", "#df8a2b+", "#ffc55e+", "#ffe9a5+")
FLEUR = (
    ("#a12d56~", "#e74866~", "#ff9191~", "#ffd292~"),
    ("#8c5c83~", "#d6bfa1~", "#fff5dd~", "#ffbb38~"),
    ("#bc542b~", "#fc9622~", "#ffda3d~", "#763532~"),
    ("#653457~", "#b75abe~", "#f097e0~", "#ffdda8~"),
)


def disc(m, x, y, z, r, height, color):
    for dz in range(-r, r + 1):
        d = min(r, int((r + .38) * 1.34) - abs(dz))
        m.box(
            x - d, y, z + dz, d * 2 + 1, height, 1, color)


def rootstock(m, rng, radius, height):
    # Flared roots, bark steps, a warm stripe on a sunward side.
    for i in range(6):
        a = i * pi / 3 + rng.uniform(-.22, .21)
        end = rng.randint(radius + 1, radius * 2 + 1)
        for j in range(end):
            x, z = round(cos(a) * j), round(sin(a) * j)
            y = ceil((end - j) * .82)
            m.box(x - 1, 0, z - 1, 2, y, 2, BARK[1 + (i & 1)])
            m.cell(x, y, z, BARK[rng.choice([2, 3])])
    disc(m, 0, 0, 0, radius - 1, height, BARK[1])
    for i in range(radius * 5):
        a = i * 2 * pi / (radius * 5)
        x, z = round(cos(a) * (radius - .6)), round(sin(a) * (radius - .6))
        m.box(x, 1, z, 1, rng.randint(height // 3, height - 1), 1, BARK[rng.choice([1, 2, 2, 3])])
    for x, z in [(-radius, 1), (1, radius)]:
        m.box(x, 2, z, 1, height // 3, 1, BARK[3])


def pine(seed=0):
    # Branch pads are faceted masses, with broken drooping tips and light shelves.
    rng = Random(seed + 682)
    m = Model(.04)
    count, width, base, gap = [(6, 11, 11, 7), (5, 12, 10, 7), (5, 12, 8, 6)][seed % 3]
    height = base + count * gap
    rootstock(m, rng, 3, height - 3)
    for layer in range(count):
        y = base + layer * gap
        r = round(width * (1 - .72 * layer / (count - 1)))
        branches = max(5, r)
        off = rng.random() * 6
        for i in range(branches):
            a = off + i * 2 * pi / branches
            ca, sa = cos(a), sin(a)
            length = r + rng.randint(-2, 1)
            drop = rng.randint(1, 4)
            x, z = round(ca * length), round(sa * length)
            if layer < 3:
                m.line((0, y + 2, 0), (x * .78, y, z * .78), BARK[1], 2)
            for segment in range(4):
                t = (segment + 1) / 4
                cy = y + round(4 - t * (drop + 3))
                pad = max(1, round(3.5 - 2 * t)) if r > 5 else 1
                sx, sz = round(x * t) - pad, round(z * t) - pad
                size = 2 * pad + (1 if t < 1 else 0)
                tone = 1 + (i + seed) % 2 + int(layer >= count - 2)
                m.box(sx, cy, sz, size, 3, size, PINE[tone])
                m.box(sx, cy + 3, sz, size, 1, size, PINE[tone + 1 + int(ca < -.35)])
                if t == 1:
                    m.box(sx, cy - 1, sz, 2, 2, 2, PINE[tone])
                    m.box(sx, cy + 3, sz, 2, 2, 2, PINE[rng.randint(3, 5)])
        disc(m, 0, y + 1, 0, max(2, r // 2), gap - 2, PINE[2 + layer % 2])
    m.box(-1, height - 4, -1, 3, 5, 3, PINE[4])
    m.box(-1, height, -1, 2, 3, 2, PINE[5])
    m.box(-1, height + 2, -1, 1, 2, 1, PINE[6])
    return m


def fir_far():
    m = Model(.1)
    m.box(-1, 0, -1, 2, 18, 2, BARK[1])
    for i, r in enumerate((5, 4, 3, 2)):
        for j in range(3):
            d = r - j
            if d <= 0:
                break
            y = 4 + i * 4 + j * 2
            m.box(-d, y, 1 - d, 2 * d, 2, max(1, 2 * d - 2), PINE[1 + j])
            m.box(1 - d, y, -d, max(1, 2 * d - 2), 2, 2 * d, PINE[2 + j])
    m.box(-1, 19, -1, 2, 2, 2, PINE[4])
    m.box(-1, 21, 0, 1, 2, 1, PINE[5])
    m.cell(-1, 23, 0, PINE[6])
    return m


def crown(m, rng, x, y, z, r, palette, tint=0):
    # Overlapping boxy lobes share a shaded underside, then separate in the light.
    m.box(x - r, y - r // 2, z - r + 1, 2 * r, r, 2 * r - 2, palette[1 + tint])
    m.box(x - r + 1, y - r // 2, z - r, 2 * r - 2, r, 2 * r, palette[2 + tint])
    for index in range(10):
        angle = index * pi * .2
        dx, dz = round(cos(angle) * r * .91), round(sin(angle) * r * .91)
        w = rng.randint(max(1, r // 3), max(2, r // 2))
        top = y + rng.randint(0, r - 1)
        shade = rng.randint(1, 3) + tint
        m.box(x + dx - w, top - w * 2, z + dz - w, 2 * w, 2 * w, 2 * w, palette[shade])
        m.box(x + dx - w, top, z + dz - w, 2 * w, 1, 2 * w, palette[shade + 1])
        if index % 3:
            m.box(x + dx - w, top + 1, z + dz - w, w, 1, w, palette[shade + 2])
    m.box(x - r + 1, y + r // 2, z - r + 1, r * 2 - 2, 2, r * 2 - 2, palette[3 + tint])
    for _ in range(r):
        ix, iz = rng.randint(1 - r, r - 2), rng.randint(1 - r, r - 2)
        m.box(x + ix, y + r // 2 + 2, z + iz, 2, rng.randint(1, 2), 2, palette[rng.randint(3, 5) + tint])


def oak(seed=0):
    rng = Random(312 + seed)
    m = Model(.038)
    rootstock(m, rng, 5, 19)
    m.line((0, 15, 0), (-3, 25, -2), BARK[2], 6)
    for i in range(7):
        a = 2 * pi * i / 7 + seed
        span = rng.randint(12, 17)
        x, z = round(cos(a) * span), round(sin(a) * span)
        y = rng.randint(20, 27)
        m.line((0, 9 + i, 0), (x * .73, y - 7, z * .73), BARK[1], 4)
        m.line((0, 10 + i, 0), (x * .73, y - 6, z * .73), BARK[3], 2)
        m.line((x * .73, y - 7, z * .73), (x, y + 2, z), BARK[2], 3)
        crown(m, rng, x, y, z, rng.randint(5, 7), OAK)
    for x, y, z, r in [(-7, 30, 8, 7), (7, 30, 6, 8), (-7, 32, -6, 8), (6, 31, -7, 7),
                       (-3 + 4 * seed, 37, 0, 8)]:
        crown(m, rng, x, y + rng.randrange(3), z, r, OAK, 1)
    for i in range(6):
        m.box(-4 - i % 2, 1 + i, 2, 2, 2, 2, MOSS[1 + i % 3])
    return m


def bush(seed=0):
    m = Model(.024)
    rng = Random(19 + seed)
    for x, y, z, r in [(-6, 3, 0, 4), (5, 4, -1, 4), (0, 6, 1, 5), (4, 2, 4, 3)]:
        crown(m, rng, x, y, z, r, OAK, int(y > 4))
    return m


def flowers(seed=0, kind="flowers"):
    rng = Random(116 + seed)
    m = Model(.0125)
    for i in range(10 if kind == "flowers" else 5):
        x, z = rng.randint(-10, 10), rng.randint(-6, 6)
        h = rng.randrange(5, 13)
        if kind == "foxglove":
            h += 12
        if kind == "sunflower":
            h += 21
        m.box(x, 0, z, 1, h, 1, MOSS[1])
        for s in [-1, 1]:
            y = rng.randint(1, max(2, h // 2))
            m.line((x, y, z), (x + s * rng.randint(2, 4), y + 2, z), MOSS[rng.randint(2, 4)], 2)
        if kind == "foxglove":
            for j in range(6):
                c = FLEUR[3][int(j > 0) + int(j > 3)]
                m.box(x - 2 + 2 * (j % 2), h - 10 + j * 2, z - 1, 3, 3, 3, c)
                m.cell(x + (1 if j % 2 else -1), h - 9 + j * 2, z + 2, FLEUR[3][2])
        elif kind == "sunflower":
            m.ellipsoid(x, h, z, 4, 4, 1, FLEUR[2][1])
            for j in range(8):
                m.box(x + round(cos(j * pi / 4) * 4) - 1, h + round(sin(j * pi / 4) * 4), z, 2, 2, 2, FLEUR[2][2])
            m.box(x - 1, h - 1, z + 1, 3, 3, 1, FLEUR[2][3])
        else:
            f = FLEUR[(seed + i % 2) % 3]
            m.box(x - 1, h - 1, z - 1, 3, 1, 3, f[1])
            m.box(x - 1, h, z, 3, 1, 1, f[2])
            m.box(x, h, z - 1, 1, 1, 3, f[2])
            m.cell(x, h + 1, z, f[3])
    return m

def rock(seed=0):
    rng = Random(seed + 117)
    m = Model(.032)
    for x, z, w, h, d in [(-3, 0, 9, 9, 9), (3, -2, 8, 6, 7), (3, 4, 6, 4, 6), (-6, 4, 6, 3, 4)]:
        x, z = x - w // 2, z - d // 2
        c = rng.choice([1, 2])
        m.box(x, 0, z + 1, w, h - 2, d - 2, ROCK[c])
        m.box(x + 1, 0, z, w - 2, h - 1, d, ROCK[c + 1])
        m.box(x + 1, h - 1, z + 1, w - 2, 1, d - 2, ROCK[c + 2])
        m.box(x + 2, h, z + 1, w // 2, 1, d // 2, ROCK[c + 2])
        for _ in range(3):
            xx = x + rng.randint(0, w - 3)
            m.box(xx, h - 1, z + d - 2, 2, 1, 2, MOSS[rng.randint(2, 4)])
            m.box(xx, h - rng.randint(2, 3), z + d - 1, 1, 2, 2, MOSS[1])
    return m


def bank():
    m = Model(.029)
    for i in range(5):
        m.paste(rock(i + 12), (i - 2) * 12, i % 2 - 2, i % 3 - 2, i % 4)
    return m


def fence(seed=0):
    m = Model(.021)
    for y in (5, 11):
        m.box(-22, y, -1, 44, 3, 2, BARK[2])
        m.box(-22, y + 2, -1, 44, 1, 2, BARK[4])
        m.box(-21, y + 1, 1, 42, 1, 1, BARK[3])
    for x in (-20, 0, 20):
        m.box(x - 2, 0, -2, 4, 17, 4, BARK[2])
        m.box(x - 2, 2, 2, 2, 13, 1, BARK[3])
        m.box(x - 1, 6, 2, 2, 1, 2, BRONZE[0])
        m.box(x - 1, 12, 2, 2, 1, 2, BRONZE[3])
        m.box(x - 2, 15, -2, 4, 1, 5, BRONZE[2])
        m.box(x - 1, 17, -1, 2, 1, 2, BARK[5])
    return m


def barrel(seed=0):
    m = Model(.015)
    rng = Random(315 + seed)
    for y, r, h, color in [(0, 7, 4, BARK[2]), (4, 8, 10, BARK[3]), (14, 7, 4, BARK[2])]:
        disc(m, 0, y, 0, r, h, color)
        for k in range(-r, r + 1):
            a = min(r, int((r + .38) * 1.34) - abs(k))
            for sign in (-1, 1):
                if k % 3 == 0:
                    m.box(k, y, a * sign, 1, h, 1, BARK[1])
                    m.box(a * sign, y, k, 1, h, 1, BARK[1])
                elif rng.random() < .6:
                    m.box(k, y, a * sign, 1, h, 1, BARK[4])
    for y, r in [(1, 8), (6, 9), (13, 9), (17, 8)]:
        disc(m, 0, y, 0, r, 1, "#393446+")
        disc(m, 0, y + 1, 0, r, 1, "#706375+")
        for x in [-3, 3]:
            m.cell(x, y, r, BRONZE[3])
    disc(m, 0, 19, 0, 7, 1, BARK[4])
    for x in (-4, -1, 2, 5):
        d = min(7, 9 - abs(x))
        m.box(x, 19, -d, 1, 1, 2 * d, BARK[2])
    m.box(3, 20, 1, 2, 1, 2, BARK[1])
    return m


def crate(seed=0):
    m = Model(.018)
    rng = Random(170 + seed)
    m.box(-7, 1, -7, 14, 13, 14, BARK[1])
    for x in range(-6, 6, 3):
        m.box(x, 1, -7, 2, 13, 14, BARK[rng.randint(2, 3)])
        m.box(x, 13, -6, 2, 1, 12, BARK[rng.randint(3, 4)])
        m.box(-7, 1, x, 14, 12, 2, BARK[3])
    for s in [-8, 6]:
        m.box(s, 0, -8, 2, 16, 16, BARK[4])
        m.box(-8, 0, s, 16, 16, 2, BARK[3])
        m.box(s, 2, -6, 2, 12, 12, None)
        m.box(-6, 2, s, 12, 12, 2, None)
    # Inset planks leave an actual raised rim on each face.
    for x in range(-6, 6, 3):
        m.box(x, 2, -7, 3, 12, 14, BARK[rng.randint(2, 3)])
        m.box(-7, 2, x, 14, 12, 3, BARK[2 + int(x % 2)])
    for z in (7, -7):
        m.line((-5, 2, z), (5, 13, z), BARK[4], 2)
        for x in (-7, 6):
            for y in (1, 14):
                m.cell(x, y, z if z == 7 else -8, BRONZE[3])
    for x in (-7, 7):
        m.line((x, 2, -5), (x, 13, 5), BARK[4], 2)
    return m


def crates():
    m = Model(.018)
    m.paste(crate(0), -9, 0, 1)
    m.paste(crate(1), 7, 0, -1, 1)
    m.paste(crate(2), -6, 16, -2, 2)
    m.paste(barrel(), 14, 0, 12)
    return m


def bench():
    m = Model(.018)
    for x in (-12, 10):
        for z in (-4, 2):
            m.box(x, 0, z, 3, 9 if z > 0 else 18, 3, BARK[2])
            m.box(x, 1, z, 3, 1, 3, BRONZE[1])
    for z in (-4, 0, 4):
        m.box(-16, 8, z, 32, 2, 3, BARK[3 + int(z == 0)])
    for y in [12, 16]:
        m.box(-16, y, -3, 32, 3, 2, BARK[3])
        m.box(-16, y + 2, -3, 32, 1, 2, BARK[5])
        for x in [-11, 11]:
            m.cell(x, y + 1, -1, BRONZE[3])
    return m


def planter(seed=0):
    m = Model(.015)
    m.box(-14, 0, -6, 28, 9, 12, BARK[2])
    for x in range(-14, 14, 4):
        m.box(x, 1, 6, 3, 8, 1, BARK[3 + (x // 4) % 2])
    for h in (1, 8):
        m.box(-15, h, -7, 30, 1, 15, BARK[1])
        for x in (-12, -4, 4, 12):
            m.cell(x, h, 7, BRONZE[3])
    m.paste(flowers(seed), -2, 8, 0)
    m.paste(flowers(seed + 1), 2, 8, 1, 2)
    return m


def lantern():
    m = Model(.021)
    m.box(-6, 0, -2, 4, 38, 4, BARK[2])
    m.box(-6, 3, 2, 2, 31, 1, BARK[3])
    m.line((-4, 24, 0), (5, 34, 0), BARK[2], 2)
    m.box(-7, 33, -2, 20, 3, 4, BARK[3])
    m.box(-7, 35, -2, 20, 1, 4, BARK[4])
    for y in (2, 24, 34, 37):
        m.box(-7, y, -3, 6, 2, 6, BRONZE[1])
        m.cell(-4, y + 1, 3, BRONZE[4])
    m.box(7, 26, -1, 2, 10, 2, BRONZE[0])
    m.box(5, 18, -3, 6, 8, 6, "#ffb52b!")
    m.box(6, 20, -3, 4, 5, 6, "#fff1a0!")
    for x in (4, 11):
        for z in (-4, 3):
            m.box(x, 17, z, 1, 10, 1, BRONZE[0])
    for y, width, c in ((16, 3, 0), (17, 4, 2), (26, 5, 0), (27, 4, 2), (28, 3, 1), (29, 2, 3)):
        m.box(8 - width, y, -width, width * 2, 1, width * 2, BRONZE[c])
    return m


def models():
    for name, create in [
        ("pine", pine), ("pine_b", lambda: pine(1)), ("pine_c", lambda: pine(2)),
        ("fir_far", fir_far), ("oak", oak), ("oak_b", lambda: oak(1)),
        ("bush", bush), ("flowers", flowers), ("foxglove", lambda: flowers(1, "foxglove")),
        ("sunflower", lambda: flowers(2, "sunflower")), ("rock", rock),
        ("bank", bank), ("fence", fence), ("barrel", barrel), ("crate", crate),
        ("crates", crates), ("bench", bench), ("planter", planter), ("lantern", lantern),
    ]:
        yield "common/" + name, create()
