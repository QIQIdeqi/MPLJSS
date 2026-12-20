"""MPLJSS campaign v5 original field kit. Coordinate conventions of voxel.py.
Run via build_campaign_v5.py; keyed identities do not consume gameplay RNG.
"""
import math
from random import Random
from voxel import Model
from regions import (TIMBER as W,STONE as S,SLATE as T,BRICK as B,BRASS as G,IRON as I,
                     MOSS as M,LEAF as L,ROSE,LILAC,CREAM,FLAME,disc,flower,ivy)
Y=("#65472c","#8d612e","#af7b37","#c99442","#e3b35b","#f3d18a")
RW=("#402f35","#664044","#86544c","#aa7864","#c1a087")
RED=("#672f37","#97423c","#b75240","#de7853")
R=Random
def box(m,x,y,z,dx,dy,dz,c): m.box(x,y,z,dx,dy,dz,c)
def line(m,a,b,c,w=1):m.line(a,b,c,w)
def footing(m,x,y,z,r,p):
    for h,rr in enumerate((r,r,r-1,r-2)):
        disc(m,x,y+h,z,rr,1,p[2+h%2],True)
def brick(m,x,y,z,nx,ny,d,p,seed):
    rng=R(seed); m.box(x,y,z,nx,ny,d,p[0])
    for row in range(0,ny,4):
        a=x-((row//4)%2)*3
        while a<x+nx:
            w=rng.randint(5,8); left=max(a,x); right=min(x+nx,a+w-1)
            if right>left:
                m.box(left,y+row,z,right-left,min(3,ny-row),d+int(rng.random()<.45),p[rng.choice([1,2,2,3])])
            a+=w
def timber(m,x,y,z,w,h,d,seed,p=W):
    m.box(x,y,z,w,h,d,p[1]);m.box(x,y,z+d-1,w,h,1,p[2])
    r=R(seed)
    for _ in range(max(2,h//3)):
        xx=r.randrange(x,x+w); yy=r.randrange(y,y+h);m.box(xx,yy,z+d-1,1,min(h+y-yy,r.randint(2,6)),1,r.choice((p[1],p[3])))
def roof(m,x0,x1,z0,z1,eave,p):
    # Split front/back pitches with individually coursed shingles; ridge along X.
    zmid=(z0+z1)//2
    for z in range(z0,z1+1):
        y=eave+min(z-z0,z1-z);m.box(x0,y-1,z,x1-x0+1,2,1,p[1])
        for x in range(x0,x1+1):
            ix=(x+24+(z//3%2)*2)//4; ny=(z-z0)//3
            ci=(ix*31+ny*71+(ix%5)*(ny%4)*19)%8
            m.cell(x,y,z,p[2 if ci<2 else 3 if ci<5 else 4])
            if z%3==0 and x%4==0: m.cell(x,y,z,p[1])
    m.box(x0-1,eave+(z1-z0)//2,zmid-1,x1-x0+3,2,3,p[2])
def grass(m,x,y,z,p,rng):
    for _ in range(5):
        xx=x+rng.randint(-3,3); zz=z+rng.randint(-3,3); h=rng.randint(1,5)
        line(m,(xx,y,zz),(xx+rng.choice((-1,0,1)),y+h,zz),p[rng.choice((1,2,3))])
def cote():
    m=Model(.041); p=W
    for x in (-8,6):
        for z in (-6,5):
            footing(m,x,0,z,3,T);timber(m,x-1,4,z-1,3,18,3,x*z,p)
    for z in (-6,5):
        m.box(-9,17,z-1,18,3,3,p[1])
        line(m,(-7,11,z),(0,18,z),p[3],2);line(m,(0,18,z),(7,11,z),p[3],2)
    for y in range(20,32):
        m.box(-9,y,-7,18,1,14,p[2+(y//2)%2])
    # nest-holes on two floors; protruding perches, iron strap nails.
    for x in (-6,-1,4):
        for y in (22,27):
            m.box(x,y,6,3,3,1,I[0]);m.box(x-1,y-1,6,5,1,3,p[4]);m.cell(x,y-1,8,p[5])
    for x in (-9,7):timber(m,x,20,6,2,12,2,x,p)
    roof(m,-12,11,-10,9,32,Y)
    for a in (-9,8):m.box(a,41,-1,1,3,2,p[4])
    disc(m,-2,0,0,4,3,Y[3],True);m.box(-6,1,0,9,1,1,Y[1])
    return m
def woven():
    m=Model(.04)
    for x in (-12,0,11):
        timber(m,x,0,-1,2,10 if x==0 else 12,2,x+23);m.cell(x,12 if x else 10,0,W[4])
    for row in range(1,9):
        y=row
        for x in range(-12,13):
            z=round(math.sin(x*.37+row*math.pi)) + (0 if row%2 else 1)
            m.cell(x,y,z,(W[3],W[2],W[4],W[3])[row%4])
    for x in (-9,6):
        line(m,(x,0,1),(x+2,11,1),L[1]);line(m,(x+2,8,1),(x+5,10,1),L[2]);m.ellipsoid(x+4,10,1,2,1,1,L[3])
    return m
def daisies():
    m=Model(.014)
    for x,z,h in ((-3,0,7),(3,1,11),(0,-2,6)):
        line(m,(x-1,0,z),(x,h,z),L[2]);m.box(x-2,h//2,z,3,1,1,L[3])
        # White petals remain separate in plan silhouette.
        for dx,dz in ((1,0),(-1,0),(0,1),(0,-1)): m.box(x+dx*2,h,z+dz*2,2,1,2,"#eadcba")
        m.cell(x+1,h+1,z+1,Y[4])
    grass(m,1,0,1,L,R(9));return m
def hoist():
    m=Model(.044)
    for x in (-8,7):
        for z in (-6,5):footing(m,x,0,z,3,T)
    # The traction frame bears on both skids, not four disconnected feet.
    for z in (-6,5):
        m.box(-9,3,z-1,19,2,3,RW[2])
        m.box(6,5,z-1,3,7,3,RW[2]);m.box(5,8,z-2,5,1,4,I[1])
        line(m,(-3,14,z),(7,7,z),RW[3],2)
    m.box(5,4,-6,3,2,13,RW[1])
    # Masonry and timber work independently; boom and counterweight, open wheel.
    brick(m,-10,3,-6,7,25,9,T,64)
    for z in (-4,4):
        timber(m,-5,3,z,3,33,2,54+z,RW);line(m,(-4,20,z),(8,33,z),RW[2],2)
        m.box(-7,32,z,18,3,2,RW[3])
        for x in (-5,6):m.box(x,32,z+1,2,3,1,I[1])
    m.box(-6,32,-4,17,3,9,RW[2]);m.box(7,31,-5,2,5,11,I[2])
    for j in range(120):
        a=math.tau*j/120; m.box(round(-2+6*math.cos(a)),round(13+6*math.sin(a)),6,2,2,2,RW[3])
    for k in range(8):
        a=k*math.pi/4;line(m,(-1,14,7),(round(-1+6*math.cos(a)),round(14+6*math.sin(a)),7),RW[2])
    m.box(-3,12,-3,4,4,12,I[2]); m.cell(-1,14,9,G[2])
    line(m,(8,31,0),(8,18,0),G[1]);m.box(7,18,-1,3,2,2,I[2]);m.box(8,15,0,1,4,2,I[3]);m.box(8,14,0,3,2,2,I[2]);m.cell(10,16,0,I[3])
    ivy(m,-8,24,4,16,72);return m
def rubble():
    m=Model(.041)
    for i,(x,w,h) in enumerate(((-12,7,13),(-5,5,7),(0,6,4),(6,6,2))):
        brick(m,x,0,-3,w,h,5,T,44+i)
    for x,h in ((-2,9),(10,11)):
        timber(m,x,0,3,2,h,2,4+x,RW);m.cell(x,h,4,I[0])
    line(m,(-2,2,4),(10,9,4),RW[2],2);line(m,(-2,8,4),(10,2,4),RW[1],2)
    for x in (-9,-3,5,8):m.box(x,0,4,3,2,2,B[2])
    return m
def rope():
    m=Model(.016)
    for j in range(100):
        a=j*math.tau/100
        m.box(round(1+4*math.cos(a)),int(j>70),round(2.5*math.sin(a)),2,1,1,Y[1+(j//10)%3])
    line(m,(-2,0,-1),(-6,0,1),Y[3]);line(m,(-3,0,4),(4,1,6),I[2]);m.box(3,0,5,2,3,3,I[3]);return m
def sundial():
    m=Model(.035)
    footing(m,0,0,0,10,S);disc(m,0,4,0,8,3,S[3],True);disc(m,0,7,0,6,15,S[2],True)
    for x in (-5,4):
        for z in (-5,4):m.box(x,7,z,2,15,2,S[4])
    m.box(-3,9,6,6,10,1,S[1]);m.box(-2,10,7,4,8,1,S[3]);m.cell(-1,14,8,G[3])
    for y,rr in ((22,7),(23,8),(24,9),(25,10),(26,11),(27,11),(28,10)):disc(m,0,y,0,rr,1,S[3+y%2],True)
    for i in range(12):
        a=i*math.tau/12; xx,zz=round(8*math.cos(a)),round(8*math.sin(a))
        m.box(xx,29,zz,1,1,2,G[3]);m.cell(round(7*math.cos(a)),29,round(7*math.sin(a)),G[1])
    for x in range(-5,6):m.box(x,29,0,1,x+6,1,G[2 if x%3 else 3]);m.cell(x,35+x,0,G[4])
    ivy(m,-5,24,6,15,259);return m
def balusters():
    m=Model(.041)
    for y,w in ((0,5),(1,5),(2,4),(9,4),(10,5)):m.box(-12,y,-w//2,25,1,w,S[2 if y%2==0 else 4])
    for x in (-12,-6,0,6,11):
        for y,w in ((3,3),(4,2),(5,2),(6,3),(7,3),(8,2)):m.box(x-w//2,y,-w//2,w,1,w,S[3 if y%4 else 2])
    m.box(-12,2,-2,4,11,4,S[3]);disc(m,-10,12,0,3,2,S[4],True);m.ellipsoid(-10,16,0,4,4,4,L[2]);m.ellipsoid(-10,17,-1,3,3,3,L[3]);ivy(m,9,11,2,9,19)
    return m
def petals():
    m=Model(.016)
    line(m,(-5,0,-1),(5,4,2),L[1])
    for i in range(5):flower(m,-4+i*2,1+i%2,i%3,LILAC)
    m.box(4,4,2,4,1,2,L[3]);m.cell(6,0,-3,LILAC[2]);return m
def oratory():
    m=Model(.045)
    footing(m,0,0,0,9,T);brick(m,-7,4,-5,14,13,9,T,31)
    for x in (-7,4):brick(m,x,17,-5,3,13,9,T,43+x)
    brick(m,-4,17,-5,8,14,3,T,39)
    # Dark hollow niche with stepped voussoirs, no black decal.
    for x,h in ((-4,3),(-3,2),(-2,1),(1,1),(2,2),(3,3)):m.box(x,28-h,2,1,h+3,2,T[3])
    m.box(-8,30,-6,16,2,12,T[3]);roof(m,-9,8,-7,7,32,T)
    for z in range(-3,3):m.box(-1,20,z,2,2,2,G[1])
    m.box(-2,22,-1,4,2,3,Y[1]);m.box(-1,24,-1,2,4,2,FLAME[2])
    line(m,(6,26,0),(9,29,0),RW[3],2);line(m,(7,30,0),(11,30,0),I[2]);line(m,(11,30,0),(11,26,0),I[2])
    m.box(10,23,-1,3,3,3,Y[3]);m.box(9,26,-2,5,1,5,I[1]);m.box(9,22,-2,5,1,5,I[2])
    for i in range(5):m.box(-7+i%2,13-i,5,2,1,1,RED[1+i%2])
    return m
def ridge():
    m=Model(.040)
    for i,(x,w,h) in enumerate(((-12,8,5),(-4,7,7),(3,6,9),(8,5,10))):
        for y in range(0,h,2):
            m.box(x-(y//2%2),y,-3,w+(y//2%2),2,5+(i+y)%2,T[(i+y//2)%3+1])
        m.box(x-1,h,-4,w+1,1,7,T[4])
    line(m,(4,1,1),(9,9,0),M[1]);return m
def cairn():
    m=Model(.017)
    for y,rr,h in ((0,5,2),(2,4,3),(5,3,2),(7,2,2),(9,1,2)):
        disc(m,0 if y%2 else -1,y,0,rr,h,T[1+(y%3)],True)
    m.box(-1,6,-3,4,1,2,RED[2]);m.box(1,5,-3,3,1,2,RED[3]);m.box(3,4,-3,3,1,1,RED[2]);return m
def bellpost():
    m=Model(.042)
    footing(m,0,0,0,9,T);brick(m,-7,4,-5,14,14,10,B,82)
    m.box(-8,18,-6,16,2,12,T[3])
    for x in (-7,5):
        for z in (-4,4):timber(m,x,20,z,2,13,2,43+x+z,RW)
    roof(m,-10,9,-8,7,34,T)
    for z in (-4,4):
        m.box(-7,32,z,14,2,2,RW[3]);line(m,(-7,28,z),(-3,33,z),RW[2]);line(m,(7,28,z),(3,33,z),RW[2])
    # Bell silhouette, flared lip and clapper in open chamber.
    line(m,(0,35,0),(0,30,0),I[2],2)
    for y,r in ((31,1),(30,2),(29,2),(28,3),(27,3),(26,3),(25,4),(24,5)):disc(m,0,y,0,r,1,G[2+y%2],True)
    m.box(-1,22,0,2,2,2,I[2]);m.box(-4,10,6,8,6,1,I[1]);m.box(-3,11,7,6,4,1,G[2]);m.box(-2,12,8,4,1,1,G[4])
    line(m,(4,31,0),(4,16,2),Y[1]);return m
def drain():
    m=Model(.040)
    brick(m,-12,0,-3,25,6,6,B,52);m.box(-13,6,-4,26,2,8,T[3])
    for x in range(-11,13,4):
        m.box(x,8,-1,1,4,1,I[1]);m.box(x-1,12,-1,3,2,1,I[2]);m.cell(x,14,-1,I[3])
    m.box(-11,10,-1,22,1,1,I[2]);m.box(-4,0,4,10,1,4,I[0])
    for x in range(-4,7,2):m.box(x,1,4,1,1,4,I[2])
    return m
def shingles():
    m=Model(.016)
    for z,w in enumerate((4,6,8,10,10,7,4)):m.box(-5,0,z-4,w,2,1,T[1+int(z>3)])
    for z,w in enumerate((3,5,7,7,5,3)):m.box(-1,2+(z>2),z-2,w,1,1,T[3])
    m.box(2,4,1,2,1,3,B[2]);m.cell(3,5,2,I[2]);m.box(-4,0,6,3,1,2,T[2]);return m

KITS={
    "greyford_01":(cote,woven,daisies),
    "trade_road_02":(hoist,rubble,rope),
    "manor_03":(sundial,balusters,petals),
    "pilgrimage_04":(oratory,ridge,cairn),
    "capital_05":(bellpost,drain,shingles),
}
ROLES=("landmark","boundary","verge")
