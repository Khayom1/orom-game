export function layout(w,h,safe={}) {
  const {left=0,right=0,top=0,bottom=0}=safe;
  if (![w,h,left,right,top,bottom].every(Number.isFinite) || Math.min(w,h)<=0 || Math.min(left,right,top,bottom)<0) throw new RangeError('invalid viewport');
  const x=left+12,y=top+12,W=w-left-right-24,H=h-top-bottom-24;
  if(W<176||H<112) return null;
  const z=Math.min(112,Math.floor(W*.27),Math.floor(H*.36));
  const side=Math.max(44,Math.min(z,84));
  if(z<44||W<z+side+12) return null;
  const bottomY=y+H-z;
  return {move:{x,y:bottomY,w:z,h:z},look:{x:x+W-z,y:bottomY,w:z,h:z},
    interact:{x:x+W-side,y:bottomY-side-12,w:side,h:side}};
}
export class PointerState {
  constructor(){this.active=new Map()}
  start(id,control){
    if(!['move','look','interact'].includes(control)||this.active.has(id)||[...this.active.values()].includes(control))return false;
    this.active.set(id,control);return true;
  }
  end(id){return this.active.delete(id)}
  clear(){this.active.clear()}
}
