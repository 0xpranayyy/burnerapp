// A touchable study of the onboarding, built from the app's own art, positions and timings (OnboardingView.swift).
// `node onboarding.mjs` writes onboarding.html. Browsers can't play the app's haptics.
import { readFileSync, writeFileSync } from 'node:fs';
import { layers, svg } from './artwork.mjs';

const font = readFileSync(new URL('../ios/Matchhead/Resources/AlloVariable.ttf', import.meta.url)).toString('base64');
const art = (name) => `<div class="l ${name}">${svg(layers[name]).replace('fill="#000"', 'fill="var(--card)"')}</div>`;
const lines = [['type: "Permit"', 'Let them spend'], ['value: 25000000', 'up to 25 USDC'], ['deadline: +3600', 'for one hour'], ['chainId: 8453', 'on Base']];
const sheet = (i) => `<div class="sheet ${i ? 'plain' : ''}">${lines.map((l) => `<span>${l[i]}</span>`).join('')}</div>`;

writeFileSync(new URL('onboarding.html', import.meta.url), `<!DOCTYPE html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover"><title>Matchhead onboarding study</title><style>
@font-face{font-family:Allo;src:url(data:font/ttf;base64,${font});font-weight:100 900}
*{box-sizing:border-box;margin:0;-webkit-tap-highlight-color:transparent}html,body{height:100%}body{font:400 17px/1.4 Allo;background:#160912;color:#fff;display:grid;place-items:center;user-select:none;-webkit-user-select:none}
#app{position:relative;overflow:hidden;width:min(100vw,393px);height:min(100dvh,852px);display:flex;flex-direction:column;padding:max(env(safe-area-inset-top),20px) 24px 34px;--spring:linear(0,.24 9%,.62 20%,.93 31%,1.07 42%,1.09 50%,1.04 64%,.99 80%,1)}
@media(min-width:500px){#app{border-radius:48px;padding-top:59px}}
.world{position:absolute;inset:0;transition:clip-path .65s ease-in-out}#app>:not(.world){position:relative}
#lit{clip-path:circle(0 at 68% 26%)}.is-lit #lit{clip-path:circle(150% at 68% 26%)}#met{clip-path:circle(0 at 50% 32%)}.met #met{clip-path:circle(150% at 50% 32%)}
#lit>div{position:absolute;inset:0;opacity:0;transition:opacity .45s}#lit>.on{opacity:1}
.bar{height:52px;display:flex;align-items:center;justify-content:space-between;flex:none}.back{width:44px;height:44px;border-radius:50%;border:0;background:#ffffff2b;color:#fff;font:600 20px Allo}
.fuse{position:relative;width:112px;height:4px;border-radius:4px;background:#ffffff4d}.fuse i{position:absolute;inset:0;left:var(--b);background:#fff;border-radius:4px;transition:left .55s var(--spring)}.fuse b{position:absolute;width:12px;height:12px;border-radius:50%;background:#FFD85C;top:-4px;left:calc(var(--b) - 6px);transition:left .55s var(--spring)}
#scene{flex:1;min-height:0;position:relative;touch-action:none}.s{position:absolute;left:50%;top:50%;width:calc(268*var(--u));height:calc(268*var(--u));translate:-50% -50%;transition:transform .5s var(--spring),opacity .35s}
.s.before{transform:translateX(420px);opacity:0}.s.after{transform:translateX(-420px);opacity:0}.l{position:absolute;inset:0}.l svg{width:100%;height:100%;display:block}
.s0{top:47%}.head{position:absolute;inset:0;transform:translate(calc((var(--x) - 120)*var(--u)),calc((var(--y) - 120)*var(--u)))}.ease .head{transition:transform .5s var(--spring)}.go .head{transition:transform .25s ease-in}.match{rotate:-24deg;transition:rotate .6s var(--spring)}.is-lit .match{rotate:-14deg}
.flame{transform-origin:50% 52%;scale:.01;opacity:0;transition:scale .6s var(--spring),opacity .1s}.is-lit .flame{scale:1;opacity:1;animation:f 1.9s ease-in-out infinite alternate}@keyframes f{0%{transform:rotate(-4deg)}50%{transform:rotate(2deg) scale(1.03,.96)}100%{transform:rotate(4deg) scale(.98,1.05)}}
canvas{position:absolute;inset:0;width:100%;height:100%}
.tilt{position:absolute;inset:0;rotate:-3deg}.sheet{position:absolute;left:50%;top:50%;translate:-50% -50%;width:calc(212*var(--u));height:calc(208*var(--u));background:#FFF6E3;border:calc(4*var(--u)) solid #141414;border-radius:calc(18*var(--u));display:flex;flex-direction:column;justify-content:center;text-align:center;color:#14141480;font-weight:500;font-size:calc(15*var(--u))}
.sheet span{height:calc(46*var(--u));line-height:calc(46*var(--u))}.plainbox{position:absolute;inset:0;clip-path:circle(calc(67.2*var(--u)) at calc(50% + var(--lx)*var(--u)) calc(50% + var(--ly)*var(--u)))}.plain{background:#FFD85C;color:#141414;font-weight:700;font-size:calc(17*var(--u))}
.lens{transform:translate(calc(var(--lx)*var(--u)),calc(var(--ly)*var(--u))) scale(1.2)}
@property --lx{syntax:'<number>';inherits:true;initial-value:0}@property --ly{syntax:'<number>';inherits:true;initial-value:-23}@property --x{syntax:'<number>';inherits:true;initial-value:66}@property --y{syntax:'<number>';inherits:true;initial-value:189}
.s1{transition:transform .5s var(--spring),opacity .35s,--lx .5s var(--spring),--ly .6s ease-in-out}.s1.held{transition:none}
.phone{transform:translateY(calc(14*var(--u)));transition:transform .7s var(--spring),opacity .4s}.met .phone{transform:translateY(calc(180*var(--u)));opacity:0}
.waves{transform:translateY(calc(-62*var(--u))) scale(.5);opacity:0;transition:.4s}.touch .waves{transform:translateY(calc(-62*var(--u))) scale(.72);opacity:1}.met .waves{opacity:0!important}
.card{position:absolute;inset:0;transition:transform .6s var(--spring);transform:translate(calc(74*var(--u)),calc(-88*var(--u))) rotate(34deg) scale(.54)}.touch .card{transform:translate(0,calc(-62*var(--u))) rotate(19deg) scale(.54)}.met .card{transform:none}.spin{position:absolute;inset:0;transition:transform .8s var(--spring)}.met .spin{transform:perspective(900px) rotateY(360deg)}
.words{height:172px;margin-bottom:16px;flex:none;position:relative}.words>div{position:absolute;inset:0;transition:.4s .09s cubic-bezier(.2,.9,.3,1)}.words .in{opacity:0;filter:blur(6px);transform:translateX(calc(28px*var(--d)))}.words .out{opacity:0;filter:blur(6px);transform:translateX(calc(-28px*var(--d)));transition:.14s ease-in}
h1{font-size:40px;line-height:1.06;letter-spacing:-.6px;margin-bottom:12px}button{cursor:pointer}.main{height:56px;border:0;border-radius:28px;font:600 20px Allo;flex:none;transition:background .5s,color .5s,scale .2s}.main:active{scale:.98}.quiet{height:44px;margin-top:8px;border:0;background:none;color:#fff;font:600 17px Allo;flex:none}
@media(prefers-reduced-motion:reduce){*{transition-duration:.01s!important;animation:none!important}}
</style><div id="app"><div class="world" id="night"></div><div class="world" id="lit"><div></div><div></div><div></div></div><div class="world" id="met"></div>
<div class="bar"><button class="back" aria-label="Back">‹</button><div class="fuse"><i></i><b></b></div></div>
<div id="scene"><div class="s s0">${art('matchbook')}<div class="head">${art('match')}${art('flame')}<canvas></canvas></div></div>
<div class="s s1"><div class="tilt">${sheet(0)}<div class="plainbox">${sheet(1)}</div>${art('lens')}</div></div>
<div class="s s2">${art('phone')}${art('waves')}<div class="card"><div class="spin">${art('card_body')}${art('card_ink')}</div></div></div></div>
<div class="words"></div><button class="main"></button><button class="quiet"></button></div><script>
const $=(q)=>document.querySelector(q),app=$('#app'),scene=$('#scene'),P={night:['#3B1A33','#260E20','#FFD6E6'],cherry:['#FF87B7','#A62B5E','#FFD6E6'],mandarin:['#EE7A52','#AB4019','#FFDCCF'],sapphire:['#6EC3F2','#2A5FA8','#CFEAFF'],galaxy:['#DE93DA','#86488A','#F8D3F5']};
const paint=(el,n)=>el.style.background='linear-gradient('+P[n][0]+' 20%,'+P[n][1]+' 46%)'; // where World() fades
paint($('#night'),'night');paint($('#met'),'galaxy');['cherry','mandarin','sapphire'].forEach((n,i)=>paint($('#lit').children[i],n));
let step=0,lit=false,met=false,strike=0,busy=false,touched=false,read=false,line=1,shown='';
const calm=matchMedia('(prefers-reduced-motion:reduce)').matches;
const fit=()=>{const w=scene.clientWidth,h=scene.clientHeight;$('.s0').style.setProperty('--u',Math.min(w,h/1.1)/268+'px');for(const c of['.s1','.s2'])$(c).style.setProperty('--u',Math.min(w,h)/268+'px')};
const unit=()=>$('.s'+step).clientWidth/268;
const place=(hint=0)=>{const a=strike+hint,m=$('.s0');m.style.setProperty('--x',lit?206:66+114*a);m.style.setProperty('--y',lit?84:189-23*a)};
const look=(x,y)=>{$('.s1').style.setProperty('--lx',x);$('.s1').style.setProperty('--ly',y)},rowY=(i)=>(i-1.5)*46;
const sparks=(n)=>{const c=$('canvas'),k=c.getContext('2d');c.width=c.height=536;if(n<.04)return;k.lineCap='round';k.lineWidth=7;for(let i=0;i<7;i++){const r=(n*9+i*.37)%1,a=Math.PI*(.95+i*.13),q=14+r*26*n,f=q+5+7*(1-r);k.globalAlpha=1-r;k.strokeStyle=i%2?'#FF7A3D':'#FFD85C';k.beginPath();k.moveTo(268+Math.cos(a)*q*2,268+Math.sin(a)*q*2);k.lineTo(268+Math.cos(a)*f*2,268+Math.sin(a)*f*2);k.stroke()}};
const copy=()=>step===0?(lit?['Your Burner is the match','Your keys stay on the card. Nothing gets signed until you tap it to your iPhone.']:['Strike to begin','Drag the match along the strip.']):step===1?['Read before you sign',"Requests arrive as code. Slide the lens: Matchhead puts them in plain words, and warns you when it can't."]:met?['Meet Weekend card',"It's connected at 0xf39F…2266. Matchhead wears its colour now."]:['Bring your Burner',"Hold it flat against the top of your iPhone. We'll read its name, colour and public address."];
const draw=(d=1)=>{app.classList.toggle('is-lit',lit);app.classList.toggle('met',met);[0,1,2].forEach(i=>{$('.s'+i).classList.toggle('before',i>step);$('.s'+i).classList.toggle('after',i<step);$('#lit').children[i].className=i===step?'on':''});
 app.style.setProperty('--d',d);app.style.setProperty('--b',(met?112:112*(step+(lit?1:0))/4)+'px');$('.fuse b').style.opacity=lit?1:0;app.style.setProperty('--card',met?P.galaxy[2]:'#FFD85C');
 const [t,x]=copy();if(t!==shown){shown=t;const w=$('.words');for(const o of[...w.children]){o.className='out';setTimeout(()=>o.remove(),200)}const n=document.createElement('div');n.className='in';n.innerHTML='<h1></h1><p></p>';n.children[0].textContent=t.replace(/ (?=[^ ]*$)/,'\\u00a0');n.children[1].textContent=x;w.append(n);n.getBoundingClientRect();n.className=''}
 const p=P[met?'galaxy':['cherry','mandarin','sapphire'][step]],m=$('.main');m.style.background=p[2];m.style.color=(step===0&&!lit)?P.night[1]:p[1];m.textContent=step===0?(lit?'Continue':'Strike it for me'):step===1?'Continue':met?'Start':'Connect Burner';
 $('.quiet').textContent=step===2?'Look around first':'Skip';$('.quiet').style.visibility=met?'hidden':'';$('.back').style.visibility=step===0||met?'hidden':'';place()};
const light=()=>{lit=true;$('.s0').className='s s0 ease';sparks(0);draw()};
const go=(n)=>{const d=n>step?1:-1;step=n;lit=true;strike=1;fit();draw(d)};
$('.main').onclick=()=>{if(busy)return;if(step===0&&!lit){busy=true;touched=true;$('.s0').className='s s0 go';strike=1;place();setTimeout(()=>{busy=false;light()},250)}else if(step<2)go(step+1);else if(!met){met=true;draw()}else{step=0;lit=met=touched=read=false;strike=0;line=1;look(0,rowY(1));draw(-1)}};
$('.quiet').onclick=()=>{if(!busy&&step<2)go(2)};$('.back').onclick=()=>go(step-1);
let from=null;scene.onpointerdown=(e)=>{if(busy||(step===0&&lit)||step===2)return;scene.setPointerCapture(e.pointerId);touched=touched||step===0;read=read||step===1;const s=$('.s1').style;from=[e.clientX,e.clientY,strike,+s.getPropertyValue('--lx')||0,+s.getPropertyValue('--ly')];if(step===0)$('.s0').className='s s0';else $('.s1').classList.add('held')};
scene.onpointermove=(e)=>{if(!from)return;const dx=(e.clientX-from[0])/unit(),dy=(e.clientY-from[1])/unit();if(step===0){strike=Math.min(Math.max(from[2]+dx/114,0),1);place();sparks(strike);if(strike>=.8){from=null;light()}}else{const y=Math.min(Math.max(from[4]+dy,rowY(0)-16),rowY(3)+16);look(Math.min(Math.max(from[3]+dx,-70),70),y);line=Math.min(3,Math.max(0,Math.round(y/46+1.5)))}};
scene.onpointerup=scene.onpointercancel=()=>{if(!from)return;from=null;if(step===0){$('.s0').className='s s0 ease';strike=0;sparks(0);place()}else{$('.s1').classList.remove('held');look(0,rowY(line))}};
setInterval(()=>{if(calm)return;if(step===0&&!touched&&!lit&&!busy){$('.s0').className='s s0 ease';place(.22);setTimeout(()=>{if(!touched&&!lit)place()},320)}},2500);
setInterval(()=>{if(step===1&&!read&&!calm){line=(line+1)%4;look(0,rowY(line))}},2200);
setInterval(()=>$('.s2').classList.toggle('touch'),1900);$('.s2').classList.add('touch');
look(0,rowY(1));onresize=fit;fit();draw();
</script></html>`);
