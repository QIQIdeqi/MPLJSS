"""Landmarks at the river, market and apothecary. Grid origins match layout.json."""
from math import cos, pi, sin
from random import Random

from voxel import Model
import greyford_roofs
from greyford_market import alembic, gate_finish, well_finish
from village_arch import (
    AMBER, BLOOMS, BRASS, COAL, COPPER, DARK_STONE, EDGE, GLASS, GLINT, GOLD,
    HONEY, INK, IRON, JOIST, LEAVES, LIME, OAK, PLASTER, RED, SLATE,
    SMOKE, STONE, STRAW, TEAK, TERRA, VIOLET, bottle, chimney, counter, door,
    frame, herbs, ivy, lantern, planter_box, roof, still, window,
)


def _book(m, x, y, z):
    m.box(x-4,y,z-2,9,1,6,"#912f39")
    for side in (-1,1):
        left = x-4 if side < 0 else x+1
        m.box(left,y+1,z-2,4,1,6,PLASTER[-1])
        m.box(left+1,y+1,z-1,2,1,1,TEAK)
        m.box(left+1,y+1,z+1,3,1,1,TEAK)
    m.box(x,y+1,z-2,1,1,7,BRASS)


def _banner(m, x, y, z):
    m.box(x-11,y,z-1,22,2,2,JOIST)
    m.box(x-10,y+1,z,21,1,1,BRASS)
    for side in (-9,9):
        m.box(x+side-1,y-1,z-1,3,3,3,BRASS)
        m.cell(x+side,y+1,z+2,GLINT)
    for i in range(-7,8):
        bottom = y-16-abs(i)//2
        m.box(x+i,bottom,z,1,y-bottom,1,("#643a80" if abs(i) < 6 else "#935694"))
        m.cell(x+i,bottom,z,GLINT)
    # A squat flask over two separate sparks. Drawn at final texel size.
    for j, row in enumerate(("   ###   ", "    #    ", "   # #   ", "  #   #  ", " #     # ",
                              " # ### # ", " #     # ", "  #####  ")):
        for i,c in enumerate(row):
            if c == "#":
                m.cell(x+i-4,y-5-j,z+1,GLINT)
    m.cell(x+4,y-5,z+1,GLINT)
    m.cell(x-5,y-8,z+1,GLINT)


