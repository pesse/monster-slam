const fs=require("fs"), tmp="/tmp/cloze-"+process.pid+".rgba";function run(args,input){if(input){fs.writeFileSync(tmp,input);args[args.indexOf("-")]=tmp;args.splice(-1,0,"-frames:v","1")}try{return require("child_process").execFileSync("ffmpeg",["-loglevel","error","-y",...args],{stdio:["ignore","pipe","inherit"],maxBuffer:16000000})}finally{if(input)fs.unlinkSync(tmp)}}
const read=f=>run(['-i',f,'-f','rawvideo','-pix_fmt','rgba','-'])
const write=(f,b,w,h)=>run(['-f','rawvideo','-pix_fmt','rgba','-s',w+'x'+h,'-i','-',...(/webp/.test(f)?['-c:v','libwebp','-lossless','1','-pix_fmt','bgra']:[]),f],b)
const a=read('sources/atlas.png'), clip=t=>Math.max(0,Math.min(1,t)),mix=(x,y,t)=>x+(y-x)*clip(t)
function sample(x,y,c){
let i=(Math.floor(y)*1752+Math.floor(x))*4+c
return mix(mix(a[i],a[i+4],x%1),mix(a[i+7008],a[i+7012],x%1),y%1)
}
let assets={}
function make(name,w,h,m,fn,uniform=false){
for(let s of [2,1]){
let W=w*s,H=h*s,b=Buffer.alloc(W*H*4)
for(let i=0;i<b.length;i+=4){
let x=(i/4%W+.5)/s,y=(Math.floor(i/4/W)+.5)/s
for(let c=0;c<4;c++){
let v=0
for(let dx of [-.25,.25])for(let dy of [-.25,.25])v+=fn(x+dx/s,y+dy/s,c)
b[i+c]=Math.round(v/4)}
if(b[i+3]<12)b.fill(0,i,i+4)
}
let f=name+(s==2?'@2x':'')+'.webp'
write(f,b,W,H)
let z=read(f)
for(let j=0;j<z.length;j+=4)if(!z[j+3])z.fill(0,j,j+3)
if(!z.equals(b)||z[3]||z[(H/2*W+W/2)*4+3]<240)throw Error(f)
if(uniform)for(let y=0;y<H;y++)for(let x=m*s+1;x<W-m*s;x++)if(z.readUInt32LE((y*W+x)*4)!=z.readUInt32LE((y*W+m*s)*4))throw Error(f)
if(s==1)assets[name]={b:z,w,h,m}
}}
make('scroll_body',512,512,48,(x,y,c)=>{
let d=Math.min(x,512-x),v=sample(35+x*1.56,224+y*1.19,c)
return mix(v,[255,241,214,255][c],.86*(d-31)/65)
})
make('scroll_roll',1024,96,96,(x,y,c)=>{
let d=Math.min(x,1024-x),Y=87+(y-48)*1.48
let v=sample(x<512?33+d*1.5:1727-d*1.5,Y,c)
return mix(v,sample(820,Y,c),(d-55)/39)
},true)
for(let [i,n] of ['empty','focus','right','wrong'].entries()){
make('gap_'+n,96,48,12,(x,y,c)=>{
let d=Math.min(x,96-x),Y=[269,416,564,714][i]+(y-24)*3.25
let v=sample(x<48?879+d*3.35:1712-d*3.35,Y,c)
return mix(v,sample(1100,Y,c),(d-10)/2)
},true)}
make('divider',512,24,48,(x,y,c)=>sample(x<48?890+x*2.7:x>464?1709-(512-x)*2.7:1200,838.5+(y-12)*2.65,c),true)
let bg=read('../../../reports/battle_themes/cloze_walk.png')
function coord(t,n,k,m){return t<m?t:t>=n-m?k-n+t:m+Math.floor((t-m)*(k-2*m)/(n-2*m))}
function draw(name,X,Y,W,H,flip=false,mirror=false){
let {b,w,h,m}=assets[name]
for(let y=0;y<H;y++)for(let x=0;x<W;x++){
let u=coord(mirror?W-x-1:x,W,w,m),v=H==h?(flip?h-y-1:y):coord(y,H,h,m)
let j=(v*w+u)*4,k=((Y+y)*1152+X+x)*4
for(let c=0;c<3;c++)bg[k+c]=Math.round(mix(bg[k+c],b[j+c],b[j+3]/255))
}}
let Y=184
draw('scroll_body',96,Y+48,960,284)
draw('scroll_roll',56,Y,1040,96)
draw('scroll_roll',56,Y+284,1040,96,true)
draw('divider',236,Y+104,230,24)
draw('divider',686,Y+104,230,24,false,true)
for(let [n,x,y] of [['focus',222,141],['empty',705,141],['empty',432,198],['right',172,254],['wrong',648,254]])draw('gap_'+n,x,Y+y,192,48)
write('preview/composite-1152x648.png',bg,1152,648)
