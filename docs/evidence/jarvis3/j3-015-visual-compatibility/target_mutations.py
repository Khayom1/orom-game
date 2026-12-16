"""Run isolated semantic and integrity controls on imported copies, never on producer inputs."""
from pathlib import Path
import shutil,json,hashlib,os,subprocess,time
here=Path(__file__).resolve().parent
run=here/(here/'latest.txt').read_text().strip()
scratch=here/f'controls-{time.time_ns()}'
scratch.mkdir()
engine=here/'Godot_v4.6.3-stable_linux.x86_64'
defs=[
 ('008','manifest.json',None,None,'decoded triangle count'),
 ('009','manifest.json',None,None,'decoded surface count'),
 ('010','manifest.json',None,None,'sha256'),
 ('011','manifest.json',None,None,'bounds'),
 ('012','puddle.tres','roughness = 0.24','roughness = 0.89','roughness/opacity'),
 ('013','ambient_fallback.tscn','ambient_light_source = 2','ambient_light_source = 3','ambient source'),
 ('013','fog.tscn','fog_enabled = true','fog_enabled = false','fog flag'),
 ('014','pivot_rigs.tscn','name="Leg2"','name="NotLeg2"','missing Sheep/Leg2')]
res=[]
for i,(id,file,old,new,want) in enumerate(defs):
 src=next(run.glob(f'j3-{id}*'))
 dst=scratch/str(i)
 shutil.copytree(src,dst,ignore=shutil.ignore_patterns('.cache','.local','.config','.home'))
 f=dst/file
 mf=dst/'manifest.json'; d=json.loads(mf.read_text()); item=next(v for k,v in d['files'].items() if k.endswith('.gltf'))
 if old is not None:
  assert old in f.read_text()
  f.write_text(f.read_text().replace(old,new))
  d['files'][file]['sha256']=hashlib.sha256(f.read_bytes()).hexdigest()
  d['files'][file]['bytes']=f.stat().st_size
 elif id=='008': item['triangles']+=1
 elif id=='009': item['materials']+=1
 elif id=='010': item['sha256']='0'*64
 elif id=='011': item['bounds'][0][0]-=.10
 mf.write_text(json.dumps(d,indent=2)+'\n')
 env=dict(os.environ,HOME=str(dst/'.home'), XDG_CACHE_HOME=str(dst/'.cache'),XDG_CONFIG_HOME=str(dst/'.config'),XDG_DATA_HOME=str(dst/'.local'))
 p=subprocess.run([str(engine),'--headless','--path',str(dst),'--script','res://target_check.gd'],env=env,capture_output=True,text=True,timeout=20)
 rec=[json.loads(l.replace('TARGET_RECEIPT ','')) for l in p.stdout.splitlines() if l.startswith('TARGET_RECEIPT ')]
 ok=(p.returncode==2 and len(rec)==1 and len(rec[0]['errors'])==1 and want in rec[0]['errors'][0] and not p.stderr.strip())
 res.append(dict(scope=src.name,mutated_file=file,expected=want,exit=p.returncode,observed=rec[0]['errors'] if rec else [],rejected_as_expected=ok))
 print(res[-1],flush=True)
 if not ok: print(p.stderr,p.stdout)
(here/'target_controls.json').write_text(json.dumps({'engine_sha256':hashlib.sha256(engine.read_bytes()).hexdigest(),'probe_sha256':hashlib.sha256((here/'target_check.gd').read_bytes()).hexdigest(),'controls':res},indent=2,sort_keys=True)+'\n')
if not all(r['rejected_as_expected'] for r in res): raise SystemExit(1)
