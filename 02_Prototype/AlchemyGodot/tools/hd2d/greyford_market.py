"""Street masonry, linen stalls and copper roof ornaments for the playable village."""
from math import cos, pi, sin
from random import Random

from voxel import Model
from village_arch import (
    AMBER, BLOOMS, BRASS, COPPER, DARK_STONE, EDGE, GLASS, GLINT, GOLD, HONEY, INK,
    IRON, JOIST, LEAVES, LIGHT, LIME, OAK, PLASTER, RED, SLATE, SMOKE, STONE, TEAK, TERRA,
    VIOLET, bottle, footing, herbs, ivy, lantern, planter_box, window,
)
from greyford_yard import BLUE, CRIMSON, LINEN, roundel

VERDIGRIS = ("#223745", "#22505c", "#2c6672", "#348091", "#419c9c", "#77b59a")
PATINA = ("#414561+", "#775134+", "#aa652c+", "#c88533+", "#f5b84a+", "#ffe48b+")


def onion(m, x, y, z, radii, palette, rng):
    """Eight facets, standing seams. Flatten two successive sides of each circle."""
    for j, r in enumerate(radii):
        v = y+j
        for i in range(-r, r+1):
            d = min(r, r+round(.46*r)-abs(i))
            m.box(x+i, v, z-d, 1, 1, 2*d+1,
                  palette[min(len(palette)-1, 2+int(abs(i)<r*.4)+int(j%5>2))])
            if i in (-r, r, 0) or abs(i) == round(.46*r):
                m.cell(x+i, v, z+d, palette[-1])
                m.cell(x+i, v, z-d, palette[1])
            elif j%4 == 0:
                m.cell(x+i, v, z+d, rng.choice(palette[1:3]))
                m.cell(x+i, v, z-d, palette[1])


