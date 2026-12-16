// All coordinates are drawing units in a fictional diagram, not OROM locations.
export const stops = Object.freeze([
  ['gate', 'Дарвоза', 46, 152], ['grove', 'Боғ', 112, 66],
  ['bridge', 'Пул', 210, 126], ['school', 'Мактаб', 321, 67],
  ['square', 'Майдон', 142, 218], ['mill', 'Осиёб', 311, 217],
  ['island', 'Ҷазира', 387, 141],
].map(([id, name, x, y], i) => Object.freeze({id, name, x, y, number: i+1})));
export const roads = Object.freeze([
  ['gate','grove',2], ['grove','bridge',2], ['bridge','school',2],
  ['gate','square',3], ['square','mill',4], ['mill','school',3],
  ['square','bridge',4],
].map(([a,b,weight]) => Object.freeze({a,b,weight})));

function validGraph(nodes, edges) {
  if (!Array.isArray(nodes) || !Array.isArray(edges)) return false;
  const ids = new Set(), used = new Set();
  for (const n of nodes) {
    if (!n || typeof n.id !== 'string' || !/^[a-z]+$/.test(n.id) ||
        !Number.isFinite(n.x) || n.x < 0 || n.x > 440 ||
        !Number.isFinite(n.y) || n.y < 0 || n.y > 280 ||
        typeof n.name !== 'string' || !n.name.trim() || ids.has(n.id)) return false;
    ids.add(n.id);
  }
  for (const edge of edges) {
    if (!edge || !ids.has(edge.a) || !ids.has(edge.b) || edge.a===edge.b ||
        !Number.isSafeInteger(edge.weight) || edge.weight < 1 ||
        edge.weight > Number.MAX_SAFE_INTEGER / (nodes.length+1)) return false;
    const key = [edge.a,edge.b].sort().join('/');
    if (used.has(key)) return false;
    used.add(key);
  }
  return true;
}
export const isBridge = ({a,b}) => a === 'bridge' || b === 'bridge';
export const isOnPath = (edge,path) => path.some((id,i) =>
  i>0 && ((id===edge.a && path[i-1]===edge.b) || (id===edge.b && path[i-1]===edge.a)));

export function route(from,to,closed=false,nodes=stops,edges=roads) {
  const empty = state => ({state,path:[],cost:null});
  if (!validGraph(nodes,edges) || typeof closed !== 'boolean') return empty('invalid');
  if (!nodes.length) return empty('empty');
  if (from === '' || to === '') return empty('choose');
  const ids = new Set(nodes.map(n=>n.id));
  if (!ids.has(from) || !ids.has(to)) return empty('unknown');
  if (closed && [from,to].includes('bridge')) return empty('closed');
  if (from===to) return {state:'same',path:[from],cost:0};

  // Positive undirected weights. Resolve equal-cost ties by stable fixture order.
  const left = new Set(ids), previous = new Map(), costs = new Map([[from,0]]);
  while (left.size) {
    let best = Infinity, current;
    for (const id of left) {
      const candidate = costs.get(id) ?? Infinity;
      if (candidate < best) {best=candidate; current=id;}
    }
    if (current === undefined) break;
    left.delete(current);
    if (current===to) break;
    for (const edge of edges) {
      if (closed && isBridge(edge)) continue;
      const neighbor = edge.a===current ? edge.b : edge.b===current ? edge.a : null;
      if (!left.has(neighbor)) continue;
      const total = best + edge.weight;
      if (total < (costs.get(neighbor) ?? Infinity)) {
        previous.set(neighbor,current);
        costs.set(neighbor,total);
      }
    }
  }
  if (!costs.has(to)) return empty('unreachable');
  const path=[to];
  while (path[0]!==from) path.unshift(previous.get(path[0]));
  return {state:'ready',path,cost:costs.get(to)};
}
