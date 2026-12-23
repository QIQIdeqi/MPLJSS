"""Street landmarks cut into the existing buildings, in their local voxel grids.

The ridge of the granary runs along Z. The other two run along X. Keep the
original doors, flue positions, fire socket, foundations and wheel hub clear.
"""
from math import cos, pi, sin
from random import Random

from village_arch import (
    AMBER, BRASS, COPPER, EDGE, GOLD, GLINT, HONEY, INK, IRON, JOIST, LEAVES,
    OAK, PLASTER, SLATE, SMOKE, STRAW, TEAK, TERRA, ivy, roof,
)

SCARLET = ("#592537", "#8c2a30", "#b14434", "#e4663b")
BLUE = ("#254152", "#347272", "#50a698", "#9edbc0")


def granary(m):
    """A low cross-gabled grain vent, ridge bindings and a sheaf above the hoist."""
    rng = Random(341)
    # Folding brass-stitched leather straps tie down the straw courses.
    for z in (-26, 22):
        for side in (-1, 1):
            for s in range(0, 42, 3):
                x = s if side > 0 else -s - 3
                y = 58 - round(21*s/37)
                m.box(x, y-1, z, 3, 3, 2, OAK)
                m.box(x, y+1, z+1, 3, 1, 1, HONEY if s%12 else GLINT)
                if s%12 == 0:
                    m.box(x, y, z-1, 3, 2, 4, COPPER)
                    m.cell(x+1, y+2, z, GLINT)
        m.box(-3, 58, z-1, 6, 4, 4, JOIST)
        m.box(-2, 62, z-1, 4, 1, 4, BRASS)
    # A shuttered vent faces the crossroads. Keep the bell tower visible.
    m.box(14, 41, -11, 17, 10, 21, TEAK)
    roof(m, 8, 11, 23, -1, 50, 7, STRAW, rng, front=False, over=2, loft=False)
    m.box(31, 41, -10, 2, 9, 19, INK)
    for z in (-10, -1, 8):
        m.box(33, 40, z, 2, 10, 2, JOIST)
        m.box(34, 40, z, 1, 2, 2, BRASS)
    for y in (42, 45, 48):
        m.box(33, y, -8, 1, 1, 16, EDGE)
    m.box(32, 39, -11, 4, 2, 21, OAK)
    for side in (-1, 1):
        # Front corners support the same diamond-cut ears as the ridge vane.
        m.box(side*22-4, 33, 31, 9, 11, 1, SMOKE)
        for u in range(-3, 4, 2):
            m.box(side*22+u, 35, 32, 1, 7-abs(u), 1, EDGE)
    m.box(-2, 54, 26, 4, 10, 5, JOIST)
    m.box(-3, 60, 26, 6, 2, 6, BRASS)
    for i in (-1, 0, 1):
        x, y = i*7, 69-abs(i)*4
        m.line((0, 61, 29), (x, y+6, 29), BRASS, 2)
        for j in range(3):
            for sign in (-1, 1):
                at = x + (j-1)*i
                m.line((at, y+2*j, 30), (at+sign*2, y+2*j+2, 30),
                       GLINT if sign < 0 else HONEY, 2)
        m.box(x+i-1, y+6, 29, 2, 3, 2, GLINT)


