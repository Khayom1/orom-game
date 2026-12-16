import argparse,json,math,re,subprocess
from pathlib import Path
BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
def no_duplicates(pairs):
    out={}
    for key,v in pairs:
        if key in out: raise ValueError("duplicate key: "+key)
        out[key]=v
    return out
def bad_constant(c): raise ValueError("non-finite JSON constant: "+c)
def parse(raw):
    if len(raw)>1048576: raise ValueError("settings input too large")
    return json.loads(raw,object_pairs_hook=no_duplicates,parse_constant=bad_constant)
def exact_keys(obj,fields):
    if type(obj) is not dict: raise ValueError("object expected")
    missing=sorted(fields-obj.keys());extra=sorted(obj.keys()-fields)
    if missing or extra: raise ValueError(f"missing keys {missing}; unknown keys {extra}")
def references(values,known):
    if type(values) is not list or any(type(x) is not str for x in values):raise ValueError("reference list must contain only strings")
    if len(values)!=len(set(values)):raise ValueError("duplicate reference")
    dangling=sorted(set(values)-known)
    if dangling:raise ValueError("dangling references: "+", ".join(dangling))
def finite_range(x,lo,hi):
    return type(x) in {int,float} and lo<=x<=hi and math.isfinite(x)
def baseline(repo):
    def show(path):return subprocess.check_output(["git","-C",str(repo),"show",BASE+":"+path],text=True)
    store=show("game/phone_store.gd");ui=show("game/phone_ui.gd")
    a=re.search(r"^const DEFAULT_SETTINGS := (\{[^\n]+\})$",store,re.M)
    b=re.search(r"^const APPS := (\{[\s\S]*?\}\})",ui,re.M)
    if not a or not b:raise ValueError("exact-source settings declarations not found")
    apps=parse(b[1].encode())
    return parse(a[1].encode()),set(apps)
def validate(config,defaults,apps):
    exact_keys(config,defaults.keys())
    for key,v in defaults.items():
        x=config[key]
        if key in {"brightness","volume"}:
            if not finite_range(x,.2 if key=="brightness" else 0,1):raise ValueError("out of range: "+key)
        elif key=="installed":references(x,apps)
        elif type(x) is not type(v) or (key=="reminder_minutes" and x<0):raise ValueError("invalid setting: "+key)
    return config
if __name__=="__main__":
    p=argparse.ArgumentParser(description="Validate exported phone UI settings subsection only")
    p.add_argument("config",nargs="?");p.add_argument("--repo",default=".");a=p.parse_args()
    try:
        defaults,apps=baseline(a.repo)
        config=parse(Path(a.config).read_bytes()) if a.config else defaults
        print(json.dumps(validate(config,defaults,apps),ensure_ascii=False,indent=2,sort_keys=True))
    except (ValueError,OSError,subprocess.CalledProcessError,RecursionError) as e:p.exit(1,f"invalid UI config: {e}\n")
