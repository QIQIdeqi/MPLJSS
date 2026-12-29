// PixelFX © 2026 Patch and Hugo Duprez, MIT. See LICENSE and NOTICE.md.
// Bake native motions once. Runtime keeps the 12 x 48 grid shared with rune paths.
import { pathToFileURL } from 'node:url'
import { resolve, dirname } from 'node:path'
import { writeFileSync } from 'node:fs'

const S = 64, N = 12
const LARGE = [8,9,10,11,24,34,35], D = 128
const palettes = [
  '301824 70202a c0341c ee511b ff8729 ffc651 ffeb9e fffde8',
  '122542 183c6d 175990 008fad 27c4d1 83f4e5 c6fffb effffe',
  '211839 362b62 5642a6 7170d5 7aaafb a8dcff d5f6ff ffffff',
  '261536 482062 712aa0 a558db e292f9 fdc9ed fff3fa fffff2',
  '132d29 27523d 409949 78b442 95d95a b6ee73 f1fcbd fffee2',
  '202d35 365156 358672 41b58c 71d99a c7f3aa e1ffce ffffe3',
  '8e8e8e b3b3b3 d3d3d3 e7e7e7 fdfdfd ffffff ffffff ffffff'
].map(a => a.split(' ').map(c => '#' + c))

// Crop rectangles relative to the native origin. The ground-plane layers
// undo the library's foreshortening so the Godot camera applies it once.
const rows = [
  ['fire/fireball',0,[0,0,64],null,{radius:9,speed:82}],
  ['water/water-orb',1,[0,-52,61]],
  ['ice/ice-crystal',2,[0,-38,64],null,{height:38}],
  ['arcane/arcane-orb',3,[0,-52,66]],
  ['impacts/crit-hit',0,[0,-26,116],[.028,.49],{aim:-.27}],
  ['water/splash',1,[0,-16,79],[.253,.79]],
  ['ice/ice-shatter',2,[0,-19,100],[.727,1.24]],
  ['arcane/mana-burst',3,[0,-28,108],[.235,.85]],
  ['explosions/small-explosion',0,[0,-17,132],[.075,.81],{size:1.03,stone:'#733333'}],
  ['water/splash',1,[0,-23,111,102],[.253,1.15]],
  ['ice/frost-nova',2,[0,-18,201,134],[.44,1.45],{reach:75}],
  ['arcane/mana-burst',3,[0,-28,140],[.245,1.08]],
  ['fire/fire-ring',0,[0,-7,226,73],[1.10,1.65]],
  ['water/whirlpool',1,[0,0,122,64]],
  ['arcane/rune-circle',2,[0,0,124,42]],
  ['shadow/void-orb',3,[0,-63,99]],
  ['fire/fire-ring',0,[0,-8,215,76],[.93,1.48]],
  ['water/ripples',1,[0,0,126,43]],
  ['arcane/rune-circle',2,[0,0,124,42]],
  ['arcane/rune-circle',3,[0,0,124,42]],
  ['arcane/arcane-beam',0,[99,-24,208,109]],
  ['water/water-jet',1,[58,2,134,74]],
  ['arcane/arcane-beam',2,[99,-24,208,119]],
  ['arcane/arcane-beam',3,[99,-24,202,128]],
  ['impacts/ground-slam',0,[0,-16,175,124],[.026,.89],{stone:'#682528',reach:72}],
  ['fire/spirit-flame',0,[0,-33,72]],
  ['nature/quake',0,[0,-9,191,116],[.15,1.13],{reach:68,glow:palettes[0]}],
  ['impacts/hit-spark',6,[0,-20,98],[.004,.24],{aim:-.24,light:.75}],
  ['projectiles/energy-disc',0,[0,0,49],null,{size:7,teeth:4,speed:24,light:.47}],
  ['ice/ice-lance',0,[-23,0,94],null,{length:51}],
  ['seal',0],
  ['fire/campfire',0,[0,-37,66],null,{height:29,light:.56}],
  ['water/waterfall',1,[0,-19,110,70],null,{ledge:false,width:40,height:49}],
  ['water/water-orb',1,[0,-52,38,35],null,{radius:10}],
  ['nature/toxic-puddle',4,[0,-5,155,75],null,{width:61}],
  ['nature/poison-cloud',1,[0,-17,188,86],null,{spread:.82,light:1.1}],
  ['boulder',2],
  ['nature/earth-spike',2,[0,-31,85,91],[.50,1.40],{height:64,glow:palettes[2].slice(3)}],
  ['holy/divine-shield',2,[0,-22,82]],
  ['projectiles/energy-disc',2,[0,0,43],null,{size:12,teeth:9,speed:28}],
  ['ice/ice-lance',3,[-21,0,87],null,{length:58}],
  ['water/whirlpool',3,[0,0,123,71]],
  ['holy/heal',5,[0,-21,67],[.12,1.19]],
  ['projectiles/laser-bolt',3,[-21,0,62]],
  ['ice/ice-crystal',2,[0,-43,58],null,{height:43}],
  ['arcane/rune-circle',0,[0,0,124,42]],
  ['arcane/spell-charge',0,[15,-24,65]],
  ['water/ripples',1,[0,0,128,55]]
]

