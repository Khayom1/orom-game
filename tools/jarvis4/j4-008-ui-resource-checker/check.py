import argparse,json,re,subprocess
BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
SURFACES=("game/main.tscn","game/settings_panel.gd","game/phone_ui.gd","game/phone_map.gd","game/touch_controls.gd")
RESOURCE=re.compile(r'(?:^|\W)(?:load|preload)\(\s*"res://([^"]+)"\s*\)')
ATTR=re.compile(r'(\w+)="([^"]*)"')
def gd(text):
    results=[]
    for n,row in enumerate(text.splitlines(),1):
        if row.lstrip().startswith("#"):continue
        for match in RESOURCE.finditer(row):results.append((n,match[1]))
    return results
def scene(text,exists):
    errors=[];external={};local={};nodes=set();seen_root=False;uses=[]
    for n,row in enumerate(text.splitlines(),1):
        if row.startswith(";"):continue
        a=dict(ATTR.findall(row))
        if row.startswith("[ext_resource "):
            i=a.get("id");p=a.get("path","")
            if not i or i in external:errors.append((n,"missing/duplicate external id",i))
            external[i]=p
            if p.startswith("res://") and not exists(p[6:]):errors.append((n,"missing resource",p))
        if row.startswith("[sub_resource "):
            i=a.get("id")
            if not i or i in local:errors.append((n,"missing/duplicate subresource id",i))
            local[i]=True
        if row.startswith("[node "):
            parent=a.get("parent");name=a.get("name")
            if not name:errors.append((n,"missing node name",name));continue
            if parent is None:
                if seen_root:errors.append((n,"duplicate root",name))
                seen_root=True;nodes.add(".")
            elif "instance" not in row and "index" not in a:
                if parent not in nodes:errors.append((n,"missing static parent",parent))
                node=name if parent=="." else parent+"/"+name
                if node in nodes:errors.append((n,"duplicate node path",node))
                nodes.add(node)
        for kind,i in re.findall(r'(ExtResource|SubResource)\("([^"]+)"\)',row):uses.append((n,kind,i))
    for n,kind,i in uses:
        if i not in (external if kind=="ExtResource" else local):errors.append((n,"undeclared resource id",i))
    return errors
def inspect(repo):
    def git(*args):return subprocess.check_output(["git","-C",repo,*args],text=True)
    tracked=set(git("ls-tree","-r","--name-only",BASE).splitlines())
    results=[]
    for path in SURFACES:
        data=git("show",BASE+":"+path)
        if path.endswith(".tscn"):
            findings=scene(data,tracked.__contains__);checked=len(re.findall(r'(?:ExtResource|SubResource)\(',data))
        else:
            refs=gd(data);checked=len(refs)
            findings=[(n,"missing resource",p) for n,p in refs if p not in tracked]
        results.append(dict(path=path,reference_uses=checked,findings=findings))
    return dict(baseline=BASE,results=results,not_verified=["dynamic resource strings", "runtime nodes, inherited/instanced node paths", "runtime-generated directories", "Godot engine loading"])
if __name__=="__main__":
    parser=argparse.ArgumentParser();parser.add_argument("--repo",default=".");a=parser.parse_args()
    r=inspect(a.repo);print(json.dumps(r,indent=2));raise SystemExit(any(x["findings"] for x in r["results"]))
