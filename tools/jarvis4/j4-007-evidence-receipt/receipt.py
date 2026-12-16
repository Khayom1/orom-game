import argparse,json,re,subprocess
from pathlib import Path
SHA=re.compile(r"[a-f0-9]{40}\Z")
BRANCH=re.compile(r"jarvis4/(j4-[0-9]{3}-[a-z0-9-]+)\Z")
STATES={"passed","failed","not_run"}
SCOPES={"source","local","native","device","integrated"}
def git(repo,*args):
    return subprocess.check_output(["git","-C",str(repo),*args],text=True,stderr=subprocess.DEVNULL).strip()
def unique(pairs):
    r={}
    for k,v in pairs:
        if k in r: raise ValueError("duplicate key: "+k)
        r[k]=v
    return r
def validate(r,repo=None):
    if not isinstance(r,dict) or set(r)!={"version","branch","base","commit","paths","checks","claims"} or type(r["version"]) is not int or r["version"]!=1: raise ValueError("receipt shape/version")
    branch=BRANCH.fullmatch(r["branch"]) if isinstance(r["branch"],str) else None
    if not branch or any(not isinstance(r[key],str) or not SHA.fullmatch(r[key]) for key in ("base","commit")) or r["base"]==r["commit"]: raise ValueError("branch or SHA")
    slug=branch[1]
    paths=r["paths"]
    approved=tuple(f"{root}/jarvis4/{slug}/" for root in ("tools","tests","assets","docs/evidence"))
    if not isinstance(paths,list) or not paths or any(not isinstance(p,str) or not p.startswith(approved) or any(x in {"",".",".."} for x in p.split("/")) or any(ord(c)<32 or c=="\\" for c in p) for p in paths) or len(set(paths))!=len(paths): raise ValueError("invalid or duplicate path")
    seen={}
    checks=r["checks"]
    if not isinstance(checks,list) or not checks: raise ValueError("checks required")
    for row in checks:
        if not isinstance(row,dict) or set(row)!={"id","scope","status","evidence"}: raise ValueError("check shape")
        key,scope,status,evidence=(row[k] for k in ("id","scope","status","evidence"))
        if not isinstance(key,str) or not key.strip() or key in seen or not isinstance(scope,str) or scope not in SCOPES or not isinstance(status,str) or status not in STATES or not isinstance(evidence,str) or not evidence.strip(): raise ValueError("invalid check")
        if scope in {"native","device","integrated"} and status!="not_run": raise ValueError("portable receipts cannot substantiate runtime or device claims")
        seen[key]=(scope,status)
    claims=r["claims"]
    if not isinstance(claims,list) or any(not isinstance(c,str) or c not in {"source","local"} for c in claims) or len(set(claims))!=len(claims): raise ValueError("unsupported claim scope")
    for claim in claims:
        group=[status for scope,status in seen.values() if scope==claim]
        if not group or any(status!="passed" for status in group): raise ValueError("unsubstantiated claim: "+claim)
    if repo:
        ref="refs/remotes/origin/"+r["branch"]
        if git(repo,"rev-parse","--verify",ref)!=r["commit"]: raise ValueError("fetched branch SHA mismatch")
        parents = [row[7:] for row in git(repo,"cat-file","-p",r["commit"]).split("\n\n",1)[0].splitlines() if row.startswith("parent ")]
        if parents != [r["base"]]: raise ValueError("unexpected parent")
        diff=git(repo,"diff","--no-renames","--name-status",r["base"],r["commit"])
        actual=list(map(lambda l:l.split("\t",1),diff.splitlines()))
        if any(status!="A" for status,_ in actual) or set(paths)!={path for _,path in actual}: raise ValueError("commit changed-path mismatch")
    return True
if __name__=="__main__":
    p=argparse.ArgumentParser();p.add_argument("receipt");p.add_argument("--repo",required=True);a=p.parse_args()
    try:validate(json.loads(Path(a.receipt).read_text(encoding="utf-8"),object_pairs_hook=unique),a.repo)
    except (ValueError,OSError,subprocess.CalledProcessError) as e:p.exit(1,f"invalid receipt: {e}\n")
    print("Receipt structure, fetched ref, parent and additive paths verified")
