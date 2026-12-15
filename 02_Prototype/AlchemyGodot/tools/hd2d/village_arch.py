"""Greyford façades. Integer coordinates, +Y up, +Z to the street.

Each architecture recipe returns one solid-colour voxel model, merged by the
shared baker. Doors, stacked timbers and dormers have depth on all sides.
"""
from math import sin
from random import Random

from voxel import Model

# Wood from exposed end grain through walnut shadow.
INK = "#37273a"
SMOKE = "#503341"
JOIST = "#613832"
OAK = "#885039"
TEAK = "#af693c"
EDGE = "#d78a4f"
HONEY = "#ecad64"
DARK_STONE = "#635363"
STONE = ("#98828a", "#ad9286", "#b49680", "#c7a989", "#d2b597")
PLASTER = ("#dfb790", "#e8bf94", "#efcd9e", "#f1d3a0")
TERRA = ("#663746", "#8c4040", "#ae4e38", "#ba583a", "#cf693b", "#df7c46", "#ef9554")
SLATE = ("#272844", "#3b3956", "#484666", "#4d5573", "#5a647d", "#6a7792", "#798aa0")
STRAW = ("#673d35", "#905334", "#b37337", "#c99043", "#d69949", "#e6aa54", "#f3c878")
MOSS = ("#263841", "#354545", "#4d6757", "#667545", "#77844c", "#91934f", "#b9b671")
IRON = "#404055+"
COPPER = "#a5602b+"
BRASS = "#dc8e31+"
GLINT = "#ffce6b+"
COAL = "#cc5020!"
AMBER = "#ef9029!"
GOLD = "#ffbe4a!"
LIGHT = "#ffe998!"
LEAVES = ("#244635~", "#3e6433~", "#648131~", "#89a637~", "#c1c147~")
BLOOMS = ("#b64469", "#e26383", "#e980b2", "#a452a9", "#d280d2", "#f4a8e2")
GLASS = ("#187b83", "#89dfce", "#ddffff")
VIOLET = ("#604180", "#b371cb", "#ffd6fe")
RED = ("#a83642", "#ed6455", "#ffdbc1")
LIME = ("#567927", "#bdd047", "#fcffc7")


def footing(m, w, d, z, height, rng):
    """Recessed mortar, stitched corners. w and d are half extents."""
    m.box(-w, 0, z-d, 2*w, height, 2*d, DARK_STONE)
    for row in range(0, height, 3):
        for side in (-1, 1):
            for i in range(-w-4, w, 7):
                start = max(-w, i + (row % 2) * 3)
                stop = min(w, i + (row % 2) * 3 + 6)
                if stop > start:
                    m.box(start, row, z+(d if side == 1 else -d-1),
                          stop-start, min(3, height-row), 1, rng.choice(STONE))
            for i in range(-d-3, d, 6):
                start = max(-d, i + (row % 2) * 3)
                stop = min(d, i + (row % 2) * 3 + 5)
                if stop > start:
                    m.box(w if side == 1 else -w-1, row, start+z,
                          1, min(3, height-row), stop-start, rng.choice(STONE))
            for end in (-1, 1):
                m.box(w-2 if side == 1 else -w-1, row, z+(d-2 if end == 1 else -d-1),
                      3, min(3, height-row), 3, rng.choice(STONE[1:]))