def smithy(m):
    """A vented cowl over the hearth and a wrought anvil on the east gable."""
    rng = Random(457)
    # Transverse louvre with a copper weather cap, visible from the well.
    m.box(-23, 42, -19, 21, 13, 18, SLATE[0])
    for x in (-23, -14, -4):
        m.box(x, 42, -19, 2, 14, 19, JOIST)
        m.box(x, 45, 0, 2, 2, 1, COPPER)
    for y in (45, 48, 51):
        for x in (-21, -12):
            m.box(x, y, -1, 8, 2, 1, AMBER if y == 45 else "#b35b38")
            m.box(x, y+1, 0, 8, 2, 2, IRON)
            m.box(x, y+2, 1, 8, 1, 1, BRASS)
    roof(m, 11, 10, -12, -10, 55, 6, SLATE, rng, over=2, loft=False, wall=IRON)
    m.box(-14, 64, -22, 4, 2, 24, COPPER)
    m.box(-13, 65, -23, 2, 2, 26, BRASS)
    for x in (-34, 32):
        m.box(x, 53, -15, 3, 4, 4, IRON)
        m.box(x, 56, -14, 3, 2, 2, BRASS)
    # The east face, looking into the yard. A cloth drop behind the casting,
    # two stepped horns, light striking the face and three brass rivets.
    m.box(33, 31, -26, 3, 2, 27, OAK)
    for u in range(-9, 10):
        top = 31 - abs(u)//2
        m.box(35, 14+abs(u)//2, -12+u, 1, top-13-abs(u)//2, 1,
              SCARLET[1+int(u%7 in (1, 2, 3, 4))])
        m.cell(36, 14+abs(u)//2, -12+u, BRASS)
    m.box(35, 29, -24, 2, 2, 25, BRASS)
    m.box(36, 30, -23, 1, 1, 23, GLINT)
    for u in (-9, 0, 9):
        m.box(37, 29, -12+u, 1, 2, 2, GLINT)
    for j, (l, r) in enumerate([(-6, 6), (-5, 5), (-3, 3), (-2, 2),
                                   (-3, 3), (-5, 6), (-6, 8), (-6, 9)]):
        m.box(36, 19+j, -12+l, 3, 1, r-l, SLATE[0])
        m.box(38, 19+j, -12+l, 1, 1, r-l, SLATE[6] if j in (0, 7) else SLATE[3])
        m.cell(38, 19+j, -12+r-1, PLASTER[3])
    m.box(34, 10, -6, 2, 20, 2, JOIST)
    m.box(34, 10, -24, 2, 20, 2, JOIST)
    # Short, tapered braces and fireproof shields over the front furnace.
    for x in (3, 28):
        m.box(x, 27, 9, 3, 6, 7, IRON)
        m.box(x, 27, 15, 3, 3, 2, COPPER)
        m.cell(x+1, 28, 17, GLINT)
    m.box(4, 28, 14, 25, 2, 2, SLATE[1])
    m.box(5, 29, 16, 23, 1, 1, BRASS)


def watermill(m):
    """A little wheel-shaped clerestory, a patinated finial and creeping vines."""
    rng = Random(186)
    m.box(-7, 36, -11, 18, 12, 11, OAK)
    roof(m, 9, 6, 2, -6, 47, 10, TERRA, rng, loft=False, over=2)
    # The counter-rotating spokes are a wooden rosette, above the real axle.
    for u in range(-8, 9):
        for v in range(-8, 9):
            d = u*u + v*v
            if d <= 66:
                m.box(2+u, 46+v, 0, 1, 1, 3, JOIST if d >= 43 else INK)
                m.cell(2+u, 46+v, 3, BRASS if d >= 43 else AMBER if v < 0 else GOLD)
    for j in range(8):
        t = j*pi*.25
        m.line((2, 46, 4), (2+cos(t)*7, 46+sin(t)*7, 4), JOIST)
    m.box(0, 44, 4, 5, 5, 1, OAK)
    m.box(1, 45, 5, 3, 3, 1, GLINT)
    m.box(-7, 36, 0, 18, 2, 4, TEAK)
    # The cap and the restored wall never touch the drum or the race.
    m.box(1, 59, -7, 2, 7, 2, COPPER)
    m.box(0, 62, -8, 4, 2, 4, BRASS)
    for j, r in enumerate((1, 3, 4, 4, 3, 2, 2, 1)):
        m.box(2-r, 66+j, -6-r, 2*r, 1, 2*r, BLUE[1+int(j in (2, 3, 4))])
        if j in (3, 4, 5):
            m.cell(1, 66+j, -6+r, BLUE[3])
    for x, length in [(-24, 9), (-21, 5), (18, 4), (20, 8), (24, 6)]:
        m.box(x, 34, 1, 3, 2, 3, LEAVES[3])
        ivy(m, x, 34, 3, length, rng, flower=x in (-24, 24))
    for z in (-22, -19, -10, -7):
        m.box(-24, 30, z, 3, 2, 4, LEAVES[2])
        m.box(-25, 26+rng.randint(-1, 2), z, 2, 5, 2, LEAVES[3])


def wharf(m):
    """A verdigris fish on a small return gable, above the net on the old shed."""
    rng = Random(83)
    m.box(-8, 31, -8, 16, 9, 10, JOIST)
    roof(m, 8, 5, 0, -3, 40, 8, SLATE, rng, over=2, loft=False, wall=OAK)
    for x in range(-8, 8, 2):
        m.box(x, 31, 2, 2, 7, 2, BLUE[rng.choice((0, 0, 1))])
    # A sawn brass edge catches light below the walnut bargeboards.
    for side in (-1, 1):
        m.line((0, 48, 4), (side*9, 39, 4), JOIST, 2)
        m.line((0, 47, 5), (side*8, 39, 5), BRASS)
        m.box(side*8-1, 30, 2, 2, 10, 3, TEAK)
        m.box(side*8-1, 30, 4, 2, 2, 2, GLINT)
    m.box(-9, 30, 3, 18, 2, 2, BRASS)
    for i in range(-6, 4):
        h = round(3.3*sin((i+6)*pi/10))
        m.box(i, 37-h, 4, 1, 2*h+1, 2, HONEY)
        m.cell(i, 37-h, 6, GLINT)
        m.cell(i, 37+h, 6, EDGE)
        if i > -5:
            m.box(i, 38-h, 6, 1, 2*h-1, 1, BLUE[3] if i%4 == 0 else BLUE[2])
    m.cell(-3, 38, 7, INK)
    for j in range(4):
        m.box(3+j, 37-j, 4, 1, j*2+1, 3, BRASS if j == 3 else BLUE[2])
    for x in (-17, 15):
        m.box(x, 29, -1, 3, 3, 6, OAK)
        m.box(x, 30, 5, 3, 2, 1, COPPER)
        m.cell(x+1, 30, 6, GLINT)
