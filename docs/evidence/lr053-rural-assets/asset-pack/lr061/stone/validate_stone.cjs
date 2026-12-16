'use strict';
// Optional: run with a local Khronos validator package. No downloads.
const validator = require('gltf-validator');
const fs = require('node:fs');
const path = require('node:path');
const root = path.resolve(__dirname, '../../../../../../assets/rural/reference_pack_lr053/lr061/stone');

async function main() {
  const names = fs.readdirSync(root).filter(name => name.endsWith('.glb')).sort();
  if (names.length !== 16) throw new Error('Expected 16 stone GLBs');
  console.log('glTF validator', validator.version());
  for (const name of names) {
    const bytes = new Uint8Array(fs.readFileSync(path.join(root, name)));
    const report = await validator.validateBytes(bytes, {uri: name});
    const {numErrors, numWarnings, numInfos, messages} = report.issues;
    console.log(name, numErrors, numWarnings, numInfos);
    if (numErrors || numWarnings || numInfos) {
      console.error(messages);
      process.exitCode = 1;
    }
  }
}
main().catch(error => {console.error(error); process.exitCode = 1;});
