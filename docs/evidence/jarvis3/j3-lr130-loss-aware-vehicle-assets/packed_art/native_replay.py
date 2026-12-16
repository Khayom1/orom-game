#!/usr/bin/env python3
"""Cold authoritative GLB parity plus unchanged wheel-well geometry replay."""
import argparse
from pathlib import Path
import os
import shutil
import subprocess
import sys
from repack import (ART_SHA, BASE_COMMIT, BASE_TREE, MOUNT_SHA, MODELS, ROLES, bounded,
                    canonical, h, need, parse, repack)

HERE=Path(__file__).resolve().parent
ENGINE_SHA="f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
GITPATH="prototypes/jarvis3/j3-lr127-rural-fleet/"
VISUAL_SHA="3b22874b24712a6cd5fd0d199665896d672de9242db12ceec1b899a22384320d"
CHASSIS_SHA="f20fa35b986d1af21b9a2465f464e3fda7986d35f90895985d7f319746075bcf"
CATALOG_SHA="fad2e30c558a4c5ba9c8f93bba2b97f21b463feeb156c097504b8db7db79644b"
ARCH_PROBE_SHA="872e75b9e78b829b9b0c77fbf7ce811f702ce7b79d22813e0bf218683cd82484"
PROJ=('config_version=5\n[application]\nconfig/name="LR130 Independent GLB Parity"\n'
      '[physics]\n3d/physics_engine="Jolt Physics"\n[rendering]\n'
      'renderer/rendering_method="gl_compatibility"\n')

def receipt(text,prefix):
 lines=[x[len(prefix):] for x in text.splitlines() if x.startswith(prefix)]
 need(len(lines)==1,"missing or duplicate "+prefix)
 item=parse(lines[0].encode())
 need(not item["failures"],"unexpected native failures")
 return item

def generated(a):
 return {str(p.relative_to(a)):h(p.read_bytes()) for p in a.glob("*/*") if p.is_file()} | {"manifest.json":h((a/"manifest.json").read_bytes())}

def gitread(repo,*args):
 return subprocess.check_output(["git","--git-dir",str(repo),*args],timeout=15)

