"""Two waterside walks. Named parts separate feet, rails and fading blossom canopies."""
from math import cos, pi, sin
from random import Random

from voxel import Model
from village_arch import (
    AMBER, BLOOMS, BRASS, COPPER, EDGE, GLINT, GOLD, HONEY, INK, IRON, JOIST, LEAVES,
    MOSS, OAK, SLATE, STONE, TEAK, TERRA, ivy, lantern, planter_box,
)

PETALS = ("#633d58~", "#a55363~", "#cb6269~", "#ef8580~", "#ffaa8e~", "#ffd6b6~")
CITRUS = ("#233f39~", "#2d5542~", "#437049~", "#69963f~", "#99b343~", "#c5cc59~")
GOLDEN = ("#734040~", "#ac5133~", "#d67430~", "#f59438~", "#ffba44~", "#ffde73~")
FERN = ("#203947~", "#26544b~", "#327552~", "#589746~", "#83b449~", "#bac95b~")
ROCK = ("#323449", "#414059", "#534f67", "#685d76", "#7e7880", "#999490")


def boardwalk():
    """Walkable 3.20 × 1.60 metre slab. Top at .125 m, access steps at .05 m."""
    m = Model()
    rng = Random(882)
    for x in (-60, -20, 20, 59):
        m.box(x-3, -3, -32, 7, 6, 64, JOIST)
        for z in (-30, 29):
            m.box(x-3, -12, z-3, 7, 14, 7, JOIST)
            m.box(x-4, -3, z-4, 9, 2, 9, COPPER)
    for i in range(16):
        z = -32+i*4
        m.box(-64, 2, z, 128, 3, 4, OAK)
        seam = (-23 if i%2 else 22)+rng.randrange(-3, 4)
        for a, b in ((-64, seam), (seam+1, 64)):
            m.box(a, 4, z+1, b-a, 1, 3, rng.choice((TEAK, "#b56b3f", "#bd7549", "#c77d48")))
            m.box(a+2, 4, z+1, 5, 1, 1, EDGE)
            m.cell(a+1, 4, z+2, IRON)
            m.cell(b-2, 4, z+2, IRON)
    for side in (-1, 1):
        m.box(61*side-1, 4, -32, 3, 1, 64, JOIST)
        for z in (-27, 26):
            m.box(61*side-1, 4, z-1, 3, 1, 3, BRASS)
    # Small inlaid eight-point river compass on the floor.
    for i in range(8):
        a = pi*i/4
        length = 14 if i%2==0 else 9
        for j in (-1,1):
            m.line((round(4*sin(a+.4*j)), 4, round(4*cos(a+.4*j))),
                   (round(length*sin(a)), 4, round(length*cos(a))), HONEY if j<0 else OAK)
    m.box(-2, 4, -2, 5, 1, 5, JOIST)
    m.box(-1, 4, -1, 3, 1, 3, BRASS)
    # The step dimensions also drive the timber mask and floor samples in riverside_layout.gd.
    for z in (-12, -8, -4, 0, 4, 8):
        m.box(64, 0, z, 8, 2, 4, TEAK)
        m.box(64, 1, z, 8, 1, 1, OAK)
        m.cell(69, 1, z+2, IRON)
    for x in range(-20, 20, 5):
        m.box(x, 0, 32, 5, 2, 8, TEAK)
        m.box(x, 1, 32, 1, 1, 8, OAK)
        m.cell(x+2, 1, 38, IRON)
    return m