def frame(m, w, d, z, eave, rng, wall=PLASTER[2], foundation=6):
    """Solid shell with wind braces, end caps, joint pegs and a shadow belt."""
    m.box(-w, 0, z-d, 2*w, eave, 2*d, wall)
    footing(m, w, d, z, foundation, rng)
    for y, color, h in [(foundation, JOIST, 2), (eave-4, SMOKE, 3), (eave-2, OAK, 1)]:
        m.box(-w-1, y, z-d-1, 2*w+2, h, 2*d+2, color)
    for end in (-1, 1):
        fi = z + (d-2 if end > 0 else -d-1)
        f = z + (d if end > 0 else -d-1)
        for side in (-1, 1):
            i = w-2 if side > 0 else -w-1
            x = w if side > 0 else -w-1
            m.box(i, foundation, fi, 3, eave-foundation, 3, OAK)
            m.box(i+1, foundation+1, f, 1, eave-foundation-1, 1, TEAK)
            m.box(i, foundation+1, fi, 3, 1, 3, EDGE)
            m.cell(i+1, eave-3, f, BRASS)
            m.line((x, eave-10, fi+1), (x, eave-3, fi+1-7*end), OAK, width=2)
            m.line((i+1, eave-10, f), (i+1-7*side, eave-3, f), OAK, width=2)
        for i in range(-w+7, w, 10):
            m.box(i, eave-3, f-1, 2, 3, 3, JOIST)
            m.box(i, eave-2, f-1, 2, 2, 3, TEAK)
        # Hand-patched lime, a few low-contrast flecks in the recesses.
        for _ in range(max(1, w//3)):
            x = rng.randint(-w+3, w-5)
            m.box(x, rng.randint(foundation+2, eave-6), f-end, rng.choice((1,2,3)), 1, 1,
                  rng.choice(PLASTER[:3]) if wall in PLASTER else OAK)
    for side in (-1, 1):
        m.box(-w-1 if side < 0 else w-1, foundation, z-1, 2, eave-foundation, 2, JOIST)


def roof(m, w, d, x, z, eave, rise, colors, rng, *, front=True, wall=PLASTER[1],
         over=3, step=2, loft=True):
    """Gable along +Z, or along X. Separate rolled ridge, fascia and tile courses."""
    across, along = (w, d) if front else (d, w)

    def block(u, y, v, a, b, c, paint):
        if front:
            m.box(x+u, y, z+v, a, b, c, paint)
        else:
            m.box(x+v, y, z+u, c, b, a, paint)

    def strip(u, y, v, span, color):
        block(u, y, v, span, 1, 1, color)

    roof_edge = across+over
    half = along+over
    # Truss wall follows the stepped courses. A thin dark plane under each
    # tile leaves an unbroken eave visible in the oblique camera.
    for u in range(-across, across):
        h = max(1, round(rise * (1.0-abs(u+0.5)/across)))
        block(u, eave-1, -along, 1, h+1, 2*along, wall)
        for end in (-1, 1):
            line = along if end > 0 else -along-1
            if abs(u+0.5) < 1.5 or abs(u) == across//2:
                block(u, eave-1, line, 1, h, 1, OAK)
            if loft and rise > 10:
                k = min(h-1, round(abs(u+0.5)*0.72))
                block(u, eave-1+k, line, 1, 2, 1, JOIST)
            block(u, eave+h-2, line, 1, 2, 1, TEAK)
    for side in (-1, 1):
        for i, s in enumerate(range(0, roof_edge, step)):
            span = min(roof_edge-s, step)
            u = s if side > 0 else -s-span
            slope = round(rise * s / across)
            h = eave + rise - slope
            below = round(rise * (s+span) / across) - slope
            fascia = SLATE[1] if colors == TERRA else colors[0]
            block(u, h-below-1, -half, span, below+2, half*2, colors[1])
            if s+span == roof_edge:
                block(u, h-below-1, -half, span, below+1, half*2, fascia)
            block(u, h+1, -half, span, 1, half*2, colors[2])
            for end in [-half, half-1]:
                block(u, h-below, end, span, below+1, 1, JOIST)
                strip(u, h, end, span, TEAK)
            # Stagger the vertical joints. A darker return on the lip gives
            # each tile its own heel; a few chipped corners reveal the layer
            # underneath. Thatch is tied in longer bundles with loose ends.
            pitch = 5 if step == 2 else 6
            lip = u+span-1 if side > 0 else u
            for a in range(-half-(i%2)*(pitch//2),half,pitch):
                v = max(a, -half)
                size = min(a+pitch, half)-v
                tone = rng.choice((2,3,3,4,4,5))
                block(u, h+2, v, span, 1, size, colors[tone])
                block(lip, h+1, v, 1, 1, size, colors[max(2,tone-1)])
                if colors == STRAW:
                    block(u,h+2,v,span,1,1,colors[min(6,tone+1)])
                    if s+span == roof_edge:
                        drop = rng.randint(1,3)
                        block(lip, h-drop, v, 1, drop+2, size, colors[tone-1])
                        block(lip, h-drop-1, v+1, 1, drop+3, 2, colors[tone])
                elif size > 2:
                    strip(u, h+2, v, span, colors[2])
                    strip(lip, h+1, v, 1, colors[1])
                    if rng.random() < .25:
                        strip(lip, h+2, v, 1, None)
                    elif tone >= 4:
                        block(lip, h+2, v+1, 1, 1, size-1, colors[5])
    y = eave+rise+3
    block(-2, y, -half-1, 4, 1, half*2+2, colors[1])
    for v in range(-half-1, half+1, 5):
        size = min(half+1-v, 5)
        block(-2, y+1, v, 4, 1, size, rng.choice(colors[3:6]))
        block(-1, y+2, v, 2, 1, size, colors[5])
        strip(-1, y+2, v, 2, colors[6])


def chimney(m, x, y, z, h, rng):
    m.socket("chimney", x, y+h+5, z)
    m.box(x-3, y, z-3, 6, h, 6, DARK_STONE)
    for j in range(y, y+h, 3):
        for k in (-1,1):
            a = (j % 2) * 2
            m.box(x-3, j, z+(3 if k > 0 else -4), 2+a, 3, 1, rng.choice(STONE))
            m.box(x-1+a, j, z+(3 if k > 0 else -4), 4-a, 3, 1, rng.choice(STONE))
            m.box(x+(3 if k > 0 else -4), j, z-3, 1, 3, 6, rng.choice(STONE))
    m.box(x-4, y+h-3, z-4, 8, 3, 8, STONE[1])
    m.box(x-5, y+h, z-5, 10, 2, 10, DARK_STONE)
    m.box(x-5, y+h+1, z-5, 10, 2, 10, STONE[-1])
    m.box(x-3, y+h+3, z-3, 6, 2, 6, TERRA[3])
    m.box(x-2, y+h+4, z-2, 4, 1, 4, INK)


def window(m, x, y, z, *, r=5, h=10, side=0, shutters=False, glowing=True):
    """Recessed panes with a projected sill. side=-1/+1 faces west/east."""
    def box(i, j, k, w, a, b, color):
        if side:
            m.box(x+(k if side > 0 else -k-b), y+j, z+i, b, a, w, color)
        else:
            m.box(x+i, y+j, z+k, w, a, b, color)
    box(-r-1,-1,0,2*r+2,h+2,1,INK)
    box(-r,0,1,2*r,h,1,AMBER if glowing else "#256277")
    for j in range(h):
        if j not in (0, h//2, h-1):
            box(-r+1,j,1,2*r-2,1,1,(GOLD if j < h-2 else AMBER) if glowing else "#5e8d93")
    if glowing:
        box(-r+1, 1, 1, 2, 2, 1, LIGHT)
        box(1, h//2+1, 1, 1, 2, 1, LIGHT)
    box(-r-1,-1,1,1,h+2,2,OAK)
    box(r,-1,1,1,h+2,2,OAK)
    box(-r-2,h,1,2*r+4,1,2,JOIST)
    box(-r-2,-2,1,2*r+4,2,3,TEAK)
    box(-r-2,-1,3,2*r+4,1,1,EDGE)
    box(-r,h//2,2,2*r,1,1,JOIST)
    box(0,0,2,1,h,1,JOIST)
    if r >= 6:
        for i in (-r//2, r//2):
            box(i, 0, 2, 1, h, 1, JOIST)
    if shutters:
        for i in [-r-5, r+1]:
            box(i, 0, 0, 4, h, 2, "#3b6c6a")
            box(i+1, 0, 2, 1, h, 1, "#5a8c77")
            for j in (1, h-2):
                box(i, j, 2, 4, 1, 1, IRON)


def door(m, x, z, h=22, r=6, y=0):
    m.box(x-r-2,y,z,2*r+4,h+1,2,JOIST)
    m.box(x-r,y,z+1,2*r,h,2,INK)
    for i in range(-r+1,r-1):
        m.box(x+i,y+1,z+3,1,h-2,1,(OAK,TEAK,OAK)[i%3])
    for j in (4, h-5):
        m.box(x-r+1,y+j,z+4,r+1,1,1,IRON)
        m.cell(x-2,y+j,z+5,BRASS)
    m.box(x+r-3,y+h//2-1,z+4,2,3,1,IRON)
    m.cell(x+r-2,y+h//2,z+5,GLINT)
    m.box(x-r-2,y+h,z+1,2*r+4,2,3,TEAK)
    m.box(x-r-3,y,z+2,2*r+6,2,5,STONE[2])
    m.box(x-r-3,y+1,z+6,2*r+6,1,1,STONE[4])


def lantern(m, x, y, z):
    """Cage centered on a 5×7 hanging lamp."""
    if "sconce" not in m.sockets:
        m.socket("sconce", x+.5, y+.5, z+6)
    m.box(x-2,y-3,z-2,5,7,5,JOIST)
    m.box(x-2,y-2,z-2,5,5,5,GOLD)
    m.box(x-1,y-1,z+2,3,3,1,LIGHT)
    for i in (-2,2):
        for j in (-2,2):
            m.box(x+i,y-2,z+j,1,5,1,COPPER)
    m.box(x-1,y+4,z-1,3,1,3,BRASS)
    m.box(x,y+5,z,1,3,1,IRON)
    m.cell(x,y-4,z,GLINT)


def planter_box(m, x, y, z, width, rng, colors=BLOOMS):
    m.box(x,y,z,width,4,4,OAK)
    m.box(x,y+3,z,width,1,5,EDGE)
    m.box(x+1,y+3,z+1,width-2,1,3,INK)
    for i in (x+1,x+width-2):
        m.box(i,y,z+4,1,4,1,COPPER)
        m.cell(i,y+2,z+5,GLINT)
    for i in range(x+1,x+width-1,2):
        h = rng.randint(5,8)
        m.box(i,y+4,z+2,1,h-4,1,LEAVES[1])
        m.box(i-1,y+4,z+2,3,2,2,rng.choice(LEAVES[1:4]))
        m.box(i,y+h-1,z+1,2,2,2,rng.choice(colors))
        m.cell(i,y+h,z+3,rng.choice(("#fff2c5","#ffca69","#ffbfe3")))


def ivy(m, x, y, z, height, rng, flower=False):
    for j in range(height):
        xx = x + round(sin(j*0.6))
        m.cell(xx,y-j,z,LEAVES[1])
        if j < height-1:
            m.box(xx-rng.randint(0,1), y-j, z, 2, 1, 2, rng.choice(LEAVES[1:4]))
        if flower and j > height//3:
            m.box(xx-1, y-j, z+1, 2, 1, 2, rng.choice(BLOOMS[3:]))
            m.cell(xx, y-j, z+3, rng.choice(BLOOMS[4:]))


def bottle(m, x, y, z, color, size=1):
    shade, mid, high = color
    m.box(x-size, y, z-size, 2*size+1, size+2, 2*size+1, shade)
    m.box(x-size, y+1, z-size, 2*size+1, size+1, 2*size+1, mid)
    m.box(x, y+size+2, z, 1, 2, 1, mid)
    m.cell(x, y+size+4, z, EDGE)
    m.cell(x-size+1,y+size+1,z+size,high)


def herbs(m, x, y, z, count, spacing, rng):
    """Bundles on a pole, tied in brass and splayed at the tips."""
    m.box(x-2, y, z, (count-1)*spacing+5, 1, 1, BRASS)
    swatches = [LEAVES[2:], ("#a55624", "#e59b20", "#f1bd3b"), BLOOMS[3:]]
    for k in range(count):
        xx = x+k*spacing
        palette = swatches[k%3]
        m.box(xx,y-3,z,1,4,1,HONEY)
        m.cell(xx,y,z+1,GLINT)
        for i in (-1,0,1):
            h = rng.randint(6,9)
            m.line((xx,y-2,z),(xx+i*2,y-h,z),rng.choice(palette))
            m.box(xx+i*2,y-h,z,1,2,2,palette[-1])


def still(m, x, y, z):
    """Brass cucurbit, condenser arm, and catch flask."""
    m.box(x-5,y,z-5,11,2,11,IRON)
    m.ellipsoid(x,y+5,z,5,5,5,COPPER)
    m.ellipsoid(x,y+6,z,5,4,5,BRASS)
    m.box(x-5,y+5,z-5,11,1,11,COPPER)
    m.box(x-2,y+9,z-2,5,4,5,BRASS)
    m.box(x-1,y+12,z-1,3,3,3,BRASS)
    m.box(x-1,y+14,z-1,10,2,2,BRASS)
    m.box(x+8,y+9,z-1,2,6,2,COPPER)
    m.box(x-3,y+6,z+4,2,3,1,GLINT)
    m.box(x+1,y+14,z+1,2,1,1,GLINT)
    bottle(m,x+9,y,z,GLASS,2)


def counter(m, x, y, z, w, d):
    m.box(x,y,z,w,9,d,JOIST)
    m.box(x-1,y+9,z-1,w+2,2,d+2,TEAK)
    m.box(x-1,y+10,z+d,w+2,1,1,EDGE)
    n = max(1,w//7)
    for k in range(n):
        a,b = k*w//n,(k+1)*w//n
        m.box(x+a+1,y+1,z+d,b-a-1,7,1,OAK)
        m.box(x+a+1,y+7,z+d,b-a-1,1,1,TEAK)
        m.box(x+(a+b)//2,y+5,z+d+1,2,1,1,BRASS)


def cottage(seed, w, d, h, rise, colors, *, unit=.033, gable=False, dormer=False,
            chimney_side=0, shutters=False, roses=False):
    """Detail and offsets are local. The datum is the middle of the threshold."""
    rng = Random(seed)
    m = Model(unit=unit)
    z = -d
    plaster = rng.choice(PLASTER)
    frame(m,w,d,z,h,rng,plaster)
    roof(m,w,d,0,z,h,rise,colors,rng,front=gable,wall=plaster)
    xc = (w//2-1) * (-1 if seed % 2 else 1)
    xw = -xc
    r = min(5,w//3-1)
    door(m, xc, 0, min(21,h-6), r)
    window(m, xw, 11, 0, r=r, h=9, shutters=shutters)
    m.socket("sconce", xw, 15.5, 8)
    if w >= 17:
        planter_box(m, xw-r-1, 5, 3, 2*r+3, rng)
    for side in (-1,1):
        window(m, side*w, 11, z, r=min(5,d-3), h=9, side=side, glowing=side < 0 or seed%2)
    if gable:
        window(m, 0, h+1, 0, r=3, h=5, glowing=False)
    elif dormer:
        x = xw
        m.box(x-6,h-2,-8,12,10,10,plaster)
        roof(m,6,6,x,-4,h+7,6,colors,rng,over=2,loft=False)
        window(m,x,h-1,2,r=4,h=6)
    if chimney_side:
        chimney(m, chimney_side*(w//2), h-1, z-3, rise+4, rng)
    if w >= 17:
        m.box(0,h-5,0,2,2,8,TEAK)
        lantern(m,1,h-13,6)
    if roses:
        for i in range(5):
            ivy(m, (-w+2*i) * (1 if xc > 0 else -1), h-4,3,rng.randint(5,13),rng,i%2==0)
    # The miller's neighbour dries herbs. The east shop has a deep blue cloth
    # shade over a row of green shutters. The river house has a wood store.
    if seed == 5:
        herbs(m, xw-4, h-4, 5, 3, 4, rng)
        planter_box(m,xw-r-1,5,3,2*r+2,rng)
    if seed == 7:
        for k in range(5):
            m.box(xw-8,24-k,3+2*k,17,2,2,SLATE[3])
            for x in range(xw-7,xw+9,5):
                m.box(x,25-k,3+2*k,2,1,2,"#538b82")
        for x in (xw-8,xw+8):
            m.box(x,0,10,1,21,1,OAK)
            m.box(x,18,10,1,2,1,BRASS)
    if seed in (6,9):
        for j in range(3):
            for k in range(2):
                m.box(w+1+k*3,3*j,-15,3,3,13,JOIST if k else TEAK)
                m.box(w+1+k*3,3*j,-2,3,3,1,EDGE)
                m.cell(w+2+k*3,3*j+1,-1,OAK)
        m.box(w,9,-16,8,2,16,SLATE[2])
    if seed == 8:
        window(m,-2,13,0,r=4,h=10,glowing=False)
    return m