const clamp = v => Math.max(0,Math.min(1,v))

// Preserve even one-pixel highlights when fitting the native simulation into
// a small nearest-filtered cell. Faint additive halos don't become opaque mist.
function framePixels(src,w,h,crop,row,i,S=64) {
  const [cx,cy,W,H=W] = crop
  const pixels = new Uint8ClampedArray(S*S*4)
  const sx=W/S, sy=H/S
  for (let y=0;y<S;y++) for (let x=0;x<S;x++) {
    const curl = row===32 ? (Math.pow((x-32)/29,2)*12+1.6*Math.sin(x*.29+i*Math.PI/3)) : 0
    const a = cx+(x-S/2)*sx, b = cy+(y+curl-S/2)*sy
    const x0 = Math.round(a), y0 = Math.round(b)
    let pick = 0, strength = 0
    for (let yy=Math.max(y0,0); yy<Math.min(h,Math.max(y0+1,Math.round(b+sy))); yy++)
    for (let xx=Math.max(x0,0); xx<Math.min(w,Math.max(x0+1,Math.round(a+sx))); xx++){
      const off=(yy*w+xx)*4
      const light=src[off+3]*(1+(src[off]+src[off+1]+src[off+2])/2100)
      if(light>strength){pick=off;strength=light}
    }
    if(!strength)continue
    const k=(y*S+x)*4
    pixels.set(src.subarray(pick,pick+4),k)
    let fade=clamp(Math.min(x,y,S-1-x,S-1-y)/5)
    if(row===31)fade*=clamp((58-y)/7) // leave the fuel out of the fire wall
    if(row===32)fade*=clamp((59-y)/5)*clamp(1.4-Math.pow(Math.abs(x-32)/23,3))*clamp((y-9+4*Math.sin(x*.65+i*Math.PI/3))/21)
    if(row===35||row===34)fade*=clamp(1.12-Math.pow(Math.hypot(x-S/2,y-S/2)/(S/2),4))
    if(row===35)fade*=clamp((.77-y/S)*6)
    if(row>=4&&row<=11||row===24||row===26||row===27)fade*=clamp((11.5-i)/4)
    const opacity=pixels[k+3]*fade
    pixels[k+3]=opacity<12?0:opacity
  }
  return pixels
}

