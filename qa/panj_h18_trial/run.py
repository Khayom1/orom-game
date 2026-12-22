"""Repeat both candidate surveys and the dry-run comparison in isolated temp copies.
No files or saves in the source checkout are touched.
Usage: python qa/panj_h18_trial/run.py --game /path/to/OROM --godot /path/to/Godot_4.6.3 --out /path/to/newdir
"""
from pathlib import Path
from argparse import ArgumentParser
from tempfile import TemporaryDirectory
import json, os, shutil, subprocess,sys
p=ArgumentParser()
p.add_argument('--game',type=Path, required=True)
p.add_argument('--godot',type=Path, required=True)
p.add_argument('--out',type=Path, required=True)
a=p.parse_args()
home=Path(__file__).resolve().parent
game=a.game.resolve()
out=a.out.resolve()
if out.exists() and any(out.iterdir()): raise SystemExit("Output must be absent or empty")
out.mkdir(exist_ok=True,parents=True)
with TemporaryDirectory(prefix='orom-panj-h18-') as temp:
    root=Path(temp); env=os.environ.copy()
    godot=str(a.godot.resolve())
    for key in ['XDG_CONFIG_HOME','XDG_DATA_HOME','XDG_CACHE_HOME']:
        path=root/('user-'+key);path.mkdir();env[key]=str(path)
    (root/'qa').mkdir();(root/'results').mkdir()
    for rel in ['game/rural_layout.gd','game/shore.gd','game/village_layout.gd','game/world_stream.gd','shaders/rural_terrain.gdshader','shaders/terrain_quality_projection.gdshaderinc','assets/panj_housing/H18/house.tscn','assets/panj_housing/H18/distance.gd','assets/panj_housing/H18/homestead.glb']:
        dest=root/rel;dest.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(game/rel,dest)
    for name in ['h18_terrain.gd','survey.gd','survey_rotated.gd']:shutil.copyfile(home/name,root/'qa'/name)
    subprocess.run([sys.executable,str(home/'copy_sampler.py'),str(game/'game/rural_world.gd')],cwd=root,check=True)
    (root/'project.godot').write_text('config_version=5\n[application]\nconfig/name="OROM H18 QA"\n[physics]\n3d/physics_engine="GodotPhysics3D"\n[rendering]\nrenderer/rendering_method="mobile"\n')
    def call(label,*args):
        proc=subprocess.run([godot,'--headless','--path',str(root),*args],cwd=root,env=env,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=240,text=True)
        (out/(label+'.log')).write_text(proc.stdout)
        if proc.returncode or 'SCRIPT ERROR:' in proc.stdout or 'ERROR:' in proc.stdout:
            raise RuntimeError('Read '+str(out/(label+'.log')))
    call('import','--editor','--import','--quit')
    for name,flags in [('initial',[]),('screened',['--','--screen']),('rotated',['--','--screen'])]:
        call(name+'_survey','-s','qa/survey_rotated.gd' if name=='rotated' else 'qa/survey.gd',*flags)
        shutil.copyfile(root/'results/survey.json',out/(name+'_survey.json'))
        for fit,extra in [('bare',[]),('fitted',['--','--fitted'])]+([('terrace',['--','--terrace']),('aligned',['--','--aligned'])] if name=='rotated' else []):
            call(name+'_'+fit,'--fixed-fps','60','-s','qa/h18_terrain.gd',*extra)
            path=root/'results'/(('stream_trial_'+fit+'.json') if extra else 'stream_trial.json')
            shutil.copyfile(path,out/(name+'_'+fit+'.json'))
            data=json.loads(path.read_text())
            print(name,fit,len(data['continuous_waypoints_passed']),data.get('blocked_at','all reached'),'road-to-bed waypoints; site adopted:',data['site_adopted'])
