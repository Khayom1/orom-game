import os,json,pathlib,subprocess,hashlib,concurrent.futures
ROOT=pathlib.Path(os.environ['OROM_STREET_SOURCE_BUILD'])/'source'
COLL=['painted_wooden_bench','planter_pot_clay','plastic_crate_01','planter_box_01']
def get(url,p):
 p.parent.mkdir(parents=True,exist_ok=True)
 if not p.exists():
  subprocess.run(['curl','-fsSL','--retry','2','--max-time','50',url,'-o',str(p)],check=True)
def download(asset):
 d=ROOT/asset; get(f'https://api.polyhaven.com/files/{asset}',d/'files.json')
 get(f'https://api.polyhaven.com/info/{asset}',d/'info.json')
 x=json.loads((d/'files.json').read_text())['gltf']['1k']['gltf']
 doc=f"{asset}_1k.gltf"
 files={doc:x}|x['include']; receipt={}
 for name,rec in files.items():
  get(rec['url'],d/name); b=(d/name).read_bytes()
  assert len(b)==rec['size'] and hashlib.md5(b).hexdigest()==rec['md5'],name
  receipt[name]={'source':rec['url'],'sha256':hashlib.sha256(b).hexdigest(),'md5':rec['md5'],'bytes':len(b)}
 (d/'receipt.json').write_text(json.dumps(receipt,indent=2))
 print(asset,list(files),flush=True)
with concurrent.futures.ThreadPoolExecutor(max_workers=4) as ex: list(ex.map(download,COLL))
