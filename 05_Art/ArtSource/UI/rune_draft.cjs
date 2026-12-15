// Run with Node and @napi-rs/canvas. Order matches quality_rune_catalog.gd (GENERAL + SPECIAL).
// Original line drawings and seeded slate surface from the approved in-game UI study.
const {createCanvas, Path2D, loadImage} = require('@napi-rs/canvas')
const fs = require('node:fs'), path = require('node:path')
async function drawRunes({createCanvas,Path2D,ids,add}) {
 const {sin,cos,hypot,PI,max,min,floor,abs,pow,exp,sqrt,atan2}=Math,T=2*PI
 const sat=x=>Math.min(1,Math.max(0,x)),mix=(a,b,t)=>a+(b-a)*t,sm=x=>sat(x)**2*(3-2*sat(x)),ss=(a,b,x)=>sm((x-a)/(b-a))
 const colors='0d0d13 13151b 1a1e24 202930 28383d 344449 44575a 596963 737f6f 91937e bcb497 e7d2a5 ffe2aa'.split(' ').map(h=>[0,2,4].map(i=>parseInt(h.slice(i,i+2),16)))
 const W=160,H=168,ox=W/2,oy=H/2
 function base(id){
  let seed=id*71431
  const rand=()=>((seed=Math.imul(seed,1664525)+1013904223>>>0)/4294967296)
  const nums=Array.from({length:65536},()=>rand()*2-1),val=(x,y)=>nums[(x&255)+((y&255)<<8)]
  function noise(x,y,k){x/=k;y/=k;let i=floor(x),j=floor(y),u=sm(x-i),v=sm(y-j);return mix(mix(val(i,j),val(i+1,j),u),mix(val(i,j+1),val(i+1,j+1),u),v)}
  const variants=[
   [[-53,-51],[-19,-68],[14,-69],[51,-54],[65,-24],[65,23],[51,47],[18,65],[-17,65],[-52,47],[-65,21],[-64,-24]],
   [[-51,-48],[-29,-59],[30,-60],[53,-48],[66,-13],[65,10],[52,45],[24,60],[-24,62],[-51,49],[-66,12],[-65,-14]],
   [[-53,-43],[-8,-71],[9,-70],[54,-41],[64,-19],[62,25],[53,43],[9,67],[-12,66],[-54,42],[-65,19],[-65,-21]],
   [[-58,-40],[-39,-60],[8,-67],[38,-60],[60,-32],[67,3],[59,36],[41,56],[14,64],[-30,59],[-58,38],[-67,6]],
   [[-51,-51],[-23,-65],[17,-65],[48,-55],[62,-23],[63,32],[49,50],[25,61],[-21,63],[-46,52],[-65,28],[-66,-16]]
  ]
  let which=id===48?0:id===60?2:id===49?1:id%variants.length,vertices=variants[which].map(([x,y])=>[x+rand()*3-1.5,y+rand()*3-1.5])
  let edges=vertices.map(([x,y],j)=>{let [a,b]=vertices[(j+1)%vertices.length],len=hypot(a-x,b-y);return [x,y,(y-b)/len,(a-x)/len,5+rand()*6,len]})
  let chip=edges.flatMap(([x,y,u,v,w,len])=>[0,1,2,3].map(()=>{let p=rand()*len;return [x+v*p,y-u*p,rand()*4+.65]}))
  let texture=[]
  for(let j=0;j<H;j++)for(let i=0;i<W;i++){
   let x=i-ox,y=j-oy+4,u=x+noise(i,j,5)*.9+noise(j,i,2)*.37,v=y+noise(j,i,7)*.8+noise(i,j,2)*.4
   let d=500,f=200,dir=0
   for(let [a,b,m,n,w] of edges){
     let dist=(u-a)*m+(v-b)*n
     d=min(d,dist)
     if(dist/w<f){f=dist/w;dir=.6*m+.8*n}
   }
   let notch=0
   if(d<8)for(let [a,b,r] of chip)notch=max(notch,r-abs(u-a)-abs(v-b)*.8)
   d-=max(0,notch-.4)
   let wide=noise(i,j,22),mid=noise(i,j,8),gr=noise(i,j,2.6),band=noise(i-6,j*3.4+i*1.8,8)
   let m=wide*4+mid*1.7+gr*.55
   let v1=abs(sin((y+x*.58+m+id)*.092)),v2=abs(sin((x-y*.51+m+mid+id)*.066))
   let film=v1<.065&&mid+wide>.25?1:.0,crack=v2<.048&&mid>.11?1:0
   let h=sat(f+.084*wide)*7.5+wide*1.5+mid*.43+gr*.13+band*.07+sat(d/32)*2-notch*1.5
   texture.push({d,dir,h,notch,flat:f,cloud:wide*.82+mid*.51+gr*.54+band*.53,film,crack})
  }
  const get=(i,j)=>texture[i+j*W]||{d:-50,h:0}
  let c=createCanvas(W,H),g=c.getContext('2d'),pix=g.createImageData(W,H)
  for(let j=1;j<H-1;j++)for(let i=1;i<W-1;i++){
   let {d,dir,h,notch,flat,cloud,film,crack}=get(i,j)
   let side=max(get(i-1,j-3).d,get(i-2,j-6).d,get(i-3,j-9).d)
   if(max(side,d)<-2.6)continue
   let x=(i-ox)/64,y=(j-oy+4)/64,r=hypot(x,y),grain=rand()-.5
   let dx=(get(i+1,j).h-get(i-1,j).h)/2,dy=(get(i,j+1).h-get(i,j-1).h)/2,L=(dx*.6+dy*.82)/sqrt(dx*dx+dy*dy+.85)
   let outer=ss(35,9,d)
   let n=3.05+(.7+.5*outer)*cloud+.96*grain+.8*outer+L*2.8-.55*x-.7*y
   if(flat<1.02)n+=2.65*L+1.4
   if(d<2.4&&dir>.1)n+=2.4*dir
   if(d<.6)n-=1.4
   if(flat>.85&&flat<1.13)n+=1.32*dir
   if(crack)n-=outer*2
   if(d<0)n=1.24+.45*cloud+.52*dir+1.35*ss(.2,2,side)*ss(6,1,side)+noise(i-j*.32,j*.2,2)*.91+grain*.61
   if(max(side,d)<.3)n=0
   n=max(0,min(11.99,n))
   let co=colors[floor(n)].map((v,k)=>mix(v,colors[floor(n)+1][k],n%1*.65))
   if(d>1&&((film&&outer>.26&&rand()>.22)||(rand()<.012&&d<18)))co=co.map((m,k)=>mix(m,[238,181,94][k],(.2+rand()*.8)*outer))
   let q=(j*W+i)*4
   pix.data.set([...co.map(v=>floor(v)),255],q)
  }
  g.putImageData(pix,0,0)
  return c
 }
const makeSigns=(j,small=false)=>{
 let ink=[],fine=[],solid=[]
 const l=(...s)=>ink.push(...s),f=(...s)=>{if(!small)fine.push(...s)},b=(...s)=>solid.push(...s)
 const circ=(x,y,r)=>'M'+(x-r)+' '+y+'a'+r+' '+r+' 0 1 0 '+2*r+' 0 a'+r+' '+r+' 0 1 0 -'+2*r+' 0Z'
 const dot=(x,y,r=3.45)=>b(circ(x,y,r)),ring=(x,y,r)=>l(circ(x,y,r))
 const star=(x,y,w=5,h=9)=>{if(!small)b('M'+x+' '+(y-h)+' l'+(.26*w)+' '+(.72*h)+' '+(.74*w)+' '+(.28*h)+' -'+(.74*w)+' '+(.26*h)+' -'+(.26*w)+' '+(.74*h)+' -'+(.26*w)+' -'+(.74*h)+' -'+(.74*w)+' -'+(.26*h)+' '+(.74*w)+' -'+(.28*h)+'Z')}
 switch(j){
 case 48: // mercury, two returning droplets
   ring(0,1,15.6)
   l('M0 16.6V39 M-11 29H11 M0 -14.6 Q-19 -15 -24 -28 M0 -14.6 Q19 -15 24 -28')
   if(small){dot(-24,-28,5.8);dot(24,-28,5.8)}else{ring(-25,-32,5.2);ring(25,-32,5.2);star(0,1,5.8,9);f('M-31 -19 Q-18 -8 -16 -8 M31 -19 Q18 -8 16 -8')}
   break
 case 49: // sulphur under heat
   l('M0 -34 L-28 12 H28 Z M0 12 V38 M-12 26 H12')
   if(!small){f('M-32 1 L-16 -26 M32 1 L16 -26 M-33 12 H-37 M33 12 H37');b('M-6 2 Q-10 -4 -2 -11 Q-4 -5 1 -3 Q4 -6 3 -9 Q13 0 4 5 Q6 1 0 -1 Q2 1 -1 6 Q-5 5 -6 2Z');dot(0,-35,3.2)}
   break
 case 50:
   l('M-25 -19 Q0 -14 25 -19 L25 0 Q25 22 0 36 Q-25 22 -25 0Z M-11 -19 Q0 -46 11 -19')
   f('M-18 6 Q-17 18 0 28 Q17 18 18 6');ring(0,0,8);dot(0,0,2.6);break
 case 51:
   l('M-31 -4 Q-18 -17 0 5 Q18 -17 31 -4 M0 5 V32 M-10 23 H10')
   ring(0,-20,9);f('M-27 -17 Q-18 -15 -15 -7 M27 -17 Q18 -15 15 -7');dot(0,33);break
 case 52:
   l('M-26 -24 H26 L0 22 Z M0 -10 V36 M-13 29 H13');f('M-29 -31 H29');dot(0,-10);break
 case 53:
   l('M-32 -7 C-15 -31 11 9 30 -14 M-32 10 C-12 -13 13 26 31 4 M-12 17 Q0 21 12 17 L0 34Z')
   star(-2,-27,4,6);break
 case 54:
   l('M-6 -27 C-31 -26 -32 6 -10 6 Q-1 6 2 0 Q7 -8 17 -7 C36 -6 32 26 6 27 M0 -17 V17')
   dot(-7,-27);dot(7,27);f('M-8 0H8');break
 case 55:
   ring(-12,0,18);ring(12,0,18);l('M0 -14 V-30 M0 14 V30')
   f('M-8 -25 H8 M-8 25H8');star(0,0,4,8);break
 case 56:
   l('M0 -36 C-9 -19 -22 -10 -22 2 A22 22 0 0 0 22 2 C22 -10 9 -19 0 -36Z M0 24 V37 M-8 31H8')
   f('M-14 -3 Q-20 9 -6 15');star(1,1,9,13);break
 case 57:
   l('M-24 -6 Q-17 26 6 16 Q17 11 19 -6 M-30 -6 Q-14 -15 0 -6 T30 -6 M0 17 V31 M-11 31 H11')
   f('M-9 -21 Q-1 -18 7 -23');dot(29,6);dot(0,-31,2.7);break
 case 58:
   ring(0,0,12)
   l('M0 -33 V-13 M0 13V33 M-33 0H-13 M13 0H33 M-20 -20L-9 -9 M20 -20L9 -9 M-20 20L-9 9 M20 20L9 9')
   f('M-7 -27 H7 M-7 27H7 M-27 -7V7 M27 -7V7');star(0,0,4,7);break
 case 59:
   l('M-26 -7 L-1 23 L27 -19 M14 -16 L27 -19 L27 -6 M-12 31 H12')
   if(!small)ring(-29,-11,4.9);star(0,-11,5,10);break
 case 60: // salt
   ring(-1,0,22)
   l('M-23 0 H21 M-30 30 L30 -30 M13 -29 L30 -30 L29 -13')
   f('M-30 20 L-20 30 M-23 21 L-19 25');b('M30 -30 L27 -18 L23 -23 L18 -27Z')
   break
 case 61:
   l('M-30 15 H9 C36 15 35 -20 9 -20 H-20 M-9 -31 L-21 -20 L-9 -9 M0 15 V32')
   f('M-8 27 H8');dot(-30,15);break
 case 62:
   ring(0,0,12);l('M24 -18 C14 -34 -15 -32 -26 -11 Q-36 20 -4 29 Q21 34 29 8 M17 15 L29 8 L34 20')
   dot(0,0,3);break
 case 63:
   l('M-7 -30 C-40 -21 -40 19 -7 30 Q-30 -1 -7 -30 Z M5 -30 C38 -20 38 20 5 30 Q28 0 5 -30Z')
   star(0,0,7,16);f('M-4 -25 H4 M-4 25 H4');break
 case 64:
   l('M0 -33 L30 0 L0 33 L-30 0 Z M-30 0H-11 M30 0H11')
   ring(0,0,10);star(0,0,3.7,6);f('M0 -31V-19 M0 31V19');break
 case 65:
   l('M-18 -19 L8 -28 M-5 -23 L9 27 M-27 12 H27 M-14 23 H-2 M18 23 H28')
   f('M-16 -5 L10 -14 M-7 -12 L4 -16');b('M9 32 L3 19 L11 17 Z');break
 case 66:
   ring(0,2,22);l('M-15 -19 L-15 23 M15 -19 L15 23 M-15 -12 H15 M-15 16 H15 M0 -20V-34')
   f('M-9 -29 H9');star(0,2,5,8);break
 case 67:
   l('M-30 -10 L-15 11 L0 -25 L15 11 L30 -10 M-18 20 H18 M0 20 V34')
   dot(-30,-10);dot(30,-10);star(0,6);break
 case 68:
   l('M-21 -32 H21 L7 -8 Q29 23 0 31 Q-29 23 -7 -8Z M-16 5H16')
   f('M-9 -14 H9');dot(0,17,4);break
 case 69:
   ring(0,0,23);dot(0,0,5)
   f('M0 -36 V-29 M0 36 V29 M-35 0 H-29 M29 0 H35 M-24 -24 L-21 -21 M24 24 L21 21 M-24 24 L-21 21 M24 -24 L21 -21');break
 case 70:
   l('M0 -36 L-23 -7 L-8 -8 L0 29 L8 -8 L23 -7 Z M-22 24 H22')
   f('M-13 31H13');star(0,-14,4.3,8);break
 case 71:
   ring(0,0,15);l('M-24 -9 L-33 0 L-24 9 M24 -9 L33 0 L24 9 M0 -31 V-15 M0 31 V15')
   star(0,0);f('M-7 -28H7 M-7 28H7');break
 case 72:
   l('M0 -33 V33 M-24 0 H24 M-12 -18 H12 M-12 18 H12')
   ring(0,0,10);dot(0,-33);dot(0,33);break
 case 73:
   ring(0,-5,22);l('M0 -17 V-4 L12 2 M0 17 V36 M-10 27 H10')
   f('M-7 -34 H7');break
 case 74:
   ring(-23,15,8);l('M-22 6 C-18 -21 17 -26 29 -4 M13 -5 L29 -4 L30 -19 M-32 29 H-16')
   f('M-10 -3L-14 -17 M2 -9V-26');dot(29,16,3.6);break
 case 75:
   l('M-20 -28 H20 Q16 -7 0 0 Q16 7 20 28 H-20 Q-16 7 0 0 Q-16 -7 -20 -28 Z')
   f('M-10 -16 H10 M-11 21 Q-2 10 11 21');dot(0,0);break
 case 76:
   l('M-27 -23 V23 M-17 0 H30 M18 -12 L30 0 L18 12')
   f('M-34 -12 V12 M-6 -12V12');dot(-27,-23);dot(-27,23);break
 case 77:
   ring(15,-13,13)
   l('M-27 25 Q-15 2 4 -20 M-27 9 Q-18 -9 -8 -16 M-13 27 Q0 7 19 0')
   star(15,-13,5,8);f('M-33 0 L-25 -15');break
 }
 return {ink,fine,solid}
}
 const marks=(g,id,lit,mode)=>{
  let small=mode==='mini',face=mode==='paper',s=makeSigns(id,small)
  const grad=(y,Y,...q)=>{let gr=g.createLinearGradient(0,y,0,Y);q.forEach((c,i)=>gr.addColorStop(i/(q.length-1),c));return gr}
  const line=(s,k,w,fill=false)=>{if(!s.length)return;let p=new Path2D(s.join(' '));if(fill){g.fillStyle=k;g.fill(p)}else{g.strokeStyle=k;g.lineWidth=w;g.stroke(p)}}
  g.lineCap='round';g.lineJoin='round'
  function pass(c,w,sw=0){line(s.ink,c,w);line(s.fine,c,w*.49);line(s.solid,c,w*.12,true);if(sw>0)line(s.solid,c,sw)}
  if(small){pass('#ffe6b4',7.2,.9);return}
  if(face){pass('#352720',4.25,0);return}
  if(mode==='stroke'){pass('#fff4c1',4.5);return}
  if(lit){
   g.save()
   g.shadowColor='#ff9605';g.shadowBlur=24;pass('#d18b26',7.6,2.4);g.shadowBlur=10;pass('#fcb339',6,1);g.restore()
  }else{
   g.save();g.translate(0,1.6);pass('#b3a88096',6.45,2.3);g.restore()
   pass('#0c1114',6.52,2.1)
  }
  let color=lit?grad(-32,36,'#fffee1','#fff5bb','#fffdfa','#ffe994','#fffcd3'):grad(-37,34,'#d69c54','#ffedb8','#f4d790','#fff0c5','#dfad6a')
  pass(lit?'#ffbf5d':'#a26736',4.9,.82)
  pass(color,4.25)
  g.save();g.translate(-.3,-.57);pass(lit?'#fffef1':'#fff5d8aa',1.3);g.restore()
 }
 function carving(g,lit,id){
   const f=(d,c,t=1)=>{let path=new Path2D(d);if(!t){g.fillStyle=c;g.fill(path)}else{g.strokeStyle=c;g.lineWidth=t;g.stroke(path)}}
   const arc=(r,a,b,k,w=1)=>{g.beginPath();g.arc(0,0,r,a,b);g.strokeStyle=k;g.lineWidth=w;g.stroke()}
   let col=lit?'#fcd782':'#b4975e',dim=lit?'#ecae497f':'#a88d5f68'
   const muted=lit?'#ffd887b8':'#b491558c'
   for(let i=0;i<4;i++){
    g.save();g.rotate(PI*i/2)
    let a=PI/2-.15
    arc(48,.15,a,'#0b1217bf',2.67)
    arc(48,.15,a,muted,1.15)
    arc(51,.22,.48,dim,.83);arc(51,a-.32,a-.08,dim,.83)
    f('M-3.35 -48 L0 -53 L3.35 -48 L0 -43.2 Z',col,1.25)
    f('M0 -50 L1.7 -48 L0 -46 L-1.7 -48Z',col,0)
    for(let k=0;k<7;k++){
      let t=.7854+(k-3)*.059
      let r=49.5,R=50.75+(k===3?3:1)
      f('M'+r*cos(t)+' '+r*sin(t)+'L'+R*cos(t)+' '+R*sin(t),k===3?col:dim,1.12)
    }
    g.restore()
   }
 }
 for(let id of ids){
   let tile=base(id)
   for(let mode of ['mini']){
    let small=mode==='mini',d=small?90:195,c=createCanvas(d,d),g=c.getContext('2d')
    g.translate(d/2,d/2);g.scale(small?1.04:2.17,small?1.04:2.17)
    marks(g,id,false,mode)
    await add(mode+id,c.toBuffer('image/png'))
   }
   for(let lit of [0,1]){
    let c=createCanvas(W,H),g=c.getContext('2d');g.drawImage(tile,0,0);g.translate(ox,oy-4)
    if(lit){
     let a=g.createRadialGradient(0,0,0,0,0,65)
     a.addColorStop(0,'#cf691d61');a.addColorStop(.6,'#ef823e33');a.addColorStop(1,'#f5ac3800');g.fillStyle=a;g.fillRect(-65,-65,130,130)
    }
    carving(g,lit,id)
    marks(g,id,lit,'stone')
    await add('engrave'+id+'_'+lit,c.toBuffer('image/png'))
   }
 }
}

async function build(){
 const dir=path.resolve(__dirname,'../../../02_Prototype/AlchemyGodot/art/ui/combat/rune_draft')
 fs.mkdirSync(dir,{recursive:true})
 const ids=Array.from({length:30},(_,i)=>i+48)
 const atlases={mini:createCanvas(540,450),stones:createCanvas(960,840),lit:createCanvas(960,840)}
 const add=async (key,buffer)=>{
   const tile=await loadImage(buffer), idx=Number(key.match(/\d+/)[0])-48
   const name=key.startsWith("mini")?"mini":key.endsWith("_1")?"lit":"stones"
   atlases[name].getContext('2d').drawImage(tile,idx%6*tile.width,Math.floor(idx/6)*tile.height)
 }
 await drawRunes({createCanvas,Path2D,ids,add})
 for(const [name,atlas] of Object.entries(atlases)){
   fs.writeFileSync(path.join(dir,name+'.png'),atlas.toBuffer('image/png'))
 }
}
build().catch(e=>{console.error(e);process.exitCode=1})
