"""Independent forged-seat boundary and exact public source readback; no engine."""
import importlib.util
from pathlib import Path
from dataclasses import replace
from hashlib import sha256
from itertools import product
import json,sys

author, bare, shared=map(Path,sys.argv[1:4])
m="8272785bbd4adc50ab380c2c0aa717ea851184175c509f1d97d82f193e680baa"
def ck(ok,msg):
    if not ok: raise RuntimeError(msg)
b=(author/"freeze-manifest.json").read_bytes()
ck(sha256(b).hexdigest()==m,"manifest")
for n,row in json.loads(b)["files"].items():
    f=author/n; ck(not f.is_symlink() and sha256(f.read_bytes()).hexdigest()==row["sha256"],n)
sys.path.insert(0,str(author))
d=importlib.util.spec_from_file_location("world_source_verifier",author/"replay_world.py")
r=importlib.util.module_from_spec(d); sys.modules[d.name]=r; d.loader.exec_module(r)
w=r.W
stock,det,*_=r.seal(bare,shared)
s=w.preflight(stock,det)
ck(s["required_assets_present_in_exact_public_stock_tree"]==0 and s["any_separate_owner_build_seat_contents"] is None,"absence claim scope")
h=lambda label:sha256(("root-portable-source-fixture:"+label).encode()).hexdigest()
rows=tuple(w.AssetClaim(path,role,i+13,h("asset"+path),h("import"+path)) for i,(path,role) in enumerate(w.VISUALS.items()))
seen={}
for lane,algo,composition,owner_pair in product(("J1","J2","J4"),("ed25519-detached","sha256"),("claimed-comp","reuse"),("distinct","same")):
   a=w.SeatClaim(w.SEAT_SCHEMA,w.TARGET,w.SCENE,w.C,w.TREE,stock.topology_digest,det.evidence_digest,
     h("claim") if composition=="claimed-comp" else stock.topology_digest,
     "declared_world_asset_receipt_only",lane,"fixture_owner_world","fixture_witness_world" if owner_pair=="distinct" else "fixture_owner_world",
     "independent-seat-attestation","separate_owner_existing_world_build_stage",rows,"",algo,b"Z"*64)
   a=replace(a,payload_sha256=w.sha(w._seat_payload(a)))
   status=w.preflight(stock,det,a)
   ck(status["native_startup_ready"] is False and status["native_authority"] is None and
      status["verified_actual_asset_digests"] is None and status["any_separate_owner_build_seat_contents"] is None and
      not status["runtime_or_asset_bytes_observed"],"faked proof admitted or unverified facts")
   seen[status["status"]]=seen.get(status["status"],0)+1
ck(seen.get("hold_no_pinned_separate_owner_attestation_trust_root")==1,"complete untrusted claim must still hold")
print(json.dumps(dict(author_manifest=m,independent_custody_cases=sum(seen.values()),hold_statuses=seen,
                      topology=s["stock_source_topology_sha256"],tracked_assets=0,private_assets_verified=False),sort_keys=True,indent=2))
