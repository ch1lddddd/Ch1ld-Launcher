/* Minbcraft, GPL-3.0. Original landscape generated with node tools/dusk.cjs */
const fs=require('node:fs'),z=require('node:zlib');
const w=576,h=270,px=Buffer.alloc(w*h*3);
let seed=1765;
const rand=()=>((seed=(1664525*seed+1013904223)>>>0)/4294967296);
const rgb=s=>s.match(/../g).map(v=>parseInt(v,16)),mix=(a,b,t)=>a.map((v,i)=>Math.round(v+(b[i]-v)*Math.max(0,Math.min(1,t))));
function put(x,y,c){if(x>=0&&x<w&&y>=0&&y<h)px.set(c,(y*w+x)*3)}
function rect(x,y,a,b,c){for(let j=0;j<b;j++)for(let i=0;i<a;i++)put(x+i,y+j,c)}
const peaks=[[0,134],[95,102],[184,139],[238,116],[271,130],[319,85],[337,97],[378,53],[408,88],[430,77],[473,111],[521,85],[576,111]];
for(let y=0;y<h;y++)for(let x=0;x<w;x++){
 const d=Math.hypot(x-439,y-79);
 let c=mix(rgb('0d1931'),rgb('6375a7'),y/126);
 c=mix(c,rgb('ffb397'),(y-82)/76);
 c=mix(c,rgb('ffd8a6'),.38*Math.exp(-d*d/4200));
 if(d<22)c=rgb('fff1cc');
 put(x,y,c);
}
for(let i=0;i<230;i++){
 const x=rand()*w|0,y=rand()*103|0;
 if(Math.hypot(x-439,y-79)<26)continue;
 const c=rgb(i%4?'9eaed0':'fff1cf');put(x,y,c);
 if(i%25===0){rect(x-1,y,3,1,c);rect(x,y-1,1,3,c)}
}
for(let i=0;i<58;i++){
 const x=rand()*w|0,y=96+rand()*52|0;
 rect(x,y,4+rand()*38|0,1,rgb('e5b1ab'))
}
for(let k=1;k<peaks.length;k++){
 const [a,b]=peaks[k-1],[u,v]=peaks[k];
 for(let x=a;x<u;x++){
  const edge=Math.round((b+(v-b)*(x-a)/(u-a)+Math.sin(x*.54)*1.7+Math.sin(x*.23)*2.5)/2)*2;
  for(let y=edge;y<185;y++){
   const sun=b<v, snow=y<84+7*Math.sin(x*.32+y*.13)+3*Math.cos(x*.68);
   const c=rgb(snow?(sun?'ffe2ca':'abb5dd'):sun?'987f99':'454976');
   put(x,y,mix(c,rgb('ba8c9b'),(y-edge)/115))
  }
 }
}
function pine(x,y,s,c){
 rect(x-1,y-s,2,s,c);
 for(let j=1;j<6;j++){
  const r=Math.ceil(j*s/37);
  rect(x-r,y-s+Math.floor(j*s*.135),2*r+1,Math.ceil(s*.116),c);
 }
}
for(let k=0;k<3;k++){
 let c=rgb(['494673','2a3557','162742'][k]);
 for(let x=0;x<w;x++){
  const y=Math.floor((153+13*k+8*Math.sin(x*.042+k*3)+6*Math.cos(x*.075)-Math.max(0,x-464)*.48-Math.max(0,286-x)*.23)/2)*2;
  rect(x,y,1,186-y,c);
  if(rand()<.17)pine(x,y+3,4+rand()*(k+1)*4|0,c);
 }
}
for(let y=185;y<h;y++){
 const ripple=Math.floor((rand()-.5)*11);
 for(let x=0;x<w;x++){
  const i=((369-y)*w+Math.max(0,Math.min(w-1,x+ripple)))*3;
  let c=mix([...px.subarray(i,i+3)],rgb('253a5e'),.45+(y-185)/200);
  if(Math.abs(x-430+ripple)<rand()*36 && y%3==1)c=mix(c,rgb('ffbe94'),.65);
  put(x,y,c);
 }
}
for(let i=0;i<280;i++)rect(rand()*w|0,rand()*79+187|0,rand()*14|0,1,rgb('55668a'));
for(let x=0;x<w;x++){
 let y=Math.floor((266-Math.max(0,x-440)*.47-Math.max(0,305-x)*.32+Math.sin(x/19)*6)/3)*3;
 rect(x,y,1,h-y,rgb('091528'));
 if((x>479||x<264)&&rand()<.12)pine(x,y+8,25+rand()*64|0,rgb('091528'))
}
for(let y=0;y<h;y++)for(let x=0;x<w;x++){
 const i=(y*w+x)*3;
 put(x,y,mix([...px.subarray(i,i+3)],rgb('071122'),.88/(1+Math.exp((x-238)/44))+.22*Math.pow(y/h,4)));
}
const num=n=>{let b=Buffer.alloc(4);b.writeUInt32BE(n);return b};
function chunk(key,d){const a=Buffer.concat([Buffer.from(key),d]);return Buffer.concat([num(d.length),a,num(z.crc32(a))])}
const rows=[];
for(let y=0;y<h;y++)rows.push(Buffer.from([0]),px.subarray(y*w*3,(y+1)*w*3));
fs.writeFileSync('Natives/resources/MinbDusk.png',Buffer.concat([Buffer.from('89504e470d0a1a0a','hex'),chunk('IHDR',Buffer.concat([num(w),num(h),Buffer.from([8,2,0,0,0])])),chunk('IDAT',z.deflateSync(Buffer.concat(rows))),chunk('IEND',Buffer.alloc(0))]));