def apothecary():
    """Y=0 on the terrace. The opening is exactly x=-.175…+.475 in metres."""
    rng = Random(151)
    m = Model(unit=.025)
    frame(m,31,21,-18,46,rng,PLASTER[-1],foundation=8)
    roof(m,31,21,0,-18,46,24,TERRA,rng,front=False,over=4,step=3)
    chimney(m,-19,42,-19,32,rng)
    # East lean-to with boards, upright copper ties and a poured glass sign.
    m.box(29,0,-30,27,37,4,OAK)
    m.box(52,0,-29,4,10,36,STONE[1])
    for i in range(6):
        m.box(53,11,-27+5*i,2,16,4,OAK)
    m.box(52,26,-28,4,2,33,TEAK)
    m.box(52,9,-28,4,3,33,JOIST)
    m.box(52,9,-30,4,28,4,JOIST)
    for z,sign in [(-25,1),(4,-1)]:
        m.line((54,28,z),(54,36,z+8*sign),TEAK,width=2)
        m.box(52,27,z-1,4,2,3,COPPER)
        m.cell(55,28,z,GLINT)
    for y in (13,23):
        m.box(30,y,-26,22,2,8,JOIST)
        m.box(30,y+1,-18,22,1,1,EDGE)
        for x in range(33,51,5):
            bottle(m,x,y+2,-21,(VIOLET,GLASS,RED,LIME)[(x+y)%4],1+(x+y)%2)
    for x in (24,52):
        m.box(x,0,4,4,42,4,JOIST)
        m.box(x,2,5,4,38,3,TEAK)
        for y in (5,35):
            m.box(x-1,y,3,6,2,6,BRASS)
            m.cell(x+1,y+1,9,GLINT)
    m.box(20,37,3,40,4,6,JOIST)
    for i in range(10):
        y = 41+i
        m.box(22,y-1,9-i*4,39,2,4,SLATE[1])
        for x in range(22,61,5):
            m.box(x,y+1,9-i*4,min(5,61-x),1,4,rng.choice(SLATE[2:6]))
    for x in (23,39,55):
        m.box(x,38,8,3,3,3,TEAK)
        m.cell(x+1,39,11,BRASS)
    _banner(m,63,38,5)
    # Gabled hood centred over the entrance. Warm window, carved bargeboards.
    m.box(-7,41,-13,27,12,20,PLASTER[2])
    roof(m,14,10,6,-3,52,13,TERRA,rng,over=3)
    window(m,6,43,7,r=6,h=8)
    m.box(-9,39,4,30,3,7,JOIST)
    # Walkable passage, rear shutter, hinges, sill supplied as a separate
    # mesh so the production doorway alignment can be checked on both stairs.
    m.box(-7,0,-19,26,34,28,None)
    m.box(-7,0,-19,26,34,2,INK)
    m.box(-7,0,-17,26,1,27,OAK)
    for i in range(5):
        m.box(-6+i*5,1,-17,4,1,24,JOIST)
    window(m,5,13,-17,r=4,h=8)
    for x in (-11,19):
        m.box(x,0,0,4,39,10,JOIST)
        m.box(x+1,0,9,2,36,2,TEAK)
        m.box(x,1,8,4,5,3,STONE[1])
        m.box(x,28,9,4,2,2,BRASS)
    m.box(-11,34,3,34,3,8,OAK)
    m.box(-3,33,11,18,8,1,INK)
    m.box(-4,40,10,20,1,3,TEAK)
    m.box(-4,32,10,20,1,3,TEAK)
    m.box(20,33,8,5,2,8,OAK)
    lantern(m,22,25,14)
    m.box(-32,30,2,4,3,13,JOIST)
    m.box(-32,31,12,4,2,3,BRASS)
    m.cell(-31,32,15,GLINT)
    lantern(m,-30,23,13)
    for y in (6,26):
        m.box(-7,y,-12,1,2,17,IRON)
        m.cell(-6,y+1,4,GLINT)
    # Western counter, open ledger, eastern copper alembic.
    window(m,-20,17,3,r=6,h=12)
    window(m,-31,16,-16,side=-1,h=13)
    counter(m,-29,0,4,18,7)
    _book(m,-16,11,8)
    bottle(m,-26,11,8,VIOLET)
    bottle(m,-22,11,7,LIME)
    counter(m,27,0,-2,25,11)
    still(m,39,11,4)
    bottle(m,29,11,5,GLASS)
    bottle(m,33,11,5,VIOLET)
    herbs(m,29,34,8,4,6,rng)
    planter_box(m,50,0,9,10,rng)
    # Wisteria is weighted to the porch corners to frame rather than cover the entry.
    for lo,hi in [(-34,-13),(29,36),(48,56)]:
        for x in range(lo,hi,3):
            z = 8 if x < 0 else 12
            m.ellipsoid(x,44,z,4,rng.randint(2,4),3,rng.choice(LEAVES[1:4]))
            ivy(m,x,44,z+1,rng.randint(6,13 if x > 0 else 18),rng,True)
            m.box(x-1,46,z+1,3,2,2,rng.choice(BLOOMS[3:]))
    alembic(m)
    m.shadow_shell = True
    return m


def doorway():
    m = Model(unit=.025)
    m.box(-13,0,-3,26,1,6,STONE[4])
    for i in (-12,-6,0,6):
        m.box(i,0,2,5,1,1,STONE[2])
    return m


