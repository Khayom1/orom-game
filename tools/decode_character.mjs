// Build-time unpacker for the pinned Microsoft Rocketbox conversions.
// The meshoptimizer decoder is MIT; fetch_character.py verifies its bytes first.
import fs from 'node:fs';
import { pathToFileURL } from 'node:url';

const [input, output, decoderPath] = process.argv.slice(2);
if (!input || !output || !decoderPath) throw new Error('Usage: decode_character.mjs input.glb output.glb decoder.mjs');
const { MeshoptDecoder } = await import(pathToFileURL(decoderPath).href);
await MeshoptDecoder.ready;
const source = fs.readFileSync(input);
if (source.readUInt32LE(0) !== 0x46546c67 || source.readUInt32LE(4) !== 2) throw new Error('Expected a glTF 2 GLB');
const jsonLength = source.readUInt32LE(12);
const doc = JSON.parse(source.subarray(20, 20 + jsonLength).toString());
const binary = source.subarray(28 + jsonLength);
const chunks = [];
let size = 0;
for (const view of doc.bufferViews ?? []) {
  const ext = view.extensions?.EXT_meshopt_compression;
  let data;
  if (ext) {
    if (ext.buffer !== 0) throw new Error('Unexpected external compressed buffer');
    data = Buffer.alloc(ext.count * ext.byteStride);
    MeshoptDecoder.decodeGltfBuffer(data, ext.count, ext.byteStride,
      binary.subarray(ext.byteOffset ?? 0, (ext.byteOffset ?? 0) + ext.byteLength), ext.mode, ext.filter ?? 'NONE');
    if (data.length !== view.byteLength) throw new Error('Decoded view length differs from the declared length');
    delete view.extensions.EXT_meshopt_compression;
    if (!Object.keys(view.extensions).length) delete view.extensions;
  } else {
    if (view.buffer !== 0) throw new Error('Unexpected external buffer');
    data = binary.subarray(view.byteOffset ?? 0, (view.byteOffset ?? 0) + view.byteLength);
  }
  view.buffer = 0;
  view.byteOffset = size;
  chunks.push(data);
  size += data.length;
  const padding = (4 - size % 4) % 4;
  if (padding) { chunks.push(Buffer.alloc(padding)); size += padding; }
}
doc.buffers = [{ byteLength: size }];
for (const key of ['extensionsUsed', 'extensionsRequired']) {
  if (doc[key]) doc[key] = doc[key].filter(value => value !== 'EXT_meshopt_compression');
  if (doc[key]?.length === 0) delete doc[key];
}
let json = Buffer.from(JSON.stringify(doc));
if (json.length % 4) json = Buffer.concat([json, Buffer.alloc(4 - json.length % 4, 0x20)]);
const header = Buffer.alloc(20);
header.writeUInt32LE(0x46546c67, 0);
header.writeUInt32LE(2, 4);
header.writeUInt32LE(28 + json.length + size, 8);
header.writeUInt32LE(json.length, 12);
header.writeUInt32LE(0x4e4f534a, 16);
const binaryHeader = Buffer.alloc(8);
binaryHeader.writeUInt32LE(size, 0);
binaryHeader.writeUInt32LE(0x004e4942, 4);
fs.writeFileSync(output, Buffer.concat([header, json, binaryHeader, ...chunks]));
