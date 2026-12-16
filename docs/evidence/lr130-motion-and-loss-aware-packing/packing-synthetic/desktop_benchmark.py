#!/usr/bin/env python3
"""Local measured-only desktop loader benchmark. Blender and CPython, never runtime engine."""
from hashlib import sha256
import importlib.util
import json
import math
from pathlib import Path
import platform
import statistics
import subprocess
import sys
import time
import tracemalloc
import zlib

HERE=Path(__file__).resolve().parent
NAMES=("source","packed")
PATHS={k:HERE/"generated"/name for k,name in zip(NAMES,("proxy_master.glb","proxy_packed.glb"))}
PINS={"source":"ecf2c7894b3c4e1aeecc87e28f4a76db88828fbd4919b60803dcbf02c9d70873",
      "packed":"408e2d6dd940cfc7c292796d29cbad02b6fdc1880e99bd194c6a5075edc81f59"}
BLENDER=Path("/usr/bin/blender")
BLENDER_PIN="0dfe9af0f3e67643ecf15327fa5e14e7315f61d1a81afdcafe76a71b1918e2b4"
CP_ROUNDS=24
BL_ROUNDS=8

def check(v,msg):
    if not v:raise RuntimeError(msg)
def sha(b):return sha256(b).hexdigest()
def loads(b):return json.loads(b)
def out(o):print(json.dumps(o,sort_keys=True,indent=2,allow_nan=False))
def mod():
    spec=importlib.util.spec_from_file_location("fixture_pack",HERE/"fixture_pack.py")
    m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m);return m
def binary():
    check(BLENDER.is_file() and sha(BLENDER.read_bytes())==BLENDER_PIN,"observed exact local Blender binary only")
    return BLENDER_PIN
def assets():
    vals={k:p.read_bytes() for k,p in PATHS.items()}
    check({k:sha(v) for k,v in vals.items()}==PINS,"only frozen synthetic artifact preimages")
    return vals
def load_blender(k,kind):
    r=subprocess.run([str(BLENDER),"-b","--factory-startup","--disable-autoexec","-t","1",
                      "--python-exit-code","17","--python",str(HERE/"blender_witness.py"),
                      "--",str(PATHS[k]),kind],cwd=HERE,timeout=45,capture_output=True,text=True)
    parts=[line.removeprefix("LR130_REPORT ") for line in r.stdout.splitlines() if line.startswith("LR130_REPORT ")]
    check(r.returncode==0 and len(parts)==1,"Blender operator or isolated witness failed:\n"+r.stderr[-1500:])
    o=loads(parts[0]);check(o["version"]=="4.3.2","requires measured Blender 4.3.2")
    return o
def witness():
    a=load_blender("source","witness")["import_witness"]
    b=load_blender("packed","witness")["import_witness"]
    check(a==b and len(a["cpu_silhouettes"])==24,"importer or distance CPU projection not byte equivalent")
    return {"schema":"orom.lr130.original-character-desktop-semantic-check/1","blender_binary_sha256":BLENDER_PIN,
        "desktop_imported_source_and_packed_same":True,"exact_own_assets_sha256":PINS,
        "distance_cpu_projection_is_not_device_shaders_or_quality_acceptance":True,"witness":a}
def order(i):return NAMES if i%2==0 else tuple(reversed(NAMES))
def stat(s):
    rank=sorted(s);q=max(0,math.ceil(.95*len(s))-1)
    return {"n":len(rank),"median":statistics.median(rank),"min":rank[0],"max":rank[-1],"p95_nearest_rank":rank[q]}
FIELDS=("load_import_ns","rss_before_bytes","rss_after_bytes","rss_delta_bytes","rss_snapshot_peak_lower_bound_bytes")
def summary(samples):
    return {n:{f:stat([r[f] for r in samples[n]]) for f in samples[n][0]} for n in NAMES}