def interior():
    """A cutaway room. Interior feet, workbench and captain keep gameplay anchors."""
    rng = Random(2982)
    m = Model(unit=.025)
    m.box(-41,-4,-46,87,4,60,DARK_STONE)
    for x in range(-41,46,4):
        paint = rng.choice([TEAK, "#a75e3f", "#b66a44", "#be7950"])
        m.box(x,0,-46,min(4,46-x),1,60,paint)
        for z in (-37+(x%3)*8, -16+(x%3)*8):
            if z < 10:
                m.box(x,0,z,3,1,1,OAK)
    # Back wall: shelving to the left, inset drying rack to the right.
    m.box(-41,1,-46,87,45,4,PLASTER[1])
    m.box(-41,42,-47,87,5,6,JOIST)
    m.box(-41,45,-46,87,2,6,TEAK)
    m.box(-41,1,-43,87,6,2,OAK)
    for x in (-41,-12,14,42):
        m.box(x,1,-43,4,43,4,JOIST)
        m.box(x+1,8,-39,2,31,1,TEAK)
        m.box(x,37,-39,4,3,2,BRASS)
    for sign in (-1,1):
        x = -41 if sign < 0 else 42
        for i in range(14):
            top = max(5,44-i*4)
            z = -42+i*4
            m.box(x,1,z,4,top,4,PLASTER[1])
            m.box(x,top,z,4,2,4,TEAK)
            if i % 4 == 0:
                m.box(x,1,z,4,top,2,JOIST)
    # Amber shelf lit from the side. Cork necks remain one voxel wide.
    m.box(-37,1,-42,25,39,4,SMOKE)
    for y in (7,17,27,37):
        m.box(-37,y,-39,25,2,6,TEAK)
        m.box(-37,y+1,-33,25,1,1,EDGE)
        if y < 37:
            for x in range(-34,-12,5):
                bottle(m,x,y+2,-36,rng.choice((GLASS,LIME,RED,VIOLET)),rng.choice((1,1,2)))
    window(m,3,18,-42,r=8,h=17)
    # Keep the herb silhouettes separate even in direct afternoon sunlight.
    m.box(18,11,-42,24,28,2,SMOKE)
    for x in range(18,42,4):
        m.box(x,13,-40,3,25,1,JOIST)
    for y in (18,38):
        m.box(18,y,-40,24,2,4,OAK)
        m.box(18,y+1,-36,24,1,1,TEAK)
    for x in (19,39):
        m.box(x,35,-37,2,4,2,COPPER)
        m.cell(x,37,-35,GLINT)
    counter(m,19,1,-42,22,6)
    herbs(m,21,37,-36,4,5,rng)
    bottle(m,22,12,-39,LIME)
    bottle(m,26,12,-38,GLASS)
    bottle(m,30,12,-39,VIOLET,2)
    planter_box(m,32,12,-39,8,rng)
    for x in (-10,15):
        m.box(x,38,-40,2,2,10,TEAK)
        lantern(m,x,30,-31)
    # Rug running through the doorway, dark at the edges and below the desk.
    m.box(-12,0,-26,36,1,34,"#573042")
    m.box(-11,0,-25,34,1,32,"#cf8641")
    m.box(-10,0,-24,32,1,30,"#a73c43")
    for x in (-8,19):
        for z in range(-21,4,5):
            m.box(x,0,z,2,1,2,HONEY)
    for side in (-1,1):
        m.line((6,0,-20),(6+11*side,0,-9),HONEY)
        m.line((6+11*side,0,-9),(6,0,2),HONEY)
    # The living book already occupies the middle of the desk at (-.65,-.64).
    # Set a runner under its feet (.36 m) and leave the nameplate and page
    # silhouette unobstructed. The big copper still lives outside on the stall.
    counter(m,-37,1,-32,24,9)
    indigo = "#2c3552"
    m.box(-33,12,-31,15,1,10,indigo)
    m.box(-33,9,-22,15,4,1,indigo)
    for x in (-32,-20):
        m.box(x,12,-31,1,1,10,BRASS)
        m.box(x,9,-22,1,4,1,BRASS)
    m.box(-31,13,-29,11,2,7,JOIST)
    m.box(-31,14,-29,11,1,7,"#70404b")
    for x in (-31,-21):
        m.cell(x,14,-23,GLINT)
    for x in range(-31,-19,2):
        m.cell(x,8,-22,HONEY)
    for x in (-27,-25):
        m.cell(x,11,-22,BRASS)
    m.cell(-26,12,-22,GLINT)
    m.cell(-26,10,-22,GLINT)
    # Wax seal, porcelain inkwell and pale quill on the left. Two glass
    # vials and a rolled, bound receipt against the right drawer.
    m.box(-37,12,-29,4,3,4,SLATE[1])
    m.box(-37,14,-29,4,1,4,BRASS)
    m.box(-36,15,-28,2,1,2,INK)
    m.line((-36,15,-28),(-37,22,-30),PLASTER[-1])
    m.box(-36,18,-29,1,4,1,"#faf0cd")
    m.box(-38,19,-30,1,4,1,"#d1aa84")
    m.box(-36,12,-25,2,1,2,"#b53842")
    bottle(m,-16,12,-30,GLASS,2)
    bottle(m,-15,12,-27,VIOLET)
    m.box(-18,12,-25,6,2,2,PLASTER[-1])
    m.box(-16,12,-25,1,2,2,TERRA[2])
    m.cell(-16,14,-24,GLINT)
    for x in (-37,-12,14,42):
        m.box(x,0,11,3,5,3,OAK)
        m.box(x,4,11,3,1,3,EDGE)
    m.box(-41,0,11,34,3,3,JOIST)
    m.box(19,0,11,27,3,3,JOIST)
    return m


