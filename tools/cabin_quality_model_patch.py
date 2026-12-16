#!/usr/bin/env python3
"""Remove only obsolete printed-disc/tick indices from pinned original GLBs.

No Blender re-export: every existing binary byte (positions, normals, UVs and
even unused old indices) remains unchanged. Two new index arrays per model
exclude only the480SUV /432pickup legacy-dial triangles. The compact proof keeps
the originalJSON and originalBIN prefix length, allowing byte-exact sourceGLB
reconstruction and validation without shipping another3MB of model geometry.
"""
from pathlib import Path
import argparse
import base64
import copy
import hashlib
import json
import math
import struct

ROOT=Path(__file__).resolve().parents[1]
PROOF=ROOT/'assets/vehicles/instruments/model_patch.json'
MODELS={
 'assets/vehicles/sarband_4x4.glb':('aded79603ca2a40901d9441605398f7d27fb074565933463057939bf2b63edea',{'Graphite trim':216,'Clear lamp reflector':264}),
 'assets/rural_vehicle/rural_pickup.glb':('5f7f81a987ae44ee329faecfc7d664673cf58e129c4c1d1b89094bbb75ab0fae',{'Work graphite':168,'Clear lamp reflector':264}),
}

def sha(data):return hashlib.sha256(data).hexdigest()

def unpack(raw):
 magic,version,total=struct.unpack_from('<4sII',raw)
 if (magic,version,total)!=(b'glTF',2,len(raw)):raise ValueError('Unexpected GLB envelope')
 size,kind=struct.unpack_from('<I4s',raw,12)
 if kind!=b'JSON':raise ValueError('MissingGLB JSON')
 json_bytes=raw[20:20+size]
 binsize,kind=struct.unpack_from('<I4s',raw,20+size)
 if kind!=b'BIN\0' or 28+size+binsize!=len(raw):raise ValueError('Unexpected extraGLB chunks')
 return json.loads(json_bytes),raw[28+size:],json_bytes

def pack(json_bytes,blob):
 json_bytes+=b' '*((-len(json_bytes))%4)
 blob+=b'\0'*((-len(blob))%4)
 return struct.pack('<4sII',b'glTF',2,28+len(json_bytes)+len(blob))+struct.pack('<I4s',len(json_bytes),b'JSON')+json_bytes+struct.pack('<I4s',len(blob),b'BIN\0')+blob

def values(doc,blob,index):
 a=doc['accessors'][index];view=doc['bufferViews'][a['bufferView']]
 if a.get('sparse') or view.get('buffer',0)!=0:raise ValueError('Unexpected sparse/external accessor')
 width={'SCALAR':1,'VEC3':3}[a['type']];fmt={5126:'f',5123:'H',5125:'I'}[a['componentType']]
 stride=view.get('byteStride',struct.calcsize(fmt)*width);offset=view.get('byteOffset',0)+a.get('byteOffset',0)
 return [struct.unpack_from('<'+fmt*width,blob,offset+i*stride) for i in range(a['count'])]

def old_dial_point(v):
 return -.471<=v[2]<=-.450 and any(math.hypot(v[0]-cx,v[1]-.62)<=.0601 for cx in [-.59,-.39])

