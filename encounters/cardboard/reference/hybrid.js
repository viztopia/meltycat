'use strict';
/* Original authored scenes, plus exactly one desk interaction. No runtime package scripts. */
const Hybrid=(()=>{
 const S=PaperScore,{DX,RIM,HOME,C,mix,s,u,gate,peak,damp,plan,boxAt,catAt,sample}=S;
 const stock=plan(17), OUT=10_000, starter=17;
 const manualPose={...stock,bites:stock.bites.map(()=>OUT),free:OUT,stop:OUT,hint:OUT,wake:OUT,again:OUT,fold:OUT,close:OUT,exit:OUT,
   spitAt:OUT, foldTimes:[OUT,OUT,OUT],copy:[OUT,OUT,OUT],answer:[OUT,OUT,OUT]};
 const ZERO=Object.freeze({age:1,flop:0,flick:0,x:0,pop:Object.freeze(Object.assign([0,0,0],{'-1':0,'-2':0,'-3':0}))});
 const autoPlan={...stock,mode:0,hint:OUT,wake:OUT,again:OUT,
   fold:stock.stop+.77, close:stock.stop+1.91, exit:stock.stop+2.62,
   spitAt:stock.stop+.77,foldTimes:[OUT,OUT,OUT],copy:[OUT,OUT,OUT],answer:[OUT,OUT,OUT]};
 autoPlan.duration=Math.ceil((autoPlan.exit+2.43)*30)/30;
 const CONTACT=44,home=n=>HOME+(n-3)*14.9,slot=k=>DX*(1-k),goal=k=>CONTACT-slot(k),far=n=>goal(n-1)+8;
 const shot={reach:11.8,hit:.071,duration:.316,rate:158,maxStep:17.8,refractory:.304};
 const releaseAt=stock.free+.026, REWARD_TIME=stock.duration-releaseAt;
 const changeTime=1.22, startTime=1.13, sixHome=HOME; // MeltyCat 0.7.5: was -21; see CHANGES.md
 const sixIDs=[-3,-2,-1,0,1,2], sixOrder=[2,1,0,-1,-2,-3];
 const sixTimes=[.0,.29,.61,.94,1.29,1.69].map(dt=>stock.wake+dt);
 const sixLooks=sixOrder.map((_,i)=>stock.wake+2.46+i*.113);
 function keyed(times){return Object.assign([],Object.fromEntries(sixOrder.map((id,i)=>[id,times[i]])))}
 const sixProps={...stock,mode:2,order:sixOrder,lagger:-3,foldTimes:keyed(sixTimes),copy:keyed(sixLooks),
   answer:keyed(sixOrder.map(()=>OUT))};
 function blank(at){return {t:at}}
 class Play {
   constructor(t=0,mode='auto'){
     this.take=0;this.now=t;this.start(t,mode);
   }
   start(t,mode='auto'){
     this.now=t;this.take++;this.events=[];this.startAt=t;this.handoff=0;
     this.capacity=3;this.marks=[null,null,null];this.held=null;this.bite=null;
     this.prime=null;this.revAt=-OUT;this.completed=null;this.lastStart=-OUT;this.lastMotion=t;this.lastInput=t;
     this.x=home(3);this.minX=this.x;this.entry=null;this.motion=0;this.acquired=mode==='manual';
     this.mode=mode;
     this.emit(mode==='auto'?'auto':'manual');
   }
   emit(type,data={}) {
     this.events.push({type,t:this.now,capacity:this.capacity,...data});
   }
   get count(){
     if(this.mode==='auto'||this.mode==='done-auto')
       return stock.bites.filter(t=>t+.006<=this.now-this.startAt).length;
     return this.marks.filter(x=>x!==null).length;
   }
   get autoTime(){return C(this.now-this.startAt,0,autoPlan.duration)}
   get available(){
      return (this.mode==='manual'&&this.completed===null)||(this.mode==='auto'&&this.autoTime>=startTime&&this.autoTime<stock.bites[2]+.006);
   }
   takeBox(t,skin,source,visible=null){
      this.advance(t);
      const drawn=this.mode==='auto'&&visible?.skin===skin&&Math.abs(visible.t-this.autoTime)<.12?visible:null;
      const seen=drawn?.t??this.autoTime;
      const eligible=this.mode==='auto'?seen>=startTime&&seen<stock.bites[2]+.006:this.available;
      if(!eligible||this.held!==null)return false;
      if(this.mode==='auto'){
         const at=seen, d=drawn??sample(at,starter,skin,null,autoPlan);
         const a=stock.bites;
         this.marks=a.map((q,k)=>at>=q+.006 ? {t:this.startAt+q,manual:false,x:CONTACT,y:RIM+3.9,k} : null);
         this.entry={d,t:this.now};
         this.mode='manual';this.x=d.b.x;this.minX=Math.min(home(3),this.x);
         this.handoff=this.count;this.acquired=true;
         this.emit('takeover',{kept:this.handoff,autoTime:at});
      }
      this.held=source;this.lastInput=this.now;this.lastMotion=this.now;
      return true;
   }
   finish(t,source,cancel=false){
     if(this.held!==source||source===null)return;
     if(cancel&&this.bite?.hit===null)this.bite.linked=false;
     this.advance(t);this.held=null;this.prime=null;this.motion=0;
     if(this.completed!==null)this.completed=Math.max(this.completed,this.now+.12);
   }
   cancel(t){
     if(this.bite?.hit===null)this.bite.linked=false;
     if(this.held!==null)this.finish(t,this.held,true);
     else this.advance(t);
   }
   advance(t){
     if(!Number.isFinite(t))return;
     this.now=Math.max(t,this.now);
     if(this.mode==='auto'){
        if(this.autoTime>=autoPlan.duration){this.mode='done-auto';this.emit('end-auto',{count:3})}
        return;
     }
     if(this.mode==='manual'){
        const b=this.bite;
        if(b){
           const age=this.now-b.at;
           if(age>=.214&&b.hit===null)b.linked=false;
           if(b.linked && b.hit===null && age+1e-7>=shot.hit) {
             const x=this.x+slot(b.k);
             if(this.marks[b.k]===null&&Math.abs(x-CONTACT)<=shot.reach){
                this.marks[b.k]={t:this.now,manual:true,x,y:RIM+3.97,k:b.k,dir:b.dir};
                b.hit=this.now;this.emit('punch',{k:b.k,dir:b.dir,x,count:this.count});
                if(this.count===this.capacity)this.completed=this.now+.31;
             }else b.linked=false;
           }
           if(age>=shot.duration)this.bite=null;
        }
        if(this.completed!==null&&this.held===null&&this.now>=this.completed){
           const final=this.capacity===6;
           this.mode=final?'reward':'swap';this.startAt=this.now;this.transitionFrom=this.x;
           this.emit(final?'reward':'next',{from:this.capacity,to:Math.min(6,this.capacity+1)});
           this.prime=null;this.bite=null;
        }
     }else if(this.mode==='swap'&&this.now-this.startAt>=changeTime){
        this.capacity++;
        this.marks=Array(this.capacity).fill(null);
        this.mode='manual';this.startAt=this.now;this.entry=null;this.x=home(this.capacity);this.minX=this.x;this.completed=null;
        this.lastInput=this.lastMotion=this.now;this.prime=null;
        this.emit('box',{k:this.capacity});
     }else if(this.mode==='reward'&&this.now-this.startAt>=REWARD_TIME){
        this.mode='done';this.emit('end-reward');
     }
   }
   move(x,t,source,teleport=false){
     if(this.held!==source||this.held===null||this.mode!=='manual'||this.completed!==null||!Number.isFinite(x)||!Number.isFinite(t)||t<this.now-1e-6)return;
     const a=this.x, prev=this.lastInput,b=C(x,this.minX,far(this.capacity));
     this.x=b;this.lastInput=t;
     const dx=b-a,d=Math.abs(dx),dir=Math.sign(dx),v=d/C(t-prev,.012,.16);
     if(this.bite?.linked && (Math.abs(b+slot(this.bite.k)-CONTACT)>shot.reach ||
       ((dir*this.bite.dir<0)&&d>2.65&&this.bite.hit===null) || teleport)){
       this.bite.linked=false;
     }
     this.advance(t);
     if(d<.001||this.completed!==null)return;
     this.lastMotion=this.now;this.motion=dir;
     this.prime=null;
     if(teleport||d>shot.maxStep||(source!=='key'&&v>shot.rate))return;
     const crosses=this.marks.map((_,k)=>k).filter(k=>dir>0?a<goal(k)&&b>=goal(k):a>goal(k)&&b<=goal(k));
     if(crosses.length>1)return;
     if(crosses.length===1){
        const k=crosses[0];
        if(this.marks[k]!==null){this.revAt=this.now;return}
        if(!this.bite&&this.now-this.lastStart>=shot.refractory){
           this.bite={k,at:this.now,dir,linked:true,hit:null};
           this.lastStart=this.now;this.emit('catch',{k,dir,x:b+slot(k)});
        }
        return;
     }
     if(!this.bite){
       let candidate=null;
       for(let k=0;k<this.capacity;k++){
          if(this.marks[k]!==null)continue;
          const x=(goal(k)-b)*dir;
          if(x>0&&x<13.8&&(!candidate||candidate.dist>x))candidate={k,dist:x};
       }
       this.prime=candidate;
     }
   }
 }
 function flat(i,hit){
   return {i,hit,f:0,rise:0,bounce:0,lag:false,x:(i-1)*DX,y:RIM+3.64,tilt:0,
     tip:0,eye:1,right:0,gape:0,baby:0,babyFold:0,babyBlink:0};
 }
 const toothZ=(age)=>mix(-.067,.327,C(age/.333));
 function manualFrame(visit,skin,override=null){
   const t=visit.now,hold=visit.held!==null,idle=t-visit.lastMotion;
   const make=override??{x:visit.x,capacity:visit.capacity,marks:visit.marks};
   const {x,capacity,marks}=make;
   const h=visit.entry, settle=h?1-s(t,h.t,h.t+.19):0;
   if(!override&&settle>=.99999&&h.d.skin===skin)return h.d;
   const motion=hold?1:1-s(idle,.6,1.85);
   const a=visit.bite, age=a?t-a.at:0;
   const preview=!a && visit.prime && hold && idle<.34 ? visit.prime : null;
   const active=a?.linked ? a : preview;
   let z=a?.linked?toothZ(age):preview?mix(-.311,-.076,1-C(preview.dist/13.8)):-16;
   const target=active?x+slot(active.k):CONTACT;
   const dent=a?.linked ? 1.5*peak(z,-.065,.045,.16)+.6*gate(z,.01,.09,.16,.26) : 0;
   const eyebrow=peak(t-visit.revAt,0,.06,.24);
   const b={x,y:(h?.d.b.y||0)*settle+(make.y||0),a:(h?.d.b.a||0)*settle+(make.a||0),
      flap:make.flap??(h?mix(1,h.d.b.flap,settle):1),wing:(h?.d.b.wing||0)*settle,
      pressure:0,recoil:(h?.d.b.recoil||0)*settle+(make.recoil||0)+.42*damp(z-.04,6,22),dent,column:active?2-active.k:0,extra:make.extra??DX*(capacity-3)};
   const phase=mix(1.59,3.028,C(motion*.52+.44*s(x,-40,8)+(active?.18:0)))+.047*Math.sin(t*2.05);
   const tilt=S.rad(b.a), y=RIM+3.64+dent-BASE();
   const physX=b.x+(target-b.x)*Math.cos(tilt)-y*Math.sin(tilt), physY=BASE()+b.y+(target-b.x)*Math.sin(tilt)+y*Math.cos(tilt);
   const params={...manualPose,manual:{j:0,z,x:C(physX,CONTACT-shot.reach-2,CONTACT+shot.reach+2),y:physY}};
   const p={...manualPose,...make.timeline,bites:Array.from({length:capacity},(_,k)=>marks[k]?.t??OUT*10)};
   const c=catAt(phase,params,b,skin,ZERO);
   c.pose.eyeOpen*=1-.73*eyebrow;
   c.pose.earTwitch=C(c.pose.earTwitch-.38*eyebrow,-1,1);
   c.pose.swing+=.062*Math.sin(t*2.97);
   c.pose.tailWave+=.07*motion;
   if(settle>.001&&h.d.skin===skin){
      const q=h.d.c.pose;
      for(const key of ['alert','eyeOpen','brace','swing','tailMotion','tailWave','hunt','earTwitch','squint','cartonTail','pawTuckLeft','pawTuckRight'])
         c.pose[key]=mix(c.pose[key],q[key],settle);
      c.pose.cursor={x:mix(c.pose.cursor.x,q.cursor.x,settle),y:mix(c.pose.cursor.y,q.cursor.y,settle)};
      if(z<-1){
         for(const k of ['x','y','angle'])c.pose.cartonHead[k]=mix(c.pose.cartonHead[k],q.cartonHead[k],settle)
      }
   }
   const bits=Array.from({length:capacity},(_,k)=>flat(2-k,marks[k]?.t??OUT*10)).reverse();
   const bumps=marks.filter(x=>x!==null&&x.manual&&t-x.t<.88).map(q=>({at:q.t,x:q.x+.18,y:q.y,k:q.k}));
   return {t,p,b,c,bits,skin,tap:ZERO,bumps,noChip:true};
 }
 function BASE(){return S.BASE}
 function scene(visit,skin='tuxedo'){
    if(visit.mode==='auto'||visit.mode==='done-auto')return sample(visit.autoTime,starter,skin,null,autoPlan);
    if(visit.mode==='manual')return manualFrame(visit,skin);
    const age=visit.now-visit.startAt;
    if(visit.mode==='swap'){
       const old=age<.55, q=old?age:age-.55, n=visit.capacity+(old?0:1);
       const x=old?mix(visit.transitionFrom,-218,s(q,.02,.54)):mix(-218,home(n),1-Math.pow(1-u(q,0,.65),3));
       const flap=old?1-s(q,.06,.32):s(q,.29,.64);
       const bump=old?peak(q,.10,.24,.47):peak(q,.33,.47,.67);
       const z={x,capacity:n,marks:old?visit.marks:Array(n).fill(null),flap,y:-5.7*bump,a:(old?-3.9:2.2)*bump,recoil:.26*damp(q-.49,8,16)};
       return manualFrame(visit,skin,z);
    }
    const elapsed=C(age,0,REWARD_TIME), ref=releaseAt+elapsed;
    const d=sample(ref,starter,skin);
    const dx=visit.transitionFrom-boxAt(releaseAt,stock).x;
    const settle=s(elapsed,0,.80);
    d.b.x+=dx*(1-settle)+(sixHome-HOME)*settle;
    // A whole six-cell box stays. Only its left lid wing tucks to clear the window edge.
    d.b.extra=3*DX;
    d.b.leftWing=mix(1,.125,s(elapsed,.16,.85));
    d.six=true;
    d.bits=sixIDs.map(i=>{
       const bit=S.littleAt(ref,sixProps,i,ZERO);
       // The first pair of holes in each physical cell is the only face that can rise.
       // During the stock cat's double-take all six blink as a playful wave.
       const phase=ref-stock.again-.69-(i+3)*.081;
       bit.eye*=1-.9*gate(phase,-.043,.012,.052,.151);
       return {...bit,hit:i<0?-10:stock.bites[2-i],baby:0,babyFold:0,babyBlink:0};
    });
    return d;
 }
 return {Play,scene,stock,sixTimes,autoPlan,home,slot,goal,far,shot,releaseAt,REWARD_TIME,changeTime};
})();

