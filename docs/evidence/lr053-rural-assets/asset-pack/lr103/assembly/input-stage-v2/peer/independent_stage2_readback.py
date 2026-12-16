#!/usr/bin/env python3
"""Independently compare all physical LR-103 Stage 2 bytes to sealed source reconstruction."""
import argparse
import hashlib
import json
from pathlib import Path
import stat
import sys

SEAM_DRIVER = "1bc522a9421edb3344678c4e5cafb115a7292a416e7a81ef00b3055a4eb2b744"
MANIFEST = "26f98e96bda734ca8ae62212b99eec498ebada07333c7b1c4393cc4d4788b2e1"
RECEIPT = "9f5a4b0241a175b6e019080f9ddb7769946172008f89ca2b6117b43db8d9a31b"
HOLD_FIELDS=("native","native_engine_opened","runtime_integration","startup_receiver_included",
             "managed_writer_admitted","APK_CI_PR","default_main_changed")


def check(ok,message):
    if not ok:
        raise ValueError(message)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for name in ("peer-driver","stock-git","foundation","primary","guards","arbiter","stage"):
        p.add_argument("--"+name,type=Path,required=True)
    o=p.parse_args()
    check(o.peer_driver.absolute().resolve()==o.peer_driver.absolute() and o.peer_driver.is_file(),"unsafe source driver path")
    data=o.peer_driver.read_bytes()
    check(hashlib.sha256(data).hexdigest()==SEAM_DRIVER,"wrong exact independent seam verifier")
    code={"__name__":"peer_driver","__file__":str(o.peer_driver)}
    exec(compile(data,str(o.peer_driver),"exec"),code,code)
    stock=code["public_stock"](o.stock_git)
    foundation,_=code["stock_and_foundation"](stock,o.foundation,o.primary,o.guards)
    expected,seam=code["exact_seam"](stock,foundation,o.arbiter)

    root=o.stage
    check(set(x.name for x in root.iterdir())=={"project","source-manifest.json","assembly-receipt.json"},"surprise physical stage paths")
    manifest=json.loads(code["source_file"](root,"source-manifest.json",MANIFEST))
    receipt=json.loads(code["source_file"](root,"assembly-receipt.json",RECEIPT))
    project=root/"project"
    check(not project.is_symlink() and project.is_dir(),"unsafe physical tree root")
    files={}
    dirs=set()
    for node in project.rglob("*"):
        name=node.relative_to(project).as_posix()
        s=node.lstat()
        if stat.S_ISDIR(s.st_mode):
            dirs.add(name)
            continue
        check(stat.S_ISREG(s.st_mode) and s.st_nlink==1 and stat.S_IMODE(s.st_mode) in (0o644,0o755),
              "unexpected physical file type/mode "+name)
        mode="100755" if s.st_mode&stat.S_IXUSR else "100644"
        raw=code["source_file"](project,name)
        files[name]=(mode,raw)
    check(files==expected and set(files)==set(manifest["files"]),"physical paths or bytes differ")
    check(dirs=={str(d) for f in files for d in Path(f).parents if str(d)!="."},"unexpected physical directory")
    derived={p:{"mode":mode,"git_blob":code["objid"]("blob",raw),"bytes":len(raw),"sha256":code["digest"](raw)}
             for p,(mode,raw) in files.items()}
    tree=code["git_tree"](files)
    check(derived==manifest["files"] and tree==manifest["tree"]==receipt["candidate_tree"]==seam["in_memory_tree"],
          "physical Git tree or leaf manifest differs")
    check(all(receipt.get(n) is False for n in HOLD_FIELDS) and receipt.get("source_only") is True
          and all(receipt.get(n) is True for n in ("checkpoint_writer_held","living_world_sidecar_writer_held",
                                                   "village_resident_sidecar_writer_held")),
          "receipt claims beyond source-only held scope")
    check(sorted(set(files)-set(foundation))==["game/lr102_startup_input_gate.gd"]
          and sorted(x for x in foundation if foundation[x]!=files[x])==["game/main.gd","game/product_world.gd"]
          and files["game/world_save.gd"]==foundation["game/world_save.gd"]
          and not any(x.startswith("game/lr103_solo/") for x in files),
          "stage changed non-target context or introduced launcher")
    print(json.dumps({"scope":"physical scratch source readback only, no writes or native",
        "exact_compare_readback":True,"git_tree":tree,"paths":len(files),"bytes":sum(len(v[1]) for v in files.values()),
        "derived_file_manifest_sha256":MANIFEST,"physical_receipt_sha256":RECEIPT,"native":False,"receiver_mounted":False,
        "checkpoint_both_resident_writers_held_in_managed_source":True,"source_only":True},sort_keys=True,indent=2))


if __name__=="__main__":
    try:
        main()
    except (ValueError,OSError,KeyError) as e:
        print("REFUSE: "+str(e),file=sys.stderr)
        raise SystemExit(2)
