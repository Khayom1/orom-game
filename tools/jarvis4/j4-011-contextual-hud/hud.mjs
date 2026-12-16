export const MODES=Object.freeze({walk:['move','camera','jump'],near:['move','camera','jump','interact'],vehicle:['move','camera','interact'],menu:[]});
export function zones(w,h,safe={}){
 const {left=0,right=0,top=0,bottom=0}=safe;
 if(![w,h,left,right,top,bottom].every(Number.isFinite)||Math.min(w,h,left,right,top,bottom)<0)throw RangeError('viewport');
 const x=left+12,y=top+12,W=w-left-right-24,H=h-top-bottom-24;
 if(W<148||H<152)return null;
 const side=Math.min(86,Math.floor(W*.25),Math.floor(H*.28));
 if(side<44)return null;
 const box=(x,y,w,h)=>({x,y,w,h});
 const foot=y+H-2*side-8;
 return {move:box(x,y+H-side,side,side),camera:box(x+side+12,y,W-side-12,foot-y-8),
   jump:box(x+W-side,y+H-side,side,side),interact:box(x+W-side,foot,side,side)};
}
const hit=(r,x,y)=>r&&x>=r.x&&y>=r.y&&x<r.x+r.w&&y<r.y+r.h;
export class HUD{
 constructor(mode='walk'){this.owners=new Map();this.toggle(mode)}
 toggle(mode){
  if(!Object.hasOwn(MODES,mode))throw RangeError('mode');
  this.mode=mode;
  for(const [id,claim] of this.owners)if(!MODES[mode].includes(claim.action))this.owners.delete(id);
 }
 begin(id,x,y,rects){
  if(!Number.isInteger(id)||!Number.isFinite(x)||!Number.isFinite(y)||this.owners.has(id))return null;
  const action=MODES[this.mode].find(a=>hit(rects?.[a],x,y));
  if(!action||[...this.owners.values()].some(v=>v.action===action))return null;
  this.owners.set(id,{action,x,y});return action;
 }
 drag(id,x,y){
  const v=this.owners.get(id);if(!v||!Number.isFinite(x)||!Number.isFinite(y))return null;
  if(!['move','camera'].includes(v.action))return null;
  const out={action:v.action,dx:x-v.x,dy:y-v.y};v.x=x;v.y=y;return out;
 }
 rebase(dx,dy){for(const claim of this.owners.values()){claim.x+=dx;claim.y+=dy;}}
 end(id){return this.owners.delete(id)}
 clear(){this.owners.clear()}
}
