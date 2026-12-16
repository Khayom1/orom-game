"""Hydrate exact original J3 deposits into a disposable separate Godot 4.6.3 project."""
from __future__ import annotations
import argparse, hashlib, json, os
from pathlib import Path
import re, shutil, subprocess, tempfile

SCOPE="j3-123-rural-environment"
EVIDENCE=Path(__file__).resolve().parent
ROOT=EVIDENCE.parents[3]
PROJECT=ROOT/"prototypes"/"jarvis3"/SCOPE
TESTS=ROOT/"tests"/"jarvis3"/SCOPE
ENGINE_SHA256="f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
ENGINE_VERSION="4.6.3.stable.official.7d41c59c4"
PACKAGES={
 "house":("96363f5bb3a42b1a391ff7ba8963b80f9cf0a1c9","7df24c44b069acd1702f003ba0cca97d6eaa40da",1),
 "farm":("49467c88521b615ac4962aab99617cf44980a193","9917793bc2b46ef81222cec746964b3ee0ad220a",5),
 "rocks":("d1853e2b58ac9f336a852b2a7d45ee6627e4f6d6","235bdbec21f782b576b389c2664e620745b95b50",6),
}
STOCK="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
FILES=("terrain.gd","hamlet.gd","project.godot","hamlet.tscn")


def need(ok, message):
    if not ok: raise ValueError(message)


def sha(raw): return hashlib.sha256(raw).hexdigest()


def hydrate(repo,path):
    env={**os.environ,"GIT_NO_LAZY_FETCH":"1","GIT_TERMINAL_PROMPT":"0",
         "GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":os.devnull}
    def git(*args):
        return subprocess.check_output(["git",f"--git-dir={repo.resolve()}",*args],
                                       env=env,timeout=12)
    manifest=json.loads((EVIDENCE/"dependencies.json").read_bytes())
    need(manifest["baseline"]==STOCK and manifest["original_work_only"] is True,"manifest stock/license")
    need(set(manifest["packages"])==set(PACKAGES),"alias inventory")
    all_assets=[]
    for alias,(commit,tree,size) in PACKAGES.items():
        package=manifest["packages"][alias]
        need(package["commit"]==commit and package["tree"]==tree and len(package["mounts"])==size,
             f"package pin mismatch {alias}")
        need(git("show","-s","--format=%P %T",commit).decode().strip()==f"{STOCK} {tree}",f"package tree {alias}")
        producer=package["producer"]
        prefix=f"assets/jarvis3/{producer}/"
        def read(spec):
            f=spec["source"]
            need(f.startswith(prefix) or f==f"docs/evidence/jarvis3/{producer}/README.md","out-of-lane dependency")
            raw=git("show",commit+":"+f)
            oid=hashlib.sha1(b"blob "+str(len(raw)).encode()+b"\x00"+raw).hexdigest()
            need(spec["blob"]==oid and spec["sha256"]==sha(raw) and spec["bytes"]==len(raw),f"raw dependency mismatch: {f}")
            return raw
        license_evidence=read(package["provenance"])
        need(b"Original" in license_evidence and b"no external" in license_evidence,"unproven external assets")
        source=json.loads(read(package["manifest"]))
        need(source["scope"]==producer and source["license"]=="Original project contribution; no third-party payload","wrong producer/license")
        for record in package["mounts"]:
            f=Path(record["source"]).name
            target=record["target"]
            need(re.fullmatch(r"[a-z0-9_]+\.gltf",f) is not None and target==f"dependencies/{alias}/{f}" and
                 target not in all_assets, f"unexpected target {target}")
            raw=read(record)
            need(source["files"][f]["sha256"]==sha(raw),"producer manifest mismatch")
            doc=json.loads(raw)
            need(all(buffer["uri"].startswith("data:application/octet-stream;base64,") for buffer in doc["buffers"])
                 and not doc.get("images"),"embedded geometry only")
            (path/target).parent.mkdir(parents=True,exist_ok=True)
            (path/target).write_bytes(raw)
            all_assets.append(target)
    for name in FILES:
        shutil.copyfile(PROJECT/name,path/name)
    shutil.copyfile(TESTS/"fixture_test.gd",path/"fixture_test.gd")
    return all_assets


def run(engine,repo,render_path=None,project_path=None):
    need(sha(engine.read_bytes())==ENGINE_SHA256,"requires verified Godot 4.6.3 Linux binary")
    engine=engine.resolve()
    for dest in (project_path,render_path):
        need(dest is None or not dest.exists(),"staging destination must be new; nothing is overwritten")
    need(project_path is None or render_path is None or project_path.resolve()!=render_path.resolve(),"separate staging destinations")
    with tempfile.TemporaryDirectory(prefix="j3-rural-fixture-") as tmp:
        home=Path(tmp)
        fixture=home/"project"
        fixture.mkdir()
        env={**os.environ,"XDG_CONFIG_HOME":str(home/"config"),"XDG_CACHE_HOME":str(home/"cache"),
             "XDG_DATA_HOME":str(home/"data"),"GODOT_SILENCE_ROOT_WARNING":"1"}
        for sub in ("config","cache","data"): (home/sub).mkdir()
        mounted=hydrate(repo,fixture)
        bin_ver=subprocess.check_output([str(engine),"--version"],env=env,timeout=12,text=True).strip()
        need(bin_ver==ENGINE_VERSION,"wrong engine version")
        def go(*args):
            out=subprocess.run([str(engine),"--headless","--path",str(fixture),*args],env=env,
                               stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,timeout=45)
            need(out.returncode==0 and not re.search(r"(?:SCRIPT ERROR|^ERROR:|Parse Error)",out.stdout,re.M),out.stdout[-16000:])
            return out.stdout
        go("--editor","--import")
        args=["--script","res://fixture_test.gd"]
        if render_path is not None:
            args+=["--",str(fixture/"blender_input.json")]
        test=go(*args)
        rows=[json.loads(x[14:]) for x in test.splitlines() if x.startswith("HAMLET_RESULT ")]
        need(len(rows)==1 and rows[0]["failures"]==[],"missing successful native evidence")
        if render_path is not None:
            need(not render_path.exists(),"render staging target must be new")
            render_path.mkdir()
            shutil.copytree(fixture/"dependencies",render_path/"dependencies",ignore=shutil.ignore_patterns("*.import"))
            shutil.copyfile(fixture/"blender_input.json",render_path/"fixture.json")
        if project_path is not None:
            # Reopen only as an independent project. Do not copy editor caches.
            project_path.mkdir()
            shutil.copytree(fixture/"dependencies",project_path/"dependencies",ignore=shutil.ignore_patterns("*.import"))
            for source in FILES:
                shutil.copyfile(fixture/source,project_path/source)
        return dict(scope=SCOPE,evidence="Godot 4.6.3 isolated headless desktop resource/physics probes",
                    dependency_files=len(mounted),dependency_manifest_sha256=sha((EVIDENCE/"dependencies.json").read_bytes()),
                    binary_sha256=ENGINE_SHA256,engine=bin_ver,source_hashes={name:sha((PROJECT/name).read_bytes()) for name in FILES},
                    test_sha256=sha((TESTS/"fixture_test.gd").read_bytes()),native=rows[0],
                    stock_placement=False,stock_runtime=False,a35_result=False)


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--producer-git",type=Path,required=True)
    p.add_argument("--engine",type=Path,required=True)
    p.add_argument("--render-staging",type=Path)
    p.add_argument("--project-staging",type=Path)
    opts=p.parse_args()
    print(json.dumps(run(opts.engine,opts.producer_git,opts.render_staging,opts.project_staging),indent=2,sort_keys=True))