def _sack(m,x,y,z,c):
    m.box(x-4,y,z-3,9,6,7,c)
    m.box(x-5,y+2,z-2,11,3,5,c)
    m.box(x-4,y+1,z-4,9,4,9,c)
    m.box(x-3,y+6,z-2,7,1,5,HONEY)
    m.box(x-1,y+7,z-1,3,1,3,OAK)
    m.box(x-2,y+8,z-1,5,1,3,PLASTER[-1])
    m.box(x-3,y+1,z+4,2,4,1,HONEY)


def barn():
    rng = Random(167)
    m = Model(unit=.036)
    frame(m,37,28,0,35,rng,PLASTER[2],foundation=6)
    roof(m,37,28,0,0,35,21,STRAW,rng,step=3,over=5)
    # The loader's loft, pulleys and projecting cross-beam above the twin doors.
    m.box(-7,35,28,14,12,2,SMOKE)
    for x in range(-6,6,3):
        m.box(x,36,30,2,10,1,OAK)
    for d in (-1,1):
        m.line((0,36,31),(5*d,45,31),TEAK,width=2)
    m.box(-1,47,27,3,3,13,JOIST)
    m.box(-1,47,38,3,3,2,EDGE)
    m.box(0,24,37,1,23,1,HONEY)
    m.box(-1,22,36,3,3,3,IRON)
    m.cell(0,23,39,GLINT)
    # Deep opening with several individually bound stacks of deliveries.
    m.box(-26,0,8,52,29,23,None)
    m.box(-26,0,8,52,29,2,INK)
    for z in range(10,31,4):
        m.box(-27,0,z,54,2,4,rng.choice([OAK, JOIST, TEAK]))
    for side in (-1,1):
        x = -36 if side < 0 else 27
        for i in range(3):
            m.box(x+i*3,2,29,3,27,2,(OAK,TEAK,JOIST)[i])
        for y in (5,24):
            m.box(x,y,31,9,2,1,IRON)
            m.cell(x+3,y,32,GLINT)
        m.line((x,6,31),(x+8,23,31),JOIST,width=2)
        for y in (15,27):
            m.box(37*side-1,y,-28,3,2,56,OAK)
        for z in (-16,16):
            window(m,side*37,15,z,r=5,h=9,side=side,glowing=False)
        for z in range(-24,23,12):
            m.box(37*side-1,6,z,3,27,3,JOIST)
    m.box(-31,29,27,62,4,6,JOIST)
    m.box(-31,31,32,62,1,1,EDGE)
    for x in (-28,26):
        m.box(x,1,26,3,31,5,JOIST)
        m.box(x,27,30,3,3,7,TEAK)
        lantern(m,x+1,19,35)
    for j in range(2):
        for x in range(4):
            _sack(m,-19+x*12,2,15+j*10,rng.choice([EDGE,"#d69754","#d4a35e"]))
        for x in (-12,0,13):
            _sack(m,x,10,15+j*9,rng.choice(["#d69754","#eabd73"]))
        _sack(m,-6,18,15+j*9,"#d7a45d")
    for i in range(4):
        m.box(39,0,-22+i*11,2,26,2,OAK)
    # Slatted annex over the timber stock at the east side.
    for i in range(6):
        m.box(36+2*i,29-i,-25,2,2,43,rng.choice(SLATE[2:5]))
    for z in (-22,13):
        m.box(45,0,z,3,26,3,JOIST)
        m.box(45,23,z,3,2,3,BRASS)
    # Split logs sit crosswise under the shed with sawn ends facing the lane.
    # Step the rows back so that the light catches the top row at the gate.
    m.box(39,0,-19,8,2,31,JOIST)
    for j in range(3):
        y = 2 + j*4
        for i in range(8-j):
            z = -19+2*j+i*4
            end = 46 - rng.choice((0,0,1,2))
            m.box(39,y,z, end-38,4,3,JOIST)
            m.box(39,y+1,z-1,end-38,2,5,OAK)
            m.box(end,y+1,z,1,2,3,rng.choice((TEAK,EDGE,HONEY)))
            m.cell(end,y+1,z+1,OAK)
    for z,sign in [(-21,1),(14,-1)]:
        m.line((46,16,z),(46,23,z+7*sign),TEAK,width=2)
        m.box(45,12,z-1,3,2,3,COPPER)
        m.cell(47,13,z,GLINT)
    m.box(45,23,14,3,2,7,OAK)
    lantern(m,45,16,19)
    greyford_roofs.granary(m)
    m.shadow_shell = True
    return m


