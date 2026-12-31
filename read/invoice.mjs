// Reads an invoice inside the browser, free and without any outside service.
// Input: text pieces with their place on the page (from a PDF, or from OCR of a photo). Output: the same shape as kc-invoice.
const AR=/[\u0600-\u06FF]/;
export const num=s=>s.replace(/[٠-٩]/g,d=>d.charCodeAt(0)-1632).replace(/[۰-۹]/g,d=>d.charCodeAt(0)-1776).replace(/٫/g,'.').replace(/٬/g,',').replace(/٪/g,'%');
const tidy=s=>num(s.normalize('NFKC')).replace(/[\u200e\u200f\u202a-\u202e\u2066-\u2069\u064B-\u0652\u0640]/g,'').replace(/&#39;/g,"'").replace(/&amp;/g,'&');
export const norm=s=>tidy(s).toLowerCase().replace(/[أإآ]/g,'ا').replace(/ة/g,'ه').replace(/ى/g,'ي').replace(/\s+/g,' ').trim();
/* pieces -> rows of cells; Arabic runs from right to left, numbers and Latin inside it from left to right */
export function rows(P){/* some PDFs draw each Arabic letter alone and store joined pairs backwards */
 const ar=P.filter(i=>/[\u0600-\u06FF\uFB50-\uFEFC]/.test(i.s)),old=ar.filter(i=>/[\uFB50-\uFEFC]/.test(i.s)).length>ar.length*.4,fix=s=>!old?s:/^(ر[بتثنيصضشسطظفقكلمه]|[يى][بتثنلفقكمسشصضعغ])/.test(s)&&(s.length<4||!/[\u0620-\u064A]/.test(s[2]))?s[1]+s[0]+s.slice(2):s.replace(/[()]/g,b=>b=='('?')':'(');
 const p=P.map(i=>({...i,s:fix(tidy(i.s))})).filter(i=>i.s.trim()&&i.h>0).sort((a,b)=>a.y-b.y),R=[];
 for(const i of p){const m=i.y+i.h/2,r=R.slice(-6).reverse().find(r=>Math.abs(r.m-m)<Math.min(r.h,i.h)*.5);if(r){r.a.push(i);r.m+=(m-r.m)/r.a.length;r.h=Math.max(r.h,i.h)}else R.push({m,h:i.h,a:[i]})}
 return R.sort((a,b)=>a.m-b.m).map(r=>{const a=r.a.sort((x,y)=>x.x-y.x),C=[];for(const i of a){const c=C.at(-1);if(c&&i.x-c.x1<r.h*1.15){c.a.push(i);c.x1=Math.max(c.x1,i.x+i.w)}else C.push({x0:i.x,x1:i.x+i.w,a:[i]})}
  return{y:r.m,h:r.h,c:C.map(c=>({x0:c.x0,x1:c.x1,y:r.m,h:r.h,s:line(c.a,r.h)}))}})}
function line(a,h){const J=(l,rtl)=>{let o='';l.forEach((i,k)=>{if(k){const p=l[k-1],g=rtl?p.x-(i.x+i.w):i.x-(p.x+p.w);if(g>h*.16)o+=' '}o+=i.s});return o};
 if(!a.some(i=>AR.test(i.s)))return J(a).replace(/\s+/g,' ').trim();
 const G=[];for(const i of a){const l=!AR.test(i.s)&&/[A-Za-z0-9]/.test(i.s)||!AR.test(i.s)&&G.at(-1)?.l&&/^[%.,\-\/@+#]/.test(i.s)&&i.x-(G.at(-1).x+G.at(-1).w)<h*.3,g=G.at(-1);if(l&&g?.l){g.a.push(i);g.w=i.x+i.w-g.x}else G.push({l,a:[i],x:i.x,w:i.w})}
 return J(G.reverse().map(g=>({x:g.x,w:g.w,s:g.l?J(g.a):g.a[0].s})),true).replace(/\s+/g,' ').trim()}
const CUR=/sar|\bar(?=\s)|s\.r\.?|sr|usd|aed|eur|cny|rmb|us\$|[$€¥﷼]|ر\s?\.?\s?س\.?|ريال( سعودي)?/gi;
const N=s=>{s=s.replace(/\s/g,'').replace(/^[+(]+|[+)]+$/g,'');if(!/^-?[\d.,]*\d[\d.,]*$/.test(s))return null;if(/,\d{1,2}$/.test(s)&&!/\.\d/.test(s))s=s.replace(/,(\d{1,2})$/,'.$1');const v=parseFloat(s.replace(/,/g,'').replace(/\.(?=.*\.)/g,''));return isFinite(v)?v:null};
/* a cell that holds nothing but an amount */
const val=c=>c.v===undefined?(c.v=/%/.test(c.s)?null:N(c.s.replace(CUR,' '))):c.v;
/* "label: 12.50" written in one cell */
const tail=s=>{const t=s.replace(CUR,' ').trim(),m=/(?:^|[:\s])([\d.,]*\d)\s*$/.exec(t);return m&&!/%\s*$/.test(t)?N(m[1]):null};
const near=(a,b,t=0)=>Math.abs(a-b)<=Math.max(.05,t);
const MON='jan feb mar apr may jun jul aug sep oct nov dec'.split(' '),AM='يناير فبراير مارس ابريل مايو يونيو يوليو اغسطس سبتمبر اكتوبر نوفمبر ديسمبر'.split(' ');
export function date(s){s=norm(s);const ok=(y,m,d)=>y>2014&&y<2100&&m>0&&m<13&&d>0&&d<32?`${y}-${String(m).padStart(2,0)}-${String(d).padStart(2,0)}`:'';let m;
 if(m=/(20\d\d)\s?[-\/.]\s?(\d{1,2})\s?[-\/.]\s?(\d{1,2})/.exec(s))return ok(+m[1],+m[2],+m[3]);
 if(m=/(\d{1,2})\s?[-\/.]\s?(\d{1,2})\s?[-\/.]\s?(20\d\d)/.exec(s))return +m[2]>12?ok(+m[3],+m[1],+m[2]):ok(+m[3],+m[2],+m[1]);
 if(m=/\b(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?\s?(\d{1,2})(?:st|nd|rd|th)?,?\s?(20\d\d)/.exec(s))return ok(+m[3],MON.indexOf(m[1])+1,+m[2]);
 if(m=/(\d{1,2})(?:st|nd|rd|th)?[\s-]?(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?,?[\s-]?(20\d\d)/.exec(s))return ok(+m[3],MON.indexOf(m[2])+1,+m[1]);
 for(let k=0;k<12;k++)if(m=new RegExp('(\\d{1,2})\\s?'+AM[k]+'\\s?،?\\s?(20\\d\\d)').exec(s))return ok(+m[2],k+1,+m[1]);return''}
const HQ=/^(qty|q'ty|quantity|الكميه|كميه|العدد|عدد)(?![a-z])/,HP=/unit price|^price|^rate\b|سعر/,HT=/total|amount|المجموع|اجمالي|القيمه|المبلغ/,HN=/description|^items?\b|product|المنتج|الصنف|البيان|الوصف|اسم/;
/* English supplier wording -> the shop's Arabic item names, only to suggest a match */
const DIC=[[/glove/,/قفاز/],[/tissue|napkin/,/منادي/],[/storage|organi[sz]er|crevice|gap/,/ترتيب/],[/hanger|hook/,/علاق/],[/sticker|label/,/ستيكر/],[/carton|box/,/كرتون|بوكس/],[/wrap/,/تغليف/],[/keychain|chain/,/سلسل/],[/charm|bead/,/تشارم/],[/perfume|freshener|scent/,/معطر/],[/card/,/كارت|كرت/],[/\btags?\b|تاق/,/تاج|تاق/],[/\brings?\b/,/حلق/],[/ribbon|roll|reel/,/بكره/],[/thread|string/,/خيط/]];
const words=s=>norm(s).replace(/[^\p{L}\d]+/gu,' ').split(' ').map(w=>w.replace(/^(ال|لل)/,'')).filter(w=>w.length>1&&!/^(سم|cm|مقاس|حجم|قطعه|حبه|\d+)$/.test(w));
export function match(name,p,who,items,hist){const n=norm(name),ok=i=>items.some(x=>x.id==i);
 for(const h of hist)for(const l of h.lines)if(l.s&&norm(l.s)==n&&ok(l.i))return l.i;
 const w=words(name),sc=items.map(i=>{const iw=words(i.name),c=iw.filter(x=>w.includes(x)).length;let d=0;const nn=norm(i.name);for(const t of w)for(const[a,b]of DIC)if(a.test(t)&&b.test(nn))d++;return{i,v:c&&c/Math.min(iw.length,w.length)>=.5?10*c/iw.length+c:0,d}});
 const best=k=>{const b=[...sc].sort((x,y)=>y[k]-x[k]);return b[0]&&b[0][k]>0&&(!b[1]||b[0][k]>b[1][k])?b[0].i.id:''};const s=best('v')||best('d');if(s)return s;
 const f=norm(who).slice(0,12);if(f.length>4)for(const h of hist)if(norm(h.who||'').startsWith(f))for(const l of h.lines)if(ok(l.i)&&Math.abs(l.p-p)<=p*.01)return l.i;return''}
export function parse(pages,items=[],hist=[]){let y0=0;const R=[];for(const g of pages){const r=rows(g.items);r.forEach(x=>{x.y+=y0;x.c.forEach(c=>c.y+=y0);R.push(x)});y0+=g.height+40}
 const all=R.flatMap(r=>r.c),txt=norm(all.map(c=>c.s).join(' '));if(/\bsar\b|ر\s?\.\s?س/.test(txt))all.forEach(c=>{if(/usd|\$/i.test(c.s))c.v=null});let H=null,first=-1,last=-1;const L=[];
 const col=(c,k)=>H?.[k]&&(Math.min(c.x1,H[k].x1)-Math.max(c.x0,H[k].x0)>0||Math.abs((c.x0+c.x1)/2-(H[k].x0+H[k].x1)/2)<c.h*3);
 const END=/sub ?total|total|اجمالي|المجموع|ضريب|رضيب|\bvat\b|\btax\b|shipping|شحن|discount|خصم/;
 for(let k=0;k<R.length;k++){const r=R[k],hq=r.c.find(c=>HQ.test(norm(c.s))&&c.s.length<22);
  if(hq){const A=R.filter(x=>Math.abs(x.y-r.y)<r.h*2.2).flatMap(x=>x.c).filter(c=>c!=hq&&c.s.length<40&&val(c)==null),g=(re,no)=>A.find(c=>re.test(norm(c.s))&&!(no&&no.test(norm(c.s))));const pr=g(HP),to=A.filter(c=>c!=pr&&HT.test(norm(c.s)))[0],nm=g(HN,HP);if(pr||to){H={q:hq,p:pr,t:to,n:nm};if(first<0)first=k;continue}}
  const v=r.c.filter(c=>val(c)!=null),tx=r.c.filter(c=>val(c)==null&&/\p{L}{2}/u.test(c.s)&&!/^[\d%.\s]+$/.test(c.s));if(v.length<2||!tx.length)continue;
  const name=tx.sort((a,b)=>b.s.length-a.s.length)[0];if(!H&&END.test(norm(name.s)))continue;let q=null,p=null,t=null;
  const cq=v.find(c=>col(c,'q')),cp=v.find(c=>c!=cq&&col(c,'p'));
  const fit=(a,b)=>v.find(c=>c!=a&&c!=b&&val(c)>0&&Math.abs(val(a)*val(b)-val(c))<=.02+val(a)*.011);
  if(cq&&cp){q=val(cq);p=val(cp);const f=fit(cq,cp);if(f)t=val(f)}
  else if(cq){const ct=v.find(c=>c!=cq&&col(c,'t'))||v.find(c=>c!=cq);q=val(cq);t=val(ct);p=t/q}
  else if(!H||H.q){out:for(const a of v)for(const b of v)if(a!=b&&Number.isInteger(val(a))&&val(a)>0&&(H?col(a,'q')||!H.q:val(a)<=val(b)||val(a)>1)){const f=fit(a,b);if(f&&v.length>2){q=val(a);p=val(b);t=val(f);break out}}}
  if(!(q>0&&p>0)||q>1e6)continue;if(t)p=t/q;let s=name.s;
  for(let j=k+1;j<Math.min(R.length,k+3);j++){const n=R[j];if(n.y-R[j-1].y>r.h*1.9||n.c.length>1||val(n.c[0])!=null||n.c[0].x1<name.x0||n.c[0].x0>name.x1||END.test(norm(n.c[0].s))||/\.\.\./.test(n.c[0].s)||/%/.test(n.c[0].s))break;s+=' '+n.c[0].s}
  L.push({name:s.replace(/^[\d]{1,2}[.)\-]\s/,'').slice(0,120),q,p:+p.toFixed(6)});last=k}
 /* totals: only below the last item */
 let miss=0;const B=R.slice(last+1),S=L.reduce((a,l)=>a+l.q*l.p,0),got={ship:[],fee:[],vat:[],disc:[],paid:[],T:[],w:[]};
 B.forEach((r,k)=>{for(const c of r.c){if(val(c)!=null)continue;const n=norm(c.s);if(/usd|currency|number|رقم/.test(n)&&!/sar/.test(n))continue;let v=null;const o=r.c.filter(x=>x!=c&&val(x)!=null);if(o.length)v=val(o.sort((a,b)=>Math.abs(a.x0-c.x0)-Math.abs(b.x0-c.x0)).at(-1));else v=tail(c.s);
   if(v==null&&n.length<30){const z=B.slice(Math.max(0,k-1),k+2).filter(x=>x!=r&&Math.abs(x.y-r.y)<r.h*1.2).flatMap(x=>x.c).filter(x=>val(x)!=null);if(z.length)v=val(z[0])}
   if(v==null&&n.length<45&&/(processing|service|handling) fee|shipping fee|رسوم الدفع|تكلفه الشحن/.test(n))miss=1;if(v==null||n.length>60)continue;const no=/sub|فرعي|excl|غير شامل|غري شامل|قبل|before/.test(n);
   if(/discount|خصم/.test(n))got.disc.push(Math.abs(v));else if(/(processing|service|handling|customs).{0,12}fee|جمارك|رسوم (?!الشحن|التوصيل)/.test(n))got.fee.push(v);else if(/shipping|delivery|freight|شحن|توصيل/.test(n)&&!/total/.test(n))got.ship.push(v);
   else if(/amount paid|amount due|total due|المستحق|المدفوع|الصافي/.test(n))got.paid.push(v);else if(/\bvat\b|\btax\b|ضريب|رضيب/.test(n)&&!no&&!/total|اجمالي|المجموع|شامل|incl/.test(n))got.vat.push(v);
   else if(!no&&/grand total|order total|invoice total|اجمالي الطلب|اجمالي الفاتوره|شامل|incl/.test(n))got.T.push(v);else if(!no&&/total|اجمالي|المجموع/.test(n))got.w.push(v)}});
 let T=got.paid[0]||Math.max(0,...got.T)||Math.max(0,...got.w),ship=(got.ship[0]||0)+(got.fee[0]||0),disc=got.disc.at(-1)||0,V=0,tax='no';
 const sum=S+ship-disc,tol=T*.002+.05;if(got.vat.length){V=got.vat.find(v=>v>0&&near(sum+v,T,tol))||got.vat.at(-1);tax=V>0?near(sum,T,tol)?'in':'ex':'no'}else if(T&&near(sum*1.15,T,tol))tax='ex';
 if(got.fee.length&&got.paid[0]&&Math.abs(T-S-V-ship)<T*.06&&!near(sum+(tax=='ex'?V:0),T,tol))ship=Math.max(0,T-S+disc-(tax=='ex'?V:0));
 if(disc&&S>disc)L.forEach(l=>l.p=+(l.p*(1-disc/S)).toFixed(6));
 /* header fields */
 const next=(c,r)=>{const a=r.c.filter(x=>x!=c).sort((a,b)=>Math.abs(a.x0-c.x0)-Math.abs(b.x0-c.x0));return a[0]?.s||''};
 let ref='',rk=9,d='',dk=9,who='',wk=9;R.forEach((r,k)=>{for(const c of r.c){const n=norm(c.s);
  if(/(\bno\b|number|#|رقم)/.test(n)&&/invoice|receipt|order|فاتوره|طلب|ايصال/.test(n)&&!/vat|tax|ضريبي|account|حساب/.test(n)){const z=/invoice|رقم الفاتوره|رقم فاتوره/.test(n)?0:/receipt|ايصال/.test(n)?1:2,f=t=>(t.match(/[A-Za-z0-9][A-Za-z0-9\-\/]{2,}/g)||[]).find(x=>/\d/.test(x)&&!date(x));const x=f(c.s.replace(/^.*?(number|no\.?|#|:|رقم)/i,''))||f(next(c,r));if(x&&z<rk){ref=x;rk=z}}
  {const z=/date|تاريخ/.test(n)?(/order|طلب|due|استحقاق|deliver/.test(n)?1:0):2,x=date(c.s)||(z<2?date(next(c,r)):'');if(x&&z<dk){d=x;dk=z}}
  const m=/^(sold by|seller|supplier|vendor|store|company|المورد|البائع|اسم البائع|اسم المورد|المتجر ال\S+|مصدره من|اسم المنشاه)\s?:?\s?(.*)$/.exec(n);
  if(m){const z=/مصدره|company/.test(m[1])?2:0;let x='';if(m[2]&&m[2].length>1)x=c.s.slice(c.s.length-m[2].length).replace(/^[\s:]+/,'');else for(let j=k+1;j<Math.min(R.length,k+4)&&!x;j++){const l=R[j].c.find(y=>Math.abs(y.x0-c.x0)<c.h*2||Math.abs(y.x1-c.x1)<c.h*2);if(l&&R[j].y-r.y<c.h*5){x=l.s;const l2=R[j+1]?.c.find(y=>Math.abs(y.x0-l.x0)<c.h);if(!/ltd|llc|inc\b/i.test(x)&&l2&&/\b(co\.|ltd|llc|inc)\b/i.test(l2.s))x+=' '+l2.s}}if(x&&z<wk){who=x;wk=z}}}});
 if(!who){const c=R.slice(0,Math.max(6,first>0?first:12)).flatMap(r=>r.c).find(c=>/شركه|مؤسسه|موسسه|مصنع|متجر|\b(co\.|ltd|llc|est\.?|trading|company|store|factory)/.test(norm(c.s))&&c.s.length<80);if(c)who=c.s}
 const cn=(txt.match(/\bsar\b|ر\s?\.\s?س|ريال/g)||[]).length,cur=cn?'SAR':/usd|us\$|\$/.test(txt)?'USD':/aed/.test(txt)?'AED':/cny|rmb|¥/.test(txt)?'CNY':/eur|€/.test(txt)?'EUR':'';
 const old=hist.find(h=>h.ref&&norm(h.ref)==norm(ref)),used=new Set;
 const lines=L.map(l=>{let i=match(l.name,l.p,who,items,hist);const o=old?.lines.filter(x=>Math.abs(x.p-l.p)<=l.p*.01);if(o?.length==1)i=o[0].i;return{...l,i}});
 return{who:who.slice(0,120),ref,d,cur,tax,ship:+ship.toFixed(4),total:T,note:miss?'في الفاتورة شحن أو رسوم لم أتمكن من قراءة مبلغها. أضفها في خانة الشحن والرسوم.':'',lines,chars:txt.length}}
/* text of a photo: grey, enlarged when small, read as Arabic and English on this device */
let W;export async function ocr(urls,step){const at=p=>new URL('tess/'+p,import.meta.url).href;if(!W){W=(async()=>{if(!globalThis.Tesseract)await new Promise((y,n)=>{const s=document.createElement('script');s.src=at('tesseract.min.js');s.onload=y;s.onerror=n;document.head.append(s)});const w=await Tesseract.createWorker(['ara','eng'],1,{workerPath:at('worker.min.js'),corePath:at('').replace(/\/$/,''),langPath:at('').replace(/\/$/,''),workerBlobURL:false,cacheMethod:'none',logger:m=>m.status=='recognizing text'&&step?.(m.progress)});await w.setParameters({tessedit_pageseg_mode:'11',preserve_interword_spaces:'1'});return w})();W.catch(()=>W=null)}
 const w=await W,o=[];for(const u of urls){const c=await flat(u),{data}=await w.recognize(c,{},{blocks:true,text:false});const l=(data.blocks||[]).flatMap(b=>b.paragraphs.flatMap(p=>p.lines)),b=l.filter(l=>l.words.length>2).map(l=>({a:Math.atan2(l.baseline.y1-l.baseline.y0,l.baseline.x1-l.baseline.x0),w:l.bbox.x1-l.bbox.x0})).filter(x=>Math.abs(x.a)<.2).sort((x,y)=>x.a-y.a),med=a=>a[a.length>>1];
  /* straighten a tilted photo: the middle tilt of the long lines, weighted by length */
  let half=b.reduce((s,x)=>s+x.w,0)/2,t=0;for(const x of b){half-=x.w;if(half<=0){t=x.a;break}}const cs=Math.cos(-t),sn=Math.sin(-t),hh=med(l.map(l=>l.rowAttributes?.rowHeight||l.bbox.y1-l.bbox.y0).sort((x,y)=>x-y))||24,H=Math.min(hh,40),it=[];
  for(const n of l){const bl=n.baseline,k=(bl.y1-bl.y0)/Math.max(1,bl.x1-bl.x0),sl=n.words.length>2&&Math.abs(k)<.2?k:Math.tan(t);for(const w of n.words)if(w.confidence>20){const x=w.bbox.x0,mx=(w.bbox.x0+w.bbox.x1)/2,y=n.words.length>2?bl.y0+sl*(mx-bl.x0):n.bbox.y1-(sl>0?(n.bbox.x1-mx)*sl:(n.bbox.x0-mx)*sl);it.push({x:x*cs-y*sn,y:mx*sn+y*cs-H,w:w.bbox.x1-x,h:H,s:w.text})}}
  o.push({items:it,height:c.height,width:c.width})}return o}
/* even out shadows: divide by the local paper brightness */
async function flat(u){const m=new Image;m.src=u;await m.decode();const k=Math.min(2.2,Math.max(1,2000/Math.max(m.width,m.height))),W=Math.round(m.width*k),H=Math.round(m.height*k),c=document.createElement('canvas');c.width=W;c.height=H;const x=c.getContext('2d',{willReadFrequently:true});x.drawImage(m,0,0,W,H);
 const s=document.createElement('canvas'),q=24,sw=s.width=Math.ceil(W/q),sh=s.height=Math.ceil(H/q),y=s.getContext('2d',{willReadFrequently:true});const D=x.getImageData(0,0,W,H),d=D.data,B=new Float32Array(sw*sh);for(let j=0;j<H;j+=3)for(let i=0;i<W;i+=3){const p=(j*W+i)*4,g=d[p]*.3+d[p+1]*.59+d[p+2]*.11,b=(j/q|0)*sw+(i/q|0);if(g>B[b])B[b]=g}
 const M=new Float32Array(B.length);for(let j=0;j<sh;j++)for(let i=0;i<sw;i++){let v=0,n=0;for(let a=-2;a<3;a++)for(let b=-2;b<3;b++){const g=B[(j+a)*sw+i+b];if(j+a>=0&&j+a<sh&&i+b>=0&&i+b<sw){v+=g;n++}}M[j*sw+i]=Math.max(40,v/n)}
 for(let j=0;j<H;j++)for(let i=0;i<W;i++){const p=(j*W+i)*4,g=(d[p]*.3+d[p+1]*.59+d[p+2]*.11)/M[(j/q|0)*sw+(i/q|0)]*245;d[p]=d[p+1]=d[p+2]=g>255?255:g}x.putImageData(D,0,0);return c}