def run(m):
    vals=assets();binary()
    warm=[m.parse(vals[n]) for n in NAMES];del warm
    py={n:[] for n in NAMES}
    for i in range(CP_ROUNDS):
        for n in order(i):
            begin=time.perf_counter_ns()
            doc,arena=m.parse(PATHS[n].read_bytes())
            dt=time.perf_counter_ns()-begin
            check(len(doc["meshes"])==12,"benchmark did not load the same fixture")
            del doc,arena
            tracemalloc.start()
            try:
                od,ob=m.parse(PATHS[n].read_bytes())
                _,peak=tracemalloc.get_traced_memory()
                del od,ob
            finally:tracemalloc.stop()
            py[n].append({"read_and_structural_parse_ns":dt,"python_traced_incremental_peak_bytes":peak})
    # File pages already warm due exact reads. Each desktop step launches a clean Blender process.
    measured={n:[] for n in NAMES}
    for i in range(BL_ROUNDS):
        for n in order(i):
            row=load_blender(n,"measure")
            check(set(row)-{"version"}==set(FIELDS),"desktop metric shape")
            measured[n].append({k:row[k] for k in FIELDS})
    check(assets()==vals,"immutable master and packed asset after desktop import")
    filecomp={n:{"glb":len(v),"zlib_deflate_9_non_apk":len(zlib.compress(v,9))} for n,v in vals.items()}
    state={"schema":"orom.lr130.desktop-asset-load-run.metered/1","platform":platform.platform(),
        "python_version":platform.python_version(),"blender_version":"4.3.2","blender_binary_sha256":BLENDER_PIN,
        "assets_sha256":PINS,"warm_same_container_files_no_cache_eviction":True,
        "no_stock_or_A35_runtime_observation":True,"format_stays_embedded_png":True,
        "file_and_deflate_bytes":filecomp,"python_raw":py,"blender_raw":measured,
        "python":summary(py),"blender":summary(measured)}
    validate_run(state)
    return state
def validate_run(state):
    check(state["assets_sha256"]==PINS and state["blender_binary_sha256"]==BLENDER_PIN,"unbound result")
    check(state["no_stock_or_A35_runtime_observation"] is True and state["format_stays_embedded_png"] is True,
          "claims outside desktop")
    for typ,rounds in (("python",CP_ROUNDS),("blender",BL_ROUNDS)):
        raw=state[typ+"_raw"]
        check(set(raw)==set(NAMES) and all(len(v)==rounds for v in raw.values()),"wrong paired replication")
        check(state[typ]==summary(raw),"summary not based on measured run")
        for samples in raw.values():
            for row in samples:
                for k,v in row.items():
                    check(type(v) is int and (k=="rss_delta_bytes" or v>0),"nonphysical or noninteger observation")
                if typ=="blender":
                    check(set(row)==set(FIELDS) and row["rss_delta_bytes"]==row["rss_after_bytes"]-row["rss_before_bytes"]
                          and row["rss_snapshot_peak_lower_bound_bytes"]==max(row["rss_before_bytes"],row["rss_after_bytes"]),
                          "desktop snapshots not internally consistent")
    vals=assets()
    check(state["file_and_deflate_bytes"]=={n:{"glb":len(v),"zlib_deflate_9_non_apk":len(zlib.compress(v,9))} for n,v in vals.items()},
          "compressed sample measurement drift")
def main():
    check(sys.flags.isolated and sys.dont_write_bytecode,"require -IB or -IOB")
    if sys.argv[1:]==["--witness"]:
        assets();binary();out(witness())
    elif sys.argv[1:]==["--measure"]:
        out(run(mod()))
    elif sys.argv[1:]==["--audit-frozen"]:
        v=loads((HERE/"desktop-measurement.json").read_bytes());validate_run(v)
        print("Frozen record corresponds to the exact two GLBs and recomputed medians/ranges; timings are observational.")
    else:raise RuntimeError("select witness, measure or frozen audit")
if __name__=="__main__":main()