def run(args):
 src,engine,work,repo=args.source.resolve(),args.engine.resolve(),args.work.absolute(),args.repo.resolve()
 need(work.parent.is_dir() and not work.exists() and not work.is_symlink() and
      not work.parent.resolve().is_relative_to(src),"new isolated scratch dir")
 need(engine.is_file() and h(engine.read_bytes())==ENGINE_SHA,"exact official desktop Godot 4.6.3")
 need(gitread(repo,"rev-parse",BASE_COMMIT+"^{tree}").decode().strip()==BASE_TREE,"exact predecessor tree")
 need(h(gitread(repo,"show",BASE_COMMIT+":"+GITPATH+"integration_public/public-runtime-manifest.json"))==MOUNT_SHA,
      "released mount blob does not match staged input")
 need(h(gitread(repo,"show",BASE_COMMIT+":"+GITPATH+"lanes/art_revision/vehicle-art-manifest.json"))==ART_SHA,
      "released geometry lock blob")
 oldprobe=gitread(repo,"show",BASE_COMMIT+":"+GITPATH+"lanes/art_revision/arch_probe.gd")
 need(h(oldprobe)==ARCH_PROBE_SHA,"frozen arch test pin")
 work.mkdir()
 home=work/"home";home.mkdir()
 env={**os.environ,"HOME":str(home),"GODOT_SILENCE_ROOT_WARNING":"1","PYTHONDONTWRITEBYTECODE":"1"}
 for k,name in (("XDG_CACHE_HOME","cache"),("XDG_CONFIG_HOME","config"),("XDG_DATA_HOME","data"),("XDG_RUNTIME_DIR","run"),("TMPDIR","tmp")):
  d=home/name;d.mkdir(mode=0o700);env[k]=str(d)
 packed=work/"pack_a"; other=work/"pack_b"
 a=repack(src,packed)
 subprocess.run([sys.executable,"-O","-B",str(HERE/"repack.py"),"--source",str(src),"--output",str(other)],
                env=env,cwd=work,timeout=30,check=True,capture_output=True)
 need(generated(packed/"generated")==generated(other/"generated") and
      (packed/"art-pack-receipt.json").read_bytes()==(other/"art-pack-receipt.json").read_bytes(),"packed normal/-O bytes differ")
 need(len(generated(other/"generated"))==41,"exact 40 GLBs plus manifest")
 graph=work/"graph";graph.mkdir()
 (graph/"project.godot").write_text(PROJ)
 (graph/"released/generated").mkdir(parents=True)
 for model in MODELS:
  (graph/"released/generated"/model).mkdir()
  for role in ROLES:
   n=f"generated/{model}/{role}.gltf"
   q=bounded(src,n,a["assets"][model+"/"+role]["source_sha256"])
   (graph/"released"/n).write_bytes(q)
 (graph/"released/generated/manifest.json").write_bytes(bounded(src,"generated/manifest.json",ART_SHA))
 shutil.copytree(packed/"generated",graph/"packed/generated")
 shutil.copyfile(HERE/"native_graph.gd",graph/"native_graph.gd")
 arch=work/"arch";arch.mkdir()
 (arch/"project.godot").write_text(PROJ)
 shutil.copytree(packed/"generated",arch/"generated")
 (arch/"arch_probe.gd").write_bytes(oldprobe)
 for rel,pin in [("stage/stage_visual.gd",VISUAL_SHA),("chassis/road_chassis_3d.gd",CHASSIS_SHA),
                 ("chassis/chassis_catalog.gd",CATALOG_SHA)]:
  raw=bounded(src,"runtime/"+rel,pin)
  if rel.startswith("stage/"):
   need(raw.count(b' + role + ".gltf"')==1,"expected exactly one release resolver suffix")
   # A test-only resolver adaptation for the same exact approved sweep.
   # No stage integration, physics or production file is modified.
   raw=raw.replace(b' + role + ".gltf"',b' + role + ".glb"')
  f=arch/"runtime"/rel;f.parent.mkdir(parents=True,exist_ok=True);f.write_bytes(raw)
 def native(proj,tag,*flags):
  r=subprocess.run([str(engine),"--headless","--path",str(proj),*flags],cwd=work,env=env,timeout=100,
                   capture_output=True,text=True)
  txt=r.stdout+r.stderr
  (work/(tag+".log")).write_text(txt)
  need(r.returncode==0 and not any(s in txt for s in ("SCRIPT ERROR","ERROR:","Parse Error")),tag+" native failure (scratch log)")
  return txt
 native(graph,"graph-cold-import","--editor","--import")
 native_graph=receipt(native(graph,"graph-native-compare","--script","res://native_graph.gd"),"LR130_IMPORT ")
 need(len(native_graph["roles"])==40,"must import and compare every approved role")
 cache={}
 for suffix in ("gltf","glb"):
  fs=list((graph/".godot/imported").glob(f"*.{suffix}-*.scn"))
  need(len(fs)==40,"forty serialized cold Godot scene outputs")
  cache[suffix]={"count":len(fs),"serialized_scene_file_bytes":sum(i.stat().st_size for i in fs)}
 native(arch,"arch-cold-import","--editor","--import")
 native_arch=receipt(native(arch,"arch-native-compare","--script","res://arch_probe.gd"),"ARCH_RESULT ")
 check=sum(lod["tested_wheel_poses"] for e in native_arch["models"].values() for lod in e["lods"].values())
 need(check==2880,"expected unmodified released wheel-well suite")
 report={"schema":"orom.lr130.glb-native-author-receipt/1","engine_executable_sha256":ENGINE_SHA,
         "packed_art_lock_sha256":a["packed_art_manifest_sha256"],"source_commit":BASE_COMMIT,"source_tree":BASE_TREE,
         "native_graph_probe_sha256":h((HERE/"native_graph.gd").read_bytes()),"released_sweep_probe_sha256":ARCH_PROBE_SHA,
         "bit_identical_pack_normal_and_optimized":True,"native_graph":native_graph,"native_full_envelope":native_arch,
         "tested_wheel_poses":check,"serialized_godot_import_cache":cache,
         "cache_note":"Measured on disk after cold import, not loaded scene memory, VRAM, FPS/device or latency.",
         "scope":"Public static geometry and exact known near/far rotor transforms only. No textured, rigged, morph, renderer or whole gameplay claim, no runtime changes.",
 }
 out=canonical(report,newline=True,pretty=True)
 (work/"native-author-receipt.json").write_bytes(out)
 print("LR130 native author",native_graph["checks"],"graph checks;",check,"poses;",cache,h(out))

if __name__=="__main__":
 p=argparse.ArgumentParser(description=__doc__)
 for name in ("source","engine","work","repo"):
  p.add_argument("--"+name,type=Path,required=True)
 try: run(p.parse_args())
 except (OSError,ValueError,TypeError,KeyError,subprocess.SubprocessError) as e:
  print("HOLD: "+str(e),file=sys.stderr);raise SystemExit(2) from e
