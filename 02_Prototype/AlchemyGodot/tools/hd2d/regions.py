"""Voxel scenery for the five battlefields and the Wilds.

Use the project's shared voxel baker.  Inputs are integer cells, +Y up, +Z
towards the camera.  Each pivot is the gameplay foot, independent of the
silhouette's bounding box.  Local seeds keep details out of the combat RNG.
"""

import math
from random import Random
from voxel import Model


# Common wood, sandstone and metal ramps from the art bible.
TIMBER = ("#37273A", "#603437", "#885039", "#A76542", "#D78A4F", "#ECB366")
STONE = ("#474056", "#635363", "#846F70", "#AC9081", "#D5B593", "#F1D3A0")
SLATE = ("#272844", "#3E415E", "#546079", "#748099", "#A8B2BF", "#E2DAC1")
BRICK = ("#4F2E43", "#663746", "#8C4741", "#BA583A", "#DB7647", "#EF9554")
BRASS = ("#59302C+", "#79422A+", "#AC6029+", "#DC8E31+", "#F8BD55+", "#FFE5A0+")
IRON = ("#221F32+", "#313048+", "#555268+", "#8B8796+", "#C9C2BE+")
MOSS = ("#254048", "#34503F", "#536731", "#789339", "#A7AC39", "#C0BC4B")
LEAF = ("#12353B~", "#1E534A~", "#2D6C47~", "#59833E~", "#93AB40~", "#C0BC4B~")
ROSE = ("#76213F~", "#BC3158~", "#E65871~", "#FF9B99~")
LILAC = ("#452951~", "#775099~", "#B879D6~", "#ECABEE~")
CREAM = ("#905247~", "#E19B36~", "#FFDC75~", "#FFF1C3~")
FLAME = ("#E87924!", "#FFA439!", "#FFD76E!", "#FFF1B3!")
TEAL = ("#164558", "#187B83", "#30A897!", "#89DFCE!", "#EDFFD9!")


