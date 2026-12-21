"""Greyford's abandoned granary, based on art/manor/abandoned_granary.png.

The double doors face +Z. The longitudinal ridge, recessed lean-tos, cellar
stones and windmill sit north of the playable yard. Bake with bake.py regions.
"""
from math import cos, sin, pi
from random import Random

from regions import BRASS, IRON, STONE, TIMBER, FLAME, MOSS, ivy, lantern
from voxel import Model


TILES = ("#41354B", "#534059", "#68465B", "#805265", "#945460", "#A45C60")
PLANKS = ("#5A3540", "#704042", "#804642", "#905143", "#A06048")
CLOTH = ("#701A33", "#99203F", "#AE2845", "#C13C44")
STRAW = ("#935323~", "#BD742F~", "#DC9334~", "#EFAB3D~", "#F2BE54~", "#FADD86~")


def _pennant(m, x):
    m.box(x-11, 40, 39, 23, 2, 3, TIMBER[4])
    for i in range(-8, 9):
        hem = 14 - abs(i) // 2 - (3 if i in (-7, 6, 8) else 0)
        z = 41 + round(cos(.7*i))
        m.box(x+i, hem, z, 1, 41-hem, 2, CLOTH[round(1.5+1.4*cos(.7*i))])
        for y in (hem, 38):
            m.cell(x+i, y, z+2, BRASS[3])
        if abs(i) == 7:
            m.box(x+i, hem, z+2, 1, 41-hem, 1, BRASS[3])
        # Raised ears of wheat on worn oxblood fabric.
        if abs(i) <= 1:
            m.box(x+i, 17, z+2, 1, 18, 1, BRASS[4])
        if 1 <= abs(i) <= 5:
            for y in (20, 24, 28):
                m.box(x+i, y+abs(i)//2, z+2, 1, 3, 1, BRASS[5 if i < 0 else 4])
    for dx in (-10, 10):
        m.box(x+dx-1, 39, 38, 3, 4, 5, BRASS[2])


def _doors(m):
    m.box(-22, 0, 35, 45, 39, 2, TIMBER[0])
    for sign in (-1, 1):
        x = 11*sign
        for i in range(5):
            m.box(x-10+4*i, 1, 37, 4, 37, 2, TIMBER[2 + (i+sign) % 2])
            m.box(x-10+4*i, 1, 39, 1, 36, 1, TIMBER[1])
        for y in (2, 34):
            m.box(x-10, y, 39, 21, 3, 3, TIMBER[1])
            m.box(x-10, y+2, 42, 21, 1, 1, TIMBER[4])
        for dx in (-8, 8):
            m.line((x-dx, 5, 41), (x+dx, 33, 41), TIMBER[1], 3)
            m.line((x-dx, 6, 43), (x+dx, 33, 43), TIMBER[3])
        m.box(x-2, 17, 43, 5, 5, 1, IRON[1])
        m.cell(x, 19, 44, BRASS[4])
        for y in (6, 29):
            m.box(x+sign*7-4, y, 43, 9, 3, 1, IRON[1])
            for dx in (-3, 2):
                m.cell(x+sign*7+dx, y+1, 44, BRASS[3])
        m.box(3*sign-1, 17, 40, 3, 5, 3, IRON[0])
        m.box(3*sign-1, 17, 43, 3, 4, 1, BRASS[4])
        m.box(3*sign, 18, 43, 1, 2, 1, IRON[2])
    m.box(-26, 38, 36, 53, 5, 6, TIMBER[1])
    m.box(-26, 42, 42, 53, 1, 1, TIMBER[3])
    # The amber eye from the original lintel is a relief with a recessed pupil.
    for i in range(-15, 16):
        h = round(7*(1-(i/15)**2))
        m.box(i, 50-h, 36, 1, 2*h+1, 5, TIMBER[0])
        for sign in (-1, 1):
            m.box(i, 49+h*sign, 41, 1, 3, 3, TIMBER[3])
            m.cell(i, 50+h*sign, 44, BRASS[3])
        if h >= 2:
            m.box(i, 52-h, 41, 1, 2*h-3, 1, BRASS[1])
        if abs(i) < 6:
            d = round((30-i*i)**.5)
            m.box(i, 50-d, 42, 1, 2*d+1, 2, FLAME[0 if abs(i) > 3 else 1])
    m.box(-1, 47, 44, 3, 7, 1, TIMBER[0])
    m.cell(-2, 52, 44, FLAME[3])


def granary():
    rng = Random(5129)
    m = Model(.04)
    # Plank-built gable with lower wings set back from the projecting doors.
    for x in range(-87, 88, 5):
        middle = abs(x+2) < 50
        height = (70 - abs(x+2)//2) if middle else (45 - (abs(x+2)-50)//3)
        front = 35 if middle else 15
        m.box(x, 0, -34, 5, height, front+35, rng.choice(PLANKS))
        m.box(x, 6, front+1, 1, height-6, 1, TIMBER[1])
        if abs(x) > 52:
            m.box(x+1, rng.randint(7, 15), front+1, 2, rng.randint(3, 12), 1, TIMBER[2])
    for sign in (-1, 1):
        for x in (23, 46, 54, 72, 86):
            z = 36 if x < 50 else 16
            top = 45 if x < 50 else 45-(x-50)//3
            m.box(sign*x-2, 0, z, 5, top, 5, TIMBER[1])
            m.box(sign*x-1, 5, z+5, 2, top-5, 1, TIMBER[3])
            for y in (7, top-6):
                m.box(sign*x-3, y, z, 7, 2, 7, IRON[2])
                m.cell(sign*x, y+1, z+7, BRASS[4])
            m.line((sign*x, top-14, z+2), (sign*(x-11), top-2, z+2), TIMBER[1], 3)
        for j in range(2):
            for x in range(26, 87, 8):
                z = 35 if x < 50 else 15
                m.box(sign*(x+1)-4, j*4, z, 8, 4, rng.randint(7, 9), STONE[rng.randint(1, 3)])
        # Hanging lanterns cast warm spill from the same baked sockets.
        x = 47*sign
        m.box(x-1, 39, 36, 3, 3, 15, TIMBER[3])
        m.box(x, 33, 49, 1, 7, 1, IRON[1])
        lantern(m, x, 19, 49)
        m.socket("west_lamp" if sign < 0 else "east_lamp", x+.5, 24, 52)
        _pennant(m, 34*sign)
        for x in (60, 67, 77):
            m.box(sign*x-2, 18, 16, 5, 11, 2, TIMBER[0])
            m.box(sign*x-1, 19, 18, 1, 9, 1, BRASS[2])
        m.box(sign*69-17, 16, 16, 35, 2, 5, TIMBER[1])
        for z in range(-32, 34, 13):
            m.box(sign*49-2, 0, z, 5, 44, 4, TIMBER[1])
        # Undercut slate courses with broken tiles and moss along the drip edge.
        for x in range(0, 96, 4):
            wing = x >= 56
            y = 71-x//2 if not wing else 44-(x-48)//3
            front = 24 if wing else 44
            left = x if sign > 0 else -x-4
            m.box(left, y-6, -38, 4, 6, front+38, TIMBER[1])
            m.box(left, y-3, front, 4, 2, 2, TIMBER[3])
            for z in range(-38, front, 8):
                length = min(8, front-z)
                if z+length == front:
                    length += rng.choice((-3, 0, 1, 2))
                if length > 0 and rng.random() > .045:
                    m.box(left, y-1, z, 4, 3, length, rng.choice(TILES[1:]))
                    if rng.random() < .13:
                        m.box(left, y+2, z, 3, 1, length, rng.choice(MOSS[1:4]))
        for x in (26, 30, 50, 59, 62, 81, 88):
            y = 70-x//2 if x < 56 else 43-(x-48)//3
            ivy(m, sign*x, y, 46 if x < 56 else 26, rng.randrange(7, 17), x+sign)
    for z in range(-39, 47, 8):
        m.box(-3, 71, z, 6, 4, 8, rng.choice(TILES[2:]))
        m.box(-2, 75, z, 4, 1, 8, TILES[4])
    _doors(m)
    return m


def wheat():
    """Small uneven sheaf rows. Stagger and batch these in the field."""
    m = Model(.035)
    rng = Random(711)
    for row in range(4):
        for col in range(6):
            x = col*5-13+rng.randrange(3)
            z = row*5-8+rng.randrange(2)
            h = rng.randint(11, 17)
            shift = rng.randrange(-1, 2)
            m.box(x-1, 0, z-1, 3, h-4, 3, STRAW[rng.randrange(2)])
            m.box(x, h-5, z, 1, 6, 1, STRAW[2])
            m.box(x+shift-1, h, z-1, 3, 4, 2, STRAW[rng.randint(2, 4)])
            m.box(x+shift, h+3, z, 1, 3, 1, STRAW[rng.randint(4, 5)])
    return m


def windmill():
    m = Model(.035)
    for y in range(0, 44, 4):
        r = 11 - y//8
        m.box(-r, y, -r, 2*r+1, 4, r*2+1, TIMBER[2+(y//4)%2])
        m.box(-r, y, r, 2*r+1, 1, 1, TIMBER[1])
    for sign in (-1, 1):
        m.line((10*sign, 0, 12), (4*sign, 45, 7), TIMBER[1], 3)
    for y in range(11):
        m.box(y-10, y+44, -9, 21-2*y, 1, 19, TILES[2+y%3])
    m.box(-2, 36, 4, 5, 5, 15, TIMBER[0])
    for i in range(4):
        angle = i*pi/2+.64
        def blade(r, side, depth):
            return (r*cos(angle)-side*sin(angle), 38+r*sin(angle)+side*cos(angle), depth)
        m.line(blade(0, 0, 18), blade(31, 0, 18), TIMBER[1], 3)
        for r in range(10, 31, 4):
            if i == 1 and r == 26:
                continue
            m.line(blade(r, 0, 16), blade(r, 7+r//8, 16), STONE[4 if r%8 == 2 else 3], 3)
        m.line(blade(8, 5, 18), blade(31, 6, 18), TIMBER[3])
    m.box(-3, 35, 19, 7, 7, 2, IRON[2])
    m.box(-1, 37, 21, 3, 3, 1, BRASS[4])
    return m
