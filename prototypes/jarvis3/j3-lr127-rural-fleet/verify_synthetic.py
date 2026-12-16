"""Validate a real cold build contains only fresh synthetic test yard data."""
from collections import Counter
from pathlib import Path
import argparse,hashlib,json,math,re

def need(test,msg):
    if not test:raise ValueError(msg)

def d(p):return json.loads(p.read_text(encoding="utf-8"))

def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()

def verify(yard):
    manifest=d(yard/"integration-manifest.json"); reg=yard/"data/detached_registry.json"
    registry=d(reg); records=registry["instances"]
    need({p.name for p in (yard/"data").iterdir()}=={"detached_registry.json"},"unexpected data file")
    need(set(registry)=={"schema","scope","stock_authority","instances"} and registry["stock_authority"] is False and registry["scope"]=="new_fictional_flat_yard","unexpected registry columns")
    need(manifest["references"]["any_old_row_used_as_runtime_input"] is False and manifest["stock_authority"] is False and manifest["device_authority"] is False,"authority or provenance mismatch")
    need(len(records)==24 and len({r["model_key"] for r in records})==8 and set(Counter(r["model_key"] for r in records).values())=={3},"synthetic roster shape")
    keys={"instance_id","fictional_plate","model_key","trim_id","paint","paint_rgb_hex","position_xz_m","scope","yaw_rad"}
    allowed_palette={"gray","dark_blue","muted_green","white","silver","dark_red","beige","black"}
    for i,r in enumerate(records):
        need(set(r)==keys and r["scope"]=="synthetic_yard","unexpected row columns or scope")
        need(r["instance_id"]==f"lr127_detached_demo{i+1:02}" and r["fictional_plate"]==f"OROM-YARD-{i+1:03}","unexpected identity or plate")
        need(r["position_xz_m"]==[(i%8-3.5)*12.0,float(i//8)*25.0] and r["yaw_rad"]==0.0,"unexpected source location")
        need(r["paint"] in allowed_palette and re.fullmatch(r"#[a-fA-F0-9]{6}",r["paint_rgb_hex"]),"paint out of scope")
    files=manifest["files"]
    mounts={"powertrain","chassis","condition","art_manifest","art_mesh","registry","stage_runtime","adapter"}
    need(len(files)==59 and all(r["role"] in mounts for r in files),"unexpected mount role")
    need({r["path"] for r in files if r["path"].startswith("data/")}=={"data/detached_registry.json"},"non-synthetic extra data mount")
    for r in files:
        need(not r["path"].startswith("/") and ".." not in Path(r["path"]).parts and sha(yard/r["path"])==r["sha256"],"invalid native mount")
    return {"schema":"orom.lr127.independent-synthetic-privacy-gate/1","manifest_sha256":sha(yard/"integration-manifest.json"),"registry_sha256":sha(reg),
            "fixture_records":24,"model_keys":8,"row_columns":sorted(keys),"new_grid_rederived":True,
            "data_files":1,"historical_rows":0,"owner_or_home_or_identity_columns":0,"exact_mounts":len(files),
            "stock_authority":False,"claims_historical_or_device_release":False}
if __name__=="__main__":
    a=argparse.ArgumentParser(); a.add_argument("yard",type=Path);a.add_argument("--receipt",type=Path);x=a.parse_args()
    r=verify(x.yard)
    raw=json.dumps(r,sort_keys=True,indent=2)+"\n"
    if x.receipt:x.receipt.write_text(raw,encoding="utf-8")
    print(raw,end="")
