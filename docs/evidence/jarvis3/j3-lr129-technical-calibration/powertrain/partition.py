#!/usr/bin/env python3
"""Losslessly split native fixture traces into bounded-size distribution JSON and verify/reconstruct."""
import argparse
import hashlib
import json
from pathlib import Path

from run import BASE, jsonbytes, need, perform


def sha(blob):
    return hashlib.sha256(blob).hexdigest()


def save(root,name,blob,create):
    need(len(blob)<180000,"publication blob too large: "+name)
    if create:
        with (root/name).open("xb") as f:
            f.write(blob)
    else:
        need((root/name).read_bytes()==blob,"frozen byte mismatch: "+name)


def partition(raw,root,create):
    r=json.loads(raw)
    need(jsonbytes(r)==raw,"raw native receipt must be canonical")
    trace_names = {"60":"native_trace_60.json","120":"native_trace_120.json","diag":"native_trace_diagnostics.json"}
    c={h:{} for h in trace_names}
    fields = sorted(next(iter(r["observations"].values()))["at_hz"]["60"]["samples"][0])
    def get_trace(row):
        result={}
        for key in ("samples","shifts"):
            result[key]=[]
            raw_rows=row.pop(key)
            for val in raw_rows:
                need(sorted(val)==fields,"trace schema change")
                result[key].append([val[f] for f in fields])
        row["native_sample_count"]=len(result["samples"])
        row["native_shift_trace_count"]=len(result["shifts"])
        return result
    for model,row in r["observations"].items():
        for h in ("60","120"):
            c[h][model]=get_trace(row["at_hz"][h])
    for model,cases in r["diagnostics"].items():
        c["diag"][model]={k:get_trace(row) for k,row in cases.items()}
    r["native_trace_partition"]={"schema":"orom.lr129.powertrain.lossless_trace_parts/1",
                                 "raw_receipt_sha256":sha(raw),"columns":fields,"parts":{}}
    for h,name in trace_names.items():
        serialized=jsonbytes(c[h])
        save(root,name,serialized,create)
        r["native_trace_partition"]["parts"][h]={"file":name,"sha256":sha(serialized)}
    b=jsonbytes(r)
    save(root,"native_receipt.json",b,create)
    need(reconstruct(root)==raw,"lossless native trace reconstruction")
    return sha(b)


def reconstruct(root=BASE):
    summary=json.loads((root/"native_receipt.json").read_bytes())
    p=summary.pop("native_trace_partition")
    need(p["schema"]=="orom.lr129.powertrain.lossless_trace_parts/1" and set(p["parts"])=={"60","120","diag"},"partition schema")
    columns=p["columns"]
    need(len(columns)==len(set(columns)) and columns==sorted(columns),"trace columns")
    def set_trace(row,part):
        for k,n in (("samples","native_sample_count"),("shifts","native_shift_trace_count")):
            need(row.pop(n)==len(part[k]),"trace count")
            row[k]=[dict(zip(columns,line,strict=True)) for line in part[k]]
    for h,part in p["parts"].items():
        expected="native_trace_diagnostics.json" if h=="diag" else f"native_trace_{h}.json"
        need(part["file"]==expected,"unexpected trace file")
        raw=(root/expected).read_bytes()
        need(sha(raw)==part["sha256"],"trace blob changed: "+expected)
        rows=json.loads(raw)
        if h=="diag":
            need(set(rows)==set(summary["diagnostics"]),"diagnostic trace inventory")
            for model,val in rows.items():
                need(set(val)==set(summary["diagnostics"][model]),"diagnostic trace cases")
                for case,row in val.items():
                    set_trace(summary["diagnostics"][model][case],row)
        else:
            need(set(rows)==set(summary["observations"]),"baseline trace inventory")
            for model,row in rows.items():
                set_trace(summary["observations"][model]["at_hz"][h],row)
    raw=jsonbytes(summary)
    need(sha(raw)==p["raw_receipt_sha256"],"raw native receipt digest mismatch")
    return raw


def main():
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--pack",type=Path,help="pack newly measured canonical raw receipt into lane")
    cli.add_argument("--godot",type=Path,help="when supplied, also replay exact native fixtures twice")
    cli.add_argument("--lanes",type=Path)
    arg=cli.parse_args()
    need(bool(arg.godot)==bool(arg.lanes) and not (arg.pack and arg.godot),"use --pack, neither, or both engine/lanes")
    if arg.pack:
        raw=arg.pack.read_bytes()
        print("PASS summary SHA256",partition(raw,BASE,True))
    else:
        raw=reconstruct()
        if arg.godot:
            got=jsonbytes(perform(arg.godot.resolve(),arg.lanes.resolve()))
            need(got==raw,"fresh exact native receipt mismatch")
        print("PASS raw native trace reconstruction SHA256",sha(raw))


if __name__=="__main__":
    main()
