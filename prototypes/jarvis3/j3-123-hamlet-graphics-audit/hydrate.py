"""Verify exact A1 assembly and producer artifacts; write only a new scratch fixture."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys

HERE=Path(__file__).resolve().parent
BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
A1_SHA="ae988f027550d9d5ee58e3073a5fd16f94f66e69"
A1_TREE="d2e68e9c5b806d90fef779c2c46ccc3dac203513"
A1_ID="j3-123-rural-environment"
A1_EVIDENCE=f"docs/evidence/jarvis3/{A1_ID}"
A1_PROJECT=f"prototypes/jarvis3/{A1_ID}"
ENGINE_VERSION="4.6.3.stable.official.7d41c59c4"
ENGINE_SHA256="f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
A1_SOURCE=("hamlet.gd","hamlet.tscn","terrain.gd","project.godot")
A1_FILES={f"{A1_PROJECT}/{n}" for n in A1_SOURCE}|{f"{A1_EVIDENCE}/{n}" for n in ("dependencies.json","receipt.json")}
PACKS={
    "house":("j3-008-tajik-house-exterior","96363f5bb3a42b1a391ff7ba8963b80f9cf0a1c9",
             "7df24c44b069acd1702f003ba0cca97d6eaa40da",1),
    "farm":("j3-009-farm-props","49467c88521b615ac4962aab99617cf44980a193",
            "9917793bc2b46ef81222cec746964b3ee0ad220a",5),
    "rocks":("j3-011-mountain-erosion","d1853e2b58ac9f336a852b2a7d45ee6627e4f6d6",
             "235bdbec21f782b576b389c2664e620745b95b50",6),
}


def require(q,code):
    if not q:
        raise ValueError(code)


def strict(raw):
    def unique(items):
        out={}
        for k,v in items:
            require(k not in out,"JSON_DUPLICATE_KEY")
            out[k]=v
        return out
    def invalid(_):
        raise ValueError("JSON_NONFINITE")
    return json.loads(raw,object_pairs_hook=unique,parse_constant=invalid)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def git(repo,*args):
    env={k:v for k,v in os.environ.items() if not k.startswith("GIT_")}
    env|={"GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":os.devnull,"GIT_NO_LAZY_FETCH":"1",
          "GIT_TERMINAL_PROMPT":"0","GIT_OPTIONAL_LOCKS":"0"}
    return subprocess.run(["git","--no-replace-objects","-c","protocol.allow=never","--git-dir",str(repo),*args],
                          capture_output=True,check=True,env=env,timeout=20).stdout


def oid_bytes(repo,kind,oid):
    require(type(oid)is str and re.fullmatch("[0-9a-f]{40}",oid),"NOT_EXACT_GIT_PIN")
    raw=git(repo,"cat-file",kind,oid)
    expect=hashlib.sha1(kind.encode()+b" "+str(len(raw)).encode()+b"\0"+raw).hexdigest()
    require(expect==oid,"GIT_OBJECT_CONTENT_MISMATCH")
    return raw


def tree_bind(repo,commit,tree):
    raw=oid_bytes(repo,"commit",commit).split(b"\n\n",1)[0].splitlines()
    require(raw[0]==b"tree "+tree.encode(),"TREE_PIN_MISMATCH")
    require([x for x in raw if x.startswith(b"parent ")]==[b"parent "+BASE.encode()],"NOT_ONE_STOCK_BASE_PARENT")
    oid_bytes(repo,"tree",tree)


def read_pinned(repo,commit,files):
    targets=sorted(files)
    links={}
    for row in git(repo,"--literal-pathspecs","ls-tree","-r","-z",commit,"--",*targets).split(b"\0")[:-1]:
        hdr,name=row.decode("utf-8").split("\t",1)
        mode,kind,oid=hdr.split()
        require(name in files and name not in links and mode=="100644" and kind=="blob","INVALID_OR_ALIASED_GIT_PATH")
        links[name]=oid
    require(links=={name:info["blob"] for name,info in files.items()},"GIT_PATH_BINDINGS_MISMATCH")
    out={}
    for n,meta in files.items():
        content=oid_bytes(repo,"blob",meta["blob"])
        require(len(content)==meta["bytes"] and sha(content)==meta["sha256"],"DEPENDENCY_CONTENT_MISMATCH:"+n)
        out[n]=content
    return out


def validate_gltf(doc):
    require(type(doc) is dict and doc.get("asset",{}).get("version")=="2.0","UNKNOWN_GLTF_VERSION")
    require(not set(doc)&{"images","textures","samplers","extensionsRequired","animations","skins"},
            "UNEXPECTED_GLTF_TEXTURE_OR_FEATURE")
    require(len(doc["meshes"])==1 and len(doc["materials"])==1 and len(doc["buffers"])==1,
            "NONCANONICAL_MESH_CARDINALITY")
    require(doc["buffers"][0]["uri"].startswith("data:application/octet-stream;base64,"),
            "EXTERNAL_GLTF_PAYLOAD")
    require(doc["materials"][0].get("alphaMode","OPAQUE")=="OPAQUE","NONOPAQUE_GLTF_ASSET")
    primitives=doc["meshes"][0]["primitives"]
    require(len(primitives)==1 and primitives[0].get("mode",4)==4,"NONCANONICAL_GLTF_PRIMITIVE")


def source_bundle(repo,pin_path=HERE/"source-pins.json"):
    pins=strict(pin_path.read_bytes())["a1"]
    require((pins["commit"],pins["tree"])==(A1_SHA,A1_TREE) and set(pins["files"])==A1_FILES,
            "A1_PACKET_PINSET_MISMATCH")
    tree_bind(repo,A1_SHA,A1_TREE)
    a1=read_pinned(repo,A1_SHA,pins["files"])
    deps=strict(a1[f"{A1_EVIDENCE}/dependencies.json"])
    require(deps["baseline"]==BASE and deps["original_work_only"] is True and set(deps["packages"])==set(PACKS),
            "A1_DEPENDENCY_MANIFEST_MISMATCH")
    source={n:a1[f"{A1_PROJECT}/{n}"] for n in A1_SOURCE}
    props={}
    license_pins=[]
    for alias,(name,commit,tree,count) in PACKS.items():
        row=deps["packages"][alias]
        require((row["producer"],row["commit"],row["tree"],len(row["mounts"]))==(name,commit,tree,count),
                "SOURCE_PACKAGE_PINSET")
        prefix=f"assets/jarvis3/{name}/"
        for prop in row["mounts"]:
            leaf=prop["source"].removeprefix(prefix)
            require(re.fullmatch("[a-z0-9_]+\\.gltf",leaf) and prop["target"]==f"dependencies/{alias}/{leaf}"
                    and prop["target"] not in props,"UNSAFE_MOUNT_PATH")
        require(row["manifest"]["source"]==prefix+"manifest.json" and
                row["provenance"]["source"]==f"docs/evidence/jarvis3/{name}/README.md","SOURCE_MANIFEST_PATH")
        specs=[row["manifest"],row["provenance"],*row["mounts"]]
        by_path={x["source"]:x for x in specs}
        require(len(by_path)==len(specs),"REPEATED_PRODUCER_PATH")
        tree_bind(repo,commit,tree)
        original=read_pinned(repo,commit,by_path)
        m=strict(original[row["manifest"]["source"]])
        require(m["scope"]==name and m["license"]=="Original project contribution; no third-party payload",
                "SOURCE_LICENSE_NOT_PINNED")
        notes=original[row["provenance"]["source"]]
        require(b"Original" in notes and b"no external" in notes,"SOURCE_PROVENANCE_NOT_PINNED")
        for asset in row["mounts"]:
            raw=original[asset["source"]]
            record=m["files"][Path(asset["source"]).name]
            require(record["sha256"]==sha(raw) and record["bytes"]==len(raw),"INPUT_MESH_DOES_NOT_MATCH_PRODUCER_MANIFEST")
            validate_gltf(strict(raw))
            props[asset["target"]]=raw
        license_pins.append({"alias":alias,"producer":name,"commit":commit,"tree":tree,"mounted_files":count})
    require(len(props)==12,"INCOMPLETE_ASSET_SET")
    upstream_receipt=strict(a1[f"{A1_EVIDENCE}/receipt.json"])
    require(upstream_receipt["source_hashes"]=={n:sha(raw) for n,raw in source.items()} and
            upstream_receipt["dependency_manifest_sha256"]==sha(a1[f"{A1_EVIDENCE}/dependencies.json"]),
            "A1_RECEIPT_BYTES_DISAGREE")
    return source,props,license_pins


def check_materialized(path,source,props):
    require(path.is_dir() and not path.is_symlink(),"MATERIALIZED_ROOT_MISSING_OR_SYMLINK")
    for name,raw in (source|props).items():
        target=path
        for part in Path(name).parts:
            target=target/part
            require(not target.is_symlink(),"MATERIALIZED_ASSET_MISSING_OR_SYMLINK:"+name)
        require(target.is_file() and not target.is_symlink(),"MATERIALIZED_ASSET_MISSING_OR_SYMLINK:"+name)
        require(hashlib.sha256(target.read_bytes()).digest()==hashlib.sha256(raw).digest(),
                "MATERIALIZED_ASSET_CHANGED:"+name)
    found=set()
    d=path/"dependencies"
    require(d.is_dir() and not d.is_symlink(),"MATERIALIZED_DEP_ROOT_MISSING_OR_SYMLINK")
    for p in d.rglob("*"):
        require(not p.is_symlink(),"MATERIALIZED_SYMLINK")
        if p.is_file():
            found.add(p.relative_to(path).as_posix())
    require(found==set(props),"MATERIALIZED_EXTRA_OR_MISSING_ASSET")
    return {"exact_source_files":len(source),"exact_dependency_gltf_files":len(props),
            "mounted_gltf_bytes":sum(map(len,props.values())),
            "source_sha256":{k:sha(v) for k,v in sorted(source.items())},
            "mount_sha256":{k:sha(v) for k,v in sorted(props.items())}}


def create_fixture(path,source,props):
    require(not path.exists() and not path.is_symlink(),"REFUSE_EXISTING_STAGING_PATH")
    path.mkdir()
    for name,raw in (source|props).items():
        target=path/name
        target.parent.mkdir(parents=True,exist_ok=True)
        target.write_bytes(raw)
    return check_materialized(path,source,props)


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--git-dir",type=Path,required=True)
    parser.add_argument("--destination",type=Path,required=True)
    opts=parser.parse_args()
    try:
        s,p,packages=source_bundle(opts.git_dir.resolve())
        print(json.dumps(create_fixture(opts.destination,s,p)|{"packages":packages},indent=2,sort_keys=True))
    except (ValueError,OSError,KeyError,subprocess.SubprocessError) as e:
        print("REFUSED: "+str(e),file=sys.stderr)
        sys.exit(1)
