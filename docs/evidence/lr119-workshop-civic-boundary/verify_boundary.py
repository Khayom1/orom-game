"""Reproduce the prospective bridge hazard from pinned inert civic and workshop receipts."""
from copy import deepcopy
import hashlib
import json
from pathlib import Path
import sys

BASE = Path(__file__).resolve().parent
PINS = {
    "civic-replay.json": "20b61edf6893ee48a7af07c4aec039c92521c8cb97d5029237356f63a42598a5",
    "fictional_fixture.json": "0b5479e78465773656dc667b0516d74a413be0c273d8fa18528bef85ce81315a",
    "workshop.py": "b892ea565fdcbe1f988049109e25a7532a374185c7c4014f9c2910f220a6c48f",
}
def require(x):
    if not x:
        raise RuntimeError("independent gate assertion")
for file, expected in PINS.items():
    p = BASE / file
    require(not p.is_symlink() and hashlib.sha256(p.read_bytes()).hexdigest() == expected)
sys.path.insert(0, str(BASE))
import workshop as w

def refusal(expected, fn, *args):
    try:
        fn(*args)
    except w.WorkshopError as e:
        require(e.code == expected)
    else:
        raise RuntimeError("operation should hold")

f = json.loads((BASE / "fictional_fixture.json").read_bytes())
c = json.loads((BASE / "civic-replay.json").read_bytes())
witness = c["portable"]["generic_stock_tea_only_witness"]
civic = witness["j2_projection"]
require(civic["scheduled"] and not civic["live_availability_verified"] and not civic["repair_authorized"])
require(civic["reason"] == "tea_host_only_not_mechanic")
v, shop, services, t = (f[key] for key in ("vehicle","workshop","service_ids","at_minute"))
untouched = deepcopy(f)
# Deliberately wrong hypothetical binding: a generic civic projection is not authorization.
open_fixture = shop | {"open": True, "staffed": True, "closure_reason": None}
quote = w.quote_service(v, open_fixture, services, t)
require(quote["workshop_id"] == shop["workshop_id"])
receipt = {}
for name, shut, expected in (
    ("unknown_producer_or_availability", shop | {"open": False, "staffed": False, "closure_reason": "J2_UNVERIFIED"}, "CLOSED"),
    ("open_hours_but_no_mechanic", shop | {"open": True, "staffed": False, "closure_reason": None}, "UNSTAFFED"),
):
    d = w.diagnose(v, shut)
    require(d["service_state"] == expected and d["available_requests"])
    refusal(expected, w.quote_service, v, shut, services, t)
    refusal(expected, w.start_service, v, shut, quote, t)
    receipt[name] = {"diagnostic_choices_informational": True, "gate": expected, "quote": "held", "old_start": "held"}
require(f == untouched)
print(json.dumps({"checks":receipt,"wrong_generic_boolean_binding_accepts_fictional_quote":True,
                  "native_or_save_or_payment":False, "live_bridge_safe":False}, indent=2, sort_keys=True))
