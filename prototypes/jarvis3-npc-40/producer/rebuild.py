"""Repeat both fitted deliverables. Run prepare_assets first; no network here."""
from pathlib import Path
import json, os, subprocess, sys
from hashlib import sha256

root=Path(__file__).resolve().parent
os.chdir(root)
os.environ['OPENBLAS_NUM_THREADS']='1'
py=sys.executable
out=root/'out'
out.mkdir(exist_ok=True)
expected={
    0:'3fcfd1b7ac29e7b9fd581eccbfbf8cc7b40fa70dc0cafb652565e45f44e5744c',
    1:'ac99e18e4123b43430cfa0b804e693edfab390b2b403a44f0440061d3bf5c1cb',
}
for level,sha in expected.items():
    stem='F01M01_LOD'+str(level)
    raw=out/(stem+'_bind.glb')
    animated=out/(stem+'.glb')
    if raw.exists() or animated.exists():raise SystemExit('Use an empty output folder: '+str(out))
    subprocess.run([py,'-B','build.py','--output',str(raw),'--lod',str(level)],check=True)
    subprocess.run([py,'-B','../tools/motion.py',str(raw),str(animated)],check=True)
    result=sha256(animated.read_bytes()).hexdigest()
    if result!=sha:raise SystemExit(f'{stem}: expected {sha}; got {result}. Check locked assets and build tool versions.')
    subprocess.run(['node','validate.cjs',str(animated)],check=True)
    audit=json.loads(Path(str(animated)+'.audit.json').read_text())['issues']
    if audit['numErrors'] or audit['numWarnings']:raise SystemExit(str(audit))
    print(stem,animated.stat().st_size,'bytes verified',result)
