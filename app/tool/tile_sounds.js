// Writes the tile sounds of assets/sounds (tile_<look>_<g|y|x|off>[_q].wav) from
// the synthesis of the approved mockup. Run from app/: node tool/tile_sounds.js
const fs = require('fs');
const rnd=s=>()=>(s=(s*16807)%2147483647)/2147483647;
const TIME={reveal:250,hand:160};const foldTimes=quick=>quick?{step:32,len:64}:{step:50,len:100};
const SR=48000,LOUD=.075,CEIL=.28;
let B,LEN;
/* attack a, then an exponential decay that is 50 dB down at d */
const env=(t,d,a)=>t<a?t/a:Math.exp(-5.75*(t-a)/(d-a))*Math.min(1,(d-t)/.004);
function tone(t,f,d,v=1,w='sine',to=f,a=.003){d=Math.min(d,LEN-t);let ph=0;for(let i=0,n=Math.floor(d*SR);i<n;i++){const u=i/SR;ph+=f*Math.pow(to/f,u/d)/SR;const x=ph%1;
 const y=w=='sine'?Math.sin(2*Math.PI*x):w=='tri'?1-4*Math.abs(x-.5):Math.sin(2*Math.PI*x)+Math.sin(6*Math.PI*x)/3+Math.sin(10*Math.PI*x)/5;B[Math.round(t*SR)+i]+=v*y*env(u,d,a)}}
function noise(t,d,f,v=1,type='bp',Q=1,to=f,a=.002){d=Math.min(d,LEN-t);const r=rnd(1+Math.round(f));let x1=0,x2=0,y1=0,y2=0;for(let i=0,n=Math.floor(d*SR);i<n;i++){const u=i/SR,w=2*Math.PI*f*Math.pow(to/f,u/d)/SR,al=Math.sin(w)/(2*Q),c=Math.cos(w);
 const b=type=='bp'?[al,0,-al]:type=='lp'?[(1-c)/2,1-c,(1-c)/2]:[(1+c)/2,-1-c,(1+c)/2];const x=r()*2-1,y=(b[0]*x+b[1]*x1+b[2]*x2+2*c*y1-(1-al)*y2)/(1+al);x2=x1;x1=x;y2=y1;y1=y;B[Math.round(t*SR)+i]+=v*y*env(u,d,a)}}
