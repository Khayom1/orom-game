/** Deterministic authoring-time LOD. No meshoptimizer extension, loader or decoder needed at runtime. */
import { MeshoptSimplifier as s } from './devdeps/node_modules/meshoptimizer/index.js';
import fs from 'node:fs';
await s.ready;
const {vertices,triangles,attr,keep,count,level}=JSON.parse(fs.readFileSync(0,'utf8'));
const verts=Float32Array.from(vertices), idx=Uint32Array.from(triangles);
const weights=[.1,.1,.1,.3,.3,...Array(24).fill(.4)];
const [simple,err]=s.simplifyWithAttributes(idx,verts,3,Float32Array.from(attr),
    weights.length,weights,Uint8Array.from(keep),3*count,level===1 ?.036:.06,
    ['RegularizeLight','PreserveFolds']);
console.log(JSON.stringify({triangles:Array.from(simple),error:err}));