export async function bake(root,output,preview) {
  const dep = id => import(pathToFileURL(resolve(root,id)).href)
  const {createFrame,createFx,painterFor,composite,fit,Rng,stockActor,sparkle} = await dep('src/core/index.js')
  const {loadEffect,canvas} = await dep('tools/lib/fxlib.mjs')
  const {drawRock,stoneShape} = await dep('src/fx/nature/_lib.js')
  const {encodePNG} = await dep('tools/lib/png.mjs')
  const atlas=canvas(S*N,S*rows.length,[0,0,0,0])
  const large=canvas(D*N,D*LARGE.length,[0,0,0,0])
  const board=canvas(S*8,S*6,[30,31,44,255])
  const contact=canvas(S*N,S*rows.length,[30,31,44,255])
  for (const [row,[name,slot,crop,window,opts]] of rows.entries()) {
    const palette=palettes[slot], ramp=fit(palette,8)
    const effect = name.includes('/') ? (await loadEffect(name)).mod : null
    const {size:[w,h],origin:[ox,oy],duration} = effect?.meta ?? {size:[S,S],origin:[32,32],duration:1}
    // Native masks inform particle positions. Never export stock actor pixels.
    const actor=effect?.meta.actor ? {...stockActor(2),pixels:null} : undefined
    const fx = effect && createFx(effect,{x:ox,y:oy,seed:337+row,light:.59,actor,palette,...opts})
    const shape=stoneShape(new Rng(275),10)
    for(let i=0;i<N;i++){
      const f=createFrame(w,h)
      const u=i/N, a=u*Math.PI*2
      let rect = [ox,oy,S]
      if(fx) {
        const t=window? window[0]+(window[1]-window[0])*i/(N-1) : duration*u
        fx.update(t-fx.t)
        fx.draw(f)
        if(row===28)sparkle(painterFor(f).place(ox,oy),0,0,20+2*Math.sin(a),ramp[7],ramp[5],.12)
        rect=[ox+crop[0],oy+crop[1],...crop.slice(2)]
      } else {
        const p=painterFor(f).place(ox,oy)
        if(name==='boulder'){
          drawRock(p,0,0,23,0,shape,ramp)
          const cracks = [[[-21,-2],[-9,-4],[-5,2],[1,2],[9,12],[14,14]], [[-3,2],[1,-7],[7,-8],[9,-13]], [[1,2],[-5,9],[-4,16]]]
          for(const path of cracks)p.polyline(path,ramp[2])
          p.polyline([[-10,-4],[-5,2],[1,2],[8,11]],ramp[5])
          p.glow(-8,1,17,ramp[4],.2+.14*Math.sin(a))
        } else {
          // A heated stone seal shares PixelFX's rock shading and chipped edges.
          const profile=[[-1,-.65],[-.71,-.94],[.70,-.94],[.97,-.67],[.97,.76],[.73,.94],[-.72,.94],[-.98,.63]]
          const hot = [0,0,1,1,2,3,4,6].map(k=>ramp[k])
          drawRock(p,0,0,21,0,profile,hot)
          p.poly([[-17,-10],[-10,-16],[15,-15],[17,-10],[17,13],[12,17],[-13,17],[-17,11]],ramp[2])
          p.poly([[-16,-6],[-11,-10],[11,-10],[15,-6],[15,11],[10,14],[-11,14],[-16,9]],ramp[1])
          p.poly([[-20,-12],[-14,-20],[15,-20],[20,-11],[14,-7],[-15,-7]],ramp[4])
          p.poly([[-15,-8],[13,-8],[10,-2],[-8,1],[-11,5],[-15,5]],ramp[2])
          p.polyline([[-16,-8],[12,-8],[17,-11]],ramp[5])
          // The handle and raised bottom lip distinguish the seal from a loose rock.
          p.poly([[-9,-12],[-9,-19],[-7,-25],[-4,-27],[5,-27],[9,-24],[9,-13]],ramp[0])
          p.poly([[-7,-14],[-7,-21],[-3,-25],[4,-25],[8,-22],[7,-15]],ramp[2])
          p.polyline([[-7,-16],[-7,-21],[-3,-25],[4,-25],[7,-22]],ramp[6])
          p.polyline([[-6,-14],[-5,-19],[3,-19],[5,-17]],ramp[3])
          p.polyline([[-11,-13],[-9,-15],[9,-15],[12,-12]],ramp[1])
          p.line(-9,-12,10,-12,ramp[5])
          const lit=ramp[Math.sin(a)>0?5:4]
          p.polyline([[-18,-13],[-12,-18],[-10,-18]],ramp[6])
          p.polyline([[-19,4],[-12,2],[-9,6],[-3,6],[1,12],[2,18]],ramp[6])
          p.polyline([[8,-17],[5,-9],[10,-5],[7,-1],[13,2],[18,0]],ramp[5])
          p.polyline([[8,16],[6,11],[11,6],[14,6],[16,2]],lit)
          p.polyline([[-8,4],[-7,-1],[-3,-6]],ramp[4])
          p.poly([[-20,9],[18,9],[22,14],[22,21],[-22,21],[-22,13]],ramp[0])
          p.poly([[-19,10],[17,10],[20,13],[-20,13]],ramp[3])
          p.rect(-20,14,41,2,ramp[1])
          p.rect(-20,16,41,2,ramp[5])
          p.rect(-20,18,41,2,ramp[2])
          p.line(-20,13,15,13,ramp[6])
          p.line(-10,16,-3,16,ramp[7])
          p.glow(-4,-1,29,lit,.38+.09*Math.cos(a))
          p.glow(0,-7,19,ramp[5],.14+.09*Math.cos(a))
          for(let j=0;j<11;j++){
            const life=(j*.627+u)%1, x=(j%2?1:-1)*(20+6*Math.sin(j*5.2+life))
            const y=11-life*37, k=Math.sin(life*Math.PI)
            p.line(x,y,x+1,y-4*k,ramp[5+j%2],k)
          }
        }
      }
      const raw=composite(f,new Uint8ClampedArray(w*h*4),null)
      if(LARGE.includes(row)){
        const detail=framePixels(raw,w,h,rect,row,i,D)
        const b=LARGE.indexOf(row)
        for(let y=0;y<D;y++)large.data.set(detail.subarray(y*D*4,(y+1)*D*4),((b*D+y)*D*N+i*D)*4)
      }
      const pixels=framePixels(raw,w,h,rect,row,i)
      for(let y=0;y<S;y++)atlas.data.set(pixels.subarray(y*S*4,(y+1)*S*4),((row*S+y)*S*N+i*S)*4)
      if(i===(row>=4&&row<12?2:3))board.paste(pixels,S,S,row%8*S,Math.floor(row/8)*S)
      contact.paste(pixels,S,S,i*S,row*S)
    }
  }
  if(output) {
    writeFileSync(output,encodePNG(S*N,S*rows.length,atlas.data))
    writeFileSync(resolve(dirname(output),'bursts.png'),encodePNG(D*N,D*LARGE.length,large.data))
  }
  if(preview) {
    writeFileSync(preview,encodePNG(S*8,S*6,board.data))
    writeFileSync(preview+'.contact.png',encodePNG(S*N,S*rows.length,contact.data))
  }
}
