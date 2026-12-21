"""Compare two stock Solo exterior probes. Functional parity is strict; timing is descriptive."""
import argparse
import json
import pathlib
import re
import statistics
def load_run(path):
    text=pathlib.Path(path).read_text(errors="replace")
    issue=next((line for line in text.splitlines() if re.search(r"^(?:FAIL |ERROR:|SCRIPT ERROR:)|^WARNING:.*leak|Program crashed|signal 11",line)),None)
    gate=re.search(r"^SHELL_GATE (\d+)/(\d+)$",text,re.M)
    if issue or not gate or gate.group(1)!=gate.group(2) or int(gate.group(1))!=7:
        raise ValueError(f"{path}: incomplete or adverse native gate: {issue or (gate.group(0) if gate else 'missing')}")
    def payload(prefix):
        rows=[json.loads(line[len(prefix):]) for line in text.splitlines() if line.startswith(prefix)]
        if len(rows)!=1:raise ValueError(f"{path}: expected one {prefix.strip()} row")
        return rows[0]
    content=payload("SHELL_EQUALITY ");timing=payload("SHELL_TIMING ")
    if content["shells"]!=279 or content["cells"]!=128 or content["vertices"]<1 or content["physics_triangles"]<1 or timing["max_ms"]<0 or timing["stage_ms"]<=0:
        raise ValueError(f"{path}: missing geometry, physics, or stage sample")
    return content,timing
def compare(left,right):
    a,ta=load_run(left);b,tb=load_run(right)
    different=[k for k in sorted(set(a)|set(b)) if a.get(k)!=b.get(k)]
    if different or ta["quality"]!=tb["quality"]:
        raise ValueError("Geometry, collision, material, counts, or quality diverged: "+", ".join(different))
    return {"quality":ta["quality"],"render_sha256":a["render_sha256"],
            "physics_sha256":a["physics_sha256"],"material_sha256":a["geometry_material_contract_sha256"],
            "shells":a["shells"],"cells":a["cells"],"surfaces":a["surfaces"],"verts":a["vertices"],
            "solid_facets":a["physics_triangles"],"baseline":ta,"candidate":tb}
def main():
    p=argparse.ArgumentParser();p.add_argument("--pair",nargs=2,action="append",required=True)
    pairs=[compare(*q) for q in p.parse_args().pair];out={"pairs":pairs,"same_content":True,"median_by_quality":{}}
    for quality in sorted({v["quality"] for v in pairs}):
        group=[v for v in pairs if v["quality"]==quality]
        out["median_by_quality"][quality]={role:{k:round(statistics.median(x[role][k] for x in group),3) for k in ("stage_ms","frames","p95_ms","max_ms")} for role in ("baseline","candidate")}
    print(json.dumps(out,indent=2))
if __name__=="__main__":main()
