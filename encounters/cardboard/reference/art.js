'use strict';
/* Drawn in MeltyCat's logical units (GEO.cornerX / cornerY). No bitmaps or remote assets. */
const PaperArt = (() => {
 const {W,H,OX,OY,BASE,RIM,DX,C,mix,u,ease,s,gate,peak,damp,lead,rad,smooth,rng,cats,sample}=PaperScore;
 const paper='#EDBC7E', ink='#6D442E', deep='#442D26', shadow='#A25E38',inside='#9F6034',
       fold='#C67B44', card='#DEA262', cream='#FFE9B9', gum='#DC5736', graphite='#334740';
 const line=(g,p,color,width=.8,fill=null,close=false)=>{
   g.beginPath();g.moveTo(p[0],p[1]);for(let i=2;i<p.length;i+=2)g.lineTo(p[i],p[i+1]);
   if(close)g.closePath();if(fill){g.fillStyle=fill;g.fill()}if(color&&width){g.strokeStyle=color;g.lineWidth=width;g.stroke()}
 };
 const poly=(g,p,fill,color=ink,width=.86)=>line(g,p,color,width,fill,true);
 const rect=(g,x,y,w,h,r,fill,color=null,width=.8)=>{
   g.beginPath();g.roundRect(x,y,w,h,r);if(fill){g.fillStyle=fill;g.fill()}if(color){g.lineWidth=width;g.strokeStyle=color;g.stroke()}
 };
 const dot=(g,x,y,rx,ry,fill,rot=0)=>{g.beginPath();g.ellipse(x,y,Math.max(.006,rx),Math.max(.006,ry),rot,0,Math.PI*2);g.fillStyle=fill;g.fill()};
 const curve=(g,p,color,width)=>{
   g.beginPath();g.moveTo(p[0],p[1]);for(let i=2;i<p.length;i+=6)g.bezierCurveTo(...p.slice(i,i+6));g.strokeStyle=color;g.lineWidth=width;g.stroke()
 };
 const letter=(g,text,x,y,font,color)=>{g.fillStyle=color;g.font=font;g.textBaseline='alphabetic';g.fillText(text,x,y)};
 function backdrop(g,d,opt){
    const dark=!!opt.dark;
    g.save();g.translate(-OX,-OY);g.fillStyle=dark?'#294844':'#B6D5CA'; g.fillRect(0,0,W,H);
    poly(g,[0,0,203,0,22,179,0,179],dark?'#31524E':'#C3DED1',null,0);
    poly(g,[219,0,256,0,67,179,31,179],dark?'#2F504C':'#BDD9CD',null,0);
    g.restore();
    const bg=dark?'#263636':'#FFF9EB',frame=dark?'#162824':'#4F6558';
    const chrome=dark?'#394B49':'#F9EFD9';
    g.save();
    rect(g,-OX-12,BASE+.7,164+OX,H,8,'#193C3220');
    rect(g,-OX-12,BASE,164+OX,H,8,bg,frame,.92);
    g.clip();rect(g,-OX-10,BASE+.55,161.56+OX,11.7,0,chrome);
    line(g,[-OX,BASE+12.25,152,BASE+12.25],dark?'#192D28':'#D8D2BE',.68);
    for(let i=0;i<3;i++)dot(g,-OX+10+i*6.3,BASE+6.6,1.81,1.81,['#DB6145','#E0A446','#53957B'][i]);
    if(opt.titles!==false) {
      g.save();g.translate(-OX+24,128);
      const fg=dark?'#FAEDD7':graphite, muted=dark?'#C4D1BC':'#65776A';
      letter(g,'MeltyCat',0,0,'bold 8px Arial,sans-serif',muted);
      line(g,[39,-5.4,37,.08],muted,.57);
      letter(g,'纸箱际遇',43,.12,'500 6.4px "Noto Sans CJK SC","PingFang SC","Microsoft YaHei",sans-serif',muted);
      letter(g,'多订了',-.73,23,'800 18.5px "Noto Sans CJK SC","PingFang SC","Microsoft YaHei",sans-serif',fg);
      g.save();g.translate(69,16);g.rotate(-.175);
      rect(g,-7.5,-6.8,15,13.6,1.25,null,'#C85C3A',.95);
      for(const x of [-2.65,2.65]){line(g,[x,3.5,x,-3.37], '#C85C3A',1.17);line(g,[x-1.7,-1.4,x,-3.59,x+1.7,-1.4],'#C85C3A',1.12)}
      g.restore();g.restore();
    }
    g.restore();
 }
 const placeBox=(g,b)=>{g.translate(b.x,BASE+b.y);g.rotate(rad(b.a));g.translate(0,-BASE)};
 function drawCartonBack(g,d){
    const {b,p,t,tap}=d;
    const extra=b.extra||0,L=x=>x-extra;
    if(b.x<-210)return;
    g.save();
    g.globalAlpha=.18*(1-C(-b.y/13));dot(g,b.x-extra/2,72.5,46+extra/2,1.54,'#46301E');g.restore();
    g.save();placeBox(g,b);
    const open=b.flap;
    const folded=gate(t,p.stop+.01,p.stop+.54,p.fold+.76,p.close-.20);
    const flapY=37-17.5*open*(1-.995*folded)+2.2*b.recoil-2.4*tap.flop;
    const flapX=38.8+5.8*open*(1-folded);
    // Back wall and an untucked lid. Warm foil tape never changes width.
    poly(g,[L(-43),RIM,L(-38.8),36.7,38.8,36.7,43,RIM,43,RIM+7,L(-43),RIM+7],inside,ink,1);
    poly(g,[L(-38.8),36.7,L(-flapX),flapY,flapX,flapY,38.8,36.7],card,ink,1.03);
    if(open>.15) {
      g.save();g.globalAlpha=C((open-.15)/.48)*(1-folded);
      poly(g,[-8.2,36.43,-8.9,flapY+.31,2.9,flapY+.31,3.6,36.43],'#C17A44',null);
      line(g,[L(-37.8),36.1,38.8,36.1],shadow,.75);
      line(g,[L(-flapX)+1.4,flapY+1,flapX-1.8,flapY+1],cream,.72);
      const lines=29+Math.round(extra/3);
      for(let i=0;i<lines;i++){
        let x=L(-flapX)+3+i*(flapX*2-6+extra)/(lines-1);
        line(g,[x,flapY+.29,x+.67,flapY+1.1],inside,.36);
      }
      line(g,[-32,32.6,-25,32.6], '#9D593169',.72);
      g.restore();
    }
    for(const side of [-1,1]) {
      g.save();if(side===-1&&extra)g.translate(-extra,0);g.scale(side,1);
      poly(g,[38.8,36.7,43,RIM,43,70,38.8,62],fold,ink,.86);
      const w=((17-2.25*b.wing*b.wing)*open+1.42*b.recoil)*(side===-1?(b.leftWing??1):1);
      const a=(side===-1?6:4)*open+4*b.recoil-tap.flop*3+13*b.wing;
      poly(g,[38.8,36.7,38.8+w,36.7+a,43+w,RIM+a-1.4,43,RIM],paper,ink,.98);
      if(w>6.5){
        line(g,[40.4,38.9,38.16+w,38.25+a],cream,.69);
        line(g,[38.05+w,37.14+a,41.60+w,RIM+a-2.09],shadow,.56);
      }
      g.restore();
    }
    if(open<.997){
      const h=(1-open)*11.4;
      const y=RIM-h;
      poly(g,[L(-43),RIM,L(-43)+4.1*(1-open),y,43-4.1*(1-open),y,43,RIM],paper,ink,1);
      line(g,[L(-40.5),y+.56*h,40.5,y+.56*h],fold,.67);
      poly(g,[-8.4,RIM,-8.56,y,3.12,y,3.49,RIM],'#E96A46',null);
      line(g,[-7.2,y+.6,-6.96,RIM-.65],'#FBA378',.66);
    }
    g.restore();
 }
 function cartonLabel(g,extra=0) {
    // Off-centre adhesive and an unbranded address slip.
    poly(g,[-8.4,58.7,3.7,58.7,3.7,70.9,2.1,70,1.2,70.84,-.18,69.7,-1.81,70.8,-3.1,69.8,-4.61,70.6,-6.2,69.88,-8.4,70.6],gum,null);
    line(g,[-7.23,59.7,-7.3,68.9],'#F78658',.57);
    g.save();g.translate(26.1,65.2);g.rotate(-.053);
    rect(g,-12,-4.27,24,8.42,.69,'#FFF0CB','#B9804C',.59);
    for(const [x,w] of [[-9.95,1.02],[-7.99,.45],[-6.39,.82],[-4.74,1.43],[-2.87,.58],[-1.42,.77],[.13,1.17]])
       line(g,[x,-2.48,x,2.04],'#5F4B39',w);
    line(g,[3.9,-1.62,9.59,-1.62],shadow,.8);line(g,[3.9,.19,8.6,.19],shadow,.65);line(g,[3.9,2.18,7,2.18],shadow,.65);
    g.restore();
    g.save();if(extra)g.translate(-extra,0);
    for(const x of [-36.1,-30.7]){
      line(g,[x,67.89,x,62.15],ink,1.01);
      line(g,[x-1.79,64.03,x,61.98,x+1.79,64.03],ink,1.13)
    }
    line(g,[-38.5,68.97,-28.43,68.97],ink,.79);g.restore();
 }
 function faceLayer(g,d){
    const {b}=d,extra=b.extra||0,L=x=>x-extra;
    const top=i=>RIM+(i===b.column?b.dent:0);
    const p=[L(-43),RIM];
    for(let i=-Math.ceil(extra/DX);i<0;i++){
       p.push(Math.max(L(-40.5),(i-1)*DX-DX/2+.01),top(i),(i-1)*DX+DX/2-.01,top(i));
    }
    p.push(Math.max(L(-40.5), extra ? -40.49 : -40.5),top(0),-13.51,top(0),-13.49,top(1),13.49,top(1),13.51,top(2),40.5,top(2),43,RIM,43,71.17,42.17,72,L(-42.17),72,L(-43),71.17);
    poly(g,p,card,ink,1.13);
    rect(g,L(-42.42),50.46,84.83+extra,8.52,0,'#D79253');
    if(b.dent<.025)line(g,[L(-42.08),49.05,42.38,49.05],cream,.78);
    line(g,[L(-42.43),59.55,42.43,59.55],fold,.86);
    line(g,[L(-41.8),70.8,41.88,70.8],'#BA754389',.65);
    cartonLabel(g,extra);
 }
 function pupil(g,x,y,w,h,a,side,look,lighting=0) {
    g.save();g.translate(x,y);g.rotate(a*side);
    if(h<.24){curve(g,[-w,0,-.67,.55,.72,.55,w,0],ink,.94);g.restore();return}
    dot(g,.05,.74,w+.47,h+.1,cream);
    dot(g,0,0,w+.25,h,ink);
    dot(g,0,-.045,w,h*.91,deep);
    if(lighting>.001){
      const light=C(lighting);
      g.save();g.globalAlpha=light;
      dot(g,.11*side,0,w*.76,h*.84,'#FFE099');
      dot(g,.12*side+.67*look,0,w*.47,h*.76,'#3B302A');
      if(h>1.38)dot(g,-.25+.53*look,-.68,.45,.47,'#FFF8D6');
      g.restore();
    }
    g.restore();
 }
 function tear(g,x,y,side,amt){
    g.save();g.translate(x,y);g.rotate(-.18*side);g.scale(amt,amt);
    poly(g,[-1.7,-1.03,-2.67,-1.97,-1.52,-1.7,-.14,-2.5,.73,-1.87,2.31,-2.21,1.82,-.77,2.37,-.04,1.69,1.1,2.26,2.01,.61,1.89,-.3,2.42,-1.11,1.75,-2.3,2.03,-2.01,.32],fold,null);
    g.restore();
 }
 function mini(g,d,k){
    const {p,t,b,tap}=d, {i,f,rise,x,y,tilt,gape}=k;
    const hit=k.hit??p.bites[2-i], hole=s(t,hit-.016,hit+.061);
    const lean=f*rise, dent=b.column===i?b.dent:0;
    const earL=rise*(k.lag?.57+.4*s(t,k.q+.75,k.q+1.23):1);
    const earR=rise*(k.lag?1:i===2?.87:1);
    const dark=C(rise*1.7);
    const ty=y+dent, top=-3.64-3.1*f, base=7.38-.23*f-dent;
    const baseWidth=13.45-2.12*f;
    const lx=-baseWidth+.81*f, rx=baseWidth-.91*f;
    const earHeight=7.8;
    const eyl=top-earHeight*earL,eyr=top-earHeight*earR;
    const scuffed=gate(t,p.fold+.07,p.fold+.26,p.close+.16,p.close+.48);
    if (rise>.01 && ty<RIM-1.5) {
       g.save();
       g.beginPath();g.rect(x-14,RIM-33,28,33.4);g.clip();
       poly(g,[x-6.42,ty+2.07,x+6.4,ty+2.07,x+9.06,RIM+1.72,x-9.06,RIM+1.72],fold,ink,.94);
       poly(g,[x-4.82,ty+3.17,x+4.82,ty+3.1,x+4.03,RIM+1.24,x-4.55,RIM+1.24],cream,null);
       for (const side of [-1,1]) {
         const e=x+side*6.51;
         poly(g,[e-2.42,ty+4,e+2.8,ty+4,e+2.8,RIM+1.34,e-2.31,RIM+1.34],paper,ink,.63);
       }
       g.restore();
    }
    g.save();g.translate(x,ty);g.rotate(rad(tilt));
    // A bite pair stays on this panel all the way from the fresh puncture to the folded cat.
    const Lh=mix(top,top+.97,lean),Rh=mix(top,top+.97,lean);
    const fill=['#F4C987','#EDB46B','#EDBE7B'][((i%3)+3)%3];
    const shape=[lx,eyl,-3.83,Lh,4.2,Rh,rx,eyr,baseWidth,2+2.55*f,baseWidth-3.87*f,base,1.05,base+.19*rise,-baseWidth+3.82*f,base,-baseWidth,2+2.75*f];
    poly(g,shape,fill,f<.05?'#A86B3D':ink,.58+.44*rise);
    if(f<.965) {
      g.save();g.globalAlpha=C(1-f*1.05);
      line(g,[-13.13,top+.29,13.13,top+.29],ink,.68);
      line(g,[-12.94,top+1.08,12.89,top+1.08],cream,.64);
      for(let q=-12.5;q<12.7;q+=2.4)line(g,[q,top+.08,q+.64,top+1.09],shadow,.46);
      if(i!==0)for(let j=0;j<3;j++)line(g,[-12.96,top+1.97+j*2.63,-12.96,top+3.08+j*2.63],ink,.52);
      g.restore();
    }
    if(f>.001) {
      g.save();g.globalAlpha=C(f*1.5);
      for(const side of [-1,1]) {
        const ex=(side===-1?lx:rx)*side,ey=side===-1?eyl:eyr;
        g.save();g.scale(side,1);
        const e=C((top-ey)/7.8);
        if(e>.06) {
          poly(g,[ex-.82,ey+1.93*e,4.94,top+.94,ex-.61,top+3.08*e],'#CA7241',null);
          line(g,[ex-.85,ey+1.66*e,ex-.71,top+2.91*e],cream,.55);
        }
        poly(g,[baseWidth-.52,1.49,baseWidth-.43,2+2.55*f,baseWidth-4.1*f,base-.33,1.53,base-.42],side===-1?'#DFA164':'#D79A5D',null);
        line(g,[6.99,2.38,10.32,1.82],'#7F523B',.69);
        line(g,[6.93,3.88,9.55,4.24],'#7F523B',.66);
        g.restore();
      }
      poly(g,[-5.73,6.8,0,2.47,5.72,6.8,0,7.07],cream,null);
      if(i===1)poly(g,[-2.89,top+.85,2.8,top+.85,.49,-1.5],'#C67B43',null);
      if(i===0)poly(g,[lx+.41,top+.71,-3.9,top+1.36,-9.94,-2.01],'#B26F3E',null);
      if(i===2)poly(g,[5.91,top+1.16,10.3,top-1.32,10.34,top+2.4],'#B07546',null);
      poly(g,[-1.24,2.01,1.25,2.01,0,3.16],ink,null);
      if(gape>.04) {
         dot(g,0,5.03,3.97,2.04*gape,deep);
         for(const side of [-1,1])poly(g,[side*1.55,4.36,side*3.45,4.46,side*2.59,4.73+3.35*gape],'#FFFADE',null);
      }
      g.restore();
    }
    if(hole>0) {
      for(const side of [-1,1]){
        const px=4.8*side,py=.02*side;
        if(!f)tear(g,px,py,side,hole*(1-.43*scuffed));
        pupil(g,px,py,hole*(1.48+1.13*f),hole*(2.02+.73*f)*k.eye,.14*(1-f),side,k.right,dark);
      }
    }
    if(rise>.02){
      for(const side of [-1,1]){
        g.save();g.scale(side,1);g.globalAlpha=C(rise*2);
        line(g,[.04,3.11,1.27,3.84,2.02,3.53],ink,.48);
        g.restore()
      }
    }
    g.restore();
 }
 function nextFold(g,d,k) {
    if(k.baby<=0)return;
    const v=k.babyFold, i=k.i;
    g.save();g.translate(DX*(i-1),RIM+3.7-1.2*v);g.rotate(rad(v*[-7,5,-2][i]));
    if(v>.001) {
      g.save();g.globalAlpha=C(v*2.47);
      const top=-1.94-v*.94, end=top-v*3.38;
      poly(g,[-6.08,end,-1.98,top,1.79,top,6.12,end,5.79,2.14,3.51,4.19,-3.77,4.19,-5.75,2.43],'#FAD394',ink,.81);
      for(const side of [-1,1])poly(g,[side*5.37,end+1.27,side*3.21,top+.32,side*5.12,top+1.11],fold,null);
      poly(g,[-.91,1.51,.91,1.51,0,2.44],ink,null);
      g.restore();
    }
    for(const side of [-1,1])pupil(g,2.63*side,0,(1.05+.13*v)*k.baby,(1.24+.24*v)*k.baby*(1-k.babyBlink),.1,side,.05,v*.19);
    g.restore();
 }
 function littlePaws(g,d,k) {
    const w=gate(d.t,k.q+.23,k.q+.42,d.p.fold+(k.lag?.47:0),d.p.fold+.21+(k.lag?.47:0));
    if(!w)return;
    for(const side of [-1,1]){
      g.save();g.translate(k.x+side*7.44,RIM+.66+side*k.tilt*.048);g.scale(1,w);
      poly(g,[-2.76,-1.9,-2.61,1.72,-1.53,2.78,1.42,2.78,2.82,1.38,2.65,-1.9],cream,ink,.79);
      line(g,[-.69,1.49,-.69,2.47],fold,.55);line(g,[.76,1.49,.76,2.47],fold,.55);
      g.restore();
    }
 }
 function fleckBurst(g,z,x,y,scale,seed,amount=5){
    if(z<0||z>.86)return;
    const rand=rng(seed+213);
    g.save();g.translate(x,y);g.scale(scale,scale);
    for(let i=0;i<amount;i++) {
      const side=i%2===0?1:-1, vx=side*(11+rand()*51),vy=-36-rand()*55;
      const px=side*4.7+vx*z,py=vy*z+158*z*z;
      const spin=side*(1+rand()*14), fade=1-s(z,.37+rand()*.11,.75+rand()*.10);
      const w=.7+rand()*.82;
      g.save();g.translate(px,py);g.rotate(spin*z);g.scale(w,w*(.46+.44*Math.sin(z*12+i)));
      g.globalAlpha=fade;
      poly(g,[-1.84,-.46,.4,-1.19,1.84,-.47,1.63,.82,-.6,1.04],i%3===1?cream:'#D89549','#885637',.52);
      g.restore();
    }
    g.restore();
 }
 function tick(g,x,y,weight,side=1){
   if(weight<=0)return;
   g.save();g.translate(x,y);g.scale(side,1);g.scale(weight,weight);g.globalAlpha=C(weight*1.5);
   for(let j=0;j<2;j++){
     const a=-.92+.59*j;
     line(g,[3*Math.cos(a),3*Math.sin(a),8.2*Math.cos(a),8.2*Math.sin(a)],ink,1.33)
   }
   g.restore();
 }
 function drawCartonFront(g,d){
   const {t,p,b,c,tap,bits}=d;
   if(b.x<-210)return;
   g.save();placeBox(g,b);
   faceLayer(g,d);
   for(const k of bits)mini(g,d,k);
   for(const k of bits)littlePaws(g,d,k);
   if(!d.six)for(const k of bits)nextFold(g,d,k);
   if(b.flap<.99){
      const a=C(1-b.flap);
      poly(g,[-8.5,RIM-.1,3.6,RIM-.1,3.61,RIM+11.21*a,-8.43,RIM+11.21*a],gum,null);
      line(g,[-7.25,RIM+.37,-7.26,RIM+10.73*a],'#F78D63',.7);
   }
   if(!d.six)for(const k of bits){
      const z=t-p.answer[k.i];
      fleckBurst(g,z,DX*(k.i-1),RIM+3.7,.43,34+k.i,4)
   }
   const zap=peak(tap.age,0,.09,.29);
   tick(g,-43,RIM-17,zap,-1);
   tick(g,43,RIM-17,zap);
   g.restore();
   // Only the ivory tips are in front of the paper. The jaw itself stays behind the lip.
   if(c.lock>.1&&c.pose.chatter>.13) {
     g.save();g.globalAlpha=c.pose.chatter;
     for(const set of c.fangs) {
       const points=set.flatMap(q=>[q.x,q.y]);
       poly(g,points,'#FFF5D9','#624432',.32);
     }
     g.restore();
   }
   const bumps=d.bumps??p.bites.map((q,i)=>({at:q,x:44.18,y:RIM+3.97,k:i}));
   for(const h of bumps){
      const z=t-h.at;fleckBurst(g,z-.008,h.x,h.y,1.03,p.seed+h.k*29,5);
      const kick=peak(z,-.016,.064,.197);
      for(const side of [-1,1])tick(g,h.x-.18+side*10.1,h.y-4.46,kick*.74,side);
   }
 }
 function chip(g,d){
    const {p,t,c}=d;const when=p.spitAt??p.wake+3.61, z=p.spitAt===undefined ? t-p.wake-3.61 : t-p.spitAt;
    const amount=gate(t,p.free+.05,p.free+.23,p.spitAt===undefined?p.wake+3.96:when+.35,p.spitAt===undefined?p.wake+4.31:when+.70);
    if(amount<.002)return;
    let x,y,a,sc=amount;
    const tooth=PaperScore.facePoint(c.h,-4.8,16.95);
    if(z<0) {x=tooth.x;y=tooth.y;a=rad(c.h.angle+11+2.74*Math.sin(t*13.75));}
    else {
      const last=sample(when,p.seed,d.skin,null,p);
      const mark=PaperScore.facePoint(last.c.h,-4.8,16.95);
      x=mark.x-73*z;y=mark.y-65*z+192*z*z;
      a=.45-12*z;
    }
    g.save();g.translate(x,y);g.rotate(a);g.scale(sc,sc);
    poly(g,[-2.1,-.89,.87,-1.61,1.9,-.23,.98,.18,1.98,2.13,-1.79,2.73,-.81,1.04,-2.12,.87],paper,ink,.59);
    line(g,[-.86,-.42,.56,1.92],fold,.52);g.restore();
 }
 function render(canvas,t,opt={}) {
    const d=opt.scene??sample(t,opt.seed??17,opt.skin||'tuxedo',opt.tap);
    const g=canvas.getContext('2d');g.save();
    const sc=canvas.width/W;g.setTransform(sc,0,0,sc,OX*sc,OY*sc);
    g.clearRect(-OX,-OY,W,H);g.lineJoin='round';g.lineCap='round';
    if(!opt.transparent)backdrop(g,d,opt);
    if(!opt.catOnly)drawCartonBack(g,d);
    if(!opt.boxOnly)MeltyCat.draw(g,d.c.pose,cats[d.skin],24);
    if(!opt.boxOnly&&!opt.catOnly&&!d.noChip)chip(g,d);
    if(!opt.catOnly)drawCartonFront(g,d);
    g.restore();return d;
 }
 return {render};
})();


