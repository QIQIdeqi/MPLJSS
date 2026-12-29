// PixelFX 5294518c, MIT. Run bake(pathToPixelFX, outputPng) in node.
// 12-frame loops. The two casting apertures are projected in the runtime.
import { resolve } from 'node:path'
import { pathToFileURL } from 'node:url'
import { writeFileSync } from 'node:fs'

export async function bake(root, output, proof) {
  const dep = id => import(pathToFileURL(resolve(root,id)).href)
  const {createFrame,painterFor,composite,fit,sparkle} = await dep('src/core/index.js')
  const {glyph,floorRing} = await dep('src/fx/arcane/_lib.js')
  const {canvas} = await dep('tools/lib/fxlib.mjs')
  const {encodePNG} = await dep('tools/lib/png.mjs')
  const fire = fit(['#481423','#902029','#da3318','#ff5313','#ff9426','#ffd55c','#ffefae','#ffffec'],8)
  const lens = fit(['#231945','#4f297f','#6860d5','#8794ff','#83dfff','#a6faff','#e3fbff','#ffffff'],8)
  const sheet = canvas(768,512,[0,0,0,0]), preview = canvas(768,512,[33,26,40,255])
  const {sin,cos,PI} = Math, tau = 2*PI
  for (let row=0;row<8;row++) for (let i=0;i<12;i++) {
    const f = createFrame(64,64), p = painterFor(f).place(32,32)
    const a = i*tau/12, c = row===3 || row===7 ? lens : fire
    if(row===0){
      p.glow(0,0,31,c[3],.5)
      p.disc(0,0,21,c[1],1)
      p.disc(0,-1,20,c[3],1)
      for(let j=0;j<9;j++){
        const t=j*tau/9+a/3, x=19*cos(t), y=19*sin(t)
        const k=sin(3*t+a)*2
        p.poly([[x-4*sin(t),y+4*cos(t)],[1.25*x-6*sin(t),1.25*y+6*cos(t)],[x+4*sin(t),y-4*cos(t)]],c[3])
        p.disc(x*.76,y*.76,4+k,c[4],1)
      }
      p.disc(0,0,16,c[4],1)
      p.disc(-1,-1,13,c[5],1)
      p.disc(-3,-3,10,c[6],1)
      p.disc(-5,-5,6,c[7],1)
      p.glow(0,0,23,c[5],.43)
      sparkle(p,12,-10,4,c[7],c[5],.2)
    } else if(row===1){
      // Taper and reverse shadow between each helical cutting edge.
      p.glow(0,0,29,c[3],.32)
      for(let j=0;j<6;j++){
        const y=j*5-13
        p.poly([[-17,y-3],[-29+4*sin(a+j),y+1],[-17,y+4]],c[j%2+3])
      }
      p.poly([[-19,-18],[30,0],[-19,18]],c[0])
      p.poly([[-17,-15],[29,0],[-17,15]],c[2])
      for(let x=-17;x<=28;x++){
        const h=(29-x)*.34
        for(let y=Math.ceil(-h);y<=h;y++){
          const t=(x+5*cos(y/(h+.2)*1.6)+4*y/(h+.2)-i)%12
          const stripe=(t+12)%12
          p.rect(x,y,1,1,c[stripe<2?1:stripe<4?2:stripe<7?4:stripe<10?5:7])
        }
      }
      for(let j=0;j<3;j++)p.line(-21+2*j,-16,-21+2*j,16,c[[1,5,3][j]])
      p.line(21,-2,29,0,c[7])
      sparkle(p,25,0,4,c[7],c[5],.2)
    } else if(row<=3){
      for(const [r,k] of [[29,3],[28,6],[25,4],[17,5],[8,4],[7,7]])floorRing(p,0,0,r,1,c[k])
      const pt=(j,r)=>[cos(j)*r,sin(j)*r]
      for(let j=0;j<8;j++){
        const t=a/8+j*PI/4
        p.line(...pt(t,16),...pt(t+PI/2,16),c[5])
        glyph(p,0,...pt(t,21),c[6],1,c[2])
        p.disc(...pt(t,28),2,c[4],1)
        p.disc(...pt(t,28),1,c[7],1)
        p.line(...pt(t,7),...pt(t,11),c[7])
      }
      p.glow(0,0,25,c[4],.3)
    } else if(row===4){
      for(let j=0;j<5;j++){
        const points=Array.from({length:60},(_,k)=>{
          const t=k*tau/60
          const r=25-j*2.65+sin(3*t+a)*1.1+cos(7*t-a)*1.3+1.7*cos(5*t+j*.32)+1.1*sin(9*t)
          return [r*cos(t),r*sin(t)]
        })
        p.poly(points,c[[1,4,3,2,2][j]],.65)
      }
      for(let k=0;k<11;k++){
        const t=k*1.83,r=9+17*(k%4)/4
        p.disc(r*cos(t),r*sin(t),1.1+sin(a+k),c[5],.92)
        p.disc((28+cos(a+k))*cos(t),28*sin(t),1.2,c[3],.88)
      }
      p.glow(0,0,29,c[3],.22)
    } else if(row===5){
      for(const [r,k] of [[25,3],[23,6],[19,4]]){
        p.polyline([[-r,-r],[r,-r],[r,r],[-r,r],[-r,-r]],c[k])
      }
      for(let k=0;k<4;k++){
        const x=cos(k*PI/2),y=sin(k*PI/2)
        const pt=(l,w)=>[l*x-w*y,l*y+w*x]
        p.polyline([pt(10,-9),pt(15,-9),pt(15,9),pt(10,9),pt(10,6),pt(12,6)],c[4])
        p.polyline([pt(10,-5),pt(10,5),pt(5,0),pt(10,-5)],c[6])
        p.line(...pt(3,-3),...pt(3,3),c[5])
        sparkle(p,...pt(23,23),3+sin(a+k),c[7],c[5],.2)
      }
      p.glow(0,0,30,c[3],.42)
    } else {
      // Join the transparent lead of the shared PixelFX beam to the muzzle.
      for(let j=0;j<64;j++){
        const u=j/63, falloff=Math.min(1,(1-u)*2.6)
        const w=4+u*4+sin(a+u*PI)*1.1
        for(let k=0;k<4;k++){
          const h=w*[1.9,1.35,1,.69][k]
          p.line(j-32,-h,j-32,h,c[3+k+(k===3?1:0)],falloff*[.27,.55,.92,1][k])
        }
      }
    }
    const rgba=composite(f,new Uint8ClampedArray(16384),null)
    for(let y=0;y<64;y++)sheet.data.set(rgba.subarray(y*256,(y+1)*256),((row*64+y)*768+i*64)*4)
    preview.paste(rgba,64,64,i*64,row*64)
  }
  writeFileSync(output,encodePNG(768,512,sheet.data))
  if(proof)writeFileSync(proof,encodePNG(768,512,preview.data))
}