def forge():
    m = Model(unit=.034)
    rng = Random(79)
    frame(m,33,23,-13,33,rng,PLASTER[0])
    roof(m,33,23,0,-13,33,18,SLATE,rng,front=False,over=4)
    chimney(m,16,30,-9,31,rng)
    m.box(0,3,-8,31,27,20,INK)
    # An arc of firebrick surrounds a recessed red-hot hearth.
    for j in range(6):
        draw = max(0,(j-3)*3)
        for x in range(0,31,5):
            m.box(x,3+4*j,8,5,4,4,rng.choice(STONE))
        m.box(4+draw,3+4*j,4,23-2*draw,4,9,None)
        m.box(4+draw,3+4*j,4,23-2*draw,4,1,"#7b3025")
    for i in range(5,26):
        height = rng.randint(3,9) + (5 if i in range(10,15) else 0)
        m.box(i,6,6,1,height,3,COAL)
        m.box(i,6,9,1,height//2,1,AMBER)
        m.box(i,6,10,1,height//3,1,GOLD)
    m.box(2,3,9,28,3,7,DARK_STONE)
    m.box(1,5,9,30,2,7,STONE[2])
    m.box(4,7,13,23,1,1,IRON)
    for i in range(4,28,4):
        m.box(i,7,13,1,5,1,IRON)
        m.cell(i,11,14,BRASS)
    window(m,-19,14,10,r=6,h=11)
    window(m,-33,12,-16,r=6,h=11,side=-1)
    window(m,33,11,-22,r=6,h=11,side=1)
    # Copper sheets, rake and tongs on a narrow rail.
    m.box(-11,27,12,15,2,3,OAK)
    for x in (-9,-5,-1,3):
        m.box(x,14,14,1,14,1,IRON)
        m.box(x-1,23,14,3,2,2,BRASS)
        m.box(x-1,13,14,3,4,2,IRON)
    # Squat cast block, hot rim and octagonal quenching trough.
    m.box(-26,0,12,12,8,9,OAK)
    m.box(-27,6,11,14,2,11,IRON)
    m.box(-25,8,13,10,3,7,IRON)
    m.box(-29,11,12,18,3,9,SLATE[2])
    m.box(-28,13,12,17,1,9,SLATE[-1])
    m.box(-31,12,13,3,2,7,SLATE[3])
    m.box(-22,14,16,9,1,2,COAL)
    m.box(-35,26,8,3,3,12,TEAK)
    lantern(m,-34,19,18)
    # Slender, raised flue with a course of gold-coloured bands.
    chimney(m,16,60,-9,11,rng)
    m.box(11,64,-14,10,2,10,COPPER)
    m.box(12,65,-13,8,1,8,BRASS)
    greyford_roofs.smithy(m)
    m.shadow_shell = True
    return m


def mill():
    """Wall under the bearing is local z=0. The wheel has its own rigid pivot."""
    rng = Random(131)
    m = Model(unit=.027)
    frame(m,23,14,-14,34,rng,PLASTER[2])
    roof(m,23,14,0,-14,34,16,TERRA,rng,front=False,over=3)
    chimney(m,-13,30,-19,24,rng)
    door(m,-13,0,h=24,r=5)
    window(m,0,12,0,r=4,h=9)
    window(m,-23,10,-15,side=-1)
    window(m,23,12,-14,side=1)
    for side in (-1,1):
        m.box(23*side-1,33,-20,3,2,12,JOIST)
        m.box(23*side-1,38,-16,3,4,4,OAK)
        m.box(23*side-1,39,-15,3,2,2,GOLD)
    for i in (6,12,18):
        m.box(i,6,0,2,25,1,JOIST)
    m.box(-23,26,0,2,2,7,TEAK)
    lantern(m,-22,18,5)
    m.box(-23,-8,-28,46,8,28,STONE[0])
    for i in range(-22,22,6):
        m.box(i,-6,0,5,6,1,rng.choice(STONE[:3]))
    greyford_roofs.watermill(m)
    m.shadow_shell = True
    return m


def rotor():
    # Distinct inner/outer rims, spokes, bucket blades and rivets. The front
    # centre is (0,0,0); the shaft passes through a 2-cell axle sleeve.
    m = Model(unit=.0178)
    for z in (-15,-3):
        for u in range(-24,24):
            for v in range(-24,24):
                r = ((u+.5)**2+(v+.5)**2)**.5
                if 17 < r < 22:
                    m.box(u,v,z,1,1,3,TEAK if r < 21 else JOIST)
                if 20 < r < 21:
                    m.cell(u,v,z+3,EDGE)
        for i in range(8):
            dx,dy = cos(i*pi/4), sin(i*pi/4)
            m.line((0,0,z+1),(round(19*dx),round(19*dy),z+1),OAK,width=3)
            m.cell(round(19*dx),round(19*dy),z+3,BRASS)
        m.box(-4,-4,z,8,8,4,JOIST)
        m.box(-3,-3,z+3,6,6,2,BRASS)
        m.box(-2,-2,z+4,4,4,2,IRON)
    for i in range(16):
        dx,dy = cos(i*pi/8),sin(i*pi/8)
        for z in range(-15,0):
            m.line((round(19*dx),round(19*dy),z),(round(23*dx),round(23*dy),z),
                   (OAK, TEAK, OAK, JOIST)[i%4],width=2)
        m.box(round(22*dx)-1,round(22*dy)-1,-15,2,2,14,EDGE if i%2 else OAK)
    return m


def mill_mount():
    """The wheel's fixed axle has a local bearing at z=0 and a trestle at z=.4."""
    m = Model(unit=.02)
    m.box(-4,-4,-1,8,8,3,JOIST)
    m.box(-3,-3,2,6,6,1,IRON)
    m.box(-1,-1,1,2,2,23,IRON)
    for side in (-1,1):
        m.line((side*2,0,20),(side*9,-21,20),OAK,width=3)
        m.line((side*1,0,21),(side*9,-20,21),EDGE)
        m.box(side*9-2,-23,18,4,5,5,DARK_STONE)
        m.box(side*9-2,-20,18,4,1,5,STONE[3])
    m.box(-4,-3,18,8,6,5,JOIST)
    m.box(-3,-2,23,6,5,1,BRASS)
    m.box(-1,-1,24,2,2,1,GLINT)
    return m


def fishing():
    rng = Random(31)
    m = Model(unit=.029)
    frame(m,19,12,-12,30,rng,OAK,foundation=4)
    roof(m,19,12,0,-12,30,14,SLATE,rng,front=False)
    window(m,19,10,-13,r=4,h=8,side=1)
    window(m,-19,10,-13,r=4,h=8,side=-1)
    m.box(-16,3,-10,32,22,13,None)
    m.box(-16,3,-11,32,22,2,SMOKE)
    m.box(-16,3,-9,32,1,13,TEAK)
    window(m,-7,11,-9,r=5,h=8)
    counter(m,-15,3,-3,22,7)
    for x in (-12,-8,1):
        bottle(m,x,14,2,rng.choice((GLASS,LIME,VIOLET)))
    # Folded bobber rope, a brass pulley and a diamond-mesh fishing net.
    for x in range(4,19):
        drop = round(6*sin((x-4)*pi/14))
        m.cell(x,25-drop,4,HONEY)
        for y in range(17-drop,25-drop):
            if (x+y)%4 == 0 or (x-y)%4 == 0:
                m.cell(x,y,4,"#e8c287")
        if x%3 == 0:
            m.box(x,16-drop,4,1,2,1,IRON)
    m.box(-20,24,-2,3,2,10,OAK)
    lantern(m,-19,16,6)
    greyford_roofs.wharf(m)
    m.shadow_shell = True
    return m


def well():
    m = Model(unit=.025)
    rng = Random(100)
    for x in range(-13,13):
        for z in range(-11,11):
            r = ((x+.5)**2 + ((z+.5)*1.2)**2)**.5
            if r < 10:
                m.box(x,1,z,1,7,1,"#146671")
                if rng.random() < .05:
                    m.cell(x,7,z,GLASS[1])
            elif r < 12.6:
                for j in range(4):
                    m.box(x,j*3,z,1,3,1,STONE[(x//5+z//5+j)%4])
            if 9.2 <= r <= 13:
                m.box(x,12,z,1,2,1,STONE[4] if x%5 else STONE[3])
    for x in (-11,8):
        m.box(x,12,-2,3,21,4,JOIST)
        m.box(x+1,14,2,1,17,1,TEAK)
        m.box(x,27,-2,3,2,5,BRASS)
    m.box(-15,22,-1,30,2,2,TEAK)
    m.box(-3,21,-2,6,4,4,HONEY)
    m.box(0,9,2,1,15,1,EDGE)
    m.box(15,18,-1,1,6,2,IRON)
    m.box(15,18,-1,4,2,2,EDGE)
    roof(m,14,7,0,0,30,6,SLATE,rng,front=False,loft=False,over=2)
    well_finish(m)
    m.shadow_shell = True
    return m


def gate():
    """Carved frame, flanking standing stones and light-filled beveled inlay."""
    m = Model(unit=.03125)
    rng = Random(608)
    for sign in (-1,1):
        x = sign*20
        m.box(x-2,0,-3,5,60,6,OAK)
        m.box(x-1,0,3,2,58,1,TEAK)
        m.box(x-4,0,-5,9,12,10,STONE[1])
        m.box(x-4,10,-5,9,2,10,STONE[3])
        m.box(x-3,12,-4,7,2,8,BRASS)
        m.line((x,46,0),(x-11*sign,56,0),JOIST,width=3)
        m.line((x,46,2),(x-11*sign,56,2),TEAK,width=2)
        for y in (45,55,60):
            m.box(x-3,y,-4,7,2,8,BRASS)
            m.cell(x,y,4,GLINT)
        # Chiselled rune stone with a bright diamond and split tail.
        x = sign*33
        for j in range(11):
            span = min(8,14-j)
            m.box(x-span,j*4,-5,span*2+1,4,10,rng.choice(STONE[:3]))
            m.box(x-span+2,j*4,5,span*2-3,4,1,"#465565")
        m.box(x-9,0,-7,19,6,14,DARK_STONE)
        m.box(x-8,5,-6,17,3,12,STONE[3])
        m.box(x-7,8,-6,15,3,12,STONE[1])
        runes = [(0,34),(-5,26),(0,20),(5,26),(0,34),(0,36)]
        for a,b in zip(runes,runes[1:]):
            m.line((x+a[0],a[1],6),(x+b[0],b[1],6),"#66dfed!")
        for i in (-1,1):
            m.line((x,15,6),(x+i*4,19,6),"#66dfed!")
        m.box(x,12,6,1,8,1,"#8efafb!")
        m.box(x-1,25,6,3,3,1,"#deffeb!")
        m.box(x-4,41,-5,9,3,10,STONE[-1])
        m.box(x-2,44,-3,5,2,6,BRASS)
        ivy(m,x-6*sign,37,5,11,rng)
        m.box(19 if sign > 0 else -34,56,-2,15,3,4,TEAK)
        lantern(m,x,49,3)
    m.box(-27,55,-4,54,5,8,JOIST)
    m.box(-28,58,-4,56,2,8,EDGE)
    m.box(-24,60,-2,48,1,4,TEAK)
    for x in (-22,-18,18,22):
        m.box(x-1,54,-5,2,7,10,BRASS)
        m.cell(x,58,5,GLINT)
    m.box(-4,53,-5,8,9,10,COPPER)
    m.box(-3,54,5,6,7,1,IRON)
    m.box(-1,56,6,2,3,1,"#89dfce!")
    # The veil and arch use the original StableShadow across the opening.
    gate_finish(m)
    return m
