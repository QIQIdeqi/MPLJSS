#!/usr/bin/env python3
"""Compile authored front/side depth plates into editable VOX, native Godot mesh and a matched HD2D sprite."""
import argparse, json, math, struct, subprocess, sys, tempfile, shutil
from pathlib import Path
from PIL import Image, ImageDraw

IDS = ("greyford_01", "trade_road_02", "manor_03", "pilgrimage_04", "capital_05")
def main():
    p = argparse.ArgumentParser()
    p.add_argument("step", choices=["concept","bake","check"])
    p.add_argument("--repo", type=Path, default=Path(__file__).resolve().parents[4])
    p.add_argument("--source-engine", type=Path, help="read-only alternate source for the project's existing voxel toolchain")
    p.add_argument("--godot", default="godot")
    a=p.parse_args(); root=a.repo.resolve()
    source=root/"05_Art/ArtSource/world_event_sites"
    eng=(a.source_engine or (root/"02_Prototype/AlchemyGodot")).resolve()
    out=root/"02_Prototype/AlchemyGodot"
    models=out/"art/hd2d/models/campaign_v5"
    sprites=out/"art/world_event_sites"
    plates=json.loads((source/"site-plates.json").read_text())
    assert list(plates)==list(IDS)
    if a.step=="concept":
        for key,q in plates.items(): plate_svg(q,source/(key+".svg"))
        return
    sys.path.insert(0,str(eng/"tools/hd2d"))
    from voxel import Model,bake
    with tempfile.TemporaryDirectory() as temp:
        t=Path(temp); catalog={}; sprites.mkdir(parents=True,exist_ok=True)
        for key,q in plates.items():
            # Only accept an up-to-date, serialized 2D approval plate. Paint and dimensions live in the plate declaration.
            ref=t/(key+".svg"); plate_svg(q,ref)
            if not (source/(key+".svg")).exists() or ref.read_bytes()!=(source/(key+".svg")).read_bytes():
                raise SystemExit("Create/review the updated 2D plate before generating: "+key)
            m=Model(unit=q["unit"]); lookup=q["palette"]
            for kind,fill,xy,depth in q["layers"]:
                pts=list(zip(xy[::2],xy[1::2])); z0,z1=depth[:2]; roundness=depth[2] if len(depth)>2 else 0
                mask=Image.new("1",(64,64)); d=ImageDraw.Draw(mask)
                coords=[(x+30,y) for x,y in pts]
                if kind=="box": d.rectangle(coords,fill=1)
                elif kind=="oval": d.ellipse(coords,fill=1)
                else: d.polygon(coords,fill=1)
                for xx in range(mask.width):
                    for y in range(mask.height):
                        if not mask.getpixel((xx,y)): continue
                        x=xx-30
                        for z in range(z0,z1+1):
                            if roundness:
                                # Bevel front/back caps toward the perimeter of the unmodified front silhouette.
                                end=min(z-z0,z1-z); inset=max(0,roundness-end)
                                if inset and any(not(0<=xx+u<64 and 0<=y+v<64 and mask.getpixel((xx+u,y+v))) for u,v in [(inset,0),(-inset,0),(0,inset),(0,-inset)]):continue
                            m.cell(x,y,z,lookup[fill])
            unit=m.unit
            xyz=list(zip(*m.cells)); ext=[(max(axis)-min(axis)+1)*unit for axis in xyz]
            assert 0.5<=ext[1]<=1.0001 and ext[0]<=.7001 and ext[2]<=.7001 and min(xyz[1])==0,(key,ext)
            m.socket("event_focus",0,max(xyz[1])+1,0)
            vox=t/(key+".vox"); write_vox(m,vox)
            pic=t/(key+".png"); render(m,pic)
            id="campaign_v5/"+key+"/event"
            if a.step=="check":
                assert (source/vox.name).read_bytes()==vox.read_bytes(),key
                assert Image.open(sprites/pic.name).convert("RGBA").tobytes()==Image.open(pic).tobytes(),key
                assert (models/key/"event.res").stat().st_size>150,key
                print(key,len(m.cells),"voxels",*[round(x,3) for x in ext])
            else:
                catalog[id]=bake(m,id,t); shutil.copyfile(vox,source/vox.name);shutil.copyfile(pic,sprites/pic.name)
        if a.step=="bake":
            # Never run against a user's open project, autoload scripts, or live save.
            (t/"catalog.json").write_text(json.dumps(catalog))
            proj=t/"project";proj.mkdir();(proj/"project.godot").write_text("config_version=5\n")
            subprocess.run([a.godot,"--headless","--path",str(proj),"--script",str(eng/"tools/hd2d/bake.gd"),"--",str(t)],check=True)
            for key in IDS:
                dest=models/key/"event.res";dest.parent.mkdir(parents=True,exist_ok=True)
                shutil.copyfile(proj/"art/hd2d/models/campaign_v5"/key/"event.res",dest)