def triangles(doc):
 return sum(doc['accessors'][p['indices']]['count']//3 for m in doc['meshes'] for p in m['primitives'])

def patch(original,path):
 expected,expected_counts=MODELS[path]
 if sha(original)!=expected:raise ValueError('Refuse unpinned original model: '+path)
 doc,blob,original_json=unpack(original);source=copy.deepcopy(doc);old_blob=blob;changes=[]
 cabin=next(n for n in doc['nodes'] if n.get('name')=='Cabin')
 if set(cabin)!={'name','mesh'}:raise ValueError('ExpectedidentityCabin node')
 for primitive_index,p in enumerate(doc['meshes'][cabin['mesh']]['primitives']):
  material=doc['materials'][p['material']]['name']
  if material not in expected_counts:continue
  xyz=values(doc,blob,p['attributes']['POSITION']);old_accessor=p['indices'];indices=[v[0] for v in values(doc,blob,old_accessor)]
  kept=[];removed=[]
  for i in range(0,len(indices),3):
   tri=indices[i:i+3]
   (removed if all(old_dial_point(xyz[v]) for v in tri) else kept).extend(tri)
  count=len(removed)//3
  if count!=expected_counts[material]:raise ValueError('Unexpectedlegacytriangle extent/count: '+material+' '+str(count))
  accessor=copy.deepcopy(doc['accessors'][old_accessor]);fmt={5123:'H',5125:'I'}[accessor['componentType']]
  chunk=struct.pack('<'+fmt*len(kept),*kept);blob+=b'\0'*((-len(blob))%4)
  view={'buffer':0,'byteOffset':len(blob),'byteLength':len(chunk),'target':34963};blob+=chunk
  doc['bufferViews'].append(view);accessor.update({'bufferView':len(doc['bufferViews'])-1,'count':len(kept),'byteOffset':0})
  if 'min' in accessor:accessor['min']=[min(kept)]
  if 'max' in accessor:accessor['max']=[max(kept)]
  doc['accessors'].append(accessor);p['indices']=len(doc['accessors'])-1
  changes.append({'primitive':primitive_index,'material':material,'old_accessor':old_accessor,'new_accessor':p['indices'],'removed_triangles':count,'kept_index_sha256':sha(chunk),'old_index_sha256':sha(struct.pack('<'+fmt*len(indices),*indices))})
 if len(changes)!=2:raise ValueError('Expected exactlytwo changedCabin index arrays')
 doc['buffers'][0]['byteLength']=len(blob)
 candidate=pack(json.dumps(doc,separators=(',',':'),ensure_ascii=False).encode(),blob)
 # Revert only permitted metadata changes and compare the complete original
 # document, not just coordinates near the cluster.
 reconstructed=copy.deepcopy(doc)
 for c in changes:reconstructed['meshes'][cabin['mesh']]['primitives'][c['primitive']]['indices']=c['old_accessor']
 reconstructed['accessors']=reconstructed['accessors'][:len(source['accessors'])]
 reconstructed['bufferViews']=reconstructed['bufferViews'][:len(source['bufferViews'])]
 reconstructed['buffers']=source['buffers']
 if reconstructed!=source or not blob.startswith(old_blob):raise ValueError('Change escaped strict index-only scope')
 record={'path':path,'original_sha256':expected,'candidate_sha256':sha(candidate),'original_bytes':len(original),'candidate_bytes':len(candidate),'original_triangles':triangles(source),'candidate_triangles':triangles(doc),'removed_triangles':sum(c['removed_triangles'] for c in changes),'changed_cabin_primitives':changes,'all_original_binary_bytes_preserved':True,'original_binary_prefix_bytes':len(old_blob),'original_binary_sha256':sha(old_blob),'all_original_attribute_accessor_and_material_node_data_unchanged':True,'original_json_base64':base64.b64encode(original_json).decode()}
 return candidate,record

def validate(record,candidate=None):
 if candidate is None:candidate=(ROOT/record['path']).read_bytes()
 # A later steering-only successor must first reconstruct this exact prior
 # asset. The original dial-removal proof and its verifier below stay intact.
 if sha(candidate)!=record['candidate_sha256']:
  import importlib.util
  spec=importlib.util.spec_from_file_location('orom_verified_rim_successor',ROOT/'tools/steering_quality_rim_patch.py')
  rim=importlib.util.module_from_spec(spec);spec.loader.exec_module(rim)
  successor=json.loads((ROOT/'assets/vehicles/instruments/rim_patch.json').read_text())
  if successor!=rim.proof_for(successor['models']) or [row['path'] for row in successor['models']]!=list(rim.MODELS):raise ValueError('Invalid steering successor proof inventory')
  rows=[row for row in successor['models'] if row['path']==record['path']]
  if len(rows)!=1:raise ValueError('Missing exact steering successor')
  candidate=rim.restore_prior(rows[0],candidate)
  if sha(candidate)!=record['candidate_sha256']:raise ValueError('Steering successor does not restore the exact instrument phase')
 _,blob,_=unpack(candidate)
 original=pack(base64.b64decode(record['original_json_base64'],validate=True),blob[:record['original_binary_prefix_bytes']])
 expected,proof=patch(original,record['path'])
 if candidate!=expected or proof!=record:raise ValueError('Original reconstruction or boundedcandidate differs')
 return record['removed_triangles']

def main():
 parser=argparse.ArgumentParser(description=__doc__)
 parser.add_argument('--apply',action='store_true');parser.add_argument('--original-backup',type=Path)
 args=parser.parse_args()
 if args.apply:
  if args.original_backup is None:raise ValueError('Preserve originals outsideworktree before applying')
  if args.original_backup.resolve().is_relative_to(ROOT):raise ValueError('Original backup must be outside the worktree')
  # Validate both originals and all existing backups before mutating either
  # model, so an unexpected second asset cannot leave a partial two-car patch.
  prepared=[]
  for path in MODELS:
   original=(ROOT/path).read_bytes();candidate,record=patch(original,path)
   backup=args.original_backup/path
   if backup.exists() and backup.read_bytes()!=original:raise ValueError('Conflicting original backup')
   prepared.append((path,original,candidate,record))
  records=[]
  for path,original,candidate,record in prepared:
   file=ROOT/path
   backup=args.original_backup/path;backup.parent.mkdir(parents=True,exist_ok=True)
   if not backup.exists():backup.write_bytes(original)
   file.write_bytes(candidate)
   manifest_path=file.with_name('manifest.json');manifest=json.loads(manifest_path.read_text())
   manifest.update({'bytes':len(candidate),'sha256':sha(candidate),'triangles':record['candidate_triangles'],'instrument_refinement':'Obsolete dial-disc/tick indices removed; runtime calibrated instruments behind steering hardware. Original vertex/material/hinge data unchanged; exactproof assets/vehicles/instruments/model_patch.json.'})
   manifest_path.write_text(json.dumps(manifest,indent=2,ensure_ascii=False)+'\n')
   records.append(record)
  PROOF.write_text(json.dumps({'base_commit':'1cefb799ad4b6519b02ead0aded31d546c5cdf31','method':'StrictoriginalBIN-preservinglegacydialindexfilter','models':records},indent=2)+'\n')
 proof=json.loads(PROOF.read_text())
 for record in proof['models']:validate(record)
 print('OROM_CABIN_MODEL_PATCH_OK',json.dumps([{k:r[k] for k in ['path','original_triangles','candidate_triangles','removed_triangles','candidate_sha256']} for r in proof['models']]))

if __name__=='__main__':main()
