export const villages=Object.freeze({a:'Деҳаи намунавии А',b:'Деҳаи намунавии Б',c:'Деҳаи намунавии В'});
export const categories=Object.freeze({home:'Хона',school:'Мактаб',clinic:'Дармонгоҳ',shop:'Мағоза',road:'Роҳ'});
export const points=Object.freeze([
 ['a-home','a','home',14,20],['a-school','a','school',36,21],['a-road','a','road',28,39],
 ['b-clinic','b','clinic',55,42],['b-shop','b','shop',70,26],['b-road','b','road',74,48],
 ['c-home','c','home',23,75],['c-shop','c','shop',45,72],['c-road','c','road',66,76]
].map(Object.freeze));
export function filter(village='all',types=Object.keys(categories)){
 if(village!=='all'&&!Object.hasOwn(villages,village))throw new RangeError('unknown village');
 if(!Array.isArray(types)||types.some(t=>!Object.hasOwn(categories,t)))throw new RangeError('unknown category');
 return points.filter(p=>(village==='all'||p[1]===village)&&types.includes(p[2]));
}
export function project(x,y,w,h){
 if(![x,y,w,h].every(Number.isFinite)||x<0||x>100||y<0||y>100||w<24||h<24)throw new RangeError('outside diagram');
 return [12+(w-24)*x/100,12+(h-24)*y/100];
}
