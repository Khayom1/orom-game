import {HUD,MODES,zones} from './hud.mjs';

export function mount(doc,view=doc.defaultView){
 const el=id=>doc.getElementById(id),s=el('stage'),h=new HUD(),btn=[...s.querySelectorAll('button')];
 let frame,r;
 const refresh=()=>{for(const b of btn)b.dataset.on=String([...h.owners.values()].some(v=>v.action===b.id));};
 function end(id){
  const b=el(h.owners.get(id).action);
  h.end(id);if(b.hasPointerCapture(id))b.releasePointerCapture(id);
 }
 function clear(){for(const id of h.owners.keys())end(id);refresh();}
 function place(box=s.getBoundingClientRect()){
  const {paddingLeft:l,paddingRight:t,paddingBottom:b}=view.getComputedStyle(el('safe'));
  r=zones(box.width,box.height,{left:parseFloat(l),right:parseFloat(t),bottom:parseFloat(b)});
  if(!r)clear();else if(frame)h.rebase(frame.left-box.left,frame.top-box.top);
  frame=box;
  for(const b of btn){
   b.hidden=!r||!MODES[h.mode].includes(b.id);
   if(r){const {x,y,w,h}=r[b.id];Object.assign(b.style,{left:x+'px',top:y+'px',width:w+'px',height:h+'px'});}
  }
  return box;
 }
 function sync(){
  const box=s.getBoundingClientRect();
  return ['left','top','width','height'].some(k=>box[k]!==frame[k])?place(box):box;
 }
 el('mode').addEventListener('change',e=>{
  const next=e.target.value;
  for(const [id,c] of h.owners)if(!MODES[next].includes(c.action))end(id);
  h.toggle(next);place();refresh();
 });
 for(const b of btn){
  const owns=id=>h.owners.get(id)?.action===b.id;
  b.addEventListener('pointerdown',e=>{
   if(doc.hidden||e.button>0)return;
   const g=sync(),id=e.pointerId,a=h.begin(id,e.clientX-g.left,e.clientY-g.top,r);
   if(a!==b.id){if(a)h.end(id);return;}
   try{b.setPointerCapture(id);}catch(e){h.end(id);if(e.name!=='NotFoundError')throw e;return;}
   el('status').textContent=b.textContent;sync();refresh();
  });
  b.addEventListener('pointermove',e=>{if(owns(e.pointerId)){const g=sync();h.drag(e.pointerId,e.clientX-g.left,e.clientY-g.top);}});
  for(const t of ['pointerup','pointercancel','lostpointercapture'])b.addEventListener(t,e=>{if(owns(e.pointerId)){end(e.pointerId);refresh();}});
  b.addEventListener('click',e=>{if(!e.detail&&!b.hidden){el('status').textContent=b.textContent;sync();}});
 }
 view.addEventListener('blur',clear);
 view.addEventListener('resize',()=>{clear();place();});
 doc.addEventListener('visibilitychange',()=>doc.hidden?clear():place());
 if(view.ResizeObserver)new view.ResizeObserver(()=>place()).observe(s);
 place();refresh();
}
