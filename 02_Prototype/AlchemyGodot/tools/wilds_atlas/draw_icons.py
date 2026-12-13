"""Original authored pixel silhouettes for MPLJSS. No external image input.
Requires Pillow. Run from anywhere; outputs beside this file.
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
from collections import OrderedDict
import json, math

ROOT=Path(__file__).resolve().parent
SIZE=16
NN=Image.Resampling.NEAREST
H="#221a24"
INK="#231d24"
DARK="#3f3035"
PEARL="#fbe9ca"

def icon():
    return Image.new("RGBA",(SIZE,SIZE))

def grid(src,palette):
    rows=[s.strip() for s in src.strip().splitlines()]
    assert len(rows)==16 and all(len(row)==16 for row in rows), rows
    im=icon()
    for y,row in enumerate(rows):
        for x,c in enumerate(row):
            if c!=".":
                im.putpixel((x,y), ImageColor(palette[c]))
    return im

def ImageColor(color):
    return tuple(int(color.lstrip("#")[i:i+2],16) for i in (0,2,4))+(255,)

def body(im,points,c):
    ImageDraw.Draw(im).polygon(points,fill=c)

def sq(im,box,c):
    ImageDraw.Draw(im).rectangle(box,fill=c)

def line(im,points,c,width=1):
    ImageDraw.Draw(im).line(points,fill=c,width=width)

def px(im,points,c):
    ImageDraw.Draw(im).point(points,fill=c)

def outline(fill,c=INK):
    out=icon()
    a=fill.getchannel("A")
    for y in range(SIZE):
        for x in range(SIZE):
            if any(0<=x+dx<SIZE and 0<=y+dy<SIZE and a.getpixel((x+dx,y+dy))
                   for dx,dy in ((0,0),(0,1),(0,-1),(1,0),(-1,0))):
                out.putpixel((x,y),ImageColor(c))
    out.alpha_composite(fill)
    return out

def head():
    # Hand placed characteristic hair hook, three roses, garnet eyes, amber scarf.
    return grid("""
