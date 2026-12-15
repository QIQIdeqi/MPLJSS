"""Eight low gathering landmarks. Anchor is the same point as the F prompt.
Axes are in the common 3-D frame. One cell is 1.8 cm. The buried stone skirt
is intentional and covers slight variations of the terrain around the pivot.
"""
from math import cos, sin, tau

from voxel import Model

ROCK = ("34303c", "564451", "796069", "9b847a", "c4ab91")
MOSS = ("163e40~", "22594a~", "438143~", "8dbc47~", "ceea74~")
COPPER = ("572c36+", "9b5033+", "d17b4a+", "f7b35c+", "fff0aa+")
PEARL = ("735052", "ad7170", "e2b48e", "f7dcac", "fff9ca")


def bed(vegetation=False):
    m = Model(.018)
    for x, y, z, w, h, d in ((0, -2, 0, 10, 5, 7), (6, -1, 3, 5, 3, 4),
                             (-7, 0, -2, 4, 4, 4), (4, 0, -4, 4, 4, 4),
                             (-4, -1, 6, 3, 3, 2)):
        m.ellipsoid(x, y, z, w, h, d, ROCK[1])
        m.ellipsoid(x, y + 1, z, w - 1, h, d - 1, ROCK[2])
    for (x, y, z) in tuple(m.cells):
        # An irregular cap of lichen and leaf litter on the base.
        k = (x * 13 + z * 19 + y * 11) % 17
        if (x, y + 1, z) not in m.cells and y >= 0:
            m.cell(x, y, z, MOSS[1 + k % 3] if vegetation or k < 4 else ROCK[2 + k % 3])
    for x, z, d in ((-9, 2, -1), (8, -4, 1)):
        for i in range(3):
            m.line((x, 0, z), (x + d * i, 4 + i % 2 * 2, z + 2 - i * 2), MOSS[i + 1])
            m.cell(x + d * i, 5 + i % 2 * 2, z + 2 - i * 2, MOSS[i + 2])
    return m


def nitrate():
    m = bed()
    for x, z, height, tilt in ((-5, 0, 7, -2), (3, -2, 10, 3), (0, 0, 13, -1),
                               (5, 3, 6, 2), (-2, 4, 7, 0)):
        for y in range(1, height + 1):
            cx = x + round(tilt * y / height)
            m.box(cx-1, y, z-1, 3, 1, 3, "4088ac" if y < 5 else "6ec6de")
            m.box(cx-1, y, z+1, 1, 1, 1, "acf4ff")
            if y == height:
                m.cell(cx, y+1, z, "eeffff!")
            elif y % 4 == 0:
                m.cell(cx, y, z+1, "7cc3d7")
        m.box(cx-1, height, z, 2, 1, 2, "cfedff")
    return m


