"""Independent isolated Godot J3-013 regression controls. No stock-world access."""
from pathlib import Path
import hashlib, json, os, shutil, subprocess, tempfile

def run(engine: str, assets: Path, base: Path):
    control=base/'project'
    control.mkdir()
    expected_files = {'ambient_fallback.tscn', 'day.tscn','night.tscn','fog.tscn','reference_stage.gltf','manifest.json'}
    for filename in expected_files:
        src = assets/filename
        if not src.is_file() or src.is_symlink():
            raise ValueError('Expected standalone source file: '+filename)
        shutil.copyfile(src,control/filename)
    shutil.copyfile(Path(__file__).with_name('verify.gd'),control/'verify.gd')
    (control/'project.godot').write_text('config_version=5\n[application]\nconfig/name="LightingSemanticAudit"\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
    for cmd in (['--editor','--import'],['--script','verify.gd']):
        proc=subprocess.run([engine,'--headless','--path',str(control),*cmd],text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=60)
        if proc.returncode or 'ERROR:' in proc.stdout or ('verify.gd' in cmd and 'J3_013_SCENE_AUDIT failures=0 ' not in proc.stdout):
            raise RuntimeError(('positive check',cmd,proc.stdout))
        if 'verify.gd' in cmd:
            print(proc.stdout.strip())
    cases = [
        ('day', 'ambient_light_source = 2', 'ambient_light_source = 3', 'ambient source must be Color, not Sky'),
        ('fog', 'fog_enabled = true', 'fog_enabled = false', 'fog selection'),
        ('night', 'shadow_enabled = false', 'shadow_enabled = true', 'directional light'),
        ('ambient_fallback', 'light_energy = 0.0', 'light_energy = 1.0', 'directional light'),
        ('day', 'rotation_degrees = Vector3(-20, 31, 0)', 'rotation_degrees = Vector3(-20, 210, 0)', 'center outside view'),
    ]
    for i, (scene, old, new, expected) in enumerate(cases):
        with tempfile.TemporaryDirectory(dir=base,prefix='control_') as tmp:
            target = Path(tmp)
            shutil.copytree(control,target,dirs_exist_ok=True)
            path = target/f'{scene}.tscn'
            text = path.read_text()
            if text.count(old)!=1:
                raise RuntimeError(('source text',old))
            path.write_text(text.replace(old,new))
            # The mutation is repinned so exact source digests alone cannot reject it.
            info = json.loads((target/'manifest.json').read_text())
            info['files'][path.name]['sha256']=hashlib.sha256(path.read_bytes()).hexdigest()
            (target/'manifest.json').write_text(json.dumps(info))
            p=subprocess.run([engine,'--headless','--path',str(target),'--script','verify.gd'],text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=15)
            if p.returncode!=1 or expected not in p.stdout or 'ERROR: hash ' in p.stdout:
                raise RuntimeError(('control',i,p.returncode,expected,p.stdout))
            print(f"REJECT {i+1} {scene}: {expected}")
    print('J3_013_REPINNED_NEGATIVE_CONTROLS_OK',len(cases))
if __name__ == '__main__':
    import argparse
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('assets',type=Path,help='J3-013 payload containing manifest.json, TSCN and glTF files')
    parser.add_argument('--godot',default=os.environ.get('GODOT','godot'))
    args=parser.parse_args()
    with tempfile.TemporaryDirectory(prefix='j3_013_proof_') as temp:
        run(args.godot,args.assets,Path(temp))
