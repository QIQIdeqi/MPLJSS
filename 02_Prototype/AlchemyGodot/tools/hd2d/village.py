"""Bake Greyford from the shared voxel tool.

Run tools/hd2d/bake.py TEMP_DIRECTORY village, then the shared bake.gd.
Dimensions below are in local cells. Model anchors, road splines and crops
belong to V2's layout. Re-bake if the two bridge spans or rises change.
"""
from math import cos, dist, pi, sin
import json
from pathlib import Path
from random import Random

from voxel import Model
from village_arch import (
    BRASS, COPPER, DARK_STONE, EDGE, GLASS, GLINT, HONEY, INK,
    IRON, JOIST, LEAVES, MOSS, OAK, PLASTER, SLATE, STONE, STRAW, TEAK,
    TERRA, cottage, herbs, ivy,
)
import village_shops as shops


def bridge(span):
    """Working deck follows the V2 sinusoidal elevation; all piers cross Y=-.13."""
    m = Model(unit=.025)
    rng = Random(span["width"])
    n = round(dist(span["a"],span["b"])/m.unit)
    width = round(span["width"]/m.unit/2)
    rise = span["rise"]/m.unit

    def at(i):
        return round(rise*sin(pi*i/n))

    # A continuous soffit, individual planks, end grain and sparse iron pins.
    colors = ("#985139", "#a56039", "#bf7241", "#cc8244", "#b16a3c")
    for i in range(n):
        h = at(i+.5)
        m.box(-width,h-4,i,width*2,3,1,JOIST)
        shade = colors[(i//6*5+i//12*2+3)%len(colors)]
        if i%6 == 0:
            shade = OAK
        elif i%6 == 1:
            shade = EDGE
        m.box(-width,h-2,i,width*2,2,1,shade)
        if i%6 == 3:
            m.box(rng.randint(-width+4,width-14),h-1,i,rng.randint(4,9),1,1,TEAK)
            for x in (-width+3,width-4):
                m.cell(x,h-1,i,IRON)
        for side in (-1,1):
            x = (width-2)*side
            m.box(x-2,h-7,i,4,4,1,OAK)
            m.box(x-2,h-4,i,4,1,1,TEAK)
            m.box(x-1,h+11,i,3,3,1,OAK)
            m.box(x-1,h+13,i,3,1,1,EDGE)
            m.box(x-1,h+5,i,2,2,1,JOIST)
    # Curved girders and brass-capped piles. Centre of the arch stays open.
    bays = 4 if n < 100 else 5
    for j in range(bays+1):
        i = round(j*(n-4)/bays)+2
        y = at(i)
        for side in (-1,1):
            x = (width-1)*side
            bottom = -13 if j in (0,1,bays-1,bays) else y-9
            m.box(x-2,bottom,i-2,5,y+16-bottom,5,JOIST)
            m.box(x-1,bottom,i-2,3,y+16-bottom,5,TEAK)
            m.box(x-3,y+12,i-3,7,3,7,BRASS)
            m.box(x-2,y+15,i-2,5,2,5,EDGE)
            m.box(x-1,y+16,i-1,3,1,3,TEAK)
            m.cell(x,y+16,i,OAK)
            m.cell(x+3*side,y+13,i,GLINT)
            m.cell(x,y+13,i-4,GLINT)
            m.cell(x,y+13,i+3,GLINT)
            m.box(x-3,y+1,i-3,7,2,7,COPPER)
            m.box(x-2,y-6,i-3,5,3,7,IRON)
            if bottom < -10:
                m.box(x-4,-10,i-4,9,8,9,DARK_STONE)
                m.box(x-4,-4,i-4,9,2,9,STONE[2])
                m.box(x-3,-2,i-3,7,2,7,STONE[3])
            if j < bays:
                m.line((x,y-8,i),(x,at(i+7)-4,i+7),TEAK,width=2)
            if j:
                m.line((x,y-8,i),(x,at(i-7)-4,i-7),TEAK,width=2)
    # Both handrails form one occlusion group, separate from the crossing.
    # Where the rise cuts a support, keep the post flush with its plank.
    rail = Model(unit=m.unit)
    for x,y,z in tuple(m.cells):
        if y >= at(max(0, min(z, n-1))+.5):
            rail.cell(x,y,z,m.cells.pop((x,y,z)))
    return m,rail


def pier():
    # The original Landing collider is 2.04 × 1.70. Top is y=0 here.
    rng = Random(654)
    m = Model(unit=.02)
    m.box(-51,-4,-42,102,3,85,JOIST)
    for i in range(-51,51,6):
        m.box(i,-2,-42,6,2,85,rng.choice((TEAK, "#a9643e", "#c07843")))
        m.box(i,-1,-42,1,1,85,OAK)
        m.box(i+1,-1,rng.randint(-39,23),1,1,rng.randint(6,16),EDGE)
        for z in (-37,38):
            m.cell(i+3,-1,z,IRON)
    for x in (-45,-15,15,45):
        z = 36 if abs(x)==45 else 42
        y = 9 if abs(x)==45 else -3
        m.box(x-3,-36,z-3,7,36+y,7,JOIST)
        m.box(x-2,-22,z-3,5,21+y,7,OAK)
        m.box(x-4,y-4,z-4,9,2,9,COPPER)
        m.box(x-3,y-1,z-3,7,1,7,EDGE)
        m.box(x-1,y-1,z-1,3,1,3,TEAK)
        m.cell(x,y-3,z+5,GLINT)
    for x in (-45,45):
        m.box(x-3,-33,-5,7,30,7,OAK)
        m.box(x-3,-8,-41,7,5,78,JOIST)
    m.box(-51,-7,37,102,5,5,TEAK)
    m.box(-51,-4,42,102,2,1,OAK)
    return m


def quay(seed):
    """Coursed retaining stones. Local +Z faces the river."""
    rng = Random(seed)
    m = Model(unit=.025)
    m.box(-24,-9,-3,48,9,6,DARK_STONE)
    for j in range(3):
        left = -24
        while left < 24:
            size = min(24-left,rng.randint(6,10))
            height = 3 if j < 2 else rng.randint(3,5)
            shade = rng.choice(STONE[:3]) if j < 2 else rng.choice(STONE[1:])
            m.box(left,-9+j*3,-3,size,height,6+rng.randint(1,2),shade)
            if j == 2:
                m.box(left,-4+height,-3,size,1,1,STONE[-1])
            left += size
    for i in range(5):
        x = rng.randint(-22,21)
        m.box(x,-3,4,3,3,2,LEAVES[1])
        m.box(x,-1,4,2,2,2,rng.choice(LEAVES[2:]))
        ivy(m,x,0,5,rng.randint(2,6),rng)
    # Pebbles below the waterline, with a few broken tops appearing at the edge.
    for _ in range(5):
        x = rng.randint(-20,20)
        h = rng.randint(2,5)
        m.ellipsoid(x,-8,7,rng.randint(2,4),h,2,rng.choice(STONE[:3]))
    return m


def cellar():
    m = Model(unit=.021)
    rng = Random(719)
    m.box(-15,0,-1,30,21,2,DARK_STONE)
    for j in range(6):
        for side in (-1,1):
            m.box(-14 if side < 0 else 10,4*j,0,4,4,2,rng.choice(STONE))
    for x in range(-10,11):
        top = 13+round(6*(1-(x/11)**2)**.5)
        m.box(x,0,0,1,top,2,OAK if x%3 else JOIST)
        m.box(x,top,0,1,4,3,rng.choice(STONE[2:]))
    m.box(-1,0,1,2,19,2,JOIST)
    for y in (5,13):
        m.box(-9,y,2,20,1,1,IRON)
    m.box(4,8,3,2,3,1,BRASS)
    m.box(-17,21,-1,34,2,6,JOIST)
    m.box(-17,23,-1,34,2,7,TEAK)
    m.box(-14,25,-1,28,2,4,EDGE)
    for x in (-53,-43,-31,-20,19,26):
        for dx in (-2,0,2):
            ivy(m,x+dx,32,2,rng.randint(10,28),rng,dx==0)
    return m


def scarecrow():
    m = Model(unit=.023)
    m.box(-1,0,-1,3,32,3,TEAK)
    m.box(-15,19,-1,31,2,3,OAK)
    for side in (-1,1):
        m.line((13*side,20,0),(16*side,18,0),HONEY,width=2)
        m.box(-13 if side < 0 else 5,18,-2,8,5,5,"#805a83")
        m.box(11*side-1,18,-2,2,5,5,"#ce7e55")
        m.line((11*side,18,0),(12*side,15,0),EDGE)
        m.line((11*side,18,1),(10*side,16,1),HONEY)
        m.line((2*side,16,0),(6*side,7,0),HONEY,width=2)
        m.line((3*side,17,0),(4*side,9,0),EDGE,width=2)
    m.box(-5,12,-3,11,11,7,"#514b76")
    m.box(-3,12,4,7,10,1,"#645b88")
    m.box(-1,12,4,2,8,1,"#ca8958")
    m.box(-6,10,-3,13,3,7,"#65517a")
    m.box(-5,20,-4,11,3,9,"#ce5438")
    m.box(-4,23,-3,9,8,7,HONEY)
    for x in (-2,2):
        m.cell(x,26,4,INK)
    m.cell(0,25,4,"#da5829")
    m.box(-8,29,-6,17,2,13,EDGE)
    m.box(-5,30,-4,11,4,9,STRAW[4])
    m.box(-5,31,-4,11,1,9,"#ae3839")
    m.box(-3,34,-3,7,2,7,STRAW[-1])
    return m


def trough():
    m = Model(unit=.02)
    rng = Random(179)
    m.box(-24,0,-8,48,10,16,DARK_STONE)
    for j in range(3):
        for i in range(-24,24,8):
            m.box(i,j*3+1,-8,8,3,16,rng.choice(STONE))
    m.box(-25,9,-8,50,2,16,STONE[4])
    m.box(-21,5,-5,42,7,10,None)
    m.box(-21,5,-5,42,3,10,GLASS[0])
    m.box(-20,7,-4,40,1,8,"#269692")
    for _ in range(7):
        m.box(rng.randint(-20,17),7,rng.randint(-4,3),3,1,1,GLASS[1])
    m.box(-4,10,-8,8,9,3,STONE[1])
    m.box(-5,18,-9,10,2,5,STONE[3])
    m.box(-1,15,-6,2,2,6,COPPER)
    m.box(-1,8,0,2,8,1,GLASS[1])
    m.box(-2,8,-1,4,1,3,GLASS[2])
    return m


def rain_barrel():
    m = Model(unit=.015)
    for i in range(-8,8):
        for k in range(-8,8):
            r = ((i+.5)**2+(k+.5)**2)**.5
            if r < 6.6:
                m.box(i,0,k,1,12,1,GLASS[0])
                if (i*7+k)%17 == 0:
                    m.cell(i,11,k,GLASS[1])
            elif r < 8.1:
                m.box(i,0,k,1,15,1,TEAK if i%3 else OAK)
                for j in (3,11):
                    m.box(i,j,k,1,2,1,IRON)
                m.cell(i,14,k,EDGE)
    return m


def rack():
    m = Model(unit=.023)
    rng = Random(44)
    for x in (-15,13):
        m.box(x,0,-1,3,31,3,TEAK)
        m.box(x-1,26,-2,5,2,5,COPPER)
    for y in (13,27):
        m.box(-16,y,-1,33,2,2,OAK)
        herbs(m,-11,y,2,5,6,rng)
    return m


def laundry():
    m = Model(unit=.024)
    for x in (-22,21):
        m.box(x,0,-1,2,32,3,TEAK)
        m.box(x-1,27,-2,4,2,5,OAK)
    for x in range(-21,22):
        m.cell(x,28-round(4*cos(pi*x/44)),0,HONEY)
    for i,paint in enumerate((PLASTER[-1],"#c95251","#367b7a",PLASTER[-1])):
        x = -18+i*10
        y = 28-round(4*cos(pi*(x+3)/44))
        h = 10+i%2*3
        m.box(x,y-h,0,7,h,1,paint)
        m.box(x,y-h+1,0,7,1,1,"#d99a65")
        for dx in (1,5):
            m.box(x+dx,y-1,0,1,3,2,TEAK)
    return m


def crop(kind):
    m = Model(unit=.016)
    if kind in ("cabbage","lettuce"):
        shades = ("#286249","#3f8861","#85b456","#c9dd86") if kind == "cabbage" else LEAVES[1:]
        m.ellipsoid(0,4,0,5,4,5,shades[1])
        m.ellipsoid(0,6,0,4,4,4,shades[2])
        for i in range(7):
            x = round(5*cos(2*pi*i/7))
            z = round(5*sin(2*pi*i/7))
            m.ellipsoid(x,3,z,2,3+(i%2),2,shades[i%2])
            m.box(x-1,5+(i%2),z-1,3,2,3,shades[2])
        m.ellipsoid(0,9,0,2,1,2,shades[3])
    elif kind == "staked_tomato":
        m.box(0,0,-1,2,25,1,TEAK)
        m.box(0,0,0,1,24,1,LEAVES[1])
        for i in range(6):
            x = (4-i//3) * (-1 if i%2 else 1)
            y = 5+3*i
            m.line((0,y,0),(x,y+2,1),LEAVES[2])
            m.ellipsoid(x,y+3,0,3,2,2,LEAVES[2+i%2])
            m.box(x-1,y+4,-1,3,1,2,LEAVES[4])
            if i < 5:
                m.ellipsoid(x,y,2,2,2,2,"#d64c32")
                m.cell(x,y+1,4,"#ff9051")
    else:
        n = {"carrot_top":6, "herb":7, "sprout":3}[kind]
        if kind == "carrot_top":
            m.ellipsoid(0,1,0,2,3,2,"#d56b29")
        for i in range(n):
            angle = 2*pi*i/n
            x,z = round(cos(angle)*4),round(sin(angle)*4)
            y = i%3*2 + (5 if n==3 else 8)
            m.line((0,0,0),(x,y,z),LEAVES[1])
            m.ellipsoid(x,y,z,2,2,2,LEAVES[2+i%2])
            m.cell(x,y+2,z,LEAVES[4])
    return m


def alpine():
    """Three overlapping ridges, light glancing across receding snow shelves."""
    m = Model(unit=.20)
    rng = Random(874)
    # Each spine tapers out into a spur, lower and broader in front.
    peaks = [(-31,-4,15,.47), (-21,2,18,-.34), (-5,-2,25,.31),
             (4,3,18,-.14), (19,-3,22,-.57), (31,2,16,.48)]
    rock = ("#365370", "#456282", "#577799", "#7193b1", "#90afc4")
    ice = ("#b8cde0", "#d3d9e8", "#fae6de", "#ffeede")
    for x in range(-40,40):
        for z in range(-12,13):
            y, ridge = max((top - abs(x-px-lean*(z-pz))*.85 - abs(z-pz)*1.26, idx)
                           for idx,(px,pz,top,lean) in enumerate(peaks))
            h = max(1,min(25,round(y+sin(x*.72+z*.31)*.73+rng.uniform(-.34,.35))))
            px,pz,top,lean = peaks[ridge]
            face = x - px - lean*(z-pz)
            light = int(face < .1) + int(face < -4)
            gully = round(sin((face*1.73 + z*.38))*.61)
            value = max(0, min(4, light + gully + int(h > 10)))
            seam = max(0, h-4)
            m.box(x,0,z,1,seam,1,rock[max(0,value-1)])
            m.box(x,seam,z,1,h-seam,1,rock[value])
            if top >= 18 and h >= top - 4 - gully - light - int(z < pz):
                depth = 2 if h > top-3 else 1
                m.box(x,h-depth,z,1,depth,1,ice[light+int(h >= top-1)])
    return m


def post():
    """Heartwood fence post, iron shoe and a copper binding under the end grain."""
    m = Model(unit=.015)
    m.box(-3,0,-3,6,24,6,OAK)
    m.box(-3,3,-2,6,18,4,TEAK)
    m.box(-2,5,2,2,15,1,TEAK)
    m.box(-4,0,-4,8,2,8,STONE[1])
    m.box(-3,2,-3,6,2,6,IRON)
    m.box(-4,19,-4,8,3,8,COPPER)
    m.box(-4,21,-4,8,1,8,BRASS)
    m.box(-3,23,-3,6,1,6,EDGE)
    m.box(-2,23,-2,3,1,3,HONEY)
    for side in (-1,1):
        m.box(-1,19,4 if side == 1 else -5,2,2,1,GLINT)
    return m


def masonry():
    m = Model(unit=.025)
    m.box(-5,-1,-5,10,3,10,STONE[1])
    m.box(-4,2,-4,8,11,8,DARK_STONE)
    for j in range(3):
        y = 2 + j*4
        m.box(-4,y,-4,8,3,8,STONE[(j+2)%4])
        m.box(-4,y,3,3 if j%2 else 5,3,1,STONE[2])
    m.box(-5,13,-5,10,1,10,STONE[1])
    m.box(-5,14,-5,10,2,10,STONE[3])
    m.box(-4,16,-4,8,1,8,STONE[-1])
    return m


def cobbles():
    """Offset clusters of worn setts in the southeast lane."""
    m = Model(unit=.022)
    rng = Random(3441)
    for j in range(8):
        for i in range(9):
            x,z = (i-4)*10 + 5*(j%2), (j-4)*6
            if abs(x)/49 + abs(z)/30 + rng.uniform(-.26,.32) > 1 or rng.random() < .21:
                continue
            # Tops stay flush to within one cell of the road plane.
            m.box(x,-1,z,9,1,5,rng.choice(STONE[1:4]))
            m.box(x+1,-1,z+4,7,1,1,STONE[4])
    return m


def models():
    # Small houses keep a common door scale but have
    # different footprints, roof orientation, front trusses and planting.
    for name, build in [
        ("apothecary",shops.apothecary), ("sill",shops.doorway), ("interior",shops.interior),
        ("granary",shops.barn), ("smithy",shops.forge), ("gate",shops.gate),
        ("well",shops.well), ("mill",shops.mill), ("rotor",shops.rotor), ("mill_mount",shops.mill_mount),
        ("fishing",shops.fishing),
        ("pier",pier), ("cellar",cellar), ("scarecrow",scarecrow), ("trough",trough),
        ("rain_barrel",rain_barrel), ("herb_rack",rack), ("laundry",laundry),
        ("alpine",alpine), ("post",post), ("masonry",masonry), ("cobbles",cobbles),
    ]:
        yield "village/"+name, build()
    yield "village/riverside", cottage(6,18,11,27,13,TERRA,dormer=True,shutters=True)
    yield "village/north", cottage(5,16,10,25,12,STRAW,unit=.032,gable=True,chimney_side=1)
    yield "village/east", cottage(7,20,13,28,13,STRAW,unit=.032,dormer=True,chimney_side=-1)
    yield "village/se1", cottage(2,15,10,26,13,STRAW,unit=.031,gable=True,roses=True)
    yield "village/se2", cottage(3,14,10,25,12,SLATE,unit=.03,dormer=True)
    yield "village/se3", cottage(4,13,9,24,10,TERRA,unit=.027,gable=True,shutters=True)
    yield "village/bank", cottage(9,16,11,26,12,MOSS,unit=.032,chimney_side=1,roses=True)
    yield "village/corner", cottage(8,24,13,29,15,SLATE,unit=.034,dormer=True,chimney_side=-1,roses=True)
    for i in range(3):
        yield "village/quay_"+str(i), quay(i)
    for kind in ("carrot_top","cabbage","lettuce","herb","sprout","staked_tomato"):
        yield "village/"+kind, crop(kind)
    source = Path(__file__).resolve().parents[2] / "art/village_v2/full_restoration/layout.json"
    for span in json.loads(source.read_text(encoding="utf-8"))["bridges"]:
        deck,rail = bridge(span)
        name = "village/"+span["id"].lower()
        yield name, deck
        yield name+"_rails", rail
