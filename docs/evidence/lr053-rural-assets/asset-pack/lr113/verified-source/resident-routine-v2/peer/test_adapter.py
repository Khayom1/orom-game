import json, subprocess, sys
from pathlib import Path
sys.path.insert(0, str(Path.cwd()))
import audit_routine as peer, strict_probe as guard
review = json.loads(Path("review.json").read_bytes())
roles = review["roles"]
flags = "-IOB" if sys.flags.optimize else "-IB"
cmd = [sys.executable, flags, "strict_recommend.py", "--stock-git", sys.argv[1], "--shared", sys.argv[2]]
def invoke(raw, rc):
    p = subprocess.run(cmd, input=raw, capture_output=True, timeout=20)
    peer.need(p.returncode == rc and (bool(p.stdout) == (rc == 3)) and (bool(p.stderr) == (rc == 2)), "strict wrapper mismatch")
    return p.stdout
bad = [peer.dump(peer.packet(guard, grant=True)), b"{}", b"", b"\xff"]
for case in review["actual_cli"]["decimal_edge_cases_actual_cli"]:
    row = peer.packet(guard, ordinary_stock_priority="shelter", **{case["field"]: "TOKEN"})
    bad.append(peer.dump(row).replace(b'"TOKEN"', case["raw_token"].encode()))
for raw in bad:
    invoke(raw, 2)
valid = [(peer.ADULTS[0],450,"work",0,2), (peer.ADULTS[1],990,"work",0,3),
         (peer.ADULTS[0],600,"shelter",.081,4), (peer.ADULTS[1],600,"meal",.99,1),
         (peer.STUDY[0],600,"work",0,5), (peer.STUDY[1],600,"shelter",.2,5)]
for actor, minute, state, rain, expected in valid:
    row = peer.packet(guard, actor_id=actor, minute=minute, ordinary_stock_priority=state, rain=rain)
    peer.check_response(row, json.loads(invoke(peer.dump(row), 3)), expected, roles, guard)
print(f"strict: {len(bad)} invalid, {len(valid)} held")