/* q is the by-hand take; p the pitch of the colour; T the time there is */
const SOUND={
 'bandhani':(p,q,T)=>{[0,.04,.08].slice(0,q?1:3).forEach((t,j)=>tone(t,[523,659,784][j]*p,q?.14:.14,1-j*.15,'tri'));if(q)tone(0,1046*p,.08,.3,'tri')},
 'kantha stitch':(p,q)=>{(q?[0]:[0,.055,.11]).forEach((t,j)=>{noise(t,.022,3600*p,.9,'hp');tone(t+.008,(523+j*110)*p,q?.12:.085,1,'tri')})},
 'athangudi':(p,q,T)=>{tone(0,880*p,T,1);tone(0,880*2.76*p,T*.4,.35);if(!q){tone(.07,1319*p,.17,.7);tone(.07,1319*2.76*p,.06,.2)}},
 'kolam':(p,q,T)=>{tone(0,392*p,T,1,'sine',587*p,.02);noise(0,T*.8,2600*p,.5,'bp',4,3600*p,.025)},
 'shisha':(p,q,T)=>{noise(0,T,2400*p,.45,'bp',5,7000*p,T*.4);tone(0,1319*p,T,.5,'sine',2637*p,T*.35);tone(T*.3,1976*p,T*.65,.45,'sine',1976*p,.02);tone(T*.55,3951*p,T*.4,.25)},
 'jali screen':(p,q)=>{(q?[0]:[0,.05,.1]).forEach((t,j)=>{tone(t,[294,370,440][j]*p*(q?1.5:1),q?.14:.11,1,'tri');noise(t,.016,1400,.8,'bp',3)})},
 'block print':(p,q,T)=>{tone(0,260*p,q?.11:.17,1,'sine',150*p);noise(0,.045,900*p,1.4,'lp');if(!q)noise(.11,.09,2200*p,.25,'bp',1.5)},
 'riso halftone':(p,q,T)=>{noise(0,q?.09:.13,700*p,1,'bp',1.5,2600*p,.012);if(q)noise(.05,.09,2600*p,.8,'bp',1.5,1400*p,.008);else noise(.095,.13,2600*p,.9,'bp',1.5,800*p,.012);tone(q?0:.095,440*p,q?.1:.11,.25,'square')},
 'wax seal':(p,q,T)=>{tone(0,420*p,q?.14:.2,1,'sine',170*p);noise(0,q?.09:.14,1200*p,1.2,'lp',4,300*p,.004)},
 'cut gems':(p,q,T)=>{(q?[2093,3136]:[1568,2093,2637,3136]).forEach((f,j)=>tone(j*(q?.018:.027),f*p,T-j*.028-.01,.8-j*.1))},
 'origami':(p,q)=>{const {step,len}=foldTimes(q);[0,1,2,3].forEach(j=>{const t=j*step/1000;noise(t,len*.00042,(3400+j*280)*p,.6,'bp',1.1,(2200+j*200)*p,.008);noise(t+len*.0005,len*.00048,(1700+j*170)*p,1.3,'bp',2.2);tone(t+len*.0005,(330+j*55)*p,len*.0004,.3,'tri')})},
 'split flap':(p,q)=>{(q?[[0,.3],[.128,1]]:[[0,.3],[.105,.45],[.203,1]]).forEach(([t,v],j,a)=>{const end=j==a.length-1;noise(t,end?.03:.022,2200*p,1.2*v,'bp',2);tone(t,(end?190:260)*p,end?(q?.03:.045):.03,v,'square')})},
 'scratch card':(p,q,T)=>{tone(0,520*p,T*.3,.25,'tri');(q?[0,.24,.48]:[0,.2,.4,.6]).forEach((u,j)=>noise(u*T,T*(q?.24:.2),(j%2?3100:4200)*p,1-j*.08,'bp',1.4,(j%2?4600:2600)*p,.004));tone(T*.8,1760*p,T*.19,.3)},
 'chatai weave':(p,q)=>{noise(0,q?.12:.11,800*p,1,'bp',4,2000*p,.012);if(!q)noise(.085,.13,1100*p,.9,'bp',4,2600*p,.012);tone(q?0:.085,330*p,q?.09:.1,.15,'tri')},
 'patang kite':(p,q,T)=>{if(q)tone(0,660*p,T,1,'sine',1200*p,.012);else{tone(0,620*p,.13,1,'sine',1250*p,.012);tone(.085,1250*p,.155,.6,'sine',820*p,.02)}noise(0,T*.8,900*p,.35,'bp',2,2400*p,.02)},
 'diya':(p,q,T)=>{noise(0,.035,3200*p,.8,'hp');noise(.01,T-.02,600*p,.8,'lp',1,1800*p,.03);tone(0,330*p,T,.7,'sine',330*p,.015);tone(0,495*p,T*.9,.4,'sine',497*p,.02)},
 'filling jar':(p,q)=>{(q?[0]:[0,.055,.11]).forEach((t,j)=>tone(t,(280+j*90)*p*(q?1.2:1),q?.14:.1,1,'sine',(620+j*170)*p*(q?1.2:1),.006))},
 'contour map':(p,q,T)=>{(q?[587]:[784,587,440]).forEach((f,j)=>{tone(j*.05,f*p,T-j*.05-.03,1);tone(j*.05,f*4*p,.05,.2)})},
 'punched ticket':(p,q)=>{(q?[0]:[0,.075]).forEach((t,j)=>{noise(t,.025,1500*p,1.6,'bp',3);tone(t,(520+j*190)*p,q?.11:.09,.8,'square')})},
 'mosaic':(p,q)=>{const r=rnd(9);for(let j=0,n=q?3:6;j<n;j++){const t=j*(q?.028:.026);noise(t,.016,(1600+r()*1600)*p,1.4,'bp',6);tone(t,(700+r()*500)*p,q?.06:.07,.6,'tri')}},
 'button cushion':(p,q)=>{tone(0,240*p,q?.14:.13,1,'sine',480*p,.006);if(!q)tone(.095,300*p,.12,.55,'sine',520*p,.006)},
 'pillow':(p,q,T)=>{noise(0,T,1400*p,1,'lp',.7,300*p,.018);tone(0,200*p,T*.85,.7,'sine',150*p,.015)},
 'heart':(p,q)=>{(q?[[0,1]]:[[0,1],[.085,.65]]).forEach(([t,v])=>{tone(t,190*p,q?.14:.12,v,'sine',130*p,.006);tone(t,380*p,.09,.5*v,'tri',260*p,.006)})},
 'flower':(p,q,T)=>{(q?[659,988]:[523,659,784,1047]).forEach((f,j)=>tone(j*(q?.02:.035),f*p,T-j*(q?.02:.035)-.01,.8,'sine',f*p,.01))},
 'honey hexagon':(p,q)=>{if(q)tone(0,240*p,.14,1,'sine',520*p,.008);else{tone(0,200*p,.09,1,'sine',500*p,.008);tone(.06,500*p,.09,.75,'sine',270*p,.008);tone(.125,270*p,.11,.55,'sine',380*p,.008)}},
 'cloud':(p,q,T)=>{[392,494,587].forEach((f,j)=>{tone(0,f*p,T,.6,'sine',f*p,.02+j*.008);tone(0,f*1.008*p,T,.35,'sine',f*1.008*p,.025)});noise(0,T*.8,900*p,.4,'lp',.5,1800*p,.03)},
 'dewdrop':(p,q)=>{tone(0,520*p,q?.13:.09,1,'sine',1500*p,.004);if(!q){tone(.07,900*p,.08,.6,'sine',1900*p,.004);tone(.125,1300*p,.085,.3,'sine',2300*p,.004)}},
 'plump star':(p,q,T)=>{tone(0,520*p,q?.08:.11,.7,'tri',1320*p,.012);if(q)tone(.045,2093*p,.11,.7,'tri');else[2093,2637,3136].forEach((f,j)=>tone(.085+j*.03,f*p,.155-j*.03,.6,'tri'))}};
