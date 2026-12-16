import {route, stops, roads, isBridge, isOnPath} from './routes.mjs';

const labels = {
  choose:'Ҷойи оғоз ва мақсадро интихоб кунед.',
  empty:'Дар ин намуна ҳоло ҷойе нест.',
  unknown:'Ҷой ёфт нашуд. Аз рӯйхат ҷойи дигар интихоб кунед.',
  invalid:'Маълумоти нақша нодуруст аст. Нақшаро аз нав кушоед.',
  closed:'Пул баста аст. Онро кушоед ё ҷойи дигар интихоб кунед.',
  same:'Шумо аллакай дар ҷойи интихобшуда ҳастед. Арзиш: 0.',
  unreachable:'Байни ин ду ҷой роҳ нест. Ҷойи дигар интихоб кунед.',
};
const el = id => document.getElementById(id);
const lookup = new Map(stops.map(s=>[s.id,s]));
const nameOf = s => s.number + '. ' + s.name;
function svg(tag,values) {
  const item=document.createElementNS('http://www.w3.org/2000/svg',tag);
  for(const [name,value] of Object.entries(values)) item.setAttribute(name,value);
  return item;
}
function draw(path,closed) {
  const map=el('map');
  map.replaceChildren();
  map.append(svg('path',{d:'M0 36 Q120 15 178 88 T295 168 T440 232',stroke:'#bad8de','stroke-width':20,fill:'none'}));
  for(const edge of roads) {
    const a=lookup.get(edge.a),b=lookup.get(edge.b);
    const chosen=isOnPath(edge,path), blocked=closed && isBridge(edge);
    map.append(svg('line',{x1:a.x,y1:a.y,x2:b.x,y2:b.y,
      stroke:chosen?'#075344':blocked?'#943d0b':'#71867e',
      'stroke-width':chosen?9:4,'stroke-dasharray':blocked?'5 8':'none'}));
  }
  for(const s of stops){
    const active=path.includes(s.id);
    map.append(svg('circle',{cx:s.x,cy:s.y,r:18,fill:active?'#075344':'#fff',
      stroke:'#0b493e','stroke-width':2}));
    const text=svg('text',{x:s.x,y:s.y+6,fill:active?'#fff':'#113e36',
      'text-anchor':'middle','font-size':18,'font-weight':700});
    text.textContent=String(s.number);
    map.append(text);
  }
}
function update() {
  const closed=el('closed').checked;
  const r=route(el('from').value,el('to').value,closed);
  const status=el('status'),steps=el('steps');
  status.dataset.error=String(!['choose','same','ready'].includes(r.state));
  status.textContent=r.state==='ready'
    ? 'Роҳ ёфт шуд. Арзиш: '+r.cost+'. Ҷойҳо: '+r.path.map(k=>lookup.get(k).name).join(' → ')+'.'
    : labels[r.state];
  steps.replaceChildren();
  for(const id of r.path) {
    const li=document.createElement('li');
    li.textContent=lookup.get(id).name;
    steps.append(li);
  }
  draw(r.path,closed);
}
for(const s of stops) {
  for(const id of ['from','to']){
    const opt=document.createElement('option');opt.value=s.id;opt.textContent=nameOf(s);
    el(id).append(opt);
  }
  const item=document.createElement('span');item.textContent=nameOf(s);el('key').append(item);
}
for(const id of ['from','to','closed'])el(id).addEventListener('change',update);
el('plan').addEventListener('submit',e=>{e.preventDefault();update();});
el('swap').addEventListener('click',()=>{
  const a=el('from'),b=el('to');[a.value,b.value]=[b.value,a.value];update();
});
el('reset').addEventListener('click',()=>{
  el('from').value='';el('to').value='';el('closed').checked=false;
  update();el('from').focus();
});
update();
