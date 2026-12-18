"""Run an opt-in full main.tscn test from a fully prepared OROM checkout, without modifying it.
Usage: python full_run.py --game /path/to/orom-game --godot /path/to/4.6.3 --out /tmp/fresh-result
The original directory must include the game's pinned/generated input assets. No downloads.
"""
from argparse import ArgumentParser
from pathlib import Path
from tempfile import TemporaryDirectory
import json, os, shutil, subprocess, sys
p=ArgumentParser()
for k in ['game','godot','out']:p.add_argument('--'+k,required=True,type=Path)
a=p.parse_args();source=a.game.resolve();out=a.out.resolve();here=Path(__file__).resolve().parent
if out.exists() and any(out.iterdir()):raise SystemExit('Use an empty output directory')
out.mkdir(parents=True,exist_ok=True)
godot=str(a.godot.resolve())
required=['assets/characters/manifest.json','assets/characters/player.glb','assets/characters/player_arms.glb','assets/panj_housing/H18/house.tscn','game/main.tscn']
missing=[name for name in required if not (source/name).is_file()]
if missing:raise SystemExit('Missing production input(s): '+', '.join(missing))
with TemporaryDirectory(prefix='h18-full-main-') as tmp:
    root=Path(tmp)/'game';env=os.environ.copy()
    for v in ['XDG_CONFIG_HOME','XDG_DATA_HOME','XDG_CACHE_HOME']:
        d=Path(tmp)/v;d.mkdir();env[v]=str(d)
    shutil.copytree(source,root,ignore=shutil.ignore_patterns('.git','.godot','.asset-cache','*.import','__pycache__','*.uid'))
    test=root/'qa'/'panj_full';test.mkdir(exist_ok=True,parents=True)
    results=root/'results';results.mkdir(exist_ok=True)
    shutil.copyfile(here/'full_trial.gd',test/'h18_terrain.gd')
    subprocess.run([sys.executable,str(here/'copy_sampler.py'),str(root/'game/rural_world.gd')],cwd=root,check=True)
    shutil.move(str(root/'qa/sampler.gd'),str(test/'sampler.gd'))
    def step(log,*args):
        proc=subprocess.run(args,cwd=root,env=env,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,timeout=450)
        (out/(log+'.log')).write_text(proc.stdout)
        if proc.returncode or 'SCRIPT ERROR:' in proc.stdout or 'ERROR:' in proc.stdout:raise RuntimeError('Read '+str(out/(log+'.log')))
    step('full_import',godot,'--headless','--path',str(root),'--editor','--import','--quit')
    step('full_config',sys.executable,'tools/configure_imports.py')
    step('full_reimport',godot,'--headless','--path',str(root),'--editor','--import','--quit')
    step('full_bake',godot,'--headless','--path',str(root),'-s','res://tools/bake_settlements.gd')
    for site,option in [('initial','fitted'),('rotated','aligned')]:
        shutil.copyfile(here/'results'/(site+'_survey.json'),results/'survey.json')
        step('full_'+site+'_'+option,godot,'--headless','--path',str(root),'--fixed-fps','60','-s','res://qa/panj_full/h18_terrain.gd','--','--'+option)
        result=out/('full_'+site+'_'+option+'.json');shutil.copyfile(results/('stream_trial_'+option+'.json'),result)
        print(site,option,len(json.loads(result.read_text())['continuous_waypoints_passed']),'waypoints, running game/main.tscn')
