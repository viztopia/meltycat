'use strict';
/* 多订了 · Every frame is pure in (t, seed, skin, knock). All times in seconds. */
const PaperScore = (() => {
 const W=376,H=240,OX=150,OY=36,BASE=72,RIM=48,DX=27,HOME=-53,CONTACT=44;
 const C=(x,a=0,b=1)=>Math.max(a,Math.min(x,b));
 const mix=(a,b,u)=>a+(b-a)*u;
 const u=(t,a,b)=>C((t-a)/(b-a));
 const ease=x=>x*x*(3-2*x);
 const s=(t,a,b)=>ease(u(t,a,b));
 const gate=(t,a,b,c,d)=>s(t,a,b)*(1-s(t,c,d));
 const peak=(t,a,b,c)=>gate(t,a,b,b,c);
 const damp=(t,k,f,delay=0)=>t<delay?0:Math.sin((t-delay)*f)*Math.exp(-(t-delay)*k);
 const lead=(t,a,b)=>1-Math.pow(1-u(t,a,b),3);
 const rad=a=>a*Math.PI/180;
 const smooth=(t,list)=>{let [p,v]=list[0];for(let i=1;i<list.length;i++){const [q,y]=list[i];if(t<=q)return mix(v,y,s(t,p,q));p=q;v=y;}return v};
 const rng=seed=>()=>{seed=(seed+0x6D2B79F5)|0;let a=seed;a=Math.imul(a^a>>>15,a|1);a^=a+Math.imul(a^a>>>7,a|61);return ((a^a>>>14)>>>0)/4294967296};
 const cats = Object.fromEntries(Object.entries(PAPER_SKINS).map(([id,value])=>[id,MeltyCat.parseSkin(value)]));
 const plans = new Map();
 function plan(seed=17) {
   if(plans.has(seed))return plans.get(seed);
   const r=rng(seed), first=3.48+r()*.16;
   const bites=[first, first+.85+.26*r()];bites.push(bites[1]+1.35+.55*r());
   const free=bites[2]+.66, stop=free+.78, hint=stop+.68, wake=hint+.79;
   const mode=seed%3;
   const lagger=[0,2,1][mode], order=[2,1,0].filter(i=>i!==lagger).concat(lagger);
   const foldTimes=[],copy=[], answer=[];
   for(let i=0;i<3;i++){
     const n=order.indexOf(i);
     foldTimes[i]=wake+[0,.44,.94+.26*r()][n];
     copy[i]=wake+2.43+n*.117;
     answer[i]=wake+4.01+[.03,mode===1?.27:.09,.56+r()*.32][n];
   }
   const again=answer[lagger]+.69, fold=again+2.14, close=fold+1.26, exit=close+1.22;
   const duration=Math.ceil((exit+2.51)*30)/30;
   const p={seed,bites,first,free,stop,hint,wake,lagger,order,foldTimes,copy,answer,again,fold,close,exit,duration,mode};
   if(plans.size>64) plans.clear();plans.set(seed,p);return p;
 }
 function eventTimes(p) {
    return [0,1.27,2.09,3.04,p.first-.11,p.first,p.first+.29,p.bites[1]+.23,p.bites[2]-.18,p.bites[2]+.08,p.bites[2]+.43,p.stop+.15,p.hint+.07,p.wake+.25,p.wake+.8,p.wake+1.79,p.wake+2.98,p.answer[p.lagger]-.57,p.answer[p.lagger]+.04,p.again+.3,p.fold+.65,p.close+.64,p.exit+.45,p.duration-.03];
 }
 function boxAt(t,p) {
   let x=mix(-238,HOME,lead(t,.15,1.13))+4*damp(t-1,5.8,14);
   x+=-5*peak(t,1.66,1.95,2.21)+19*s(t,1.99,2.33)+(CONTACT-DX-HOME-19)*s(t,2.40,2.94)+2.2*damp(t-2.94,7,17);
   let y=-3.8*peak(t,.69,.91,1.08)-2.2*peak(t,1.08,1.18,1.31)-3.1*peak(t,2,2.16,2.32)-6.6*peak(t,2.39,2.63,2.92);
   let a=-4.8*gate(t,.43,.72,.9,1.08)+1.2*damp(t-1.08,5,17)+2.2*peak(t,1.99,2.13,2.32)-4.3*peak(t,2.38,2.65,2.91);
   let flap=gate(t,1.1,1.57,p.close-.28,p.close+.04), recoil=damp(t-1.54,4.8,13);
   let dent=0, pressure=0, column=0;
   const wing=-.82*peak(t,1.76,1.94,2.075)+.59*peak(t,1.99,2.12,2.31)-1.16*peak(t,2.14,2.36,2.49)+.69*peak(t,2.4,2.64,2.9)+.47*damp(t-2.94,6,18);
   for(let j=0;j<3;j++){
     const z=t-p.bites[j];
     x+=j<2 ? 9*s(z,.04,.26)+18*s(z,.17,.55)+2.6*damp(z-.55,8,19) : 8*s(z,.04,.25)+3.5*peak(z,.25,.41,.58);
     if(z>-.4&&z<.66){column=2-j; dent=1.5*peak(z,-.065,.045,.16)+.6*gate(z,.01,.09,j===2?.53:.16,j===2?.63:.26);
        pressure=gate(z,-.07,.02,j===2?.55:.185,j===2?.62:.29)}
     recoil+=.55*damp(z-.04,6,22);
   }
   const jolt=t-p.free;
   x+=(HOME-(CONTACT+DX+8))*s(jolt,0,.73)-4.7*damp(jolt-.73,5.4,16);
   y+=-6*peak(jolt,.075,.29,.53)-1.3*peak(jolt,.53,.59,.7);
   a+=-7.2*peak(jolt,.02,.21,.51)+2.4*damp(jolt-.51,7.5,19);
   recoil+=.7*damp(jolt-.53,5,18);
   for(const q of p.answer)recoil+=.3*damp(t-q,8,24);
   recoil+=-.65*damp(t-p.close,7,19);
   x+=4*peak(t,p.exit-.33,p.exit-.02,p.exit+.26)-189*Math.pow(u(t,p.exit,p.exit+1.05),1.6);
   y+=-3*peak(t,p.exit+.09,p.exit+.31,p.exit+.5);
   a+=-3.9*peak(t,p.exit+.09,p.exit+.31,p.exit+.5);
   return {x,y,a,flap,recoil,dent,pressure,column,wing};
 }
 function facePoint(h,x,y,z=16) {
    const q=h.gaze.project(x,y,z), a=rad(h.angle);
    return {x:h.center.x+q.x*Math.cos(a)-q.y*Math.sin(a),y:h.center.y+q.x*Math.sin(a)+q.y*Math.cos(a)};
 }
 function catAt(t,p,b,skin,tap) {
    const spec=cats[skin], {first,free,stop,wake,hint,fold,close,again,exit}=p;
    const rev=gate(t,.72,1.49,exit+.8,exit+2.32);
    const c=MeltyCat.newPose({x:-60,y:56});
    c.alert=rev;
    const inspect=gate(t,1.17,1.71,1.98,2.32);
    const advance=gate(t,2.22,2.98,free+.1,stop+.14);
    const peek=gate(t,stop+.1,stop+.65,wake-.17,wake+.21);
    const surprise=gate(t,wake+.02,wake+.29,wake+1.12,wake+1.98);
    const shock=gate(t,again+.17,again+.39,again+1.32,fold+.19);
    const check=gate(t,fold+.12,fold+.43,close+.11,close+.46);
    const secondLook=gate(t,close+.25,close+.44,exit+.04,exit+.32);
    const read=gate(t,wake+2,wake+2.31,wake+3.21,wake+3.65);
    const lookAtUs=gate(t,again+.72,again+1.01,fold+.05,fold+.25);
    let hunt=inspect*.32+surprise*.8+.35*read+shock*.99+.28*check+.61*secondLook+.4*peak(t,hint+.065,hint+.22,hint+.49);
    hunt+=gate(t,1.94,2.31,2.87,3.18)*.49+gate(t,free-.04,free+.1,stop-.45,stop+.03)*.88;
    let body=.68*advance+.12*inspect+.12*peek+.51*surprise+.13*read+.61*shock+.2*secondLook;
    let stretch=-2.8*inspect-5.7*advance-4*peek-1.4*surprise-1.1*read-2*check;
    let down=-6.2*advance+1.3*inspect+3.8*peek-1.9*surprise+2.4*check-.87*shock;
    let tilt=2.9*inspect-4.1*peek-5.4*surprise-14.4*read+2.3*check+6*secondLook;
    let eye=smooth(t,[[0,0],[.7,0],[.97,.27],[1.12,.25],[1.4,.86],[1.67,1],[exit+.9,1],[exit+1.69,.57],[exit+2.25,0]]);
    let squint=0, tw=0, blink=0, lock=0, tx=0,ty=0,angle=0;
    for(const [at,sgn] of [[.47,-1],[.74,-1],[1.57,1],[free+.34,-1],[hint+.14,1],[wake+1.44,-1],[again+.18,1],[fold+.82,-1],[exit+.26,-1]]){
       tw+=sgn*peak(t,at,at+.064,at+.153);
    }
    for(const q of [1.88,p.bites[1]+.58,stop-.06,wake+1.85,wake+3.55,fold+.49,exit+.36]){
       blink+=gate(t,q-.059,q+.004,q+.048,q+.159);
    }
    let targetX=mix(b.x+26,46,advance),targetY=56-30*gate(t,wake,wake+1.42,fold,fold+.15);
    targetX=mix(targetX,b.x+DX*(.25+.6*Math.cos(2.8*(t-wake))),gate(t,stop,stop+.28,exit-.42,exit));
    targetX=mix(targetX,56,lookAtUs);targetY=mix(targetY,40,lookAtUs);
    c.cursor={x:mix(targetX,8,advance)+tap.x*9,y:mix(targetY,91,advance)};
    let chompPulse=0, ear=0;
    for(let j=0;j<3;j++) {
      const z=p.manual ? (j===p.manual.j ? p.manual.z : -15) : t-p.bites[j],last=j===2&&!p.manual;
      const approach=gate(z,-.365,-.16,last?.535:.213,last?.694:.397);
      const pinch=gate(z,-.048,.017,last?.508:.16,last?.624:.285);
      const grin=gate(z,-.273,-.127,last?.515:.206,last?.61:.287);
      const tipX=p.manual?.x ?? b.x+DX*(1-j), tipY=p.manual?.y ?? RIM+3.64+b.dent;
      if(approach>0) {
        lock=approach;tx=tipX;
        ty=tipY-9.5*(1-s(z,-.158,0))-6.75*s(z,last?.549:.2,last?.646:.306);
        angle=(j===0?.25:j===1?-.45:.55)*pinch+(1-pinch)*[4.2,-2.6,2.8][j];
        body+=.13*peak(z,-.34,-.156,.004)-.078*pinch;
      }
      chompPulse+=grin;
      const squeeze=gate(z,-.078,.015,last?.42:.135,last?.61:.264);
      eye*=1-squeeze;squint+=squeeze;
      ear+=(j===1?1:-1)*peak(z,-.01,.06,.17);
      hunt+=.31*peak(z,-.39,-.249,-.081);
    }
    if(t>=free-.15&&t<=free+.65) {
      const kick=peak(t,free-.02,free+.16,free+.62);
      tilt+=6.2*kick;stretch+=6*kick;down-=6*kick;
      eye*=1-gate(t,free-.079,free+.026,free+.068,free+.17);
    }
    // A loose chip clings to the last fang. The involuntary little spit is the
    // model for the folded kittens, so their second bite has an on-screen cause.
    const sp=p.spitAt===undefined ? t-wake-3.61 : t-p.spitAt, spit=gate(sp,-.15,-.036,.026,.117);
    const flick=peak(sp,-.08,.038,.278);
    chompPulse+=spit;tilt+=4.7*flick; stretch+=-2.42*flick+3.9*shock;
    down+=2.05*flick-3.7*peak(sp,-.23,-.084,.013);
    body+=.15*peak(sp,-.23,-.084,.169);
    eye*=1-C(blink);
    tw+=tap.flick;eye*=1-.30*tap.flop*(1-lock);
    c.earTwitch=C(tw+ear,-1,1);
    c.eyeOpen=C(eye);c.squint=C(squint);c.chatter=C(chompPulse); c.chatterAge=0;
    c.hunt=C(hunt+.18*tap.flop); c.brace=C(body+.08*tap.flop*(1-lock));
    c.cartonTail=C(.14*advance+.17*surprise+.37*shock+.21*gate(t,free,free+.16,stop-.12,stop+.31)+.05*inspect);
    c.tailMotion=rev*.8;
    c.swing=.12*Math.sin(t*2.68+.09)+.095*Math.sin(t*.88-.5)+.55*peak(t,again,again+.31,again+.74);
    c.tailWave=.16*gate(t,2.3,2.69,free+.26,stop+.3)+.19*gate(t,wake+.29,wake+1.2,again+.19,fold+.17);c.tailWavePhase=4.65*t;
    c.tailTwitch=.24*Math.sin(8*t)*rev;
    for(const at of [...p.bites,hint+.18,again,close])c.tailTwitch+=.83*damp(t-at,4.91,16.7);
    c.pawTuckLeft=.55*(1-rev);c.pawTuckRight=.08*(1-rev);
    const h=MeltyCat._stockHead(c,c.brace*20,spec.isLonghair);
    const raw={x:h.center.x,y:h.center.y,a:h.angle};
    h.angle=mix(raw.a+tilt+tap.flop*2.6,angle,lock);
    const q=facePoint(h,0,18.5);
    h.center.x=raw.x+mix(stretch,tx-q.x,lock);
    h.center.y=raw.y+mix(down+.38*Math.sin(t*2.31),ty-q.y,lock);
    c.cartonHead={x:h.center.x-raw.x,y:h.center.y-raw.y,angle:h.angle-raw.a};
    const fangs=[-1,1].map(side=>[facePoint(h,2.9*side,14.8),facePoint(h,6.2*side,14.6),facePoint(h,4.8*side,14.8+3.7*c.chatter)]);
    return {pose:c,h,fangs,lock};
 }
 function littleAt(t,p,i,tap){
   const q=p.foldTimes[i], lag=p.lagger===i, z=t-p.answer[i];
   const f=gate(t,q,q+.22,p.fold+.16+(lag?.51:0),p.fold+.46+(lag?.51:0));
   const rise=gate(t,q+.07,q+.41,p.fold+.035+(lag?.53:0),p.fold+.33+(lag?.53:0));
   const bounce=damp(t-q-.41,5.5,16);
   const cock=gate(t,p.copy[i],p.copy[i]+.3,p.wake+3.34+i*.07,p.wake+3.74+i*.074);
   const tip=gate(z,-.237,.015,.103,.34);
   const up=peak(z,-.51,-.24,-.07);
   const tilt=(-13.1*cock+4*bounce+(lag?3.6:-1.4)*rise)*(1-tip);
   const y=RIM+3.64-12.5*f-4.65*rise-3.6*bounce+9.29*tip-3.5*up+tap.flop*(3.6-i*.35)*rise*(1-tip)+tap.pop[i]*7.9*rise*(1-tip);
   const x=(i-1)*DX+(lag?1:-.5)*rise*(1-tip);
   let eye=1;
   const hintBlink=i===p.order[0]?gate(t,p.hint,p.hint+.059,p.hint+.107,p.hint+.204):0;
   const wink=i===2 && p.mode===2?gate(t,p.close+.34,p.close+.405,p.close+.506,p.close+.649):0;
   eye*=(1-hintBlink)*(1-wink);
   for(const eyeAt of [q+.15,p.wake+2.03+(2-i)*.117,p.answer[i]+.01,p.again+.2+i*.07])eye*=1-gate(t,eyeAt-.067,eyeAt,eyeAt+.07,eyeAt+.163);
   eye*=1-.42*rise*tap.flop;
   eye*=1-C(tap.pop[i]*1.55);
   let right=gate(t,q+.19,q+.54,p.answer[i]-.66,p.answer[i]-.298)+.38*gate(z,.19,.34,.69,.79);
   return {i,q,f,rise,bounce,lag,x,y,tilt,tip,eye,right,gape:gate(z,-.22,-.09,.11,.19),baby:gate(t,p.answer[i],p.answer[i]+.04,p.fold+0.04,p.fold+.24),
     babyFold:gate(t,p.again+.05+(2-i)*.109,p.again+.29+(2-i)*.109,p.fold-.24+i*.09,p.fold-.04+i*.09),
     babyBlink:gate(t,p.again+(2-i)*.109,p.again+.091+(2-i)*.109,p.again+.195+(2-i)*.109,p.again+.29+(2-i)*.109)};
 }
 function sample(t,seed=17,skin='tuxedo',tapInfo=null,p=plan(seed)) {
    const b=boxAt(t,p);
    const z=tapInfo?tapInfo.age:10;
    const tap={flop:peak(z,0,.092,.34),flick:(tapInfo?.side||1)*peak(z,.025,.119,.243), x:(tapInfo?.side||0)*gate(z,.01,.099,.24,.48),age:z};
    const idx=tapInfo?.idx??1;tap.pop=[0,1,2].map(i=>{const m=Math.abs(i-idx);return (m===0?1:.34)*peak(z-.073*m,.015,.127,.43)});
    const c=catAt(t,p,b,skin,tap);
    const bits=[0,1,2].map(i=>littleAt(t,p,i,tap));
    return {t,p,b,skin,tap,c,bits};
 }
 return {W,H,OX,OY,BASE,RIM,DX,HOME,C,mix,u,ease,s,gate,peak,damp,lead,rad,smooth,rng,cats,plan,eventTimes,facePoint,boxAt,catAt,littleAt,sample};
})();


