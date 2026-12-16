#!/usr/bin/env python3
"""Explain measured category scopes and paired costs without claiming a RAM or FPS gain."""
from __future__ import annotations
import argparse
import io
import json
from pathlib import Path
from statistics import median
import sys
import zipfile
from contract import BASE_ART_SHA,canon,digest,need,package

def transport_zip(files):
    # Same Zip implementation/level, order and timestamps for only the 40 roles.
    buffer=io.BytesIO()
    with zipfile.ZipFile(buffer,"w",compression=zipfile.ZIP_DEFLATED,compresslevel=9) as container:
        for k,row in sorted(files.items()):
            z=zipfile.ZipInfo(row["path"],date_time=(2000,1,1,0,0,0))
            z.compress_type=zipfile.ZIP_DEFLATED
            container.writestr(z,row["data"],compress_type=zipfile.ZIP_DEFLATED,compresslevel=9)
    return len(buffer.getvalue())

def metrics(receipt,pre,post):
    m=receipt["paired_readings"]
    need(len(m)==3 and all(len(r["order"])==2 for r in m),"UNBALANCED_MEASURED_PAIRS","reload three matched role pairs")
    ps={}
    for field in ("Rss","Pss","Pss_Anon","Pss_File","Pss_Shmem","Private_Clean","Private_Dirty"):
        a=[]
        b=[]
        ad=[]
        bd=[]
        for pair in m:
            for name,current,delta in [("before",a,ad),("after",b,bd)]:
                q=pair[name]["os_memory"]["measurements"]
                if field not in q["MOUNTED"]["median_kib"] or field not in q["EMPTY"]["median_kib"]:
                    continue
                mounted=q["MOUNTED"]["median_kib"][field]
                empty=q["EMPTY"]["median_kib"][field]
                current.append(mounted); delta.append(mounted-empty)
        if len(a)==len(b)==len(m):
            ps[field]={"mounted_median_kib":{"before":median(a),"after":median(b)},
                 "mounted_min_max_kib":{"before":[min(a),max(a)],"after":[min(b),max(b)]},
                 "within_process_mount_minus_empty_median_kib":{"before":median(ad),"after":median(bd)},
                 "paired_median_difference_of_within_process_delta_kib":median([y-x for x,y in zip(ad,bd)])}
        else:
            ps[field]={"state":"not_observed_in_every_phase"}
    roles_count=sum(len(x["data"]) for x in pre.values())
    novel_count=sum(len(x["data"]) for x in post.values())
    need(roles_count==receipt["before_transport_bytes_all_40"] and novel_count==receipt["after_transport_bytes_all_40"],
         "TRANSPORT_BYTE_MISMATCH","the particular exact asset pair must match timing receipt")
    old_zip,new_zip=transport_zip(pre),transport_zip(post)
    wraps={"raw_40_roles":{"before":roles_count,"after":novel_count,"percent_difference":round(100*(novel_count-roles_count)/roles_count,3)},
           "deterministic_zip_deflate9_40_roles_only":{"before":old_zip,"after":new_zip,
                       "percent_difference":round(100*(new_zip-old_zip)/old_zip,3)}}
    return {"schema":"orom.lr130.independent-resource-statistics-review/1","transport":wraps,
      "os_linux_memory_categories":ps,"native_timing_categories":receipt["summary"],
      "interpretation":{"zip":"compression transport only; excludes other runtime assets and packaging formats",
          "pss_file":"shares libraries with concurrent native processes; large changes may reflect sharing, not asset reduction",
          "pss_anon_and_rss":"closer CPU-mount sanity indicators, still not VRAM or production RAM",
          "godot_static":"native tracked allocation category for this scene only",
          "timing":"three local isolated pairs and overlapping ranges; no attributable loading, FPS or A35 improvement",
          "pixel_gpu_and_device":"not measured"}}

def main():
    p=argparse.ArgumentParser(description=__doc__)
    for k in ("before","after","native","out"):
        p.add_argument("--"+k,type=Path,required=True)
    p.add_argument("--native-sha256",required=True)
    a=p.parse_args()
    try:
        raw=a.native.read_bytes()
        need(digest(raw)==a.native_sha256,"NATIVE_METRIC_PIN","exact independent timing receipt required")
        r=json.loads(raw)
        _,b,_=package(a.before,"gltf",BASE_ART_SHA)
        _,x,_=package(a.after,"glb",r["manifest_sha256"]["after"])
        d=metrics(r,b,x)
        d["native_receipt_sha256"]=a.native_sha256
        a.out.write_text(json.dumps(d,sort_keys=True,indent=2,allow_nan=False)+"\n",encoding="utf-8")
        print(json.dumps({"transport":d["transport"],"process_memory_mount":{"Rss":d["os_linux_memory_categories"]["Rss"]["mounted_median_kib"],
                  "Pss_Anon":d["os_linux_memory_categories"]["Pss_Anon"]["mounted_median_kib"]}},sort_keys=True))
    except (ValueError,OSError,KeyError,TypeError) as ex:
        print("HOLD:",getattr(ex,"code","METRIC_SCOPE"),str(ex),file=sys.stderr)
        return 2
    return 0

if __name__=="__main__":
    raise SystemExit(main())
