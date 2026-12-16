from pathlib import Path
import concurrent.futures, hashlib, json, os, re, shutil, subprocess, sys, time
here=Path(__file__).resolve().parent
engine=here/'Godot_v4.6.3-stable_linux.x86_64'
digest='f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3'
assert hashlib.sha256(engine.read_bytes()).hexdigest()==digest
run=here/f'check-{time.time_ns()}'
run.mkdir()
def test(src):
 dst=run/src.name
 dst.mkdir()
 for f in src.iterdir():
  if f.suffix in {'.tscn','.gltf','.tres','.json'}:
   shutil.copyfile(f,dst/f.name)
 (dst/'project.godot').write_text('[application]\nconfig/name="target-check"\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n[threading]\nworker_pool/max_threads=2\n')
 shutil.copyfile(here/'target_check.gd',dst/'target_check.gd')
 env=dict(os.environ, HOME=str(dst/'.home'), XDG_CACHE_HOME=str(dst/'.cache'), XDG_CONFIG_HOME=str(dst/'.config'), XDG_DATA_HOME=str(dst/'.local'))
 result={}
 for phase,flags in [('import',['--editor','--import']),('probe',['--script','res://target_check.gd'])]:
  proc=subprocess.run([str(engine),'--headless','--path',str(dst),*flags],cwd=dst,env=env,capture_output=True,text=True,timeout=100)
  log=proc.stdout+'\n'+proc.stderr
  (dst/f'{phase}.log').write_text(log)
  result[phase]=proc.returncode
  diag=[x for x in log.splitlines() if re.search('ERROR:|REJECTED|Parse Error|SCRIPT ERROR|WARNING:',x)]
  if diag:
   result[phase+'_diag']=diag[:20]
  for l in log.splitlines():
   if l.startswith('TARGET_RECEIPT '):
    result['receipt']=json.loads(l.split(' ',1)[1])
 result['payload_sha256']={p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in dst.iterdir() if p.suffix in {'.tscn','.gltf','.tres'}}
 result['ok']=result['import']==0 and result['probe']==0 and 'import_diag' not in result and 'probe_diag' not in result and 'receipt' in result
 print(src.name,json.dumps({k:v for k,v in result.items() if k!='payload_sha256'}),flush=True)
 return result
dirs=sorted((here.parent/'out').glob('j3-0*/assets/jarvis3/j3-0*'))
if sys.argv[1:]:
 dirs=[x for x in dirs if x.name[3:6] in sys.argv[1:]]
with concurrent.futures.ThreadPoolExecutor(max_workers=2) as e:results=list(e.map(test,dirs))
report={'engine_sha256':digest,'engine': '4.6.3.stable.official.7d41c59c4','archive_sha256':'d0bc2113065e481c9c2c2b2c37daa4e8be3fe9e27f0ab9ab0b6096e9a37907f3','archive_sha512':'a035258da32b77f966a5376f9fa29c30a6adde826a85ba918e1605bd1fc9823eba7d85f1dd5e748956bd2ba72827c0025ffa11bb82aec91128c407a2e723c99c','scope':'Isolated Godot 4.6.3 desktop headless import and load; not integrated gameplay, graphics, mobile, device or performance evidence','probe_sha256':hashlib.sha256((here/'target_check.gd').read_bytes()).hexdigest(),'packages':results}
(run/'receipt.json').write_text(json.dumps(report,indent=2)+'\n')
(here/'latest.txt').write_text(run.name+'\n')
print(run)
sys.exit(0 if len(dirs)>0 and all(r['ok'] for r in results) else 1)