const SOUND_TX={
 'cotton':(p,q,T)=>{noise(0,T*.7,1700*p,1,'lp',.6,700*p,.02);tone(0,230*p,T*.45,.25,'sine',180*p,.01)},
 'linen':(p,q,T)=>{noise(0,T*.3,4200*p,.8,'bp',1.2,3000*p,.006);if(!q)noise(.09,.1,3400*p,.6,'bp',1.4,5000*p,.01);tone(0,520*p,.05,.2,'tri')},
 'canvas':(p,q,T)=>{noise(0,.05,800*p,1.4,'lp',1,400*p);tone(0,170*p,q?.09:.13,.8,'sine',130*p);noise(.03,T*.6,2300*p,.35,'bp',1,1500*p,.015)},
 'cardboard':(p,q)=>{(q?[0]:[0,.085]).forEach((t,j)=>{tone(t,(210+j*40)*p,q?.11:.09,1-j*.35,'tri',(180+j*40)*p);noise(t,.03,620*p,1,'bp',2.5)})},
 'denim':(p,q,T)=>{for(let j=0,n=q?4:7;j<n;j++)noise(j*(q?.022:.027),.02,(1300+j*190)*p,1,'bp',3.5);tone(0,260*p,T*.5,.2,'tri')},
 'wool':(p,q,T)=>{noise(0,T,520*p,1,'lp',.6,260*p,.035);tone(0,150*p,T*.8,.7,'sine',120*p,.03)},
 'walnut':(p,q)=>{(q?[0]:[0,.09]).forEach((t,j)=>{const f=(430-j*60)*p;tone(t,f,q?.12:.09,1-j*.3);tone(t,f*2.57,.035,.5-j*.2);noise(t,.01,1900*p,.5,'bp',2)})},
 'leather':(p,q,T)=>{noise(0,.04,1100*p,1.3,'lp',2,500*p);tone(.01,190*p,q?.11:.18,.55,'sq',260*p,.02);if(!q)noise(.09,.12,900*p,.45,'bp',7,1500*p,.02)},
 'granite':(p,q)=>{(q?[0]:[0,.06]).forEach((t,j)=>{noise(t,.018,3100*p,1.6,'bp',4);tone(t,(1250-j*200)*p,.045,.6,'tri');tone(t,(210)*p,.05,.5)})},
 'marble':(p,q,T)=>{noise(0,.008,5000*p,.7,'hp');tone(0,1760*p,T,.9);tone(0,1760*2.41*p,T*.4,.3);if(!q)tone(.075,2217*p,T-.08,.35)},
 'brushed metal':(p,q,T)=>{noise(0,T*.55,3800*p,.5,'bp',2,6200*p,.02);[[880,1],[2112,.6],[3485,.4]].forEach(([f,v])=>tone(T*(q?.1:.2),f*p,T*(q?.85:.75),v*.8))}};
