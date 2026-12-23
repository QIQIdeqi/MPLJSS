"""Greyford drill yard. No baked shadows on the targets, they can rock on impact."""
from math import cos, pi, sin
from random import Random

from voxel import Model
from village_arch import (
    BRASS, COPPER, EDGE, GLINT, HONEY, INK, IRON, JOIST, OAK, PLASTER,
    SLATE, STONE, STRAW, TEAK, TERRA, lantern,
)

CRIMSON = ("#712b40", "#aa3341", "#dd4838", "#f9713e", "#ff9259")
BLUE = ("#223055", "#25486b", "#286886", "#348ca1", "#6abaac")
LINEN = "#ffe4a4"


def roundel(m, x, y, z, r, color, thickness=1):
    for j in range(-r, r+1):
        half = round((r*r-j*j)**.5)
        m.box(x-half, y+j, z, 2*half+1, 1, thickness, color)


def target(captain=False):
    """Straw hat, stitched eyes, scarf, belted hay-stuffed jacket and five target rings."""
    m = Model(.02)
    rng = Random(163 if captain else 605)
    palette = CRIMSON if captain else BLUE
    m.box(-2, 1, -2, 5, 44, 4, JOIST)
    for side in (-1, 1):
        for axis in (-1, 1):
            m.line((0, 9, 0), (side*8, 1, axis*6), OAK, 3)
            m.box(side*8-2, 0, axis*6-2, 5, 2, 5, IRON)
        m.line((side, 30, -2), (side*18, 28, -2), OAK, 3)
        for i in range(11):
            m.line((side*13, 29, 0), (side*rng.randint(17, 21), rng.randint(25, 32),
                    rng.randint(-3, 2)), rng.choice(STRAW[2:]), 2)
        for i in range(7, 14):
            width = 5 if i < 11 else 4
            m.box(i*side, 28-width, -width, 1, 2*width+1, 2*width, palette[2 if i != 12 else 0])
        m.box(13*side, 24, -5, 1, 9, 10, HONEY)
        m.box(9*side, 29, 4, 1, 3, 1, palette[4])
    for i in range(-8, 9):
        for j in range(-5, 6, 2):
            h = rng.randint(9, 14)
            m.line((i, h, j), (round(i*.75), 18, j), rng.choice(STRAW[1:]), 2)
    m.box(-7, 16, -6, 15, 16, 13, palette[1])
    m.box(-7, 15, -7, 15, 3, 14, JOIST)
    m.box(-5, 30, -5, 11, 7, 11, STRAW[2])
    m.box(-6, 35, -5, 13, 11, 11, STRAW[4])
    m.box(-5, 36, 5, 11, 9, 2, "#fed891")
    for s in (-1, 1):
        m.box(s*3-1, 40, 7, 2, 3, 1, INK)
        m.box(s*5-1, 38, 7, 2, 1, 1, TERRA[5])
        m.cell(s*2, 38, 7, JOIST)
    m.box(-1, 37, 7, 3, 1, 1, JOIST)
    m.box(0, 39, 7, 1, 2, 2, TERRA[3])
    m.box(-7, 33, -6, 15, 3, 13, palette[3])
    m.line((6, 34, 2), (14, 37, -2), palette[2], 3)
    m.line((14, 37, -2), (19, 35, 0), palette[3], 2)
    m.line((6, 34, 1), (12, 34, -3), palette[1], 2)
    m.ellipsoid(0, 45, 0, 11, 1.6, 10, STRAW[2])
    m.ellipsoid(0, 46, 0, 10, 1.3, 10, STRAW[5])
    for i, r in enumerate([7, 7, 7, 6, 5, 5, 4, 3, 2]):
        m.ellipsoid(0, 47+i, 0, r, .7, r, palette[2] if i<2 else STRAW[min(6, 2+i//2)])
    for i in range(8):
        x, z = round(10*cos(i*pi/4)), round(10*sin(i*pi/4))
        m.cell(x, 45, z, STRAW[6])
    if captain:
        m.line((-5, 48, 1), (-10, 54, 1), CRIMSON[2], 2)
        m.line((-7, 50, 1), (-12, 55, 1), CRIMSON[4], 2)
        m.cell(-5, 48, 6, GLINT)
    for j, (r, color) in enumerate(((10, JOIST), (9, COPPER), (8, LINEN),
                                   (6, CRIMSON[2]), (4, LINEN), (2, CRIMSON[2]))):
        roundel(m, 0, 24, 7+j, r, color, 2)
    m.socket("bullseye", .5, 24.5, 14)
    return m


def shield(m, x, y, z, palette):
    for i in range(-6, 7):
        a = y-8+abs(i)
        b = y+7-abs(i)//4
        m.box(x+i, a, z, 1, b-a+1, 2, BRASS)
        if abs(i) < 6:
            m.box(x+i, a+2, z+2, 1, b-a-2, 1, palette[1 if i<0 else 2])
    for i in (-5, 5):
        m.cell(x+i, y+5, z+3, GLINT)
    for i in (-1, 1):
        m.line((x, y-3, z+3), (x+3*i, y+1, z+3), LINEN)
        m.line((x, y+4, z+3), (x+3*i, y+1, z+3), LINEN)
    m.cell(x, y+1, z+4, GLINT)


def stockade():
    m = Model()
    rng = Random(88)
    for j in range(24):
        x = -60+j*5
        h = 30+round(4*cos((x+2)*pi/60))+rng.randrange(4)
        m.box(x, 0, -3, 5, h, 5, JOIST)
        m.box(x+1, 4, 2, 4, h-4, 1, rng.choice((OAK, OAK, TEAK)))
        m.box(x+1, h, -2, 3, 2, 3, TEAK)
        m.cell(x+2, h+2, -1, EDGE)
    for y in (4, 20):
        m.box(-60, y, 3, 120, 4, 3, JOIST)
        m.box(-60, y+3, 3, 120, 1, 4, EDGE)
    for x in (-40, -20, 0, 20, 40):
        m.box(x-2, 0, 4, 5, 28, 4, OAK)
        for y in (5, 21):
            m.box(x-3, y, 3, 7, 2, 6, IRON)
            m.cell(x, y+1, 9, GLINT)
    for x in (-20, 20):
        for i in (-1, 1):
            m.line((x-i*9, 13, 10), (x+i*9, 34, 10), SLATE[6], 2)
            m.line((x-i*8, 14, 11), (x-i*12, 9, 11), JOIST, 2)
            m.line((x-i*10, 17, 11), (x-i*5, 12, 11), BRASS, 2)
        shield(m, x, 23, 12, BLUE)
    return m


def standard(palette=CRIMSON):
    m = Model()
    m.box(-5, 0, -5, 11, 4, 11, STONE[0])
    m.box(-4, 4, -4, 9, 2, 9, STONE[3])
    m.box(-2, 4, -2, 5, 52, 5, JOIST)
    m.box(-1, 7, 2, 3, 46, 1, TEAK)
    m.box(-13, 54, -1, 27, 2, 3, OAK)
    for x in (-12, 12):
        m.box(x-1, 53, -2, 3, 4, 5, BRASS)
        m.cell(x, 56, 3, GLINT)
    m.box(-2, 56, -2, 5, 2, 5, BRASS)
    if palette == BLUE:
        # Face the light into the training circle. The two flanking standards
        # rotate the local offset inwards, clear of the canvas and straw hats.
        m.socket("sconce", .5, 62, -52)
        lantern(m, 0, 62, 0)
        m.box(-3, 66, -3, 7, 2, 7, SLATE[1])
        m.box(-2, 68, -2, 5, 1, 5, BRASS)
        m.cell(0, 69, 0, GLINT)
    else:
        m.ellipsoid(0, 60, 0, 2, 3, 2, GLINT)
    for i in range(-9, 10):
        z = 3 + round(1.5*sin((i+9)*.5))
        y = 23+abs(i)
        m.box(i, y, z, 1, 32-abs(i), 2, HONEY)
        if abs(i)<9:
            m.box(i, y+2, z, 1, 30-abs(i), 2, palette[2 if z>3 else 1])
        for j in range(-6, 7):
            if abs(i)+abs(j) == 6 or abs(i)+abs(j)<3:
                m.cell(i, 41+j, z+2, LINEN)
    return m


def rack():
    m = Model()
    for x in (-14, 14):
        m.box(x-2, 0, -5, 5, 3, 11, JOIST)
        m.box(x-1, 3, -2, 3, 21, 4, OAK)
        m.box(x-2, 23, -3, 5, 2, 6, BRASS)
    for y in (4, 19):
        m.box(-16, y, 1, 33, 3, 3, TEAK)
        m.box(-16, y+2, 3, 33, 1, 1, EDGE)
    for x, h in ((-10, 31), (-6, 36), (-2, 30)):
        m.line((x, 2, 5), (x+2, h, -1), HONEY, 2)
        m.box(x+1, h-3, -2, 3, 3, 3, IRON)
        m.ellipsoid(x+2, h+2, -1, 2, 4, 1, SLATE[6])
        m.box(x+2, h, 0, 1, 6, 1, "#e8edf5+")
    shield(m, 7, 13, 6, CRIMSON)
    return m


def bundle():
    m = Model()
    for x, y, z in ((-9, 0, 0), (10, 0, -1), (0, 12, -1)):
        m.box(x-9, y, z-6, 18, 12, 13, STRAW[3])
        m.box(x-8, y+10, z-6, 16, 2, 13, STRAW[5])
        for i in (-5, 4):
            m.box(x+i, y, z-7, 2, 13, 15, JOIST)
            m.box(x+i, y+2, z+7, 1, 11, 1, TEAK)
        for j in range(2, 10, 2):
            m.box(x-2+j%3, y+j, z+7, 5, 1, 1, STRAW[j//2])
    return m


def models():
    yield "straw_guard", target()
    yield "straw_captain", target(True)
    yield "stockade", stockade()
    yield "red_standard", standard()
    yield "blue_standard", standard(BLUE)
    yield "shield_rack", rack()
    yield "hay", bundle()
