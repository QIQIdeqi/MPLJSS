"""Trade emblems for the High Gate survey. Origin = centre screw, +Z faces the lane.

See 05_Art/ArtSource/HD2D/Greyford/hanging-crests.svg. The larger rose
flask uses the existing 06-rose-flask palette. Nothing here is a decal,
an interaction or a billboard. Every piece is baked with its own hardware.
"""
from math import cos, pi, sin, sqrt

from village_arch import BRASS, COPPER, GLINT, HONEY, INK, IRON, JOIST, OAK, TEAK
from voxel import Model

CREAM = "#ffebbc"
JADE = "#387d73"
PATINA = "#274f54"
LEAF = "#8ca448"


def bracket():
    m = Model(.0125)
    # Through-pins, cantilevered oak arms with diagonal braces, capped rail.
    m.box(-20, -2, 0, 41, 4, 3, JOIST)
    m.box(-3, -3, -1, 7, 6, 5, OAK)
    for side in [-1, 1]:
        x = 17 * side
        m.box(x-2, -4, -1, 5, 7, 4, IRON)
        m.box(x-1, -1, 0, 3, 3, 13, OAK)
        m.line((x, -4, 2), (x, 0, 10), COPPER, 2)
    m.box(-21, -1, 10, 43, 3, 4, JOIST)
    m.box(-21, 1, 11, 43, 1, 3, TEAK)
    m.box(-19, 0, 14, 39, 1, 1, BRASS)
    for x in [-20, 0, 20]:
        m.box(x-1, -2, 10, 3, 5, 5, BRASS)
        m.cell(x, 1, 15, GLINT)
    for s in [-1, 1]:
        # Double links and a curved brass yoke. Open air on either side.
        x = s * 17
        m.box(x-1, -7, 11, 3, 7, 2, COPPER)
        m.box(x, -6, 11, 1, 4, 2, None)
        m.box(x, -10, 11, 1, 6, 3, GLINT)
        m.box(x, -9, 12, 1, 3, 1, None)
        m.line((x, -10, 12), (s*14, -16, 12), BRASS, 2)
        m.line((s*14, -16, 12), (s*7, -19, 12), BRASS, 2)
        m.box(s*14-1, -17, 11, 3, 3, 3, COPPER)
        m.cell(s*14, -15, 14, GLINT)
    m.box(-9, -20, 10, 19, 3, 3, JOIST)
    m.socket("lintel_pin", .5, .5, .5)
    m.socket("emblem_face", .5, -15, 15)
    return m


def rose_elixir(m):
    # Turned solid glass with a swelled bowl, rolled lip, cork and a meniscus.
    for y, radius in enumerate([5, 7, 8, 9, 10, 11, 11, 11, 11, 11, 10, 10, 9, 8, 7, 5, 4, 4, 4]):
        for x in range(-radius, radius+1):
            rz = round(.57 * sqrt(radius*radius - x*x))
            rim = "#713747" if x > 0 else "#ad5a5b"
            m.box(x, y-25, 13-rz, 1, 1, 2*rz+1, rim)
            if abs(x) == radius:
                continue
            light = 1 if x < -radius*.59 else 0
            meniscus = 8 + round(1.25*sin(.29*x))
            if y < meniscus:
                color = ("#de284b!" if light else "#ab163e") if y > 2 else "#941940"
            elif y == meniscus:
                color = "#ff7881!"
            else:
                color = "#f9d6ae" if light else "#dc9584"
            for front in [-1, 1]:
                m.cell(x, y-25, 13+front*rz, color)
    # Dipped-gold collar and chamfered stopper. Limited hot highlights.
    m.box(-3, -6, 11, 7, 5, 5, TEAK)
    m.box(-4, -4, 10, 9, 2, 7, OAK)
    m.box(-5, -8, 10, 11, 3, 7, BRASS)
    m.box(-4, -6, 17, 8, 1, 1, GLINT)
    glint = "#ffe5c3!"
    m.line((-7, -16, 18), (-4, -12, 17), glint, 2)
    m.line((4, -17, 19), (4, -11, 18), CREAM)
    m.line((2, -14, 18), (6, -14, 18), glint)
    m.cell(-5, -20, 18, "#ff8890!")
    # Open ledger under the bowl. The gutter and binding read from above.
    for x in range(-15, 16):
        h = round(2.9 * sin(abs(x)*.14))
        m.box(x, -31+h, 10, 1, 7, 7, "#762f40")
        m.box(x, -30+h, 15, 1, 5, 3, CREAM)
        m.cell(x, -29+h, 18, HONEY)
        m.box(x, -31+h, 15, 1, 1, 4, COPPER)
        m.cell(x, -26+h, 18, GLINT)
    m.box(-1, -31, 17, 3, 6, 2, BRASS)
    for s in [-1, 1]:
        m.box(s*15-1, -28, 13, 2, 6, 5, BRASS)
        m.line((s*12, -24, 14), (s*17, -19, 13), LEAF, 3)
        m.line((s*15, -24, 16), (s*18, -22, 14), "#52783b", 2)


def anvil(m):
    for y, radius in enumerate([13, 13, 11, 8, 6, 5, 5, 6, 8, 10, 12, 12, 12, 12]):
        a = 0 if y < 9 else y-8
        m.box(-radius-a, y-28, 9, 2*radius+a+1, 1, 8, "#536078+")
        m.box(-radius-a, y-28, 17, 2*radius+a+1, 1, 1, "#93a6b0+" if y >= 12 else IRON)
    m.box(-11, -28, 18, 23, 2, 1, BRASS)
    m.line((-10, -6, 14), (8, -14, 14), OAK, 3)
    m.line((-11, -5, 16), (4, -11, 16), HONEY)
    m.line((10, -6, 15), (5, -15, 15), COPPER, 7)
    m.line((10, -5, 18), (5, -14, 18), "#e57d3b", 4)
    m.line((6, -13, 20), (8, -10, 20), GLINT, 2)


