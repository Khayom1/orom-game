"""Independent typed-epoch and display-only crossover tests; no service authority."""
from hashlib import sha256
from itertools import product
from pathlib import Path
import json, runpy, sys
a=Path(sys.argv[1])
manifest="409cb9fd0319c70d206060a121b51a80471835d790a375f450f761a5658ea58e"
def ck(ok,why):
    if not ok: raise RuntimeError(why)
b=(a/"freeze-manifest.json").read_bytes()
ck(sha256(b).hexdigest()==manifest,"wrong packet")
for name,row in json.loads(b)["files"].items():
    f=a/name
    ck(not f.is_symlink() and sha256(f.read_bytes()).hexdigest()==row["sha256"],name)
m=runpy.run_path(str(a/"service_status.py"))
x=runpy.run_path(str(a/"replay.py"))
generic,tea,nominal,j4,v11=x["sources"](*x["read_sources"]())
eps=(-1,0,42,10**9,10**9+1,False)
valid=lambda e:type(e) is int and 0<=e<=10**9
cases=info=held=0
for req_epoch,signal_epoch,diag_epoch,route_ok,source in product(eps,eps,eps,(True,False),(m["V1"],m["V11"])):
 q=x["REQ"]|{"fixture_epoch":req_epoch}
 t=x["signal"](source,tea if source==m["V1"] else v11,fixture_epoch=signal_epoch,
                  route_id=m["ROUTE"] if route_ok else "a_different_endpoint")
 d=x["demo"](fixture_epoch=diag_epoch)
 f=m["project"](q,t,d)
 expect_help=valid(req_epoch) and valid(diag_epoch) and req_epoch==diag_epoch
 ck(f.diagnosis_visible==expect_help,"diagnostic epoch or typed request gate")
 code="unknown"
 if valid(req_epoch) and valid(signal_epoch) and route_ok:
  if signal_epoch!=req_epoch: code="stale_fixture"
  else: code="tea_only" if source==m["V1"] else "symbolic_geometry_only"
 ck(f.observed_code==code and f.service_admission in ("CLOSED","UNSTAFFED"),"independent presentation oracle")
 ck(f.source_only and all(getattr(f,k) is False for k in x["MUST_BE_FALSE"]),"real service flag granted")
 cases+=1;info+=int(expect_help);held+=int(code=="unknown" or code=="stale_fixture")
print(json.dumps(dict(candidate=manifest,typed_boundary_cases=cases,diagnostic_only_cases=info,
                      unknown_or_stale=held,actual_right=False,actual_service=False),sort_keys=True,indent=2))