def wisteria():
    """Asymmetric pergola on the west end. Open frame to the river, bench to the east."""
    rng = Random(1004)
    m = Model()
    for z in (-27, 26):
        for x in (-59, -33):
            m.box(x-2, 0, z-2, 5, 56, 5, JOIST)
            m.box(x-1, 1, z+2, 3, 54, 1, TEAK)
            for y in (2, 38, 51):
                m.box(x-3, y, z-3, 7, 2, 7, BRASS)
            m.cell(x, 39, z+4, GLINT)
            m.line((x, 42, z), (x, 52, z-round(z/2.5)), OAK, 2)
            m.line((x, 42, z), (x-10 if x==-33 else x+10, 52, z), TEAK, 2)
        m.box(-64, 50, z-2, 43, 4, 5, OAK)
        m.box(-63, 53, z-2, 42, 1, 5, EDGE)
        lantern(m, -25, 42, z)
        for i in range(3):
            m.box(-56+i*8, 2, z-1, 2, 10, 2, TEAK)
        m.box(-57, 12, z-1, 23, 2, 3, EDGE)
    for x in range(-61, -25, 7):
        m.box(x-1, 54, -34, 3, 3, 68, JOIST)
        m.box(x-1, 56, -34, 3, 1, 68, EDGE)
        for z in (-34, 33):
            m.box(x-1, 55, z, 3, 1, 1, GLINT)
    for x in (-58, -31):
        m.box(x, 49, -34, 3, 4, 68, TEAK)
    # Individual benches stay low. Blossoms are densest on the outer two beams.
    for z in (-14, 14):
        m.box(-58, 0, z-1, 12, 7, 3, OAK)
    for i in range(4):
        m.box(-59+i*3, 7, -17, 3, 2, 35, EDGE if i%2 else TEAK)
        m.box(-60, 9+i*3, -17, 2, 2, 35, OAK if i%2 else TEAK)
    for z in range(-29, 33, 6):
        for x in (-60, -32):
            m.ellipsoid(x, 57, z, rng.randint(5, 8), rng.randint(3, 5), 6, rng.choice(LEAVES[1:4]))
            m.box(x-2, 60, z-3, 6, 2, 5, rng.choice(LEAVES[3:]))
            for k in range(2):
                xx = x + (-4 if x<-40 else 4) + k*2
                h = rng.randint(9, 20)
                for i in range(h):
                    w = 2 if i<=h*.35 else 1 if i<h*.78 else 0
                    m.box(xx-w, 57-i, z-w, w*2+1, 1, w*2+1, BLOOMS[min(5, 3+int(i*3/h))])
                m.cell(xx, 57-h, z, "#ffe1ea")
    for z in (-29, 31):
        for x in range(-56, -27, 4):
            m.box(x-2, 56, z-2, 6, 4, 6, rng.choice(LEAVES[1:4]))
            ivy(m, x, 55, z+2, rng.randint(7, 15), rng, True)
    return m


def rail():
    """One metre. Shallow openwork so the river is still visible behind it."""
    m = Model()
    for x in (-18, 18):
        m.box(x-2, 0, -2, 5, 16, 5, JOIST)
        m.box(x-1, 1, 2, 3, 14, 1, TEAK)
        m.box(x-2, 13, -2, 5, 2, 5, BRASS)
        m.box(x-1, 16, -1, 3, 2, 3, HONEY)
    m.box(-16, 10, -1, 33, 2, 3, TEAK)
    m.box(-16, 12, -1, 33, 1, 3, EDGE)
    for i in (-1, 1):
        m.line((i*16, 3, 0), (0, 11, 0), OAK, 2)
        m.line((i*15, 10, 0), (0, 3, 0), OAK, 2)
    return m


def mooring():
    m = Model()
    m.box(-4, -6, -4, 9, 23, 9, JOIST)
    m.box(-3, 0, 4, 6, 16, 1, OAK)
    for y in (4, 6, 8):
        m.box(-5, y, -5, 11, 1, 11, EDGE)
    m.box(-5, 14, -5, 11, 2, 11, BRASS)
    lantern(m, 0, 20, 0)
    m.box(-2, 25, -2, 5, 1, 5, BRASS)
    for j in range(3):
        for i in range(30):
            m.box(round((6-j)*cos(i*pi/15))+10, j, round((6-j)*sin(i*pi/15))+2,
                  2, 1, 2, HONEY if j%2 else TEAK)
    return m


def maple(palette, seed, fruit=False):
    """Branch crotches, denser stepped tufts toward the sun, asymmetric silhouette."""
    rng = Random(seed)
    m = Model(.055 if fruit else .065)
    for i in range(5):
        a = i*2*pi/5
        m.line((0, 5, 0), (round(4*cos(a)), 0, round(4*sin(a))), JOIST, 2)
    m.line((0, 1, 0), (-1, 10, 0), JOIST, 4)
    m.line((1, 1, 1), (0, 12, 1), OAK, 2)
    m.line((-1, 9, 0), (2, 22, 0), OAK, 3)
    clusters = []
    for i in range(7):
        a = i*pi*2/7
        x, z = round(9*cos(a)), round(9*sin(a))
        y = rng.randint(14, 19)
        m.line((-1, 8+i%4, 0), (x, y-3, z), JOIST, 2)
        m.line((x, y-3, z), (x, y+3, z), OAK, 2)
        clusters.append((x, y+1, z, rng.randint(4, 6)))
    clusters.extend([(-4, 23, 1, 7), (3, 23, -2, 7), (3, 25, 4, 5), (0, 28, 0, 5)])
    for x, y, z, r in clusters:
        offset = rng.randrange(2)
        for j, w in enumerate([r-2, r, r, r-1, r-2]):
            yy = y+j*2-4
            c = palette[min(5, j+offset)]
            m.box(x-w, yy, z-w+2, 2*w+1, 2, max(1, 2*w-3), c)
            m.box(x-w+2, yy, z-w, max(1, 2*w-3), 2, 2*w+1, c)
        for _ in range(6):
            a = rng.random()*2*pi
            xx, zz = x+round(r*cos(a)), z+round(r*sin(a))
            yy = y+rng.randrange(-2, 4)
            m.box(xx-1, yy, zz-1, 3, 2, 3, palette[rng.randrange(2, 5)])
            if fruit:
                m.box(xx-1, yy-2, zz-1, 2, 2, 2, TERRA[3])
                m.cell(xx, yy-1, zz, "#ff8350")
            else:
                m.cell(xx-1, yy+2, zz+1, palette[-1])
    return m


