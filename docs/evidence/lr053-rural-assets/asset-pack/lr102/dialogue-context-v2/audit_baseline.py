#!/usr/bin/env python3
"""Read-only #90 corpus and original identifier check, no audio decode/rights claim."""
from argparse import ArgumentParser
from hashlib import sha1,sha256
import json
from pathlib import Path
import re
import sys

HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
from contextual_dialogue import default_corpus


def need(ok,why):
    if not ok:
        raise ValueError(why)


def sha(raw):
    return sha256(raw).hexdigest()


def git(raw):
    return sha1(f"blob {len(raw)}\0".encode()+raw).hexdigest()


def group(raw,name):
    part=re.search(r"^const "+name+r" := \[\n([\s\S]*?)\n\]",raw.decode(),re.M)
    need(part is not None,"missing source profile group: "+name)
    return [dict(re.findall(r'"([a-z_]+)"\s*:\s*"([^"]+)"',q))
            for q in re.findall(r"\{[^\n]+\}",part[1])]


def main():
    p=ArgumentParser(description=__doc__)
    p.add_argument("--baseline",type=Path,required=True,help="exact #90 source root")
    x=p.parse_args()
    lock=json.loads((HERE/"source-lock.json").read_bytes())
    loaded={}
    for rel,m in lock["checked_files"].items():
        path=x.baseline/rel
        need(path.is_file() and not path.is_symlink() and path.resolve().is_relative_to(x.baseline.resolve())
             and path.stat().st_size==m["bytes"],"non-pinned file: "+rel)
        raw=path.read_bytes()
        need(git(raw)==m["git_blob"] and sha(raw)==m["sha256"],"source pin mismatch: "+rel)
        loaded[rel]=raw
    c=default_corpus()
    legacy=json.loads(loaded["assets/dialogue/tg.json"])
    manifest=json.loads(loaded["assets/audio/speech.json"])
    lakeshore=re.search(r"^const PEOPLE := \[(.+)\]$",loaded["game/living_world.gd"].decode(),re.M)
    need(lakeshore is not None,"wrong lake cast")
    shoreline=re.findall(r'"([a-z]+)"',lakeshore[1])
    players={}
    for id in shoreline:
        q=legacy["actors"][id]
        players[id]={"name":q["name"],"profile":q["profile"],"site":"lake","job":"",
                      "job_tg":"","relative":"","family":""}
    for q in group(loaded["game/village_residents.gd"],"PROFILES"):
        players[q["id"]]={"name":q["name"],"profile":q["voice"],"site":"village","job":"",
                           "job_tg":"","relative":q["relative"],"family":q["family"]}
    for q in group(loaded["game/rural_profiles.gd"],"PEOPLE"):
        players[q["id"]]={"name":q["name"],"profile":q["voice"],"site":q["site"],"job":q["job"],
                           "job_tg":q["job_name"],"relative":q["relative"],"family":q["family"]}
    need(players==c.actors,"candidate actor differs from exact game metadata")
    old={t["id"]:t["text"] for terms in legacy["topics"].values() for t in terms}
    count=0
    for ident,profiles in c.legacy.items():
        for band,r in profiles.items():
            f=band+"/"+ident+".ogg"
            exact=manifest["clips"][f]
            need(r["resource"]==legacy["voice_directory"]+f and r["text_sha256"]==exact["text_sha256"]==sha(old[ident].encode())
                 and r["sha256"]==exact["sha256"],"unapproved lexical/audio pairing")
            count+=1
    need(len(manifest["clips"])==121 and manifest["license"]=="https://creativecommons.org/licenses/by-nc/4.0/",
         "original speech provenance mismatch")
    for l in c.by_id.values():
        if "legacy" in l:
            need(l["text"]==old[l["legacy"]],"legacy caption mismatch")
    out={"baseline":lock["baseline_commit"],"source_blobs":len(loaded),"site_actor_counts":{site:sum(
         a["site"]==site for a in players.values()) for site in sorted({a["site"] for a in players.values()})},
         "candidate_authored_and_legacy_rules":len(c.by_id),"exact_legacy_caption_ids":sorted(c.legacy),
         "verified_clip_manifest_entries":count,"existing_synthetic_clip_manifest_total":len(manifest["clips"]),
         "existing_legacy_license":manifest["license"],"audio_decoded_or_played":False,
         "scope":"Public exact-source identity only. Legacy paths are trace IDs, not playback or licensing approval."}
    print(json.dumps(out,sort_keys=True,ensure_ascii=False,indent=2))


if __name__=="__main__":
    main()