def plate_svg(q,path):
    parts=['<svg xmlns="http://www.w3.org/2000/svg" viewBox="-20 -3 40 48" shape-rendering="crispEdges">','<rect x="-20" y="-3" width="40" height="48" fill="#23272E"/>','<g transform="translate(0 40) scale(1 -1)">']
    for k,f,xy,z in sorted(q["layers"],key=lambda a:a[3][1]):
        c=q["palette"][f].rstrip("+~!"); pts=list(zip(xy[::2],xy[1::2]))
        if k=="poly":s='<polygon points="'+' '.join(f'{x},{y}' for x,y in pts)+'"'
        else:
            (x,y),(u,v)=pts;w=u-x+1;h=v-y+1
            s=f'<rect x="{x}" y="{y}" width="{w}" height="{h}"' if k=="box" else f'<ellipse cx="{x+w/2}" cy="{y+h/2}" rx="{w/2}" ry="{h/2}"'
        parts.append(s+' fill="'+c+'"/>')
    parts+=['</g>','</svg>'];path.write_text("\n".join(parts)+"\n")
def write_vox(m,path):
    axes=list(zip(*m.cells)); ox,oy,oz=[min(a) for a in axes]
    dims=[max(a)-min(a)+1 for a in axes]; palette=sorted(set(m.cells.values()));idx={c:i+1 for i,c in enumerate(palette)}
    def chunk(k,d):return k+struct.pack("<ii",len(d),0)+d
    def rgb(code):return bytes.fromhex(code.lstrip("#").rstrip("+~!"))+b"\xff"
    # VOX is Z up. Reverse local +Z for a right-handed glTF/Godot re-import.
    pts=b"".join(bytes((x-ox,dims[2]-1-(z-oz),y-oy,idx[c]))for (x,y,z),c in sorted(m.cells.items()))
    body=chunk(b"SIZE",struct.pack("<iii",dims[0],dims[2],dims[1]))+chunk(b"XYZI",struct.pack("<i",len(m.cells))+pts)+chunk(b"RGBA",b"".join(map(rgb,palette))+b"\x00"*(4*(256-len(palette))))
    path.write_bytes(b"VOX "+struct.pack("<i",150)+b"MAIN"+struct.pack("<ii",0,len(body))+body)
def render(m,path):
    # Orthographic front three-quarter, 28 degrees from front, elevated 24 degrees. Exposed faces only.
    az=math.radians(28);el=math.radians(24);sn,cs=math.sin(az),math.cos(az);se,ce=math.sin(el),math.cos(el)
    def proj(p):
        x,y,z=p;return (cs*x-sn*z,se*(sn*x+cs*z)-ce*y)
    faces=[]; pixels=[]
    for (x,y,z),color in m.cells.items():
        for normal,pnts,shade in [((0,1,0),[(0,1,0),(1,1,0),(1,1,1),(0,1,1)],1.08),((0,0,1),[(0,0,1),(1,0,1),(1,1,1),(0,1,1)],.97),((1,0,0),[(1,0,0),(1,0,1),(1,1,1),(1,1,0)],.77)]:
            if (x+normal[0],y+normal[1],z+normal[2]) in m.cells: continue
            world=[(x+i,y+j,z+k)for i,j,k in pnts]; points=[proj(p) for p in world]; pixels.extend(points)
            depth=sum((sn*ce*a+se*b+cs*ce*c)for a,b,c in world)/4
            rgb=bytes.fromhex(color[1:].rstrip("+~!"))
            faces.append((depth,points,tuple(min(255,round(v*shade)) for v in rgb)))
    xs,ys=zip(*pixels); ymax=max(ys);ymin=min(ys); left=min(xs);right=max(xs)
    scale=min(40/max(abs(left),abs(right)),84/(ymax-ymin))
    oversample=3;img=Image.new("RGBA",(96*oversample,96*oversample));draw=ImageDraw.Draw(img)
    for _,points,rgb in sorted(faces,key=lambda e:e[0]):
        poly=[(round((48+px*scale)*oversample),round((91+(py-ymax)*scale)*oversample)) for px,py in points]
        draw.polygon(poly,fill=rgb+(255,))
    img=img.resize((96,96),Image.Resampling.BOX)
    img.save(path)
if __name__=="__main__":main()