def bell_tower():
    """Watch bell visible above the granary. The louvres are open to the sky."""
    rng = Random(179)
    m = Model(.03125)
    footing(m, 18, 17, 0, 16, rng)
    m.box(-15, 16, -15, 30, 37, 30, PLASTER[1])
    for i in (-1, 1):
        for j in (-1, 1):
            x, z = i*14, j*14
            m.box(x-2, 5, z-2, 4, 83, 4, JOIST)
            m.box(x-1, 7, z-1, 2, 82, 3, TEAK)
            for y in (19, 46, 63, 85):
                m.box(x-3, y, z-3, 6, 2, 6, COPPER)
                m.cell(x, y+1, z+3, GLINT)
            m.line((x, 39, z), (19*i, 48, 19*j), OAK, 3)
            m.line((x, 76, z), (7*i, 85, z), TEAK, 2)
            m.line((x, 76, z), (x, 85, 7*j), TEAK, 2)
        m.box(-17, 31, i*15-1, 34, 2, 2, OAK)
        m.line((11, 18, i*15), (-11, 42, i*15), OAK, 2)
        m.line((-11, 18, i*15), (11, 42, i*15), OAK, 2)
        window(m, 15*i, 23, 0, side=i, r=4, h=12)
    for h, r, color in ((15, 18, STONE[4]), (17, 17, JOIST), (43, 16, JOIST),
                        (46, 19, OAK), (48, 21, JOIST), (50, 21, EDGE),
                        (52, 18, VERDIGRIS[2]), (54, 17, VERDIGRIS[3]),
                        (56, 16, VERDIGRIS[4]), (58, 15, JOIST), (60, 16, OAK),
                        (62, 17, EDGE), (85, 17, OAK), (87, 19, JOIST), (89, 21, BRASS)):
        m.box(-r, h, -r, r*2, 2, r*2, color)
    for i in (-1,1):
        m.box(14*i-1, 63, -14, 3, 4, 28, JOIST)
        m.box(-14, 63, 14*i-1, 28, 4, 3, JOIST)
        for x in (-9, -6, 6, 9):
            m.box(x, 63, i*14, 2, 6, 2, TEAK)
    # The bell hangs from a cross brace. A gap in the floor silhouette lets the clapper show.
    m.box(-16, 83, -1, 32, 4, 3, JOIST)
    m.box(-1, 80, -1, 3, 5, 3, IRON)
    onion(m, 0, 69, 0, [8, 8, 6, 5, 5, 5, 5, 5, 5, 4, 4, 3], PATINA, rng)
    m.ellipsoid(0, 67, 0, 2, 3, 2, GLINT)
    # A copper-rimmed blue sundial, with brass indices at the cardinal points.
    for depth, (radius, color) in enumerate(((11, JOIST), (10, BRASS), (9, INK),
                                             (8, VERDIGRIS[1]), (7, "#2b425c"))):
        roundel(m, 0, 32, 16+depth, radius, color, 2)
    for i in range(12):
        a = i*pi/6
        m.box(round(7*sin(a)), 32+round(7*cos(a)), 22, 1+i%3//2, 1, 1, GOLD)
    m.line((0, 32, 22), (-4, 36, 22), LINEN, 2)
    m.line((0, 32, 23), (4, 34, 23), LINEN, 2)
    m.box(-1, 31, 24, 3, 3, 1, GLINT)
    for h, r in enumerate((23, 23, 22, 20, 18, 16, 15, 14, 13, 12, 11, 10,
                           10, 9, 9, 8, 8, 7, 7, 6, 6, 5, 5, 4, 4, 3)):
        y = 91+h
        m.box(-r, y, -r, 2*r, 1, 2*r, VERDIGRIS[1] if h%4==0 else VERDIGRIS[2+h%4])
        for i in (-r, r-1):
            for j in (-r, r-1):
                m.box(i, y, j, 2, 2, 2, BRASS if h<3 else VERDIGRIS[4])
    m.box(-1, 116, -1, 3, 11, 3, BRASS)
    m.ellipsoid(0, 118, 0, 3, 3, 3, GLINT)
    m.ellipsoid(0, 128, 0, 1, 2, 1, GLINT)
    m.box(-9, 123, 0, 20, 1, 1, BRASS)
    for j in (-1, 1):
        m.line((9, 123, 0), (6, 123+j*3, 0), GLINT)
        m.line((-5, 123, 0), (-10, 123+j*3, 0), GLINT, 2)
    planter_box(m, -13, 14, 16, 26, rng, BLOOMS[:3])
    for x in (-15, 15):
        lantern(m, x, 39, 20)
        m.box(x-1, 46, 15, 3, 2, 7, OAK)
        ivy(m, x, 61, 18, rng.randint(11, 17), rng, True)
    return m


def stall(herbal):
    """Bunched canvas, uneven scalloped valance, hook, bottles or fruit in tilted trays."""
    rng = Random(106 if herbal else 623)
    colors = VERDIGRIS if herbal else CRIMSON
    m = Model()
    for x in (-24, 24):
        for z in (-11, 11):
            m.box(x-1, 0, z-1, 3, 49 if z<0 else 39, 3, JOIST)
            m.box(x, 2, z+1, 1, 36, 1, TEAK)
            m.box(x-2, 1, z-2, 5, 4, 5, STONE[2])
            m.box(x-2, 32, z-2, 5, 2, 5, BRASS)
        m.line((x, 25, -11), (x, 39, 5), TEAK, 2)
        m.line((x, 48, -11), (x, 36, 14), JOIST, 2)
    for y in (5, 14, 26, 42):
        m.box(-24, y, -12, 49, 3, 3, OAK)
    m.box(-25, 34, 12, 51, 3, 3, TEAK)
    m.box(-24, 1, 0, 49, 13, 12, JOIST)
    for k in range(8):
        m.box(-23+k*6, 2, 12, 5, 11, 1, TEAK if k%3 else OAK)
    m.box(-26, 13, -1, 53, 2, 16, TEAK)
    m.box(-26, 14, 14, 53, 1, 1, HONEY)
    m.box(-24, 2, 13, 49, 2, 1, OAK)
    for i in range(-31, 32):
        stripe = (i+31)//7%2 == 0
        palette = colors if stripe else ("#9a6051", "#bc7958", "#ddae7d", "#f3cf9f", "#ffe3ad")
        fold = (i+31)%7
        for z in range(-15, 18):
            y = 38+round(11*((17-z)/32)**1.85)+int(fold in (2, 3, 4))
            m.box(i, y, z, 1, 2, 1, palette[2 if fold==0 else 4 if fold==3 else 3])
        h = 3+round(2.4*sin(fold*pi/6))
        m.box(i, 39-h, 17, 1, h+1, 1, palette[2 if fold!=0 else 1])
        m.cell(i, 38-h, 17, HONEY)
    for x in (-24, 24):
        m.box(x-2, 49, -13, 5, 2, 5, BRASS)
        m.cell(x, 51, -11, GLINT)
    if herbal:
        herbs(m, -16, 33, -5, 6, 6, rng)
        m.box(-20, 22, -12, 41, 2, 6, TEAK)
        for i in range(7):
            bottle(m, -18+6*i, 24, -8, (GLASS, VIOLET, LIME)[i%3], 1)
    else:
        for i in range(5):
            x = -18+i*9
            m.box(x, 25, -8, 1, 14, 1, HONEY)
            for j in range(3):
                m.ellipsoid(x+(-1)**j, 25+j*3, -7, 2, 2, 2, TERRA[3+i%3])
            m.box(x, 32, -7, 3, 2, 2, LEAVES[2])
    for k, x in enumerate((-15, 0, 15)):
        m.box(x-7, 15, 2, 15, 4, 12, JOIST)
        m.box(x-7, 18, 1, 15, 1, 13, EDGE)
        m.box(x-6, 18, 2, 13, 1, 10, SMOKE)
        if herbal and k==0:
            for j, color in enumerate((GLASS, VIOLET, RED)):
                bottle(m, x-4+j*4, 19, 7, color, 2 if j==1 else 1)
        else:
            shades = ((BLOOMS[3:], BLOOMS[:3], LEAVES[2:]) if herbal else
                      (CRIMSON[1:4], ("#e89a31", "#ffc345", "#ffe17b"), LEAVES[2:]))
            for i in range(3):
                for j in range(2):
                    m.ellipsoid(x-4+i*4, 20, 4+j*5, 2, 2, 2, rng.choice(shades[k]))
                    m.cell(x-4+i*4, 22, 4+j*5, LEAVES[1])
            m.ellipsoid(x, 22, 6, 3, 2, 2, shades[k][-1])
    m.box(-32, 36, 13, 10, 2, 2, JOIST)
    lantern(m, -30, 29, 13)
    return m


def festival():
    """A 2.8 metre span. Centre pennants hang above the actor's head."""
    m = Model()
    for x in (-56, 56):
        m.box(x-3, 0, -3, 7, 7, 7, STONE[1])
        m.box(x-2, 7, -2, 5, 3, 5, BRASS)
        m.box(x-1, 8, -1, 3, 58, 3, OAK)
        m.box(x, 11, 1, 1, 50, 1, EDGE)
        m.box(x-2, 58, -2, 5, 4, 5, COPPER)
        m.ellipsoid(x, 65, 0, 2, 3, 2, GLINT)
    for i in range(-56, 57):
        y = 53+round((i/56)**2*10)
        m.cell(i, y, 0, JOIST)
        m.cell(i, y+1, 0, HONEY)
    for i in range(-4, 5):
        x = 12*i
        y = 53+round((x/56)**2*10)
        if i%3==0:
            lantern(m, x, y-7, 0)
        else:
            palette = CRIMSON if i%3==1 else BLUE
            for j in range(10):
                half = 4-j//2
                m.box(x-half, y-j, 0, half*2+1, 1, 1, palette[2 if j<8 else 3])
                if j in (2, 3, 4):
                    m.box(x-1+abs(j-3), y-j, 1, 3-2*abs(j-3), 1, 1, LINEN)
    return m


def alembic(m):
    """A moon-glass condenser on the apothecary ridge. Retain the real chimney socket."""
    rng = Random(646)
    x, z = 19, -19
    m.box(x-8, 56, z-8, 17, 17, 17, JOIST)
    m.box(x-9, 70, z-9, 19, 3, 19, COPPER)
    m.box(x-8, 73, z-8, 17, 1, 17, GLINT)
    for i in (-1, 1):
        m.box(x+6*i-1, 73, z-6, 3, 11, 13, PATINA[2])
        m.box(x+6*i-1, 78, z+6, 3, 2, 2, GLINT)
    m.box(x-5, 74, z-6, 11, 10, 13, VERDIGRIS[2])
    for i in (-4, 0, 4):
        m.box(x+i-1, 75, z+6, 3, 8, 1, AMBER)
        m.box(x+i, 77, z+6, 1, 5, 1, LIGHT)
    onion(m, x, 84, z, [11, 11, 9, 9, 8, 8, 6, 5, 4, 4, 3, 3], PATINA, rng)
    # Crooked copper neck with beaded flare. Its curled silhouette reads at street scale.
    m.box(x-1, 95, z-1, 3, 2, 3, BRASS)
    m.line((x, 96, z), (x+6, 100, z), BRASS, 3)
    m.line((x+6, 100, z), (x+13, 98, z), BRASS, 3)
    m.line((x+13, 98, z), (x+19, 90, z), COPPER, 3)
    m.box(x+17, 89, z-2, 5, 3, 5, GLINT)
    m.box(x+18, 81, z-1, 3, 8, 3, IRON)
    m.ellipsoid(x+19, 80, z, 4, 5, 4, "#31948d")
    m.ellipsoid(x+19, 79, z+1, 3, 3, 3, "#62d5ba!")
    m.cell(x+18, 81, z+4, "#f1fff4!")
    m.box(x+17, 74, z-2, 5, 2, 5, BRASS)
    m.line((x+19, 74, z), (x+19, 55, z), COPPER, 2)
    m.line((x+19, 55, z), (x+12, 47, z), BRASS, 2)
    for i in range(6):
        m.box(-30+i*6, 70, -20, 3, 3, 4, TERRA[3+i%3])
    # Brass star in the gable, clear of existing sign and door lettering.
    for j in (-1, 1):
        m.line((6, 64, 10), (6+4*j, 59, 10), BRASS)
        m.line((6+4*j, 59, 10), (6, 55, 10), BRASS)
    m.box(5, 58, 11, 3, 3, 1, GOLD)


def well_finish(m):
    for side in (-1, 1):
        m.box(side*12-1, 29, 0, 3, 2, 12, TEAK)
        lantern(m, side*12, 22, 10)
        m.box(side*13-1, 34, -2, 3, 6, 4, COPPER)
        m.ellipsoid(side*13, 40, 0, 2, 2, 2, BRASS)
    # Exterior lanterns on this open canopy have no interior window bounce.
    m.sockets.pop("sconce", None)
    m.box(-13, 37, -1, 27, 1, 2, BRASS)
    m.box(-3, 12, 1, 7, 6, 6, OAK)
    for y in (12, 16):
        m.box(-3, y, 1, 7, 1, 6, COPPER)
    m.box(-2, 17, 2, 5, 1, 4, INK)
    for i in (-1, 1):
        m.line((i*3, 17, 4), (0, 20, 3), IRON)


def gate_finish(m):
    rng = Random(206)
    for sign in (-1, 1):
        for j in range(15):
            high = 62+round(j*.6)
            m.box(sign*(4+j), high-4, -2, 1, 4, 5, VERDIGRIS[1])
            m.box(sign*(4+j), high, -2, 1, 1, 5, BRASS)
            if j%3==0:
                m.box(sign*(4+j), high-5, 3, 1, 3, 1, VERDIGRIS[-1])
        x = sign*20
        m.box(x-1, 61, -1, 3, 10, 3, IRON)
        m.ellipsoid(x, 71, 0, 2, 4, 2, "#82e5d3!")
        ivy(m, sign*34, 42, 6, 14, rng)
    for i in range(-7, 8):
        for j in range(-7, 8):
            r = abs(i)+abs(j)
            if r <= 7:
                m.box(i, 65+j, -3, 1, 1, 7, BRASS if r>=6 else VERDIGRIS[0])
            if r <= 3:
                m.box(i, 65+j, 4, 1, 1, 1, "#85dada!" if r>=2 else "#e3fff7!")


def models():
    yield "bell_tower", bell_tower()
    yield "fruit_awning", stall(False)
    yield "herb_awning", stall(True)
    yield "garland", festival()
    yield "yard_sign", waymark(True)
    yield "falls_sign", waymark(False)
    yield "fruit_cart", fruit_cart()
    yield "terrace_pier", terrace_pier()


def waymark(yard):
    """Carved relief at eye level, sharing the timber and its occlusion grid."""
    m = Model(.02)
    c = CRIMSON if yard else VERDIGRIS
    m.box(-6, 0, -5, 13, 5, 11, STONE[1])
    m.box(-5, 4, -4, 11, 2, 9, STONE[3])
    m.box(-2, 2, -2, 5, 42, 5, JOIST)
    m.box(-1, 6, 2, 3, 32, 1, TEAK)
    for y in (9, 20, 43):
        m.box(-3, y, -3, 7, 2, 7, BRASS)
        m.cell(0, y+1, 4, GLINT)
    m.box(-15, 23, -2, 31, 16, 5, JOIST)
    m.box(-15, 24, 2, 31, 14, 1, EDGE)
    m.box(-14, 25, 3, 29, 12, 1, "#56333a")
    for i in (-1, 1):
        x = i*14
        for y in (25, 35):
            m.box(x-1, y, 3, 2, 2, 1, GLINT)
        m.line((x, 39, 0), (0, 45, 0), c[2], 4)
        m.line((x, 41, 2), (0, 47, 2), c[4], 2)
    m.box(-2, 44, -1, 5, 5, 5, BRASS)
    m.box(-1, 48, 0, 3, 3, 3, GLINT)
    if yard:
        # Crossed arrows on the ridge. Concentric raised rings project
        # from the tablet, with a diagonal training bolt lodged in the gold.
        for side in (-1, 1):
            m.line((-side*5, 39, 4), (side*5, 49, 4), LINEN, 2)
            m.box(side*5-1, 48, 4, 3, 3, 2, CRIMSON[2])
            m.line((side*8, 30, 4), (side*12, 30, 4), BRASS, 2)
        for j, (r, color) in enumerate(((7, COPPER), (6, LINEN), (5, CRIMSON[1]),
                                        (3, LINEN), (2, CRIMSON[2]), (1, GLINT))):
            roundel(m, 0, 31, 4+j, r, color)
        m.line((0, 31, 10), (9, 39, 13), HONEY, 2)
        m.box(7, 38, 12, 5, 2, 2, BLUE[3])
        m.box(9, 36, 12, 2, 5, 2, BLUE[4])
    else:
        for i in (-1, 1):
            m.line((i*4, 42, 4), (0, 48, 4), BRASS, 2)
            m.line((i*4, 42, 4), (0, 39, 4), BRASS, 2)
        m.ellipsoid(0,43,5,2,3,1,"#69dec9!")
        # A pair of ridges with a continuous pair of cut wave crests.
        m.box(-13, 25, 3, 26, 12, 1, VERDIGRIS[0])
        for x, top in [(-5, 37), (5, 35)]:
            for r in range(7):
                m.box(x-r, top-r, 4, 2*r+1, 2, 2, LINEN if r < 2 else VERDIGRIS[3])
        for x in range(-12, 13):
            y = round(sin((x+3)*.7))
            m.box(x, 29+y, 4, 1, 2, 3, VERDIGRIS[5])
            m.box(x, 26+y, 4, 1, 1, 2, GLASS[1])
    m.socket("carved_relief", .5, 31, 6)
    return m


def fruit_cart():
    """Planks on two spoked wheels. A full and a half-full crate of orchard fruit."""
    m = Model()
    rng = Random(226)
    m.box(-14, 8, -8, 28, 2, 16, JOIST)
    m.box(-15, 10, -9, 30, 2, 18, EDGE)
    for i in (-1,1):
        m.box(-17, 6, i*10, 49, 2, 2, OAK)
        m.box(29, 6, i*10, 5, 2, 2, HONEY)
        m.box(14, 0, i*7, 2, 9, 2, JOIST)
        z = 12*i
        for j in range(48):
            a = j*pi/24
            m.box(-6+round(7*cos(a)), 7+round(7*sin(a)), z-1, 2, 2, 2, TEAK)
            m.cell(-6+round(8*cos(a)), 8+round(8*sin(a)), z, IRON)
            if j%6 == 0:
                m.line((-6, 8, z), (-6+round(7*cos(a)), 8+round(7*sin(a)), z), OAK)
        m.box(-7, 7, z-1, 3, 3, 4, BRASS)
        m.cell(-6, 8, z+3*i, GLINT)
    for x in (-7, 7):
        m.box(x-7, 12, -7, 14, 6, 14, OAK)
        for y in (12, 16):
            m.box(x-6, y, -8, 12, 2, 16, TEAK)
        m.box(x-6, 17, -6, 12, 1, 12, INK)
        for i in range(3):
            for j in range(3):
                color = CRIMSON[2] if x<0 else "#e79a20"
                y = 18+rng.randrange(-1,2)
                m.ellipsoid(x-4+i*4, y, -4+j*4, 2, 2, 2, color)
                m.cell(x-4+i*4, y+2, -4+j*4, LEAVES[2])
        if x < 0:
            m.box(x-1, 20, -1, 3, 3, 3, CRIMSON[3])
    return m


def terrace_pier():
    """A dressed sandstone return on the pharmacy stairs with recessed joints."""
    m = Model()
    rng = Random(202)
    for y in range(0, 33, 4):
        m.box(-5, y, -5, 10, 4, 10, DARK_STONE)
        m.box(-5, y, -5, 10, 3, 11, rng.choice(STONE[1:4]))
        m.box(-6, y, -5, 12, 3, 10, rng.choice(STONE[1:4]))
    m.box(-7, 32, -7, 14, 2, 14, COPPER)
    m.box(-7, 34, -7, 14, 2, 14, STONE[4])
    m.box(-6, 36, -6, 12, 2, 12, STONE[3])
    m.box(-4, 38, -4, 8, 1, 8, TEAK)
    lantern(m, 0, 42, 0)
    m.box(-2, 46, -2, 5, 2, 5, BRASS)
    for i in (-1, 1):
        ivy(m, i*5, 35, 6, 19 if i==-1 else 9, rng, True)
    return m