def disc(m, x, y, z, r, h, color, cut=False):
    """Short lathed course, round or chamfered octagon."""
    for dz in range(-r, r + 1):
        half = (min(r, r + (r + 1) // 2 - abs(dz)) if cut
                else int(math.sqrt((r + .35) ** 2 - dz * dz)))
        m.box(x - half, y, z + dz, half * 2 + 1, h, 1, color)


def leaf_cluster(m, x, y, z, r, shade, palette=LEAF):
    m.ellipsoid(x, y, z, r, max(1, r * 2 // 3), r, palette[shade])
    m.box(x - r // 2, y + r // 2, z - r // 2, r, 1, r, palette[shade + 1])


def flower(m, x, y, z, palette, full=False):
    """Small florets read as cross shapes. Larger flowers have an inner whorl."""
    if full:
        m.box(x - 1, y - 1, z - 1, 3, 2, 3, palette[0])
        for sx, sz in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            m.box(x + sx * 2 - abs(sz), y, z + sz * 2 - abs(sx),
                  1 + 2 * abs(sz), 2, 1 + 2 * abs(sx), palette[1 if sz > 0 else 2])
    m.box(x - 1, y + 1, z, 3, 1, 1, palette[2])
    m.box(x, y + 1, z - 1, 1, 1, 3, palette[3])
    m.cell(x, y + 1, z, palette[1])
    m.cell(x, y + 2, z, palette[3] if full else CREAM[2])


def verge(m, seed, x, y, z, span, count, palette=CREAM, height=6):
    rng = Random(seed)
    for i in range(count):
        xx = x + rng.randint(-span, span)
        zz = z + rng.randint(-2, 1)
        h = rng.randint(2, height)
        m.box(xx, y, zz, 1, h, 1, LEAF[1 + i % 3])
        m.box(xx - 1, y + h // 2, zz + 1, 2, 1, 1, LEAF[3 + i % 2])
        if i % 3 == 0:
            flower(m, xx, y + h - 1, zz, palette)


def ivy(m, x, y, z, length, seed):
    rng = Random(seed)
    for i in range(length):
        xx = x + round(math.sin(i * .63))
        m.box(xx, y - i, z, 1, 1, 1, LEAF[1])
        if i % 2 == 0:
            dx = 1 if rng.random() > .5 else -1
            m.box(xx + dx - 1, y - i - 1, z + 1, 2, 2, 1, LEAF[2 + i % 3])
            m.cell(xx + dx, y - i, z + 2, LEAF[4])


def hay():
    m = Model(unit=.025)
    rng = Random(77)
    straw = ("#794124", "#965026", "#BA6829", "#D99035", "#F6B741", "#FFDF7C")
    # The lower layers flare into individual stalks below the eaves.
    for y, base, crown, height in ((0, 15, 11, 12), (10, 14, 8, 11), (19, 11, 3, 9)):
        for i in range(height):
            radius = round(base + (crown - base) * i / height)
            disc(m, 0, y + i, 0, radius, 1, straw[min(4, i // 3 + 1)])
        for i in range(3 * base):
            angle = math.tau * i / (3 * base)
            a, b = math.cos(angle), math.sin(angle)
            outer = base + rng.randint(0, 1)
            inner = crown
            stem = (round(a * outer), max(1, y + rng.randint(-2, 1)), round(b * outer))
            color = straw[rng.choice([2, 3, 3, 4, 4, 5])]
            m.line(stem, (round(a * inner), y + height, round(b * inner)), color, width=2)
    for i in range(28):
        a = i * math.tau / 28
        m.line((round(2 * math.cos(a)), 26, round(2 * math.sin(a))),
               (round(5 * math.cos(a)), rng.randint(32, 35), round(5 * math.sin(a))), straw[3 + i % 3])
    disc(m, 0, 28, 0, 4, 2, TIMBER[1])
    disc(m, 0, 29, 0, 4, 1, TIMBER[3])
    # Leaning pitchfork, brazed collar and worn tines.
    m.line((10, 4, 16), (12, 28, 4), TIMBER[3], width=2)
    m.box(9, 5, 15, 3, 2, 2, BRASS[2])
    m.box(7, 4, 16, 7, 1, 1, IRON[3])
    for x in (7, 10, 13):
        m.line((x, 4, 16), (x, 0, 18), IRON[3])
        m.cell(x, 0, 18, IRON[4])
    verge(m, 174, -10, 0, 12, 5, 9)
    return m


def sign():
    m = Model(unit=.025)
    for x, y, z, w in ((-4, 0, -1, 5), (0, 0, 3, 4), (4, 0, 0, 4)):
        m.box(x - 2, y, z - 2, w, 3, 4, STONE[2])
        m.box(x - 2, y + 3, z - 2, w - 1, 1, 3, STONE[4])
    m.box(-2, 0, -2, 5, 37, 5, TIMBER[2])
    m.box(-1, 1, 2, 1, 34, 1, TIMBER[4])
    m.box(-2, 8, 2, 1, 9, 1, TIMBER[1])
    for y in (6, 32):
        m.box(-3, y, -3, 7, 2, 7, BRASS[2])
        m.cell(0, y + 1, 4, BRASS[5])
    m.box(-2, 37, -2, 5, 1, 5, TIMBER[4])
    # Split wood direction boards. Chevrons stay readable at gameplay zoom.
    for y, d, length, inset in ((22, 1, 16, 5), (13, -1, 13, 6)):
        for k in range(-3, 4):
            lo = -inset
            hi = length - abs(k)
            color = TIMBER[1 if k in (-3, 0) else (4 if k in (3, -1) else 3)]
            m.box(min(d * lo, d * hi), y + k, 3, hi - lo + 1, 1, 2, color)
            if abs(k) <= 2:
                m.cell(d * (length - 4 - abs(k)), y + k, 5, CREAM[3])
        m.box(-1, y - 1, 5, 2, 2, 1, IRON[1])
        m.cell(0, y, 6, BRASS[4])
    m.box(-16, 29, -1, 19, 3, 3, TIMBER[2])
    m.box(-16, 32, -1, 15, 1, 3, TIMBER[4])
    for x in (-15, -11):
        m.box(x, 25, 0, 1, 4, 1, BRASS[3])
    m.box(-16, 19, -1, 7, 7, 2, SLATE[1])
    for k in range(-2, 3):
        m.box(-13 - (2 - abs(k)), 22 + k, 1, 5 - 2 * abs(k), 1, 1, BRASS[4])
    m.box(-14, 24, 1, 3, 1, 1, BRASS[4])
    m.cell(-13, 22, 2, TEAL[2])
    verge(m, 13, -6, 0, 5, 4, 9)
    return m


def masonry(m, seed, xmin, y, z, width, rows, depth, palette, brick=7, course=4):
    """Bonded masonry with recessed joints, quoins and scattered chips."""
    rng = Random(seed)
    for row in range(rows):
        left = xmin
        while left < xmin + width:
            use = brick // 2 if row % 2 and left == xmin else brick
            w = min(use + rng.randrange(-1, 2), xmin + width - left)
            dye = rng.choice((1, 2, 2, 3, 3, 3, 4))
            z0 = z + rng.choice((-1, 0, 0, 0))
            by = y + row * course
            m.box(left, by, z0, w, course, depth, palette[dye])
            if w > 2:
                m.box(left + 1, by + course - 1, z0 + depth - 1, w - 2, 1, 1, palette[dye + 1])
                if row == rows - 1:
                    m.box(left, by + course - 1, z0, 1, 1, depth, palette[max(0, dye - 1)])
            if w > 4 and rng.random() < .33:
                m.cell(left + 1, by + course - 1, z0 + depth - 1, None)
            left += w


def ruin(red=False):
    m = Model(unit=.025)
    rng = Random(98)
    rock = SLATE if red else STONE
    brick = ("#3E233C", "#532D42", "#713443", "#944552", "#B96255", "#D48363") if red else BRICK
    masonry(m, 12, -23, 0, -5, 46, 2, 11, rock, 9)
    masonry(m, 20, -21, 8, -4, 42, 2, 9, brick, 7, 3)
    for row, (lo, w) in enumerate(((-21, 33), (-20, 28), (-20, 19), (-17, 16), (-17, 12), (-15, 8))):
        masonry(m, 7 + row, lo, 14 + row * 3, -4, w, 1, 9, brick, 6, 3)
    masonry(m, 19, 15, 14, -5, 7, 3, 10, rock, 6)
    if red:
        m.box(-22, 0, -6, 9, 37, 13, rock[2])
        m.box(-21, 8, 6, 7, 26, 2, rock[3])
        for y in (6, 19, 34):
            m.box(-23, y, -7, 11, 3, 15, rock[4])
            m.box(-23, y, 8, 11, 1, 1, rock[1])
        for x in range(-8, 16, 5):
            h = int(25 - (x + 8) * .45)
            m.box(x, 13, 0, 2, h, 2, IRON[1])
            m.box(x, 13 + h, 0, 2, 2, 2, BRASS[3])
            m.cell(x, 15 + h, 0, BRASS[5])
        m.line((-9, 33, 1), (14, 23, 1), IRON[1], width=2)
        ivy(m, -15, 36, 8, 17, 82)
        ivy(m, 16, 25, 5, 12, 74)
    else:
        m.box(-21, 15, -5, 7, 19, 10, STONE[3])
        for y in (11, 19, 30):
            m.box(-22, y, -6, 9, 3, 12, STONE[4])
        # A broken arc of alternating stone voussoirs.
        for i in range(8):
            a = math.pi * (1.0 - i / 15.0)
            x = round(-4 + 14 * math.cos(a))
            y = round(22 + 14 * math.sin(a))
            m.box(x - 2, y - 2, -5, 5, 5, 11, STONE[(3, 4, 2)[i % 3]])
        for i in range(3):
            m.line((3 + i, 14, -4), (5 + 2 * i, 27 + 2 * i, -6), TIMBER[0])
    for _ in range(19):
        x = rng.randint(-22, 22)
        z = rng.choice((-1, 1)) * rng.randrange(6, 10)
        m.box(x, 0, z, rng.randint(1, 4), rng.randint(1, 3), 2, rng.choice((brick[3], rock[3], rock[2])))
    return m


def wheel(m, x, y, z, r, broken):
    for i in range(8):
        if broken and i in (1, 2):
            continue
        theta = math.tau * i / 8.0
        m.line((x, y, z), (x + round((r - 1) * math.cos(theta)), y + round((r - 1) * math.sin(theta)), z), TIMBER[4])
    for dx in range(-r, r + 1):
        for dy in range(-r, r + 1):
            if broken and dy > 0 and dx >= -3:
                continue
            d = math.hypot(dx, dy)
            if r - 2.1 < d <= r + .4:
                m.box(x + dx, y + dy, z - 1, 1, 1, 3, IRON[1] if d > r - .5 else TIMBER[3])
    m.box(x - 1, y - 1, z - 2, 3, 3, 5, BRASS[2])
    m.cell(x, y, z + 3, BRASS[4])


def cart():
    m = Model(unit=.025)
    m.box(0, 10, -12, 3, 3, 25, TIMBER[1])
    for z in (-7, 6):
        m.line((-26, 1, z), (17, 16, z), TIMBER[1], width=2)
        m.box(-25, 0, z - 1, 6, 2, 3, BRASS[1])
    # The cargo bed has slipped down onto the shafts.
    for i in range(10):
        x, y = -13 + i * 3, 7 + i
        m.box(x, y, -8, 3, 2, 17, TIMBER[2 + i % 3])
        for z in (-9, 8):
            for j in (0, 1, 2):
                if (j == 2 and i < 3 and z > 0) or (i == 8 and j > 0 and z < 0):
                    continue
                m.box(x, y + 2 + j * 3, z, 3, 2, 2, TIMBER[2 + (j + int(z > 0)) % 3])
    for x, y in ((-12, 7), (1, 11), (15, 16)):
        for z in (-10, 10):
            m.box(x - 1, y, z - 1, 3, 12, 2, TIMBER[1])
            m.box(x - 1, y + 9, z - 1, 3, 2, 2, BRASS[2])
            m.cell(x, y + 10, z + 1, BRASS[5])
    for i in range(4):
        m.box(15, 17 + 2 * i, -8, 2, 2, 17, TIMBER[2 + i % 2])
    wheel(m, 1, 11, -13, 11, True)
    wheel(m, 1, 11, 13, 11, False)
    for i, (x, y, z) in enumerate(((-7, 12, 0), (3, 16, -3), (8, 16, 2))):
        m.ellipsoid(x, y, z, 5, 5, 4, ("#AC754B", "#D1965D", "#CA8C43")[i])
        m.box(x - 1, y + 4, z - 1, 3, 2, 3, TIMBER[2])
        m.box(x - 2, y + 6, z - 2, 5, 1, 5, STONE[4])
    for i in range(5):
        m.box(13 + 2 * i, 0, 5 + i, 2, 2, 3, BRICK[2 + i % 3])
    return m


def hedge():
    m = Model(unit=.025)
    rng = Random(38)
    masonry(m, 112, -21, 0, -6, 42, 1, 12, SLATE, 10, 3)
    m.box(-20, 3, -5, 40, 16, 10, LEAF[1])
    for x in range(-20, 20, 2):
        for side in (-1, 1):
            for y in range(3, 20, 3):
                dye = min(4, (y - 3) // 6 + rng.choice([0, 1, 1, 2]))
                m.box(x, y, side * 5 - rng.randrange(2), 2, 3, 2, LEAF[dye])
        for z in range(-5, 5, 2):
            m.box(x, 18, z, 2, rng.randint(3, 4), 2, LEAF[rng.choice((2, 3, 3, 4))])
    # Clipped ball topiary at one end, roses escaping the cut plane.
    m.box(-14, 19, -1, 3, 8, 3, TIMBER[1])
    m.ellipsoid(-13, 30, 0, 7, 7, 7, LEAF[2])
    for _ in range(46):
        a = rng.random() * math.tau
        y = rng.randrange(-5, 7)
        r = math.sqrt(36 - y * y)
        leaf_cluster(m, -13 + round(r * math.cos(a)), 30 + y, round(r * math.sin(a)),
                     2, (y + 6) // 4 + 1)
    for x, y in ((-16, 13), (-11, 10), (4, 16), (7, 11), (13, 17)):
        flower(m, x, y, 7, ROSE, True)
    return m


def urn():
    m = Model(unit=.021)
    stone = ("#41394E", "#685969", "#92838C", "#BAA7A3", "#E2CDB1", "#FFF2CB")
    # A fluted limestone urn on a moulded plinth.
    m.box(-9, 0, -9, 19, 3, 19, stone[2])
    m.box(-8, 3, -8, 17, 2, 17, stone[4])
    for y, r, h, tone in ((5, 7, 2, 3), (7, 5, 2, 2), (9, 4, 3, 3), (12, 5, 2, 4),
                          (14, 7, 2, 2), (16, 9, 3, 3), (19, 11, 5, 3), (24, 10, 2, 2),
                          (26, 12, 2, 4), (28, 11, 1, 5)):
        disc(m, 0, y, 0, r, h, stone[tone])
    for i in range(12):
        a = math.tau * i / 12
        for y, r in ((15, 8), (16, 9), (17, 10), (18, 10), (19, 11), (20, 12), (21, 12), (22, 12), (23, 12)):
            m.box(round(r * math.cos(a)), y, round(r * math.sin(a)), 1, 1, 1, stone[4])
    disc(m, 0, 29, 0, 10, 1, TIMBER[0])
    rng = Random(70)
    for _ in range(40):
        x, z = rng.randint(-10, 10), rng.randint(-10, 10)
        if x * x + z * z <= 120:
            leaf_cluster(m, x, 30 + rng.randrange(4), z, 4, rng.randrange(1, 4))
    for i in range(20):
        a = math.tau * i / 7
        r = (12, 8, 4)[i // 7]
        x, z = round(math.cos(a) * r), round(math.sin(a) * r)
        y = rng.randrange(30, 34) + (i // 7) * 3
        flower(m, x, y, z, (CREAM, LILAC, ROSE)[i % 3], True)
    ivy(m, 2, 31, 12, 14, 88)
    ivy(m, -6, 30, 10, 7, 30)
    return m


def stele():
    m = Model(unit=.025)
    for x, y, z, w, h, d, tone in ((-8, 0, -5, 17, 4, 11, 1), (-7, 4, -4, 15, 3, 9, 2),
                                   (-8, 7, -5, 17, 2, 11, 4), (-6, 9, -3, 13, 26, 7, 3),
                                   (-7, 32, -4, 15, 3, 9, 2), (-6, 35, -3, 13, 2, 7, 4),
                                   (-5, 37, -3, 11, 2, 7, 3), (-3, 39, -2, 7, 2, 5, 4)):
        m.box(x, y, z, w, h, d, SLATE[tone])
    # An inset relief of a hooded traveller carrying a pin of light.
    for side in (-1, 1):
        m.box(-4, 11, 3 * side, 9, 20, 1, SLATE[1])
        m.box(-5, 10, 4 * side, 1, 22, 1, SLATE[4])
        m.box(5, 10, 4 * side, 1, 22, 1, SLATE[4])
        for x in range(-4, 5):
            height = 31 - abs(x) // 2
            m.cell(x, height, 4 * side, STONE[4])
        m.box(-2, 23, 4 * side, 5, 5, 1, STONE[4])
        m.box(-1, 24, 5 * side, 3, 2, 1, SLATE[3])
        for y in range(13, 22):
            r = 3 - (y - 13) // 4
            m.box(-r, y, 4 * side, 2 * r + 1, 1, 1, SLATE[3])
            m.cell(r - 1, y, 5 * side, STONE[4])
        m.box(-3, 12, 5 * side, 1, 11, 1, STONE[4])
        m.cell(-3, 23, 5 * side, TEAL[2])
        m.box(-1, 34, 5 * side, 3, 2, 1, BRASS[3])
    m.box(-5, 9, 0, 10, 1, 5, MOSS[2])
    m.box(-3, 41, -1, 4, 1, 4, MOSS[3])
    ivy(m, 5, 35, 4, 9, 411)
    verge(m, 49, -7, 0, 6, 5, 12, LILAC, 10)
    return m


def shrine():
    m = Model(unit=.025)
    for y, r, h, tone in ((0, 9, 3, 1), (3, 8, 2, 3), (5, 6, 2, 2), (7, 5, 8, 2), (15, 6, 2, 3),
                          (17, 8, 1, 1), (18, 10, 2, 3), (20, 9, 1, 4), (21, 7, 2, 1)):
        disc(m, 0, y, 0, r, h, SLATE[tone], True)
    for s in (-1, 1):
        m.box(-2, 8, 5 * s, 5, 6, 1, SLATE[1])
        m.box(-1, 9, 6 * s, 3, 4, 1, STONE[3])
        for t in (-1, 1):
            m.box(s * 6 - 1, 21, t * 6 - 1, 3, 13, 3, SLATE[2])
            m.box(s * 6 - 1, 23, t * 6 - 1, 3, 1, 3, BRASS[3])
            m.box(s * 6 - 1, 31, t * 6 - 1, 3, 2, 3, SLATE[4])
    # Amber inner bowl. Four windows are really open.
    disc(m, 0, 23, 0, 4, 2, BRASS[2])
    disc(m, 0, 25, 0, 3, 2, FLAME[0])
    m.ellipsoid(0, 27, 2, 3, 4, 3, FLAME[2])
    m.box(-1, 26, 5, 2, 4, 1, FLAME[3])
    m.box(1, 29, 0, 1, 3, 1, FLAME[1])
    for i, r in enumerate((9, 11, 10, 8, 6, 4, 3)):
        disc(m, 0, 33 + i * 2, 0, r, 2, SLATE[(1, 3, 4, 3, 2, 4, 2)[i]], True)
    disc(m, 0, 47, 0, 2, 2, BRASS[3])
    m.ellipsoid(0, 50, 0, 2, 2, 2, SLATE[3])
    for i in range(15):
        x = (i * 5) % 17 - 8
        z = (i * 9) % 14 - 6
        distance = max(abs(x), abs(z))
        m.box(x - 1, 45 - distance, z, 2, 2, 3, MOSS[2 + i % 3])
    ivy(m, 6, 38, 9, 8, 46)
    verge(m, 335, 6, 0, 8, 5, 8, LILAC)
    return m


def pennant(m, x, y, z, dye="#802342"):
    for i in range(-5, 6):
        h = 17 - abs(i)
        m.box(x + i, y - h, z, 1, h, 1, BRASS[3] if abs(i) == 5 else dye)
        m.cell(x + i, y - h, z + 1, BRASS[4])
    for i in range(5):
        d = 2 - abs(i - 2)
        for side in (-1, 1):
            m.cell(x + d * side, y - 5 - i, z + 1, BRASS[4])
    m.box(x, y - 11, z + 1, 1, 9, 1, BRASS[3])
    m.box(x - 6, y, z, 13, 1, 1, BRASS[3])


def lantern(m, x, y, z):
    # y is the bottom of the hanging glass.
    disc(m, x, y - 3, z, 1, 2, BRASS[2])
    disc(m, x, y - 1, z, 3, 1, BRASS[4], True)
    for i in range(10):
        r = 2 + i // 4
        disc(m, x, y + i, z, r, 1, FLAME[2 if 2 <= i <= 7 else 1], True)
        m.box(x - 1, y + i, z + r, 2, 1, 1, FLAME[3])
        for sx in (-1, 1):
            for sz in (-1, 1):
                m.cell(x + sx * r, y + i, z + sz * r, IRON[1])
    for i, r in enumerate((5, 5, 4, 3, 2, 1)):
        disc(m, x, y + 10 + i, z, r, 1, (BRASS[3], IRON[1], BRASS[2], BRASS[3], BRASS[4], BRASS[1])[i], True)


def capital_lamp():
    m = Model(unit=.023)
    m.box(-6, 0, -6, 13, 3, 13, SLATE[1])
    m.box(-5, 3, -5, 11, 3, 11, SLATE[3])
    m.box(-6, 6, -6, 13, 2, 13, SLATE[4])
    for y, r, h, color in ((8, 5, 2, BRASS[2]), (10, 4, 9, IRON[1]), (19, 4, 2, BRASS[3]),
                           (21, 3, 4, IRON[2]), (25, 2, 34, IRON[1]), (59, 3, 2, BRASS[3]),
                           (61, 2, 3, IRON[2]), (64, 1, 3, BRASS[4])):
        disc(m, 0, y, 0, r, h, color, True)
    for y in (15, 23, 27, 39, 45, 56):
        disc(m, 0, y, 0, 3 if y > 15 else 4, 2, BRASS[2])
        m.cell(0, y + 1, 4, BRASS[5])
    for side in (-1, 1):
        x = 13 * side
        y = 40 + side * 4
        m.line((0, y + 17, 0), (x, y + 17, 0), BRASS[2], width=2)
        m.line((0, y + 10, 0), (side * 7, y + 16, 0), IRON[1], width=2)
        m.box(x - 1, y + 14, -1, 3, 5, 3, BRASS[3])
        lantern(m, x, y, 0)
    m.box(0, 34, 0, 16, 2, 2, BRASS[2])
    pennant(m, 10, 33, 0)
    return m


def arch(m, y, r, width, depth, palette, z=0):
    """Stone arch with a real aperture and a projecting keystone."""
    for x in range(-r - width, r + width + 1):
        low = math.ceil(math.sqrt(max(0, r * r - x * x)))
        high = round(math.sqrt((r + width) ** 2 - x * x))
        for h in range(low, high + 1):
            sector = round(math.atan2(h, x) * 15 / math.pi)
            m.box(x, y + h, z - depth // 2, 1, 1, depth, palette[3 + (sector % 3 == 0)])
            if (x * x + h * h) ** .5 < r + 1:
                m.cell(x, y + h, z + depth // 2, palette[1])
        if high > low:
            m.box(x, y + high, z - depth // 2, 1, 1, depth, palette[4])
    m.box(-2, y + r - 1, z - depth // 2 - 1, 5, width + 3, depth + 2, palette[4])


def threshold():
    """Wilds gate. Leaves the center open for the existing portal VFX."""
    m = Model(unit=.03)
    for s in (-1, 1):
        x = s * 19
        masonry(m, 54 + s, x - 5, 0, -5, 11, 3, 11, SLATE, 7)
        m.box(x - 4, 12, -4, 9, 20, 9, SLATE[2])
        m.box(x - 3, 13, 5, 7, 18, 1, SLATE[1])
        m.box(x - 2, 14, 6, 5, 16, 1, SLATE[3])
        m.box(x, 15, 7, 1, 14, 1, TEAL[2])
        for y in (10, 27, 31):
            m.box(x - 5, y, -5, 11, 2, 11, BRASS[2] if y == 27 else SLATE[4])
        m.ellipsoid(x, 20, 7, 2, 3, 1, TEAL[4])
        m.box(x - 1, 4, 6, 3, 3, 1, BRASS[4])
        verge(m, 41 + s, x, 0, 8, 7, 12, LILAC)
    arch(m, 32, 15, 8, 9, SLATE)
    for i in range(13):
        a = i * math.pi / 12
        x = round(18 * math.cos(a))
        y = 32 + round(18 * math.sin(a))
        m.box(x - 1, y - 1, 5, 3, 3, 1, BRASS[2])
        m.cell(x, y, 6, TEAL[3])
    for j in range(-6, 7):
        w = (6 - abs(j)) * 2 // 3
        m.box(-w, 52 + j, 6, 2 * w + 1, 1, 3, BRASS[3])
        if w > 0:
            m.box(-w + 1, 52 + j, 9, 2 * w - 1, 1, 1, TEAL[3])
    ivy(m, -17, 46, 6, 15, 16)
    ivy(m, 15, 47, 6, 7, 9)
    return m


def stump():
    m = Model(unit=.025)
    for i in range(7):
        a = math.tau * i / 7
        m.line((round(6 * math.cos(a)), 6, round(6 * math.sin(a))),
               (round(12 * math.cos(a)), 0, round(12 * math.sin(a))), TIMBER[1 + i % 3], width=3)
    for y in range(12):
        disc(m, 0, y, 0, 10 - min(2, y // 4), 1, TIMBER[1])
    for i in range(22):
        a = math.tau * i / 22
        m.line((round(10 * math.cos(a)), 0, round(10 * math.sin(a))),
               (round(8 * math.cos(a)), 11, round(8 * math.sin(a))), TIMBER[1 + i % 3], width=2)
    for r in range(7, 0, -1):
        disc(m, 0, 12, 0, r, 1, TIMBER[4 if r in (7, 4, 1) else 5])
    m.line((1, 12, 0), (6, 12, 5), TIMBER[2])
    verge(m, 47, 6, 0, 9, 5, 9)
    return m


def logs():
    m = Model(unit=.025)
    for i, (x, y, z) in enumerate(((-21, 4, -8), (-19, 4, 0), (-21, 4, 8), (-18, 11, 4), (-20, 11, -4))):
        length = 42 - (i + 3) % 4
        for j in range(-4, 5):
            w = int(math.sqrt(18.0 - j * j))
            m.box(x, y + j, z - w, length, 1, 2 * w + 1, TIMBER[1 + (j + i) % 3])
            for end in (x, x + length - 1):
                if abs(j) < 4:
                    m.box(end, y + j, z - w + 1, 1, 1, 2 * w - 1, TIMBER[4])
        for end in (x, x + length - 1):
            m.box(end, y - 1, z - 1, 1, 3, 3, TIMBER[5])
            m.cell(end, y, z, TIMBER[2])
    for x in (-12, 10):
        for s in (-1, 1):
            m.line((x, 2, s * 12), (x, 14, s * 7), "#B48D59", width=2)
        m.box(x, 15, -7, 2, 1, 15, "#DEB069")
    return m


def stone_wall():
    m = Model(unit=.025)
    masonry(m, 146, -20, 0, -4, 40, 3, 9, SLATE, 8)
    masonry(m, 17, -19, 12, -5, 32, 1, 11, STONE, 9, 2)
    for x in (-17, -4, 4, 12):
        m.box(x, 14, -3, 4, 1, 6, MOSS[2])
        m.box(x - 1, 15, -1, 4, 1, 4, MOSS[4])
    ivy(m, -5, 14, 5, 8, 71)
    return m


def parapet(iron=False):
    m = Model(unit=.022)
    stone = SLATE if iron else STONE
    masonry(m, 11, -20, 0, -3, 41, 1, 7, stone, 7)
    for x in (-17, 17):
        for y, r, h, dye in ((1, 4, 4, 3), (5, 3, 13, 3), (18, 4, 3, 4), (21, 3, 1, 1)):
            m.box(x - r, y, -r, 2 * r + 1, h, 2 * r + 1, stone[dye])
        m.box(x - 1, 7, 4, 3, 9, 1, stone[4])
        m.ellipsoid(x, 24, 0, 2, 2, 2, BRASS[3])
        m.cell(x, 26, 1, BRASS[5])
    if iron:
        for x in range(-12, 13, 4):
            m.box(x, 4, 0, 1, 16, 2, IRON[1])
            m.box(x - 1, 18, 0, 3, 2, 2, BRASS[2])
            m.cell(x, 20, 1, BRASS[4])
        m.box(-14, 8, 0, 29, 2, 2, IRON[2])
        m.box(-14, 15, 0, 29, 2, 2, IRON[1])
    else:
        for x in range(-10, 11, 5):
            m.box(x - 1, 4, -1, 3, 11, 3, STONE[4])
            for y in (5, 11):
                m.box(x - 2, y, -2, 5, 2, 5, STONE[3])
        m.box(-14, 14, -3, 29, 3, 7, STONE[4])
        m.box(-14, 16, -3, 29, 1, 7, STONE[5])
        ivy(m, 12, 17, 4, 13, 112)
    return m


def flowerbed(kind):
    """Low silhouettes for the non-solid brush. No extra obstructions."""
    rng = Random(957)
    m = Model(unit=.022)
    if kind == "dry":
        for _ in range(21):
            x = rng.randint(-9, 9)
            z = rng.randint(-4, 4)
            h = rng.randint(4, 12)
            xx = x + rng.randint(-4, 4)
            m.line((x, 0, z), (xx, h, z), ("#915533", "#B37237", "#D59540")[h % 3])
            m.box(xx, h, z, 1, h // 3, 1, "#E4B457")
        for i in range(5):
            m.box(i * 3 - 10, 0, 5, rng.randint(2, 4), 2, 3, BRICK[2 + i % 3])
    elif kind == "rose":
        for i in range(13):
            leaf_cluster(m, rng.randint(-8, 8), 2 + i // 3, rng.randrange(-3, 4), 4, 1 + i // 5)
        for x, y, z in ((-7, 6, 3), (-3, 8, -1), (4, 7, 4), (7, 6, 0), (1, 9, -2)):
            flower(m, x, y, z, ROSE, True)
    else:
        for i in range(9):
            x, z = rng.randint(-8, 8), rng.randint(-5, 5)
            h = rng.randint(6, 14)
            m.line((x, 0, z), (x + 1, h, z), LEAF[3])
            for y in range(h - 4, h, 2):
                m.box(x + (y + i) % 2 - 1, y, z - 1, 3, 2, 2, LILAC[(y + 1) % 3])
            m.cell(x + 1, h, z, LILAC[3])
            m.box(x - 2, 0, z - 1, 4, h // 3, 3, LEAF[2 + i % 2])
    return m


def elder_root(m, i, axis, reach):
    """Tapering buttress with a broken moss seam, sunk into the soil at the toes."""
    rng = Random(1657 + i)
    side = axis[1], -axis[0]
    bend = rng.choice((-1, 1)) * rng.uniform(1.2, 3.5)
    for j in range(reach + 1):
        u = j / reach
        drift = math.sin(u * math.pi * 1.4) * bend
        r = 5 + (reach - 5) * u
        x = round(r * axis[0] + drift * side[0])
        z = round(r * axis[1] + drift * side[1])
        h = round((1 - u) ** 1.75 * 18 + 1.5 * math.sin(u * math.pi) - 1)
        w = max(1, round((1 - u) * 3.7))
        m.ellipsoid(x, h // 2 - 1, z, w + 1, max(1, h // 2 + 2), w + 1, TIMBER[1])
        m.ellipsoid(x, h, z, w, max(1, w - 1), w,
                    ("#7F4430", "#663232", "#925132")[i % 3])
        for bank in (-1, 1):
            xx, zz = x + round(side[0] * w * bank), z + round(side[1] * w * bank)
            if h > 0:
                m.cell(xx, h + w - 2, zz, TIMBER[3 if bank < 0 else 0])
            if j > 4 and (j + i * 3 + bank * 2) % 13 < 5:
                m.ellipsoid(xx, max(0, h + w - 2), zz, 1.6, 1.1, 1.8, MOSS[2])
                m.cell(xx, max(1, h + w), zz, MOSS[rng.choice((3, 4))])
        if j in (reach * 3 // 5, reach * 4 // 5):
            hand = -1 if j % 2 else 1
            ankle = (x + 3 * axis[0] + 4 * hand * side[0], 1,
                     z + 3 * axis[1] + 4 * hand * side[1])
            m.line((x, h, z), ankle, TIMBER[2], 2)
            m.line(ankle, (ankle[0] + 3 * axis[0], -1, ankle[2] + 4 * axis[1]), TIMBER[1])
            m.ellipsoid(round(ankle[0]), 0, round(ankle[2]), 2, 1, 2, MOSS[3])
    # A few fallen acorns and clusters of red-capped fungi hug the moss.
    for j in range(2 + i % 3):
        r = rng.randrange(15, reach - 2)
        d = 3 + j
        x, z = round(axis[0] * r + side[0] * d), round(axis[1] * r + side[1] * d)
        m.ellipsoid(x, 0, z, 2.8, 1, 2.4, MOSS[2 + j % 2])
        m.box(x, 1, z, 1, 2, 1, STONE[5])
        if not j:
            m.ellipsoid(x, 3, z, 1.5, 1, 1.5, "#B5452E")
            m.cell(x, 4, z, "#FCA553")
            m.cell(x, 3, z + 1, "#FFE5A6")
        else:
            m.cell(x, 2, z, "#E99141")


def oak_growth(kind):
    """A wind-shaped maple, a scorched roadside tree, or the ancient oak."""
    old = kind == "elder"
    fire = kind == "burnt"
    m = Model(unit=.082 if old else .038)
    rng = Random(323 + int(old))
    bark = TIMBER if old else ("#2A202F", "#472939", "#683735", "#A35838", "#D5854A")
    maple = ("#44233A~", "#71283C~", "#9D2944~", "#C63741~", "#DF5735~", "#F09442~")
    palette = LEAF if old else maple
    g = 2 if old else 1
    trunk_radius = 9 if old else 4
    # Root knuckles and terraced moss form a broad, non-walkable foot.
    for i in range(10):
        a = i * math.tau / 10
        xz = math.cos(a), math.sin(a) * .76
        reach = rng.randrange(10, 15) if not old else rng.randrange(26, 39)
        start = (round(xz[0] * trunk_radius * .6), 9 * g, round(xz[1] * trunk_radius * .6))
        knee = (round(xz[0] * reach * .55), 4 * g, round(xz[1] * reach * .55))
        end = (round(xz[0] * reach), 1, round(xz[1] * reach))
        if old:
            elder_root(m, i, xz, reach)
            m.ellipsoid(knee[0], 1, knee[2], 7, 3, 6, MOSS[2])
            for j in range(5):
                x, z = knee[0] + rng.randrange(-6, 6), knee[2] + rng.randrange(-4, 5)
                leaf_cluster(m, x, 4, z, 3, 2 + j % 2)
        else:
            m.line(start, knee, bark[1 + i % 2], width=3 * g)
            m.line(knee, end, bark[2 + i % 2], width=2 * g)
    length = 37 if old else 24
    for y in range(length):
        x = round(2.2 * math.sin(.16 * y))
        r = round(trunk_radius * (.85 + .22 * math.cos(.154 * y)))
        disc(m, x, y, 0, r, 1, bark[1 + int(y > length * .8)])
        for i in range(13):
            a = math.tau * i / 13 + .18 * math.sin(y * .2)
            m.box(x + round(r * math.cos(a)), y, round(r * math.sin(a)), g, 1, g,
                  bark[(0, 2, 1, 3, 2)[i % 5]])
    knots = []
    for i in range(9):
        a = i * math.tau / 9 + .2
        reach = rng.randrange(10, 17) if not old else rng.randrange(25, 37)
        x, z = round(reach * math.cos(a)), round(reach * math.sin(a) * .82)
        h = (34 if old else 22) + i % 3 * 4
        knee = (round(x * .65), h - 4, round(z * .68))
        tip = (x, h + rng.randint(4, 11), z)
        m.line((0, h - 10, 0), knee, bark[1 + i % 2], width=3 * g)
        m.line(knee, tip, bark[2], width=2 * g)
        fork = (knee[0] - 4, h + 5, knee[2] + 4)
        m.line(knee, fork, bark[1], width=g)
        if old:
            # Lichen under the crook and two asymmetrical, hanging vine tails.
            for j in (0, 1):
                vx = round(knee[0] * 0.58 + x * 0.42) + j * 2
                vz = round(knee[2] * 0.58 + z * 0.42) + 1
                m.line(knee, (vx, h, vz), MOSS[1 + j], 2)
                ivy(m, vx, h, vz, 10 + (9 * i + 6 * j) % 14, 137 * i + j)
                leaf_cluster(m, vx, h, vz, 3, 2)
        if not fire or i in (2, 4, 8):
            knots.extend([tip, fork])
    if fire:
        m.line((1, 20, 1), (-3, 37, 0), bark[1], width=4)
        m.line((-3, 33, 0), (2, 40, 2), bark[0], width=2)
    else:
        for i in range(4):
            knots.append((rng.randint(-6, 6), (53 if old else 36) + i, rng.randrange(-6, 7)))
    for i, (x, y, z) in enumerate(knots):
        r = rng.randrange(8, 14) if old else (4 if fire else rng.randint(5, 8))
        m.ellipsoid(x, y, z, r, r * .6, r, palette[1])
        m.ellipsoid(x, y + 2, z, r, r * .5, r, palette[2 + i % 2])
        for _ in range(12 if old else 6):
            dx, dz = rng.randrange(-r, r), rng.randrange(-r, r)
            h = int(r * .65 - .55 * math.hypot(dx, dz)) + rng.randint(-3, 4)
            shade = max(1, min(4, 2 + h // 2))
            if fire:
                shade = min(4, shade + 1)
            leaf_cluster(m, x + dx, y + h, z + dz, rng.randint(2, 5 if old else 3), shade, palette)
    if old:
        # Ochre shelf fungi, a naturally hollow trunk and beard moss.
        for y in range(7, 22):
            w = min(4, 22 - y)
            m.box(-w, y, 4, w * 2 + 1, 1, 7, None)
            m.box(-w, y, 4, w * 2 + 1, 1, 1, TIMBER[0])
        for j in range(6):
            x, y, z = 5 + j, 10 + j * 3, 8 - j
            m.ellipsoid(x, y, z, 3, 1, 3, "#F0BF77")
            m.ellipsoid(x, y + .6, z, 2.7, 1, 2.5, "#AF522E")
            m.ellipsoid(x - 1, y + 1, z - 1, 1.8, .7, 1.9, "#73352E")
        ivy(m, -8, 27, 7, 11, 19)
        ivy(m, 3, 27, 9, 8, 79)
        verge(m, 71, -7, 0, 17, 8, 13, CREAM, 5)
        verge(m, 36, 17, 0, 9, 6, 9, LILAC, 6)
    return m


def bridge_panel(variant=0):
    # A 24 cm unit along the bridge (Z), scaled to the exact span in X.
    # The walking top is y=0 so it never rises above ground warning rings.
    m = Model(unit=.02)
    # One 24 cm weathered oak sleeper. The ends are cut short against
    # another sleeper on the ford. The top must stay exactly at y=0.
    rng = Random(551 + variant)
    oak = (("#714238", "#996141", "#AA7651", "#BC8758"),
           ("#6F4239", "#8B5642", "#9D684A", "#B17B54"),
           ("#704638", "#955C40", "#A57651", "#C3895E"))[variant]
    m.box(-36, -5, -6, 72, 5, 12, TIMBER[1])
    m.box(-36, -3, -6, 72, 3, 12, oak[0])
    m.box(-35, -1, -5, 70, 1, 11, oak[2])
    for i in range(9):
        length = rng.randrange(4, 22)
        x = rng.randint(-34, 34 - length)
        z = rng.randint(-5, 5)
        m.box(x, -1, z, length, 1, 1, oak[rng.choice((1, 3))])
    for x in (-31, 30):
        z = rng.randint(-2, 2)
        m.box(x - 1, -1, z - 1, 3, 1, 3, oak[1])
        m.box(x, -1, z, 2, 1, 2, IRON[2])
        m.cell(x, -1, z, IRON[3])
    if variant == 2:
        m.box(-15, -1, 1, 8, 1, 3, oak[1])
        m.box(-13, -1, 2, 4, 1, 1, oak[0])
        m.box(-17, -1, 0, 11, 1, 1, oak[3])
    for x in (-36, 31):
        m.box(x, -13, -6, 5, 9, 12, TIMBER[1])
        m.box(x, -9, -6, 5, 2, 12, TIMBER[3])
    return m


def bridge_post():
    m = Model(unit=.025)
    m.box(-3, -85, -3, 6, 103, 6, TIMBER[1])
    for y in (-20, -5, 11, 17):
        m.box(-4, y, -4, 8, 2, 8, BRASS[2] if y != 17 else TIMBER[4])
        m.cell(0, y + 1, 4, BRASS[4])
        m.cell(-5, y + 1, 0, BRASS[4])
    m.box(-2, -54, 2, 1, 70, 1, TIMBER[3])
    m.box(-2, 19, -2, 4, 1, 4, TIMBER[3])
    m.box(-1, 20, -1, 2, 1, 2, IRON[3])
    for y in (3, 5, 7):
        m.box(-4, y, -4, 8, 1, 8, "#C58A5B")
    m.line((3, 3, -2), (4, 8, 2), "#AD6744", 1)
    return m


def bridge_rail():
    m = Model(unit=.025)
    m.box(-2, 10, -20, 4, 4, 40, TIMBER[2])
    m.box(-2, 14, -20, 4, 1, 40, TIMBER[4])
    for z in (-19, 17):
        m.box(-2, 10, z, 4, 5, 2, BRASS[2])
    m.line((0, -20, -19), (0, -5, 0), TIMBER[2], width=3)
    m.line((0, -20, 19), (0, -5, 0), TIMBER[2], width=3)
    m.box(0, 4, -19, 1, 1, 38, "#986848")
    m.box(-1, 15, -12, 1, 1, 16, "#C07E4C")
    return m


def abutment():
    """Weathered ashlar foot and mooring cleat at the end of a timber rail."""
    m = Model(unit=.025)
    m.box(-7, -5, -8, 14, 8, 16, STONE[1])
    m.box(-7, 1, -7, 14, 4, 14, STONE[2])
    m.box(-6, 4, -6, 12, 1, 12, STONE[3])
    for s in (-1, 1):
        m.box(5*s-1, 5, -4, 2, 2, 8, IRON[2])
        m.box(5*s-1, 6, -2, 2, 1, 4, IRON[3])
        for z in (-4, 3):
            m.cell(5*s, 7, z, BRASS[3])
    m.box(-6, 3, 5, 5, 2, 2, MOSS[2])
    m.box(-6, 4, 4, 3, 2, 3, MOSS[3])
    m.box(3, 0, -7, 4, 2, 14, MOSS[2])
    m.box(-3, 4, -3, 6, 2, 6, None)
    return m


def reed():
    """A tuft of soft rush, two dark cattails, and coarse bank pebbles."""
    m = Model(unit=.018)
    rng = Random(151)
    for i in range(9):
        x, z = rng.randint(-4, 4), rng.randint(-3, 3)
        h = rng.randint(5, 12)
        m.box(x, 0, z, 1, h, 1, ("#526D36~", "#5F8946~", "#849839~")[i % 3])
        s = 1 if x > 0 else -1
        m.line((x, h//2, z), (x + s * (i % 3 + 1), h, z), "#9FAC4B~")
        m.cell(x, h, z, "#C7BB57~")
        if i in (0, 3, 5):
            m.box(x, h, z, 1, 16-h+i//2, 1, "#8E9A4A~")
            m.box(x, 15+i//2, z, 2, 4, 1, "#8C4933~")
            m.cell(x, 19+i//2, z, "#FFC677~")
    m.ellipsoid(-3, 1, 3, 3, 2, 2, SLATE[3])
    m.ellipsoid(4, 0, 2, 2, 1, 2, MOSS[2])
    return m


def fern():
    """Low whorl with hooked leaf tips, a dark heart and two seed spikes."""
    m = Model(unit=.014)
    for i, (x, z) in enumerate(((3, 6), (-4, 6), (-7, 0), (-3, -6), (3, -5), (6, 0))):
        h = 4 + i % 3
        m.line((0, 0, 0), (x*.67, h, z*.67), LEAF[2 if i % 2 else 3], 2)
        m.line((x*.67, h, z*.67), (x, h - 1, z), LEAF[3 if i % 2 else 4], 2)
        m.cell(x, h - 2, z, LEAF[4])
    for x, z, h in ((-1, -1, 9), (1, 1, 7)):
        m.box(x, 0, z, 1, h, 1, LEAF[3])
        m.box(x, h, z, 1, 2, 1, LEAF[5])
    return m


def window(m, x, y, z, trim, capital=False):
    # The grate is proud of the glass and the sill sits outside the wall.
    m.box(x - 6, y - 2, z, 13, 18, 2, trim[1])
    m.box(x - 5, y, z + 1, 11, 14, 1, FLAME[1] if capital else FLAME[2])
    for i in range(-5, 6):
        h = math.floor(math.sqrt(30 - i * i))
        m.box(x + i, y + 14, z + 1, 1, h, 1, FLAME[0])
        m.box(x + i, y + 14 + h, z + 1, 1, 2, 2, trim[3])
    for sx in (-6, -2, 2, 6):
        m.box(x + sx, y, z + 2, 1, 14 + int(abs(sx) == 2) * 4, 1, TIMBER[1])
    for offset in (5, 13):
        m.box(x - 6, y + offset, z + 2, 13, 1, 1, TIMBER[1])
    m.box(x - 8, y - 2, z + 1, 17, 2, 4, trim[4])
    m.box(x - 1, y + 19, z + 2, 3, 3, 2, BRASS[3])


def tiled_roof(m, height, half_span, depth, tile):
    rng = Random(262)
    n = (depth + 3) // 4
    for i in range(n):
        d = (n - i) * 4 - 5
        if d > 0:
            m.box(-half_span + 4, height + i * 2 - 2, -d, 2 * half_span - 8, 2, d * 2, TIMBER[1])
    for side in (-1, 1):
        for i in range(n):
            y = height + (n - i - 1) * 2
            z = (4 * i if side == 1 else -4 * i - 4)
            m.box(-half_span, y - 2, z, 2 * half_span, 2, 4, TIMBER[1])
            for x in range(-half_span, half_span, 6):
                tint = rng.choice((2, 3, 3, 4))
                m.box(x, y, z, 6, 2, 4, tile[tint])
                m.box(x, y, z, 1, 2, 4, tile[1])
                m.box(x + 1, y + 1, z + (3 if side == 1 else 0), 5, 1, 1, tile[tint + 1])
        m.box(-half_span, height - 4, side * (n * 4 - 1), half_span * 2, 3, 2, TIMBER[0])
    m.box(-half_span, height + n * 2 - 1, -2, half_span * 2, 3, 4, tile[2])
    m.box(-half_span, height + n * 2 + 2, -1, half_span * 2, 1, 2, tile[4])


def farmhouse():
    m = Model(unit=.047)
    masonry(m, 42, -28, 0, -14, 56, 3, 28, STONE, 8, 3)
    m.box(-27, 9, -12, 54, 28, 24, "#E1BC85")
    for x in (-28, -8, 6, 25):
        m.box(x, 8, -14, 3, 30, 29, TIMBER[1])
        m.box(x, 9, 14, 2, 26, 1, TIMBER[3])
    for y in (9, 30, 36):
        m.box(-28, y, -14, 56, 3, 29, TIMBER[2])
    for side in (-1, 1):
        m.line((24 * side, 12, 14), (10 * side, 28, 14), TIMBER[2], width=2)
        m.line((26 * side, 29, 14), (26 * side, 37, 19), TIMBER[3], width=2)
    m.box(-6, 0, 14, 12, 26, 2, TIMBER[2])
    for x in range(-6, 6, 3):
        m.box(x, 0, 16, 2, 25, 1, TIMBER[3])
    m.line((-5, 22, 17), (5, 4, 17), TIMBER[1], width=2)
    for y in (3, 23):
        m.box(-6, y, 17, 12, 2, 1, TIMBER[1])
    m.box(-2, 29, 14, 4, 4, 2, BRASS[3])
    for x in (-17, 16):
        m.box(x - 5, 14, 15, 10, 11, 1, TIMBER[1])
        m.box(x - 4, 15, 16, 8, 9, 1, FLAME[1])
        m.box(x - 5, 19, 17, 10, 1, 1, TIMBER[2])
        m.box(x, 14, 17, 1, 11, 1, TIMBER[2])
        m.box(x - 6, 12, 15, 12, 2, 4, TIMBER[3])
    tiled_roof(m, 38, 30, 19, BRICK)
    masonry(m, 663, 12, 41, -9, 8, 5, 8, BRICK, 6, 3)
    m.box(11, 55, -10, 10, 2, 10, STONE[3])
    m.box(14, 56, -8, 4, 1, 5, TIMBER[0])
    ivy(m, -22, 35, 17, 13, 23)
    verge(m, 22, 17, 0, 16, 9, 20, CREAM)
    return m


def market_arch():
    m = Model(unit=.052)
    for side in (-1, 1):
        x = 20 * side
        masonry(m, 8 + side, x - 5, 0, -6, 11, 6, 13, BRICK, 7, 5)
        masonry(m, 15 + side, x - 7, 0, -7, 15, 2, 15, STONE, 8)
        m.box(x - 7, 27, -7, 15, 3, 15, STONE[4])
        m.box(x - 4, 9, 7, 9, 16, 1, STONE[2])
        m.box(x - 3, 10, 8, 7, 15, 1, STONE[3])
        for i in range(3):
            size = 4 + i
            masonry(m, 10 * i + side, (25 + 5 * i) * side - size, 0,
                    -6, size * 2, 4 - i, 10, BRICK, 6)
    arch(m, 30, 14, 10, 11, STONE)
    for i in range(8):
        m.box(-26 + i * 2, 29 + i * 2, -5, 2, 6, 9, BRICK[2 + i % 2])
    for x in (24, 42):
        m.box(x, 0, 16, 2, 22, 2, TIMBER[1])
        m.box(x, 16, 15, 2, 2, 4, BRASS[1])
    # A frayed canopy sagging between the remaining posts.
    rng = Random(41)
    for x in range(19, 46):
        h = round(2 * math.cos((x - 22) * .29))
        dye = ("#993D35", "#983637", "#A64532", "#A64E37", "#B75B38", "#D49754")[x % 6]
        for z in range(7, 20):
            m.box(x, 26 + h - z // 3, z, 1, 1, 1, dye)
        length = rng.randrange(1, 7)
        m.box(x, 21 + h - length, 19, 1, length, 1, dye)
    masonry(m, 52, -42, 0, 8, 28, 1, 6, STONE)
    return m


def townhouse(capital):
    m = Model(unit=.05)
    base = SLATE if capital else STONE
    brick = ("#412942", "#522E42", "#62354B", "#7D3C47", "#974853", "#A65848") if capital else STONE
    masonry(m, 221, -30, 0, -11, 60, 3, 23, SLATE, 10)
    masonry(m, 416, -30, 12, -10, 60, 10, 20, brick, 12 if not capital else 8)
    for x in (-29, -10, 10, 28):
        m.box(x - 2, 0, 9, 5, 52, 5, base[2])
        m.box(x - 1, 5, 13, 3, 41, 1, base[3])
        for y in (5, 12, 45, 49):
            m.box(x - 3, y, 9, 7, 2, 6, base[4])
    for x in (-20, 0, 19):
        window(m, x, 20, 11, base, capital)
    m.box(-31, 50, -12, 62, 4, 26, base[3])
    m.box(-31, 53, -12, 62, 1, 26, base[4])
    tiled_roof(m, 55, 36, 16, SLATE)
    if capital:
        for x in (-9, 11):
            m.box(x - 1, 38, 13, 2, 2, 5, BRASS[2])
            m.line((x, 34, 13), (x, 38, 17), IRON[1])
            pennant(m, x, 39, 17, "#6B233D")
        for x in (-20, 0, 19):
            m.box(x - 6, 14, 12, 13, 4, 5, TIMBER[1])
            verge(m, x + 4, x, 18, 16, 5, 14, LILAC, 4)
        masonry(m, 28, -21, 58, -7, 8, 5, 8, brick, 5, 3)
    else:
        for x in (-29, -12, -7, 20, 25):
            ivy(m, x, 52, 14, 9 + (x * 5) % 21, x * 7)
        for x in (-24, -18, -11, -7, 9, 15, 24, 29):
            leaf_cluster(m, x, 7, 15, 6, 2)
            flower(m, x, 11, 18, ROSE, True)
        for x in (-29, 28):
            m.ellipsoid(x, 57, 14, 3, 3, 3, BRASS[3])
    return m


def belfry():
    m = Model(unit=.055)
    masonry(m, 14, -19, 0, -11, 39, 3, 23, SLATE, 8)
    for s in (-1, 1):
        x = s * 13
        m.box(x - 4, 12, -8, 9, 27, 17, SLATE[2])
        m.box(x - 3, 14, 9, 7, 24, 2, SLATE[3])
        m.box(x - 5, 34, -9, 11, 3, 19, SLATE[4])
        ivy(m, x, 34, 11, 15, s)
    arch(m, 37, 9, 8, 15, SLATE)
    for i in range(10):
        half = 21 - i * 2
        m.box(-half, 41 + i * 2, -9, 2 * half + 1, 2, 19, SLATE[2 + i % 2])
        m.box(-half, 42 + i * 2, 9, 2 * half + 1, 1, 1, SLATE[4])
    for y, r, h, metal in ((20, 1, 4, 2), (23, 8, 2, 3), (25, 7, 1, 1), (26, 6, 6, 2),
                            (32, 5, 2, 3), (34, 4, 2, 4), (36, 2, 7, 2)):
        disc(m, 0, y, 0, r, h, BRASS[metal])
    m.box(-1, 60, -1, 3, 6, 3, BRASS[3])
    m.ellipsoid(0, 67, 0, 2, 2, 2, BRASS[4])
    for x in (-13, 9):
        verge(m, x * 3, x, 0, 13, 7, 13, LILAC, 9)
    return m


def beacon():
    m = Model(unit=.03)
    masonry(m, 631, -9, 0, -9, 19, 3, 19, SLATE, 8)
    # Recessed glass diamond, fluted stone and a split metal crown.
    for y, r, h, color in ((11, 10, 2, SLATE[3]), (13, 8, 2, BRASS[2]),
                           (15, 7, 24, SLATE[2]), (39, 8, 3, BRASS[2]),
                           (42, 9, 3, SLATE[3]), (45, 7, 3, SLATE[1])):
        disc(m, 0, y, 0, r, h, color, True)
    for i in range(4):
        a = i * math.pi * .5
        x, z = round(7 * math.cos(a)), round(7 * math.sin(a))
        m.box(x - 1, 16, z - 1, 3, 22, 3, SLATE[1])
        m.box(x, 17, z, 2, 19, 2, BRASS[2])
        m.box(x - 1, 45, z - 1, 3, 10, 3, BRASS[3])
        m.box(x, 55, z, 1, 3, 1, BRASS[4])
        m.ellipsoid(x * 1.22, 28, z * 1.22, 2, 4, 2, TEAL[2])
    for y in range(-7, 8):
        r = max(1, int(4.8 - abs(y) * .58))
        disc(m, 0, 53 + y, 0, r, 1, TEAL[2 if y < -3 else 3], True)
        m.cell(-1, 53 + y, r + 1, TEAL[4])
    ivy(m, -6, 42, 7, 12, 121)
    return m


def caravan():
    """Fishbone road. A halt with painted canvas ribs and folded brass steps."""
    m = Model(.034)
    canvas = ("#174052", "#246369", "#469299", "#85B6A5", "#E3D596")
    for x in (-13, 13):
        m.box(x - 1, 7, -13, 3, 3, 27, TIMBER[1])
        for z in (-12, 12):
            wheel(m, x, 8, z, 8, False)
    m.box(-21, 10, -10, 42, 3, 21, TIMBER[1])
    for y in (13, 16, 19):
        m.box(-20, y, -10, 40, 3, 21, TIMBER[2 + y % 2])
        m.box(-20, y, 11, 40, 1, 1, TIMBER[1])
    for x in (-20, -10, 9, 18):
        m.box(x, 12, 11, 2, 11, 2, TIMBER[1])
        m.cell(x, 19, 13, BRASS[4])
    for z in range(-11, 12):
        height = 25 + round(11 * math.sqrt(1 - (z / 11) ** 2))
        m.box(-20, 22, z, 40, height - 20, 1, canvas[1 + int(z <= 0) + int(abs(z) < 6)])
        for x in (-20, -10, -1, 9, 18):
            m.box(x, height, z, 2, 3, 1, canvas[4] if x in (-20, 18) else canvas[0])
    for x in (-19, 9):
        m.box(x, 20, 12, 10, 12, 2, canvas[0])
        m.box(x + 1, 21, 14, 8, 9, 1, FLAME[1])
        m.box(x, 25, 15, 10, 1, 1, TIMBER[1])
        m.box(x + 4, 20, 15, 1, 11, 1, TIMBER[1])
    for i in range(4):
        m.box(-5, 13 + i * 3, 16 - i, 12, 2, 4, TIMBER[4])
    for dx in (-5, 5):
        m.box(dx, 12, 12, 2, 19, 2, canvas[4])
    m.box(-21, 30, 12, 43, 2, 5, TIMBER[2])
    for i in range(14):
        m.box(-21 + 3*i, 28 + i % 2, 16, 3, 3, 1, canvas[2 if i % 2 else 4])
    m.box(-22, 24, 2, 2, 2, 12, TIMBER[3])
    lantern(m, -22, 10, 11)
    return m


def pavilion():
    """Three Yards. Gathered canvas, gilt scalloping and a split pennon."""
    m = Model(.038)
    red = ("#5B243E", "#882A3E", "#B63F3F", "#D9613D", "#E98250")
    for y in range(15):
        r = 15 + int(y < 2)
        disc(m, 0, y, 0, r, 1, red[1 if y < 3 else 2], True)
        m.box(-4, y, 9, 9, 1, 9, TIMBER[0])
        flap = 3 + round((14 - y) * 0.33)
        for sign in (-1, 1):
            m.box(sign * flap - 2, y, 16, 5, 1, 1, CREAM[2])
            m.cell(sign * flap, y, 17, red[3])
    disc(m, 0, 15, 0, 18, 2, BRASS[3], True)
    for y in range(17):
        r = 18 - y
        disc(m, 0, 17 + y, 0, r, 1, red[2 + int(y > 6)], True)
        for i in range(8):
            a = i * math.pi / 4
            x, z = round(r * math.cos(a)), round(r * math.sin(a))
            m.box(x - 1, 17 + y, z - 1, 3, 1, 3, CREAM[2 if i % 2 else 3])
    for x in (-16, -9, 9, 16):
        z = 8 if abs(x) > 10 else 15
        m.box(x - 1, 0, z - 1, 3, 17, 3, TIMBER[1])
        m.box(x - 1, 12, z - 1, 3, 2, 3, BRASS[3])
        m.line((x, 17, z), (x + (5 if x > 0 else -5), 1, z + 3), STONE[4])
    m.box(-1, 32, -1, 3, 12, 3, BRASS[3])
    m.ellipsoid(0, 44, 0, 2, 2, 2, BRASS[4])
    for i in range(14):
        z = round(math.sin(i * 0.38) * 1.4)
        m.box(i, 35, z, 1, 7, 1, red[2 + int(i < 8)])
        m.cell(i, 41, z, CREAM[2])
        if i > 9:
            m.box(i, 38 - (i - 9) // 2, z, 1, i - 9, 1, None)
    m.box(-6, 0, 13, 13, 1, 8, red[1])
    m.box(-6, 0, 19, 13, 1, 1, CREAM[2])
    return m


def watchtower():
    """Reinforcement Keep. A slate signal tower with a teal enamel banner."""
    m = Model(.04)
    masonry(m, 781, -14, 0, -13, 29, 3, 27, SLATE, 9)
    masonry(m, 927, -11, 12, -10, 23, 7, 21, SLATE, 10)
    for x in (-12, 9):
        for z in (-11, 8):
            m.box(x, 0, z, 4, 41, 5, SLATE[2])
            for y in (6, 13, 26, 37):
                m.box(x - 1, y, z - 1, 6, 2, 7, SLATE[3])
    for y in (19, 29):
        m.box(-3, y, 10, 7, 8, 2, SLATE[0])
        m.box(-1, y + 1, 12, 3, 6, 1, FLAME[1])
        m.box(-3, y + 3, 13, 7, 1, 1, IRON[1])
    for sign in (-1, 1):
        for z in (-5, 4):
            m.box(sign * 12, 25, z - 2, 1, 10, 5, SLATE[0])
            m.box(sign * 12, 26, z - 1, 1, 8, 2, FLAME[0])
    m.box(-14, 39, -14, 29, 4, 29, SLATE[1])
    m.box(-15, 42, -15, 31, 2, 31, SLATE[4])
    m.box(-12, 44, -12, 25, 1, 25, SLATE[1])
    for i in range(-12, 13, 8):
        for x, z in ((i, -12), (i, 12), (-12, i), (12, i)):
            m.box(x - 2, 44, z - 2, 5, 5, 5, SLATE[3])
            m.box(x - 2, 49, z - 2, 5, 1, 5, SLATE[4])
    m.box(-5, 45, -5, 11, 2, 11, TIMBER[1])
    m.box(-4, 47, -4, 9, 3, 9, BRASS[2])
    m.box(-3, 50, -3, 7, 1, 7, TEAL[2])
    m.ellipsoid(0, 52, 0, 2, 3, 2, TEAL[3])
    m.box(-15, 38, 12, 12, 2, 5, TIMBER[1])
    pennant(m, -9, 38, 16, "#215367")
    ivy(m, 11, 43, 14, 25, 275)
    return m


def scatter(kind):
    """Windblown ground details for the low brush on a hard parade floor.
    Two 5 mm courses only. Leave the space above for mechanics and markings.
    """
    m = Model(unit=.005)
    colors = {
        "chaff": ("#93723A", "#B98B3F", "#D6B550", "#E1C777"),
        "chips": ("#864736", "#AD5A3B", "#B87B5B", "#CBA474"),
        "petals": ("#903852", "#C14E6B", "#E57B88", "#FFB1A9"),
        "needles": ("#3E6053", "#667449", "#9B944A", "#B8AC62"),
        "leaves": ("#8B3A39", "#AE4540", "#CE5B3D", "#DC8946"),
    }[kind]
    points = [(-28, 7), (-16, -10), (-7, 16), (1, 0), (14, -8), (20, 3), (35, -15)]
    for i, (x, z) in enumerate(points):
        s = 1 if i % 2 else -1
        c = colors[(2 * i + i // 3) % 3]
        if kind in ("chaff", "needles"):
            length = (13 if kind == "chaff" else 8) - i % 3
            for j in range(length):
                m.box(x + j, 0, z + s * (j // 2), 1, 1, 2, c)
            if not i % 2:
                for j in range(3):
                    m.box(x + j * 3, 1, z + s * j, 3, 1, 2, colors[2])
                    m.box(x + j * 3 - 1, 0, z + s * j + 1, 3, 1, 2, colors[1])
        else:
            size = 2 + i % 3
            m.box(x - size, 0, z, size * 2, 1, size + 1, colors[0])
            m.box(x - size + 1, 0, z - 1, size + 1, 1, 3, c)
            m.box(x + min(s, 0) * size, 1, z, size, 1, size, colors[1 + i % 2])
            m.box(x, 1, z, 2, 1, 1, colors[3])
            if kind == "leaves":
                m.box(x - size, 0, z - 2, 3, 1, 4, colors[1])
                m.line((x, 0, z + 1), (x + 6 * s, 0, z + 6), TIMBER[2])
    return m


def harvest_fair():
    """A pair of standing stooks tied in blue at a festooned timber trestle."""
    m = Model()
    straw = ("#855032", "#B37230", "#D89A35", "#E5AF48", "#FFDA6B")
    for x in (-16, 16):
        m.box(x - 2, 0, -2, 5, 4, 5, SLATE[2])
        m.box(x - 1, 3, -1, 3, 39, 3, TIMBER[2])
        m.box(x - 2, 39, -2, 5, 2, 5, TIMBER[4])
        m.line((x, 30, 0), (x * .52, 37, 0), TIMBER[1], 2)
        m.box(x - 2, 31, -2, 5, 2, 5, BRASS[3])
    m.box(-21, 36, -1, 43, 3, 3, TIMBER[3])
    for i, x in enumerate(range(-12, 13, 6)):
        dye = ("#24545E", "#DD823E", "#D9BA61")[i % 3]
        for j in range(-2, 3):
            h = 9 - abs(j) * 2
            m.box(x + j, 36 - h, 1, 1, h, 1, dye)
            m.cell(x + j, 37 - h, 2, CREAM[3])
    rng = Random(127)
    for x, z, height, lean in ((-10, 3, 26, -4), (2, 0, 22, 1), (11, 6, 18, 5)):
        for i in range(35):
            dx = rng.randrange(-6, 7)
            dz = rng.randrange(-4, 5)
            root = (x + dx, 0, z + dz)
            mid = (x + dx // 2, 9, z + dz // 2)
            tip = (x + dx + lean, height - rng.randrange(5), z + dz)
            m.line(root, mid, straw[i % 3], 2)
            m.line(mid, tip, straw[1 + i % 3])
            m.box(tip[0], tip[1] - 2, tip[2], 2, 4, 2, straw[2 + i % 3])
        disc(m, x, 8, z, 4, 3, "#296578", True)
        disc(m, x, 10, z, 4, 1, "#65B0A0", True)
    verge(m, 928, -10, 0, 9, 7, 12, CREAM, 9)
    return m


def cloth_stall():
    """Lengths of indigo fabric and terracotta jars on the old caravan route."""
    m = Model()
    cloth = ("#193543", "#24445B", "#266674", "#369390", "#77B7A1")
    for x in (-16, 16):
        m.box(x - 1, 0, -4, 3, 38, 3, TIMBER[1])
        m.box(x - 2, 33, -5, 5, 2, 5, BRASS[2])
        m.box(x - 1, 0, 5, 3, 28, 3, TIMBER[2])
        m.line((x, 22, 6), (x, 31, -3), TIMBER[3], 2)
    for x in range(-21, 22):
        edge = int(abs(x) > 17 or abs(x) % 9 == 4)
        hue = cloth[1 + (x % 5) // 2] if not edge else CREAM[1]
        for z in range(-6, 11):
            y = 30 - z // 2 + int(abs(x) > 9)
            m.box(x, y, z, 1, 2, 1, hue)
        m.box(x, 22 - abs(x) % 2, 10, 1, 5, 1, hue)
        m.cell(x, 22 - abs(x) % 2, 11, CREAM[2])
    m.box(-19, 10, -5, 39, 2, 15, TIMBER[3])
    m.box(-17, 2, 6, 35, 8, 1, TIMBER[1])
    for i, (x, y, z, h) in enumerate([(-8, 0, 12, 6), (9, 12, 2, 4), (1, 12, 3, 3), (16, 0, 11, 5)]):
        for j, radius in enumerate((.57, .8, 1., 1., .82, .55, .39, .49)):
            r = round(h * radius)
            disc(m, x, y + 2 * j, z, r, 2, (BRICK if i % 2 else STONE)[2 + int(j > 2)])
            if j in (3, 6):
                disc(m, x, y + 2 * j, z, r, 1, BRASS[3], True)
        disc(m, x, y + 15, z, 1, 1, TIMBER[0])
    for i in range(4):
        m.box(-16, 12 + i * 2, -4, 11, 2, 13 - i, (cloth[3], ROSE[1], CREAM[1], cloth[2])[i])
    wheel(m, -15, 7, 10, 7, True)
    return m


def rose_arbor():
    """A climbing rose on an open lattice with a gilt arch and side chains."""
    m = Model()
    for side in (-1, 1):
        x = 16 * side
        for i, r in enumerate((5, 4, 4, 4, 5)):
            disc(m, x, 2 * i, 0, r, 2, STONE[(1, 3, 3, 3, 4)[i]], True)
        for j in (-2, 2):
            m.box(x + j, 10, -1, 1, 28, 2, IRON[1])
        for y in (11, 18, 25, 32):
            m.line((x - 2, y, 0), (x + 2, y + 5, 0), BRASS[2])
            m.line((x + 2, y, 0), (x - 2, y + 5, 0), BRASS[2])
        ivy(m, x + side * 3, 41, 2, 22, 121 + side)
    for i in range(-18, 19):
        y = round(math.sqrt(18 ** 2 - i ** 2))
        m.box(i, 35 + y, -1, 1, 3 if abs(i) < 17 else 7, 3, BRASS[3])
        if abs(i) <= 14:
            m.cell(i, 35 + round(math.sqrt(14 ** 2 - i ** 2)), 0, IRON[2])
    rng = Random(339)
    for i in range(23):
        t = i * math.pi / 22
        x, y = round(17 * math.cos(t)), 35 + round(18 * math.sin(t))
        if i % 4 == 2:
            ivy(m, x, y - 1, 2, 8 + i % 11, 828 + i)
        leaf_cluster(m, x, y + 2, 0, rng.randint(3, 5), 1 + i % 3)
        if i % 3:
            flower(m, x, y, 4, CREAM if i % 6 == 2 else ROSE, i % 2 == 0)
    m.line((0, 49, 0), (0, 44, 0), BRASS[3])
    lantern(m, 0, 30, 0)
    for x in (-15, 14):
        verge(m, x + 255, x, 0, 6, 6, 16, ROSE, 9)
    return m


def votives():
    """A weathered wayside altar with a tier of beeswax lights."""
    m = Model()
    for i, w in enumerate((21, 20, 18, 18, 15, 17)):
        m.box(-w, 3 * i, -7, 2 * w + 1, 3, 15, SLATE[(1, 3, 2, 2, 3, 4)[i]])
        m.box(-w, i * 3 + 2, 8, 2 * w + 1, 1, 1, SLATE[3])
    for x in (-14, -8, 8, 14):
        m.box(x - 2, 6, 7, 5, 8, 2, SLATE[1])
        m.box(x, 7, 9, 1, 6, 1, BRASS[2])
    for y in range(7):
        w = 3 - abs(3 - y)
        m.box(-w, y + 7, 8, 2 * w + 1, 1, 2, BRASS[3])
    m.box(-1, 9, 10, 3, 3, 1, TEAL[2])
    for x, h in ((-9, 33), (-2, 43), (8, 37)):
        m.box(x - 3, 18, -6, 7, h - 19, 5, SLATE[2])
        m.box(x - 2, 20, -1, 5, h - 22, 1, SLATE[3])
        m.box(x, 22, 0, 1, h - 27, 1, TEAL[1])
        m.box(x - 1, h - 6, 0, 3, 1, 1, BRASS[4])
        for i in range(4):
            m.box(x - 3 + i, h - 1 + i, -6, 7 - 2 * i, 1, 6, SLATE[4])
    for x, y, z, h in [(-13, 18, 4, 8), (-8, 18, 3, 4), (-5, 18, 6, 6),
                         (9, 18, 4, 9), (13, 18, 2, 7), (4, 18, 5, 5),
                         (16, 0, 12, 8), (11, 0, 10, 5), (8, 0, 13, 4)]:
        m.box(x - 1, y, z - 1, 3, h, 3, "#E9C695")
        m.box(x, y + h - 3, z + 2, 1, 3, 1, "#F7D9AB")
        m.box(x, y + h, z, 1, 4, 1, FLAME[1])
        m.box(x - 1, y + h + 1, z, 3, 2, 1, FLAME[2])
        m.cell(x, y + h + 2, z + 1, FLAME[3])
    ivy(m, -14, 17, 9, 14, 371)
    verge(m, 35, -9, 0, 13, 9, 21, LILAC, 10)
    return m


def royal_standard():
    """Folded wine-red velvet and a brass sun crown around a stone plinth."""
    m = Model()
    cloth = ("#4C1936", "#721C3B", "#8A1F3C", "#AC2A41", "#CD384A")
    for i, r in enumerate((9, 8, 7, 6, 6, 6, 7, 8)):
        disc(m, 0, 2 * i, 0, r, 2, SLATE[(1, 3, 4, 2, 2, 2, 3, 4)[i]], True)
    for y in (6, 13, 16):
        disc(m, 0, y, 0, 7, 1, BRASS[2], True)
    m.box(-1, 17, -2, 3, 52, 3, IRON[1])
    m.box(-15, 60, -1, 31, 2, 3, BRASS[3])
    for x in (-15, 0, 15):
        disc(m, x, 60, 0, 2, 4, BRASS[3], True)
        m.cell(x, 64, 0, BRASS[5])
    for i in range(-4, 5):
        m.box(i, 65, -1, 1, 6 - abs(i), 2, BRASS[4])
    m.box(-1, 65, 1, 3, 3, 1, TEAL[2])
    for x in range(-12, 13):
        foot = 22 + abs(x) // 2
        z = round(3.7 + 1.5 * math.cos(x * .76))
        color = cloth[1 + round(1.5 + 1.5 * math.cos((x + 2) * .76))]
        m.box(x, foot, z, 1, 60 - foot, 2, BRASS[3] if abs(x) == 12 else color)
        m.box(x, 58, 1, 1, 2, z, color)
        for y in (foot, foot + 2, 57):
            m.cell(x, y, z + 2, BRASS[4])
        for y in range(-12, 13):
            r = math.hypot(x, y)
            if 8 < r < 9.2 or (min(abs(x), abs(y)) <= 0.0 and r > 9.0):
                m.cell(x, y + 42, z + 2, BRASS[3])
            if abs(x) <= 6 and -4 <= y <= 0.65 * abs(abs(x) - 3) * 3:
                m.cell(x, y + 42, z + 2, BRASS[4 if y > -2 else 3])
    for x in (-15, 15):
        m.box(x, 51, 0, 1, 9, 1, BRASS[3])
        m.box(x - 1, 46, -1, 3, 6, 3, cloth[3])
        m.box(x - 1, 50, -1, 3, 2, 3, BRASS[3])
    verge(m, 41, 0, 0, 10, 12, 18, ROSE, 7)
    return m


def models():
    from gathering import deposits
    from granary import granary, wheat, windmill
    yield "regions/granary", granary()
    yield "regions/granary_wheat", wheat()
    yield "regions/granary_mill", windmill()
    yield from deposits()
    for kind in ("chaff", "chips", "petals", "needles", "leaves"):
        yield "regions/" + kind, scatter(kind)
    for key, make in (
        ("harvest_fair", harvest_fair), ("cloth_stall", cloth_stall),
        ("rose_arbor", rose_arbor), ("votives", votives), ("royal_standard", royal_standard),
        ("hay", hay), ("sign", sign), ("ruin", ruin), ("cart", cart),
        ("hedge", hedge), ("urn", urn), ("stele", stele), ("shrine", shrine),
        ("lamp", capital_lamp), ("brick", lambda: ruin(True)),
        ("gate", threshold), ("stump", stump), ("logs", logs), ("wall", stone_wall),
        ("balustrade", parapet), ("railing", lambda: parapet(True)),
        ("dry", lambda: flowerbed("dry")), ("rose", lambda: flowerbed("rose")),
        ("lavender", lambda: flowerbed("lavender")),
        ("maple", lambda: oak_growth("maple")), ("burnt", lambda: oak_growth("burnt")),
        ("elder", lambda: oak_growth("elder")),
        ("deck", bridge_panel), ("deck_b", lambda: bridge_panel(1)),
        ("deck_c", lambda: bridge_panel(2)), ("post", bridge_post), ("rail", bridge_rail),
        ("abutment", abutment), ("reed", reed), ("fern", fern),
        ("farmhouse", farmhouse), ("market", market_arch), ("manor", lambda: townhouse(False)),
        ("belfry", belfry), ("capital", lambda: townhouse(True)),
        ("beacon", beacon), ("caravan", caravan), ("pavilion", pavilion),
        ("watchtower", watchtower),
    ):
        yield "regions/" + key, make()