def fern():
    m = bed(True)
    for i in range(7):
        a = i * tau / 7
        dx, dz = cos(a), sin(a)
        height = 9 if i % 2 == 0 else 12
        for t in range(9):
            x, z = round(dx * t), round(dz * t)
            y = 3 + round((height-3) * sin(t * .255))
            m.line((round(dx*(t-1)), 3+round((height-3)*sin((t-1)*.255)), round(dz*(t-1))),
                   (x, y, z), MOSS[3])
            if t in (2, 4, 6, 8):
                for sign in (-1, 1):
                    l = (4 - t // 3) * sign
                    end = (x - dz*l + dx, y + 1, z + dx*l + dz)
                    m.line((x, y-1, z), end, MOSS[1 + (t//3)], 2)
                    m.line((x, y, z), end, MOSS[2 + (t//4)])
    for x, z in ((-4, 2), (2, -3), (4, 5)):
        m.box(x, 2, z, 1, 9, 1, "95a951~")
        m.box(x, 10, z, 2, 3, 2, "f5d876~")
        m.cell(x, 12, z+1, "fff7b5!")
    return m


def strata(mica=False):
    m = bed()
    slate = ("382f47", "535075", "8f89af", "cda6cd+", "f8d1fa+") if mica else (
        "243241", "42536b", "656f82", "93acbc", "c3dade")
    # Thin foil reveals in the exposed faces, stagger each stratum by hand.
    for x, y, z, n, depth in ((-6, 2, 0, 3, 3), (4, 2, -3, 4, 3), (-1, 1, 4, 2, 2)):
        for k in range(n):
            for j in range(-4, 5):
                h = y + 2*k + round((j * .32) * (1 if x < 0 else -1))
                extent = depth if abs(j) < 4 else depth - 1
                off = int(k % 2) + int(j < -1)
                m.box(x+j, h, z-extent+off, 1, 2, extent*2, slate[1 + k % 2])
                m.box(x+j, h+1, z-extent+off, 1, 1, extent*2, slate[3 if k%2 == 0 else 2])
                if (j + k) % 4 == 0 or (mica and k % 2):
                    m.cell(x+j, h+1, z+extent-1+off, slate[4])
    if mica:
        for a, b in [((-4, 3, 0), (-7, 12, -1)), ((2, 2, -1), (-1, 14, -1))]:
            m.line(a, b, slate[2], 3)
            m.line((a[0], a[1], a[2]+1), (b[0], b[1], b[2]+1), slate[4])
            m.cell(*b, "fff2ff!")
    return m


def salvage():
    m = bed()
    # Brass wheel set in a broken timber, verdigris, hollow bearing and pin.
    m.box(-9, 2, -3, 17, 4, 6, "522f2e").box(-8, 5, -3, 14, 1, 5, "ba7347")
    m.box(-8, 3, 2, 14, 1, 1, "945a42").box(-7, 4, 2, 7, 1, 1, "dc995f")
    for x in (-6, 4):
        m.box(x, 2, -3, 2, 5, 7, "416260+")
        m.cell(x, 4, 4, COPPER[4])
    for x in range(-6, 7):
        for y in range(-6, 7):
            r = x*x + y*y
            if 12 < r <= 30 or min(abs(x),abs(y)) < 1 and 1 < r < 16:
                m.box(x-2, y+8, -1, 1, 1, 3, COPPER[1])
                m.cell(x-2, y+8, 2, COPPER[3 if r > 21 else 2])
            if 0 < r <= 4:
                m.box(x-2, y+8, 1, 1, 1, 3, COPPER[1 if y < 0 else 4])
    for i in range(8):
        x, y = round(5*cos(i*tau/8))-2, round(5*sin(i*tau/8))+8
        m.box(x-1, y-1, 0, 2, 2, 3, COPPER[2]).cell(x, y, 2, COPPER[4])
    m.line((0, 3, 6), (7, 6, 4), COPPER[1], 3)
    m.line((0, 4, 7), (7, 7, 5), COPPER[3])
    return m


def fungus():
    m = bed(True)
    for x, z, h, r in ((-5, -1, 5, 3), (0, -2, 9, 4), (5, 1, 6, 3), (-3, 4, 4, 2)):
        m.line((x-1, 2, z), (x, h, z), "79cfc4", 2)
        m.line((x-1, 2, z+1), (x, h, z+1), "f9ffd1")
        m.ellipsoid(x, h+1, z, r, 1.6, r, "216779")
        m.ellipsoid(x, h+1, z, r+1, .5, r+1, "69fcda!")
        m.ellipsoid(x, h+2, z, r, 1.5, r, "32bcba")
        m.ellipsoid(x-1, h+3, z, r-1, .8, r-1, "8bf7db")
        m.cell(x+1, h+2, z+r-1, "fffbbc!").cell(x-1, h+3, z+1, "edffda!")
    return m


def resin():
    m = bed(True)
    for x, z, rid in ((-5, -1, 4), (2, -1, 5), (5, 4, 3), (-2, 5, 2)):
        m.ellipsoid(x, rid+1, z, rid, rid+1, rid, "186968")
        m.ellipsoid(x, rid+2, z, rid-.3, rid, rid-.3, "2fc5a0")
        m.ellipsoid(x-1, rid+4, z, rid-.8, rid-1, rid-1, "91efbd")
        m.line((x-2, 2*rid+1, z+1), (x-1, 2*rid+1, z+2), "eaffd9!")
        m.cell(x+1, rid+2, z+rid, "89fdd3!")
    return m


def shells():
    m = bed()
    for x, z, r in ((-3, -2, 6), (4, 2, 4), (-4, 5, 3)):
        m.ellipsoid(x, r, z, r, r, r*.5, PEARL[1])
        m.ellipsoid(x, r+1, z+1, r-.4, r-.5, r*.5, PEARL[3])
        front = z + round(r*.5) + 1
        for i in range(45):
            t = i / 44.0
            size = t * r * .84
            a = 1.9*tau*t
            u, v = x+round(cos(a)*size), r+1+round(sin(a)*size)
            m.box(u, v, front-2, 1, 1, 3, PEARL[1])
            m.cell(u, v+1, front, PEARL[4])
        m.box(x+2, 2, z, r, 2, 3, PEARL[2])
    return m


def deposits():
    for name, make in (("nitrate_frost", nitrate), ("mist_moss", fern),
                       ("shale_flake", strata), ("copper_filings", salvage),
                       ("glow_mycelium", fungus), ("gel_bead", resin),
                       ("shell_lime", shells), ("mica_flake", lambda: strata(True))):
        yield "regions/site_" + name, make()
