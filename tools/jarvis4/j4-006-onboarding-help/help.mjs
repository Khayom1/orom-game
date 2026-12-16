export const KEY='orom.jarvis4.j4-006.preview.v1';
export const SCALES=Object.freeze([100,125,150,200]);
export const steps=Object.freeze([
 {id:'move',name:'Ҳаракат',body:'Дар компютер W, A, S ва D-ро истифода баред. Дар экрани ламсӣ ангуштро дар минтақаи ҳаракат кашед.',path:'M12 3v18M3 12h18M9 6l3-3 3 3M6 9l-3 3 3 3M18 9l3 3-3 3M9 18l3 3 3-3',source:'game/touch_controls.gd:132–150,250–254'},
 {id:'look',name:'Ба атроф нигоҳ кунед',body:'Тугмаи рости мушро дошта, мушро ҷунбонед. Дар экрани ламсӣ ангуштро дар минтақаи нигоҳ кашед.',path:'M2 12s4-6 10-6 10 6 10 6-4 6-10 6S2 12 2 12zM15 12a3 3 0 1 1-6 0 3 3 0 1 1 6 0z',source:'game/touch_controls.gd:138–153,160–173'},
 {id:'interact',name:'Амал',body:'Пиёда тугмаи E амали вобаста ба вазъро оғоз мекунад. Дар ҳолати ронандагӣ E барои аз мошин баромадан аст.',path:'M19 4H5v16h14M8 8h8M8 12h6M8 16h8',source:'game/touch_controls.gd:194–196'},
 {id:'mode',name:'Танҳо ё дар шабакаи маҳаллӣ',body:'Дар код ҳолати танҳо ва имкони мизбонӣ ё пайвастан дар шабакаи маҳаллӣ ҳастанд. Кори LAN ва сабти бозӣ дар ин намуна санҷида нашудаанд.',path:'M4 5h6v5H4V5zM14 14h6v5h-6v-5zM7 10v7h7M17 14V7h-7',source:'game/lan_session.gd:1–4,21–24,37–39'},
 {id:'access',name:'Танзимоти дастрасӣ',body:'Код андозаи тугмаҳо, ҳассосияти нигоҳ ва зернависҳои тоҷикиро нишон медиҳад. Андозаи матни поён танҳо барои ин намуна аст.',path:'M4 18l5-12 5 12M6 14h6M15 10h6M18 7v6',source:'game/settings_panel.gd:61–64'}
]);
export const initial=()=>({index:0,scale:100,done:false});
export function reduce(s,event,value){
 switch(event){
  case 'next':return s.done?s:s.index===steps.length-1?{...s,done:true}:{...s,index:s.index+1};
  case 'back':return s.done?{...s,done:false}:{...s,index:Math.max(0,s.index-1)};
  case 'skip':return {...s,done:true};
  case 'reset':return initial();
  case 'scale':return SCALES.includes(value)?{...s,scale:value}:s;
  default:return s;
 }
}
export function restore(storage){
 try{const v=JSON.parse(storage.getItem(KEY));if(v&&Number.isInteger(v.index)&&v.index>=0&&v.index<steps.length&&SCALES.includes(v.scale)&&typeof v.done==='boolean')return {index:v.index,scale:v.scale,done:v.done};}catch{}
 return initial();
}
export function save(storage,s){try{storage.setItem(KEY,JSON.stringify(s));return true}catch{return false}}
