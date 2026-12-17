const fs=require('fs');
const validate=require('./devdeps/node_modules/gltf-validator');
(async()=>{
for(const f of process.argv.slice(2)) {
const bytes=fs.readFileSync(f);
const r=await validate.validateBytes(new Uint8Array(bytes),{uri:f,format:"glb",maxIssues:16});
console.log(f,r.issues);
fs.writeFileSync(f+".audit.json",JSON.stringify(r,null,2));
}
})();