SOUND.plain=(p)=>{for(let i=0;i<B.length;i++){const x=i*44100/SR*p,j=Math.floor(x);if(j+1>=TILE_WAV.length)break;B[i]=(TILE_WAV[j]+(TILE_WAV[j+1]-TILE_WAV[j])*(x-j))/32768}};
/* plain: the app's own tile recording, at the colour's pitch */
const wav=fs.readFileSync('assets/sounds/tile1.wav');let at=12;while(wav.toString('ascii',at,at+4)!='data')at+=8+wav.readUInt32LE(at+4);
const TILE_WAV=new Int16Array(wav.buffer.slice(wav.byteOffset+at+8,wav.byteOffset+at+8+wav.readUInt32LE(at+4)));
SOUND.plain=(p)=>{for(let i=0;i<B.length;i++){const x=i*44100/SR*p,j=Math.floor(x);if(j+1>=TILE_WAV.length)break;B[i]=(TILE_WAV[j]+(TILE_WAV[j+1]-TILE_WAV[j])*(x-j))/32768}};
/* loudness as heard (ITU-R BS.1770 K-weighting), over the loudest 100 ms */
function loudness(x){const bq=(x,b,a)=>{let x1=0,x2=0,y1=0,y2=0;return x.map(v=>{const y=b[0]*v+b[1]*x1+b[2]*x2-a[0]*y1-a[1]*y2;x2=x1;x1=v;y2=y1;y1=y;return y})};
 const k=bq(bq(x,[1.53512485958697,-2.69169618940638,1.19839281085285],[-1.69065929318241,.73248077421585]),[1,-2,1],[-1.99004745483398,.99007225036621]);
 const W=Math.min(k.length,SR/10);let s=0,m=0;for(let i=0;i<k.length;i++){s+=k[i]*k[i];if(i>=W)s-=k[i-W]*k[i-W];if(i>=W-1)m=Math.max(m,s)}return Math.sqrt(m/(SR/10))}
const peak=x=>x.reduce((m,v)=>Math.max(m,Math.abs(v)),0);
/* a lower pitch for a colour taken off */
const PITCH={g:1,y:.84,x:.667,off:.56};
const all={...SOUND,...SOUND_TX};
for(const [name,make] of Object.entries(all))for(const [c,p] of Object.entries(PITCH))for(const quick of [false,true]){
 if(c=='off'&&!quick)continue;
 /* the bare tile's reveal keeps the app's own sound */
 if(name=='plain'&&!quick)continue;
 LEN=(quick?TIME.hand:TIME.reveal)/1000;B=new Float64Array(Math.round(LEN*SR));make(p,quick,LEN);
 let x=Float32Array.from(B),top=peak(x);x=x.map(v=>v/top);
 for(let i=0;i<12;i++){const g=LOUD/loudness(x);x=x.map(v=>v*g);if(peak(x)<=CEIL)break;x=x.map(v=>CEIL*Math.tanh(v/CEIL))}
 /* halved to 24 kHz */
 const n=x.length>>1,out=Buffer.alloc(44+n*2);
 out.write('RIFF',0);out.writeUInt32LE(36+n*2,4);out.write('WAVEfmt ',8);out.writeUInt32LE(16,16);out.writeUInt16LE(1,20);out.writeUInt16LE(1,22);
 out.writeUInt32LE(24000,24);out.writeUInt32LE(48000,28);out.writeUInt16LE(2,32);out.writeUInt16LE(16,34);out.write('data',36);out.writeUInt32LE(n*2,40);
 for(let i=0;i<n;i++)out.writeInt16LE(Math.round(Math.max(-1,Math.min(1,(x[2*i]+x[2*i+1])/2))*32767),44+i*2);
 fs.writeFileSync(`assets/sounds/tile_${name.replace(/ /g,'_')}_${c}${quick?'_q':''}.wav`,out)}
