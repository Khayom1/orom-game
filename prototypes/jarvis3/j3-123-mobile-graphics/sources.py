"""Read and stage exact standalone producers without checkout or Git writes."""
from __future__ import annotations
import ast
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess

from village import WIND

HERE=Path(__file__).resolve().parent
PINS=HERE/"pins.json"
GIT_SHA=re.compile(r"^[0-9a-f]{40}$")

def need(x,msg):
    if not x: raise ValueError(msg)


def gr(repo,*args):
    env={k:v for k,v in os.environ.items() if not k.startswith("GIT_")}
    env|={"GIT_NO_LAZY_FETCH":"1","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":os.devnull}
    return subprocess.run(["git","--no-replace-objects","-c","protocol.allow=never","--git-dir",str(repo),*args],
                          check=True,capture_output=True,env=env,timeout=20).stdout


def git_object(repo,kind,oid):
    need(GIT_SHA.fullmatch(oid),"not a full Git SHA")
    raw=gr(repo,"cat-file",kind,oid)
    actual=hashlib.sha1(kind.encode()+b" "+str(len(raw)).encode()+b"\0"+raw).hexdigest()
    need(oid==actual,"wrong Git object")
    return raw


def verify_digest(name,stat,raw):
    need(len(raw)==stat["bytes"] and hashlib.sha256(raw).hexdigest()==stat["sha256"],
         "producer payload mismatch: "+name)


def load_pins(repo):
    root=json.loads(PINS.read_text())
    verified={}
    for family,record in root.items():
        sha,tree,prefix=record["commit"],record["tree"],record["prefix"]
        need(git_object(repo,"commit",sha).splitlines()[0]==b"tree "+tree.encode(),"producer tree mismatch")
        git_object(repo,"tree",tree)
        files=record["files"]
        need(re.fullmatch(r"(?:assets|prototypes|tests)/jarvis3/[a-z0-9-]+",prefix),
             "literal approved producer path required")
        need(re.fullmatch(r"[a-z0-9-]+",family) and
             all(re.fullmatch(r"[a-zA-Z0-9_][a-zA-Z0-9_.-]*",n) for n in files),
             "nonliteral producer family or file name")
        wanted=[prefix+"/"+n for n in files]
        results={}
        for row in gr(repo,"--literal-pathspecs","ls-tree","-r","-z",sha,"--",*wanted).split(b"\0")[:-1]:
            header,path=row.decode("utf-8").split("\t",1)
            mode,kind,oid=header.split()
            need(path in wanted and path.startswith(prefix+"/") and mode=="100644" and kind=="blob",
                 "invalid pinned path or blob mode")
            results[path[len(prefix)+1:]]=oid
        need(results=={n:r["blob"] for n,r in files.items()},"path-to-blob pin mismatch")
        payload={}
        for name,rule in files.items():
            raw=git_object(repo,"blob",rule["blob"])
            verify_digest(name,rule,raw)
            payload[name]=raw
        if "manifest.json" in payload:
            manifest=json.loads(payload["manifest.json"])
            need(manifest["scope"]==family,"different producer manifest family")
            for name,raw in payload.items():
                if name!="manifest.json":
                    verify_digest(name,manifest["files"][name],raw)
        verified[family]=payload
    verify_wind(verified["j3-122-vegetation-wind-preview"]["phase.gd"])
    verify_light(verified["j3-013-lighting-references"])
    return verified


def verify_wind(raw):
    profile=re.search(rb"const PROFILE := (\{.*?\n\})",raw,re.S)
    need(profile,"wind profile source absent")
    expected=ast.literal_eval(profile[1].decode())
    need(set(expected)==set(WIND),"different wind profile set")
    for species,vals in WIND.items():
        row=expected[species]
        need((row["amplitude"],row["height"],row["offset"])==vals,"wind renderer/canonical profile mismatch")
    need(b"const PERIOD_TICKS := 240" in raw,"different wind period")


def verify_light(payload):
    for n in ("day","fog","ambient_fallback"):
        raw=payload[n+".tscn"].decode()
        need("ambient_light_source = 2" in raw and "shadow_enabled = false" in raw,"lighting input contract changed")
        need(f"fog_enabled = {str(n=='fog').lower()}" in raw,"fog variant mismatch")
        if n=="fog":
            need("fog_density = 0.075" in raw,"different documentary fog reference")


def stage(repo,destination):
    # Call only with a new disposable destination. Absolute or symlink aliases are refused.
    verified=load_pins(repo)
    need(not destination.exists() and not destination.is_symlink(),"staging destination exists")
    destination.mkdir()
    for family,data in verified.items():
        out=destination/family;out.mkdir()
        for n,b in data.items():
            (out/n).write_bytes(b)
    return destination