def outcrop(seed):
    """Layered slate with chamfered beds, fractured quartz and drifts of moss."""
    rng = Random(seed)
    m = Model(.068)
    # Wide pieces slide apart at different heights. Keep the centre closed so
    # there is no pinhole through to the void at the edge of the walkable map.
    beds = [(-7, -3, 8, 8), (6, -4, 8, 8), (-5, 5, 8, 6), (9, 4, 6, 6)]
    peak = 17 if seed == 676 else 14
    for j, (x, z, w, d) in enumerate(beds):
        top = peak + rng.randint(-3, 6)
        for y in range(-3, top, 5):
            h = min(5, top-y)
            a = x + rng.choice([-1, 0, 1])
            b = z + rng.randint(-1, 1)
            r = w + rng.choice([-1, 0, 0])
            t = d + rng.choice([-1, 0, 1])
            color = ROCK[min(4, max(0, (y+3)//6) + rng.randint(0, 1))]
            for side in range(3):
                cut = (2, 1, 0)[side]
                m.box(a-r+cut, y, b-t+side, (r-cut)*2, h, (t-side)*2, color)
            # One wet cleft at the bottom of each bed. Offset ledges avoid
            # a repeated tiled silhouette when the strata meet at a corner.
            if h > 2:
                m.box(a-r+1, y, b-t+1, r*2-2, 1, t*2-2, ROCK[1])
            if (j+y) % 3 == 0:
                m.box(a-r+1, y+1, b-t+2, 3, 1, 4, ROCK[5])
                m.box(a+r-1, y+1, b-2, 1, 1, 5, ROCK[5])
                m.box(a-r+3, y+1, b+t-1, 5, 1, 1, ROCK[4])
        # Small overhanging pools of vegetation, interleaved with exposed rock.
        for k in range(4):
            u = a + rng.randint(-r+2, r-3)
            v = b + rng.randint(-t+2, t-3)
            height = rng.choice([1, 1, 2])
            m.box(u-2, top-1, v-3, 6, height, 6, FERN[1])
            m.box(u-3, top+height-1, v-2, 7, 1, 4, FERN[2+k%2])
            m.box(u-1, top+height, v-2, 3, 1, 3, FERN[3+k%2])
        for side in (-1, 1):
            u = a+r-1 if side > 0 else a-r
            m.box(u, top-4, b-1, 1, 4, 3, FERN[1])
            m.box(u, top-2, b-2, 1, 2, 2, FERN[3])
            m.box(u, top, b-2, 1, 2, 1, FERN[4])
        if j in (1, 3):
            for dx in (-2, 1, 3):
                m.box(a+dx, top-1, b+1, 1, 5, 1, FERN[2])
                m.box(a+dx, top+4, b+1, 1, 1, 1, "#ffe196" if seed == 676 else "#ff9482")
    return m


def lilies():
    m = Model(.022)
    rng = Random(801)
    for x, z, r in ((-11, -1, 4), (-5, -5, 5), (0, 2, 6), (9, 1, 4), (4, -6, 3)):
        for i in range(-r, r+1):
            d = round((r*r-i*i)**.5)
            m.box(x+i, 0, z-d, 1, 1, 2*d+1, FERN[2+(i>=0)+rng.randrange(2)])
            if 0 < i < 3:
                m.box(x+i, 0, z+1, 1, 1, d, None)
        if r==4:
            continue
        for i in range(6):
            xx, zz = round(2*cos(i*pi/3)), round(2*sin(i*pi/3))
            m.box(x+xx, 1, z+zz, 2, 2, 2, BLOOMS[2] if r>4 else "#e2cbbb")
            m.cell(x+xx, 3, z+zz, "#ffede8")
        m.box(x, 2, z, 2, 2, 2, "#ffcb4e")
    return m


def reed():
    m = Model(.032)
    rng = Random(231)
    for j in range(13):
        x, z = rng.randrange(-5, 6), rng.randrange(-3, 4)
        h = rng.randrange(7, 15)
        m.line((x, -3, z), (x+(1 if x>0 else -1), h//2, z+1), FERN[3 if j%2 else 2])
        m.line((x+1, h//2, z+1), (x+(3 if x>0 else -3), h-2, z+1), FERN[4])
        if j%4==0:
            m.box(x, -2, z, 1, h+2, 1, FERN[4])
            m.box(x, h, z, 1, 4, 1, OAK)
            m.cell(x, h+4, z, HONEY)
    return m


def pots():
    m = Model()
    rng = Random(981)
    for x, z, size in ((-8, -1, 5), (3, -4, 6), (7, 5, 4)):
        for y in range(2*size):
            w = min(size, round(.65*size+y*.45))
            m.box(x-w, y, z-w+1, 2*w, 1, 2*w-2, TERRA[4])
            m.box(x-w+1, y, z-w, 2*w-2, 1, 2*w, TERRA[2 if y==size else 4])
        m.box(x-size, 2*size-2, z-size, 2*size, 2, 2*size, TERRA[6])
        m.box(x-size+1, 2*size-1, z-size+1, 2*size-2, 1, 2*size-2, INK)
        for i in range(7):
            dx, dz = rng.randint(-4, 4), rng.randint(-4, 4)
            h = rng.randint(1, 4)
            m.box(x+dx-1, 2*size, z+dz-1, 3, h, 3, rng.choice(LEAVES[1:4]))
            m.box(x+dx-1, 2*size+h, z+dz-1, 3, 2, 3, rng.choice(BLOOMS[2:]))
            m.cell(x+dx, 2*size+h+2, z+dz, "#fff3ad")
    return m


def wildflowers(sun=False):
    m = Model(.03125)
    rng = Random(389 if sun else 78)
    for i in range(4):
        x, z = rng.randrange(-10, 11), rng.randrange(-6, 6)
        y = rng.randrange(5, 10)
        m.box(x, -1, z, 1, y+1, 1, FERN[2])
        m.box(x-2, 2, z, 4, 1, 1, FERN[3])
        m.box(x-1, 4, z, 2, 1, 1, FERN[4])
        m.box(x-1, y, z, 3, 2, 2, "#ffc043" if sun else rng.choice(BLOOMS))
        m.cell(x, y+2, z+1, "#fff1bd")
    return m


def models():
    yield "lookout", boardwalk()
    yield "spring", spring()
    yield "wisteria", wisteria()
    yield "rail", rail()
    yield "mooring", mooring()
    yield "apricot", maple(PETALS, 478)
    yield "apple", maple(CITRUS, 79, True)
    yield "goldleaf", maple(GOLDEN, 87)
    yield "crag", outcrop(676)
    yield "ledge", outcrop(252)
    yield "waterlily", lilies()
    yield "rushes", reed()
    yield "pots", pots()
    yield "meadow", wildflowers()
    yield "buttercup", wildflowers(True)


def spring():
    """A break in the rock with a narrow upper feeder above the two falls.
    Mouth at local Z .60 m and Y 1.92 m. Lower ledge leaves room for the pool."""
    m = Model(.04)
    rng = Random(7852)
    for x, z, w, d, height in [
            (0, -2, 14, 16, 48), (-17, -3, 7, 13, 52), (17, -4, 8, 13, 45),
            (-19, 10, 8, 6, 37), (16, 9, 6, 6, 31), (-14, 15, 4, 4, 19),
            (21, 15, 5, 4, 18), (11, 16, 5, 3, 11)]:
        for y in range(0, height, 6):
            h = min(6, height-y)
            xx = x + rng.randrange(-1, 2)
            zz = z + rng.randrange(-1, 2)
            shade = ROCK[min(4, rng.randint(0, 2)+y//16)]
            m.box(xx-w, y-4, zz-d+1, 2*w, h, 2*d-2, shade)
            m.box(xx-w+2, y-4, zz-d, 2*w-4, h, 2*d, shade)
            m.box(xx-w+3, y-4, zz+d, w, 1, 1, ROCK[y//12])
        m.box(x-w, height-4, z-d, 2*w, 3, 2*d, FERN[2])
        m.box(x-w+1, height-1, z-d+1, 2*w-1, 1, 2*d-2, FERN[4])
        for j in range(4):
            dx = rng.randint(-w+1, w-1)
            if abs(x+dx)<10:
                continue
            ivy(m, x+dx, height, z+d, rng.randint(5, 13), rng, j==3)
            m.box(x+dx-2, height, z+d-3, 3, 2, 3, FERN[3+j%2])
            m.box(x+dx, height+1, z+d-3, 2, 2, 2, "#ffc94b" if j%2 else BLOOMS[2])
    m.box(-10, 43, -18, 20, 5, 33, "#226573")
    m.box(-10, 47, -17, 20, 1, 32, "#32918b")
    for x in (-9,-8,-4,0,4,5,8):
        m.box(x, 47, 3, 1, 1, 12, "#76c3b5")
    for x in (-14,14):
        for j in range(4):
            m.box(x-3+j,48+j*2,-6+j,7-j*2,2,7-j*2,ROCK[2+j])
    m.socket("spring", 0, 48, 15)
    return m