.......kkk......
......khhhk.....
......khkk......
....kkhhhkkk....
...khhhhhhlhk...
..khghRhhRhghk..
.khRVRgRVRgVRhk.
.khhRhhRVRhhRhk.
.khhlhhlhhhlhhk.
.khlTSjTTjSTlhk.
.khhTTbTTbTlhhk.
.khllTTTTTTlhhk.
..khhAAYYAAppk..
..khpAYYYApphk..
...kkAAAYkkk....
.....kkkkk......
""",{
       "k":"#2a2130","h":"#fbf0ef","l":"#baadb8","T":"#efc5ae",
       "p":"#9d8398","S":"#ffe3d4","g":"#788251","r":"#b73a46","R":"#7e263b","V":"#e05862",
       "j":"#301d29","b":"#ba474f","A":"#ae623a","Y":"#f2b75d",
    })

def generic():
    im=icon()
    body(im,[(7,2),(9,5),(12,4),(11,7),(14,8),(11,10),(12,12),(9,11),(7,14),(6,11),(3,12),(4,9),(2,7),(5,6),(4,4),(6,5)],"#d99a55")
    body(im,[(7,4),(8,7),(11,8),(8,9),(7,12),(6,9),(4,8),(6,7)],"#ffe0a0")
    px(im,[(7,7),(8,8),(7,8)],"#fff5d5")
    return outline(im)

def interact():
    im=icon()
    # Bronze three-spoke mechanism, not a hand silhouette.
    body(im,[(7,2),(8,2),(10,4),(11,4),(12,3),(13,4),(13,6),(12,7),(12,9),(14,10),(13,12),(11,12),(10,11),(9,12),(9,14),(6,14),(6,12),(4,11),(3,12),(2,11),(2,9),(4,8),(4,7),(2,5),(3,3),(5,4)],"#55b3ab")
    body(im,[(7,4),(9,5),(11,6),(11,9),(9,11),(6,11),(5,9),(5,6)],"#86d1c0")
    sq(im,(7,7,9,9),DARK)
    px(im,[(3,5),(12,5),(7,4),(6,6),(7,7)],"#fff0bd")
    return outline(im)

def waves():
    im=icon()
    # Main pennant over two ranks (activation / wave direction).
    body(im,[(4,2),(5,2),(5,3),(12,3),(13,4),(12,6),(10,8),(5,7),(5,10),(4,10)],"#df7664")
    body(im,[(5,4),(11,4),(9,6),(5,6)],"#f8b28a")
    sq(im,(4,3,4,10),"#edd3a5")
    line(im,[(2,10),(4,9),(6,10),(8,9),(10,10),(12,9),(13,10)],"#f6bc85")
    line(im,[(2,13),(4,12),(6,13),(8,12),(10,13),(12,12),(13,13)],"#b24f57")
    return outline(im)

def sectors():
    im=icon()
    # Three linked sector kiosks. Linked triangle is open in center.
    line(im,[(7,5),(4,10),(11,10),(7,5)],"#8a8170",2)
    body(im,[(7,2),(9,2),(10,4),(9,6),(7,6),(6,4)],"#f0af63")
    body(im,[(3,8),(5,8),(6,10),(5,12),(3,12),(2,10)],"#f0af63")
    body(im,[(11,8),(13,8),(14,10),(13,12),(11,12),(10,10)],"#f0af63")
    px(im,[(7,3),(8,3),(3,9),(4,9),(11,9),(12,9)],"#ffe1a0")
    px(im,[(9,5),(5,11),(13,11)],"#ba764d")
    return outline(im)

def altars():
    im=icon()
    # Three stepped plinths and a suspended violet ritual flame.
    body(im,[(7,2),(9,4),(10,5),(9,7),(7,7),(6,5)],"#c9a5f1")
    px(im,[(8,4),(8,5),(7,5)],"#fff0cd")
    sq(im,(6,8,9,11),"#8c6eac")
    sq(im,(5,9,10,10),"#c4accc")
    sq(im,(5,12,10,13),"#ae8ac5")
    sq(im,(3,13,12,14),"#d5bedb")
    sq(im,(2,9,3,11),"#bfb1ca")
    sq(im,(12,9,13,11),"#bfb1ca")
    px(im,[(2,8),(13,8)],"#eea978")
    return outline(im)

def recover():
    im=icon()
    # Salvage magnet: U ends upward; top speck is the recovered reagent.
    body(im,[(3,3),(5,3),(6,4),(6,9),(7,10),(9,10),(10,9),(10,4),(11,3),(13,3),(13,9),(12,12),(10,13),(6,13),(4,12),(3,10)],"#6dbcca")
    body(im,[(4,6),(5,6),(5,10),(6,11),(9,11),(10,10),(10,8),(12,8),(12,11),(10,12),(6,12),(4,10)],"#4d8a9d")
    sq(im,(3,3,5,5),"#eed6ae")
    sq(im,(11,3,13,5),"#eed6ae")
    sq(im,(7,6,8,7),"#f6b56e")
    px(im,[(8,8)],"#f6b56e")
    return outline(im)

def defend():
    im=icon()
    # Shield: wide upper edge and tapered bottom; gold field, green rim.
    body(im,[(3,4),(5,4),(7,2),(8,2),(10,4),(12,4),(13,5),(12,9),(11,11),(8,14),(7,14),(4,11),(3,9),(2,5)],"#81c0a3")
    body(im,[(4,6),(7,4),(8,4),(11,6),(10,9),(8,12),(7,12),(5,10)],"#386e67")
    line(im,[(7,6),(7,10)],"#fce0a5",2)
    line(im,[(5,7),(9,7)],"#fce0a5",1)
    return outline(im)

def empowered():
    im=icon()
    # Upright crown with an irregular lightning streak below.
    body(im,[(2,4),(4,5),(5,7),(7,3),(8,3),(10,7),(11,5),(13,4),(12,10),(10,11),(5,11),(3,10)],"#dc7864")
    body(im,[(3,6),(5,8),(7,5),(8,5),(10,8),(12,6),(11,9),(4,9)],"#ffd08a")
    body(im,[(8,9),(10,9),(8,11),(10,11),(6,14),(7,11),(6,11)],"#fff0bf")
    return outline(im)

def boss():
    im=icon()
    # Heavy spired, lighted threshold. Central opening is violet, never an arrow.
    body(im,[(3,2),(4,2),(4,5),(6,4),(7,2),(8,2),(9,4),(11,5),(11,2),(12,2),(12,7),(13,8),(13,12),(14,13),(14,14),(1,14),(1,13),(2,12),(2,8),(3,7)],"#75bdc4")
    body(im,[(5,8),(7,5),(8,5),(10,8),(10,13),(5,13)],"#194652")
    body(im,[(6,9),(7,7),(8,7),(9,9),(9,12),(6,12)],"#3c7483")
    sq(im,(2,13,13,13),"#59a6af")
    px(im,[(3,7),(3,8),(12,7),(12,8),(7,4),(8,4)],"#c8fbf1")
    px(im,[(7,8),(8,8),(8,10),(7,11)],"#8ce7ed")
    return outline(im)

def village():
    im=icon()
    # Cottage gable: chimney plus squared, low return threshold.
    body(im,[(3,3),(4,3),(4,6),(7,2),(8,2),(14,8),(12,8),(12,13),(3,13),(3,8),(1,8)],"#71bb9d")
    body(im,[(3,8),(7,4),(8,4),(12,8)],"#b9dcc0")
    sq(im,(4,9,11,12),"#6da58a")
    sq(im,(7,9,9,13),"#234d4d")
    line(im,[(5,10),(7,10),(8,9)],"#f9e3ad",1)
    px(im,[(5,9),(10,9),(6,12)],"#d3e1ab")
    return outline(im)

def collectible():
    im=icon()
    # Alchemy reagent bottle with asymmetric leaf / drop silhouette.
    body(im,[(6,2),(9,2),(9,5),(12,8),(12,11),(10,13),(5,13),(3,11),(3,8),(6,5)],"#e4ab63")
    body(im,[(5,8),(8,6),(11,8),(11,11),(9,12),(5,12),(4,10)],"#a96336")
    sq(im,(6,2,9,3),"#ead8b1")
    px(im,[(6,5),(6,6),(5,7),(5,8),(4,9),(9,10),(8,10)],"#fff3bf")
    line(im,[(13,3),(13,7)],"#ffdb83")
    line(im,[(11,5),(15-1,5)],"#ffdb83")
    return outline(im)

def quest():
    im=icon()
    # Asymmetric unrolled parchment with ink exclamation and red wax tail.
    body(im,[(3,2),(11,2),(12,3),(12,9),(11,10),(11,12),(10,13),(3,13),(2,12),(2,10),(4,10),(4,5),(2,5),(2,3)],"#eed6a1")
    sq(im,(4,3,10,4),"#fff0cb")
    line(im,[(3,11),(10,11)],"#b58a60")
    sq(im,(7,4,8,7),"#67443b")
    sq(im,(7,9,8,9),"#67443b")
    body(im,[(10,10),(12,10),(13,12),(12,14),(11,13),(10,14),(9,12)],"#c86461")
    px(im,[(11,11),(12,12)],"#f9a584")
    return outline(im)

def elite():
    im=icon()
    # Horned helmet with open cheek silhouette. Deliberately not the boss door.
    body(im,[(2,2),(4,3),(5,6),(7,4),(8,4),(10,6),(11,3),(13,2),(13,7),(11,9),(12,11),(10,13),(5,13),(3,11),(4,9),(2,7)],"#deb074")
    body(im,[(4,7),(5,6),(10,6),(11,7),(10,10),(9,11),(6,11),(5,10)],"#8e574e")
    sq(im,(5,8,6,8),"#fff3bd")
    sq(im,(9,8,10,8),"#fff3bd")
    line(im,[(7,6),(7,10)],"#f0c38b",2)
    sq(im,(6,12,9,12),"#e4a56a")
    return outline(im)

ICONS=OrderedDict([
 ("player",("莉莉塔 / Lilita",head)),
 ("boss_gate",("首领门 / Boss gate",boss)),
 ("return_gate",("回村门 / Village return",village)),
 ("collect",("重要材料 / Key reagent",collectible)),
 ("objective",("任务点 / Quest",quest)),
 ("elite",("精英点 / Elite",elite)),
 ("event",("未知事件 / Unknown event",generic)),
 ("event_interact",("机关 / Interact",interact)),
 ("event_waves",("原地杀怪 / Waves",waves)),
 ("event_sectors",("多区清剿 / Sectors",sectors)),
 ("event_altars",("卫星祭坛 / Altars",altars)),
 ("event_recover",("战斗回收 / Recover",recover)),
 ("event_defend",("守卫目标 / Defend",defend)),
 ("event_empowered",("增援首领 / Empowered",empowered)),
])
FONT_PATH="/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc"
FONT_BOLD="/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc"
def font(px,bold=False):
    return ImageFont.truetype(FONT_BOLD if bold else FONT_PATH,px)

BACKDROP={
  "dark":("#33403e","#3d5045","#516253","#344b51","#6a6552"),
  "light":("#b8b09a","#c7c5a4","#dde1b9","#859b93","#e1c78d"),
}
def map_patch(w,h,theme):
    shades=BACKDROP[theme]
    im=Image.new("RGB",(w,h),shades[0]); d=ImageDraw.Draw(im)
    # Non-semantic terrain texture, deliberately no capture or external assets.
    d.polygon([(0,18),(w//3,1),(w-9,25),(w,42),(w,h-3),(w-36,h),(0,h)],fill=shades[1])
    d.polygon([(0,0),(w//4,0),(w//2,20),(w//3,32),(w//5,43),(w//6,h),(0,h)],fill=shades[3])
    trail=[(0,h-14),(w*.22,h*.61),(w*.45,h*.62),(w*.65,h*.32),(w,h*.25)]
    d.line(trail,fill=shades[2],width=8)
    d.line([(w*.4,h*.58),(w*.53,h*.83),(w*.73,h)],fill=shades[4],width=5)
    for j in range(30):
        x=(j*29+13)%w; y=(j*43+2*j*j)%h
        if x>w*.24:
            d.line((x,y,min(w-1,x+1+(j%3)),y),fill=shades[j%2],width=1)
    return im.convert("RGBA")

def preview(sprites,gray=False):
    W,H=1256,770
    im=Image.new("RGBA",(W,H),"#1d2226")
    dr=ImageDraw.Draw(im)
    dr.text((32,22),"无垠边野  /  小地图像素标记",font=font(30,True),fill="#f5e6cf")
    dr.text((34,61),"透明像素素材　·　最近邻显示　·　底图仅为模拟地形，以下图标均按屏幕实际尺寸绘制",font=font(14),fill="#c4b79f")
    dr.line((33,87,W-33,87),fill="#43494a",width=1)
    colw=87
    x0=23
    for side,theme in enumerate(("dark","light")):
        y0=95+side*310
        dr.text((32,y0+1),("暗色地图底" if side==0 else "浅色地图底")+("　/　灰阶验形" if gray else ""),font=font(17,True),fill="#e7d5b8")
        for ci,(name,(label,_)) in enumerate(ICONS.items()):
            x=x0+ci*colw
            dr.text((x+colw/2,y0+37),label.split(" / ")[0],font=font(13),anchor="mm",fill="#eadcc2")
            for ri,sz in enumerate((16,20,24,32)):
                y=y0+56+ri*58
                panel=map_patch(82,54,theme)
                if gray:
                    gif=panel.convert("L").convert("RGBA")
                    sprite=sprites[name].convert("L").convert("RGBA")
                    sprite.putalpha(sprites[name].getchannel("A"))
                else: gif=panel; sprite=sprites[name]
                gif.alpha_composite(sprite.resize((sz,sz),NN),(41-sz//2,27-sz//2))
                im.alpha_composite(gif,(x+2,y))
                if ci==0:
                    dr.text((x+4,y+1),f"{sz}",font=font(10,True),fill="#fff4d3",stroke_width=1,stroke_fill="#212425")
    dr.text((33,738),"界面建议：人像 24–28 px，首领 / 回村 22–24 px，事件 / 任务 18–20 px，仅在必要时显示采集与精英标记。",font=font(15),fill="#cdc0a7")
    path=ROOT/("preview_grayscale.png" if gray else "preview_16_20_24_32.png")
    im.convert("RGB").save(path,optimize=True)
    return path

def export_svg(sprite,path):
    runs=[]
    for y in range(SIZE):
        x=0
        while x<SIZE:
            r,g,b,a=sprite.getpixel((x,y))
            if a==0:
                x+=1; continue
            end=x+1
            while end<SIZE and sprite.getpixel((end,y))==(r,g,b,a):
                end+=1
            runs.append(f'  <rect x="{x}" y="{y}" width="{end-x}" height="1" fill="#{r:02x}{g:02x}{b:02x}"/>')
            x=end
    path.write_text('<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" shape-rendering="crispEdges">\n'+'\n'.join(runs)+'\n</svg>\n')

def main():
    out=ROOT/"png"; out.mkdir(exist_ok=True)
    vector=ROOT/"svg"; vector.mkdir(exist_ok=True)
    variants=ROOT/"sizes"
    for n in (16,18,20,22,24,26,28,32):
        (variants/str(n)).mkdir(parents=True,exist_ok=True)
    sprites={}
    for name,(_label,func) in ICONS.items():
        s=func(); sprites[name]=s
        s.save(out/(name+".png"),optimize=True)
        export_svg(s,vector/(name+".svg"))
        for n in (16,18,20,22,24,26,28,32):
            s.resize((n,n),NN).save(variants/str(n)/(name+".png"),optimize=True)
    pos=Image.new("RGBA",(SIZE*7,SIZE*2))
    for index,s in enumerate(sprites.values()):
        pos.alpha_composite(s,((index%7)*SIZE,(index//7)*SIZE))
    pos.save(ROOT/"atlas_16.png",optimize=True)
    manifest={
        "dimensions":{"base":16,"atlas":[112,32],"variants":[16,18,20,22,24,26,28,32],"filter":"nearest","mipmaps":False},
        "world_event_catalog_order":["event_interact","event_waves","event_sectors","event_altars","event_recover","event_defend","event_empowered"],
        "icons":{name:{"asset":f"png/{name}.png","source":f"svg/{name}.svg","label":title,"atlas_rect":[(i%7)*16,(i//7)*16,16,16]} for i,(name,(title,_)) in enumerate(ICONS.items())}
    }
    (ROOT/"manifest.json").write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+"\n")
    for gray in (False,True):
        print(preview(sprites,gray))
    for size in (16,20,24,32):
        raws=[s.resize((size,size),NN) for s in sprites.values()]
        assert all(im.size==(size,size) and im.getbbox() for im in raws)
        assert len({im.getchannel("A").tobytes() for im in raws})==len(raws),f"silhouette collision at {size}px"
        assert all(set(im.getchannel("A").tobytes()) <= {0,255} for im in raws),"No soft alpha"
        print(f"{size}px: {len(raws)} distinct opaque-edged silhouettes")
if __name__=="__main__": main()
