"""Combine independent Blender renders; no shape editing, one exposure per role."""
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
import sys
source,out=map(Path,sys.argv[1:3])
rows=[('greyford_01','Greyford | timber & meadow','Dovecote','Wattle verge','Field daisies'),('trade_road_02','Broken trade road','Loading hoist','Burned wall','Lost lashing'),('manor_03','Noble manor | formal garden','Sundial','Balustrade','Fallen lilac'),('pilgrimage_04','Pilgrim highroad','Wayside oratory','Slate terrace','Ribbon cairn'),('capital_05','Lower capital','Watch bell','Drain parapet','Roof fragments')]
reg='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'; bold='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
def ft(path,n):
 try:return ImageFont.truetype(path,n)
 except OSError:return ImageFont.load_default(size=n)
bg=Image.new('RGB',(1080,1260),'#ece9df');d=ImageDraw.Draw(bg)
d.rectangle((0,0,1080,100),fill='#243832');d.text((25,19),'FIELD ATLAS   /   CAMPAIGN V.02',font=ft(bold,32),fill='#f9f4e9');d.text((27,70),'15 native voxel meshes  |  interchange render  |  details scaled individually for inspection',font=ft(reg,16),fill='#b9cbb6')
for j,(key,name,*caps) in enumerate(rows):
 y=114+j*226;d.line((26,y,1055,y),fill='#aaa99e',width=1);d.text((28,y+8),f'0{j+1}   '+name,font=ft(bold,18),fill='#49584e')
 for i,(role,c) in enumerate(zip(('landmark','boundary','verge'),caps)):
  im=Image.open(source/(key+'-'+role+'.png')).convert('RGBA'); im.thumbnail((235,172));x=70+352*i
  bg.paste(im,(x,y+29),im);d.text((x+5,y+199),c,font=ft(reg,16),fill='#283c32')
bg.save(out)
