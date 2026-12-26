"""Lossless GLB to ordinary glTF + bounded external .bin buffers/images.
No runtime assembler. Standard Godot scene importer reads the resulting glTF.
Each bufferView is moved whole and verified byte-for-byte from the approved GLB.
"""
import json,struct,sys,hashlib,pathlib,copy
P=pathlib.Path
LIMIT=900000

def sha(b):return hashlib.sha256(b).hexdigest()
def parse(p):
 with p.open('rb') as f:
  magic,version,total=struct.unpack('<4sII',f.read(12));assert magic==b'glTF' and version==2 and total==p.stat().st_size
  n,k=struct.unpack('<I4s',f.read(8));assert k==b'JSON';g=json.loads(f.read(n));n,k=struct.unpack('<I4s',f.read(8));assert k==b'BIN\0';b=f.read(n);assert len(b)==n and not f.read(1)
 return g,b

def split(p):
 original,data=parse(p);g=copy.deepcopy(original);views=original['bufferViews'];orig_image_by_view={int(im['bufferView']):im for im in original.get('images',[])}
 mapping={};newviews=[];buffers=[];chunks=[];verified=[];images=[]
 def original_view(i):
  v=views[i];assert v['buffer']==0;off=v.get('byteOffset',0);return data[off:off+v['byteLength']]
 for i,v in enumerate(views):
  q=original_view(i)
  if i in orig_image_by_view:continue
  assert len(q)<=LIMIT,(i,len(q))
  if not chunks or len(chunks[-1])+((-len(chunks[-1]))%4)+len(q)>LIMIT:chunks.append(bytearray())
  c=chunks[-1];c.extend(b'\0'*((-len(c))%4));off=len(c);c.extend(q)
  entry=copy.deepcopy(v);entry['buffer']=len(chunks)-1;entry['byteOffset']=off;mapping[i]=len(newviews);newviews.append(entry);verified.append({'source_index':i,'gltf_index':mapping[i],'bytes':len(q),'sha256':sha(q)})
 for i,c in enumerate(chunks):
  fn=p.stem+'-buffer-%02d.bin'%i;buf=p.with_name(fn);buf.write_bytes(c);buffers.append({'uri':fn,'byteLength':len(c)})
 for a in g['accessors']:
  if 'bufferView' in a:a['bufferView']=mapping[a['bufferView']]
  if 'sparse' in a:
   for key in ('indices','values'):a['sparse'][key]['bufferView']=mapping[a['sparse'][key]['bufferView']]
 for im in g.get('images',[]):
  source_id=im.pop('bufferView');fn=p.stem+'_'+im['name'];dst=p.with_name(fn);q=original_view(source_id)
  # Preserve the actual embedded image bytes, not reencoded texture pixels.
  if dst.is_file():assert dst.read_bytes()==q,(dst.name,'Godot extraction altered bytes')
  else:dst.write_bytes(q)
  im['uri']=fn;images.append({'file':fn,'bytes':len(q),'sha256':sha(q)})
 g['bufferViews']=newviews;g['buffers']=buffers;out=p.with_suffix('.gltf');out.write_text(json.dumps(g,separators=(',',':'),ensure_ascii=True))
 # Independent readback from ordinary glTF and actual external binaries.
 verified_g=json.loads(out.read_text());
 for item in verified:
  v=verified_g['bufferViews'][item['gltf_index']];bb=(out.parent/verified_g['buffers'][v['buffer']]['uri']).read_bytes();off=v['byteOffset'];assert sha(bb[off:off+v['byteLength']])==item['sha256'] and bb[off:off+v['byteLength']]==original_view(item['source_index'])
 for old,new in zip(original['accessors'],verified_g['accessors']):
  check=copy.deepcopy(new)
  if 'bufferView' in check:check['bufferView']=old['bufferView']
  if 'sparse' in check:
   for k in ('indices','values'):check['sparse'][k]['bufferView']=old['sparse'][k]['bufferView']
  assert check==old
 for key in ('materials','nodes','meshes','textures','scenes','samplers','extensionsUsed'):
  assert original.get(key)==verified_g.get(key),key
 files=[{'file':out.name,'bytes':out.stat().st_size,'sha256':sha(out.read_bytes())}]+[{'file':b['uri'],'bytes':b['byteLength'],'sha256':sha((out.parent/b['uri']).read_bytes())} for b in buffers]+images
 return {'original_glb':p.name,'original_glb_sha256':sha(p.read_bytes()),'all_accessor_definitions_equal_after_index_remap':True,'all_native_node_mesh_material_and_light_texture_links_equal':True,'verified_buffer_views':verified,'verified_image_bytes':images,'files':files,'total_runtime_source_bytes':sum(r['bytes'] for r in files),'native_standard_gltf_no_hydration':True}
root=P(sys.argv[1]);q={tier:split(root/f'Porsche-GT3-RS-{tier}.glb') for tier in ['near','far']};(root/'Porsche-GT3-RS-gltf-equivalence.json').write_text(json.dumps(q,indent=2)+'\n');print('Bitwise native source equivalence',[(t,len(v['verified_buffer_views']),len(v['files']),v['total_runtime_source_bytes']) for t,v in q.items()])
