import assert from 'node:assert/strict';import {test} from 'node:test';
import {villages,categories,points,filter,project} from '../../../tools/jarvis4/j4-005-map-legend/map.mjs';
test('all five categories, three separate villages, stable unique IDs',()=>{
 assert.equal(Object.keys(villages).length,3);assert.equal(Object.keys(categories).length,5);assert.equal(filter().length,9);
 assert.equal(new Set(points.map(p=>p[0])).size,points.length);
 assert.deepEqual(new Set(points.map(p=>p[2])),new Set(Object.keys(categories)));
});
test('combination filters, no match, reset and invalid inputs',()=>{
 assert.deepEqual(filter('b',['clinic']).map(p=>p[0]),['b-clinic']);
 assert.deepEqual(filter('a',['clinic']),[]);assert.deepEqual(filter('all',[]),[]);
 assert.equal(filter().length,9);assert.throws(()=>filter('missing'));assert.throws(()=>filter('all',['missing']));
});
test('responsive diagram keeps marker centers in bounds',()=>{
 for(const [w,h] of [[280,224],[776,380],[1080,400]])for(const [id,v,t,x,y] of points){
  const [a,b]=project(x,y,w,h);assert.ok(a>=12&&a<=w-12&&b>=12&&b<=h-12,id);
 }
 assert.throws(()=>project(105,0,280,224));assert.throws(()=>project(50,50,0,0));
});
