export const apps=Object.freeze({home:'Асосӣ',notices:'Огоҳиномаҳо',gallery:'Галерея',settings:'Танзимот'});
const fixtures=Object.freeze({notices:['first','second'],gallery:['garden','river']});
export const init=()=>({screen:'home',item:null,read:[],volume:50});
export function step(s,action,value){
 switch(action){
 case 'open':return Object.hasOwn(apps,value)?{...s,screen:value,item:null}:s;
 case 'back':return s.item?{...s,item:null}:s.screen==='home'?s:{...s,screen:'home'};
 case 'select':{
  if(!fixtures[s.screen]?.includes(value))return s;
  const read=s.screen==='notices'&&!s.read.includes(value)?[...s.read,value]:s.read;
  return {...s,item:value,read};
 }
 case 'volume':return s.screen==='settings'&&Number.isInteger(value)&&value>=0&&value<=100?{...s,volume:value}:s;
 case 'reset':return init();
 default:return s;
 }
}
export const remaining=s=>fixtures.notices.length-s.read.length;