def wheat(m):
    m.box(-1, -30, 11, 3, 23, 4, BRASS)
    m.ellipsoid(0, -8, 14, 3, 5, 3, "#f4c468")
    for s in [-1, 1]:
        for i, color in enumerate(("#ebaa47", "#dc8534", "#c0702c")):
            x, y = s*(10-i), -7-i*6
            m.line((s*2, y-6, 14), (x, y, 14), color, 4)
            m.line((s*3, y-4, 16), (x, y+1, 16), GLINT, 2)
        m.line((0,-28,12), (13*s,-22,12), "#658442", 4)
        m.line((0,-26,14), (13*s,-20,14), LEAF, 2)
    m.box(-4, -29, 13, 9, 3, 4, "#ac4535")
    m.cell(0,-28,17,GLINT)


def fish(m):
    m.ellipsoid(-3, -16, 13, 13, 8, 4, PATINA)
    m.ellipsoid(-3, -15, 14, 12, 6, 4, "#52a69b")
    for x in range(7, 17):
        h = round(.8*(x-6))
        m.box(x, -16-h, 11, 1, 2*h+1, 5, JADE if x<15 else HONEY)
    m.line((-11, -19, 16), (-4, -22, 15), CREAM, 2)
    m.box(-10,-15,16,3,3,3,INK)
    m.cell(-10,-13,19,GLINT)
    for x in [-4, 1]:
        m.line((x, -11, 17), (x+3, -16, 18), GLINT)
        m.line((x+3,-16,18), (x,-19,17), BRASS)
    m.line((-1,-10,13), (5,-6,13), PATINA, 3)
    m.line((0,-21,13), (5,-25,13), JADE, 3)


def wheel(m):
    for x in range(-14, 15):
        for y in range(-14, 15):
            r2 = x*x+y*y
            if 81 < r2 <= 169:
                m.box(x, y-16, 10, 1, 1, 6, TEAK)
                m.cell(x, y-16, 16, BRASS if r2 <= 121 else JOIST)
    for i in range(8):
        a = i*pi/4
        x, y = round(13*cos(a)), round(13*sin(a))-16
        m.line((0,-16,13), (x,y,13), HONEY, 2)
        m.box(x-1, y-1, 9, 3, 3, 8, JADE)
        m.cell(x, y, 17, GLINT)
    m.ellipsoid(0,-16,14,5,5,3,COPPER)
    m.box(-2,-18,16,5,5,3,GLINT)


def lamp(m):
    m.box(-3,-9,10,7,6,5,IRON)
    for h in range(6):
        r = 3+2*h
        m.box(-r, -7-h, 9, 2*r+1, 1, 8, JADE if h<5 else BRASS)
    for h in range(13):
        r = 10-h//3
        m.box(-r,-13-h,10,2*r+1,1,6,"#bf6636")
        m.box(1-r,-13-h,16,2*r-1,1,1,"#f4b155")
        m.box(-2,-13-h,17,5,1,1,CREAM)
        for s in [-1,1]:
            m.box(r*s-1,-13-h,15,2,1,3,JOIST)
    m.box(-8,-27,9,17,3,9,BRASS)
    m.box(-3,-30,11,7,3,5,JOIST)


def herbs(m):
    for s in [-1,1]:
        m.line((0,-24,13),(s*9,-12+3*s,13),"#7b8e4e",3)
        for i in range(10):
            r = min(i+2,4,11-i)
            m.ellipsoid(s*(4+i),-16+i+3*s,14,r,r,2.9,LEAF if s>0 else JADE)
        m.line((s*3,-17+3*s,17),(s*11,-9+3*s,17),"#e4bf68",2)
    for h in range(8):
        r=11-h//2
        m.box(-r,-21-h,9,2*r+1,1,8,OAK if h>1 else BRASS)
    m.box(-8,-29,11,17,2,5,JOIST)
    m.box(-2,-28,17,5,6,1,TEAK)


def barrel(m):
    for h in range(-11,12):
        r = 11-round((h/5.8)**2)
        for x in range(-r,r+1):
            dz=round(.5 * sqrt(r*r-x*x))
            c = IRON if abs(h) in (6,7) else BRASS if abs(h)==11 else (TEAK if x%4 else JOIST)
            m.box(x,h-16,13-dz,1,1,1+2*dz,c)
    m.box(-2,-18,18,5,5,2,COPPER)
    m.cell(0,-16,20,GLINT)


def spool(m):
    m.box(-7,-27,10,15,22,5,OAK)
    for y in range(-23,-8,2):
        m.ellipsoid(0,y,13,10,1.7,5,"#a95670" if y%4 == 1 else "#cd8091")
    for y in [-28,-8]:
        m.box(-12,y,9,25,4,9,TEAK)
        m.box(-11,y+2,18,23,1,1,GLINT)
    m.line((-9,-24,16),(13,-6,16),CREAM,2)


def models():
    for name, detail in (("elixir",rose_elixir), ("anvil",anvil), ("wheat",wheat),
                         ("fish",fish), ("wheel",wheel), ("lamp",lamp),
                         ("herbs",herbs), ("barrel",barrel), ("spool",spool)):
        m = bracket()
        detail(m)
        yield "crest_" + name, m
