'use strict';
// Run with gltf-validator 2.0.0-dev.3.10, Node 18+, from a local checkout.
// Arguments are the group directories, not arbitrary search roots.
const fs = require("node:fs");
const path = require("node:path");
const validator = require("gltf-validator");

async function inspect() {
  let count = 0;
  for (const root of process.argv.slice(2)) {
    const names = fs.readdirSync(root).filter(p => p.endsWith(".glb")).sort();
    if (!names.length) throw Error("No GLBs: " + root);
    for (const name of names) {
      const bytes = new Uint8Array(fs.readFileSync(path.join(root, name)));
      const report = await validator.validateBytes(bytes, {uri: name});
      const {numErrors, numWarnings, numInfos, numHints, messages} = report.issues;
      if (numErrors || numWarnings || numInfos || numHints) {
        throw Error(name + ": " + JSON.stringify(messages));
      }
      count++;
    }
  }
  if (!count) throw Error("No groups provided.");
  console.log("gltf-validator", validator.version(), count, "files; no issues");
}
inspect().catch(e => {console.error(e); process.exitCode=1;});
