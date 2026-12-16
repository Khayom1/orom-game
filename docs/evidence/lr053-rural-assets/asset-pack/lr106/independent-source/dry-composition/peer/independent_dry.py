#!/usr/bin/env python3
"""Independent byte tree, original-coordinate overlay algebra, default-state and role audit."""
from collections import defaultdict
from dataclasses import dataclass
import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import stat
import subprocess
import sys

BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
BASE_TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
ORIGINAL="0c9a617ddb9370a54f001a933ec18acb758b7b3f"
ORIGINAL_MF="ac49d4be5af92c5657bf055729b1b4654aa895a056d88ff9098156fb5d1b1b8f"
ORIGINAL_RECEIPT="0d2631604174fb91b4d379979493746b51475efc08eec4c57c99885df53d3c42"
DRY_TREE="b1b472070ae2a29816bb6afdd05a7c086d011702"
DRY_MF="6fc736c2921fbd1bb997b100213d634a644345e90d717adc64fe51879300bc0e"
DRY_RECEIPT="24a1b0225e3dbf23ce574b6fbbbdf92d98ca54542c8e62538084d81ea6bbfcfb"
OWNER="7b36ad06126304417e9453978838509971eb0a41"
OWNER_GIT_BLOB="df95e6f63700ec8456396ad9ee928681b8d1f4e0"
NAME_HEAD="69432eaea5f79a9b4d0a1de514861b37e6639320"
NAME_PATCH="4a2393f0927c5e297b86ce9addb2a95358b72a693148f920bc5ffb226c83c94b"
OFFICIAL_NAME_BLOBS={"game/village_identity.gd":"a036ba8cb60570450378e4948ffe9b5afa706be5",
                     "handoff/labels-only.patch":"c5eef9426ee8ccb1e118693470e7f8e420cbed1a",
                     "handoff/presentation-transforms.json":"ffca4455b6efcbb423e5b3aa93069d7e5565d9cc"}
TRAVEL_PATCH="928b16a6f1b47051873ca66f08ee7b05084c256c399d6368e90083cfbf67cfb4"
TRAVEL_MODULE="e0bef3d166534d3a65f11a1009449655ff955e4ae012b5ba356f061acdfa1fb0"
NAME_PEER="3f7de9de5af9d5810a3aaca69821b59c2d28e28f8ba8731205b3008cf7d5bb05"
TRAVEL_PEER="16f0485b338a26d6b459dcccb622d3e5bdf276aa886d23acf16746955c1c495c"
ORIGINAL_PEER="926f5b28e8179face80740250036c8fc7ade20ef5899fe87f18339f14ab97abc"
HYDRATION_PEER="cd84333f647a7c1265f0cbecdeed80d0b477b19cb925618c0ad77667b5d8c32e"
RURAL="game/rural_layout.gd";SHORE="game/shore.gd";IDENTITY="game/village_identity.gd"
VILLAGE="game/village_layout.gd";SETTLEMENT="game/settlement.gd";PHONE="game/phone_ui.gd"
TRAVEL="game/lr106_travel/travel_spine.gd";LEASE="game/lr103_desktop/desktop_lease.gd"
NAMES={RURAL,VILLAGE,SETTLEMENT,PHONE}
ROADS={RURAL,SHORE}
CHANGED=NAMES|ROADS
REQ_MEDIA=("assets/visual/lighting.hdr","assets/visual/ground_diff.jpg","assets/visual/ground_normal.jpg",
           "assets/visual/ground_rough.jpg","assets/visual/rock/rock.glb")
AUTHOR={
    "README.md":"2cd938eaf0cb44701dad6900c8b866f0fae8b863229d837af2197c443df64bef",
    "bundle.lock.json":"bd7f229f26cab6afe27c4ddc5c8a4098b030710f5fc76ff24d9efde9ba2499dc",
    "combined-dry-overlay.patch":"b9464f8f7b448c32d2262f77e90e4356d0d598b58d373c3cdc9101a09ccb1a51",
    "compose.py":"b975fdace6a65ded090f16eeb2232f3e8c548376843d26939846cbe886eaf422",
    "composition-receipt.json":DRY_RECEIPT,
    "composition-tests.json":"87ed13c3a0e73ff1df63c5cde381e06e651d389405e0a09b0f4f004c71bb6df6",
    "test_composition.py":"bcf4772919a97721a450b13cd0f508db261df784dc0fb66b6cbf36f13e535135",
}
ALIASES={
 "sarband":{"display":"Ёҳғанд","stable_map_id":"village","stable_marker_xyz_m":[0,6.5,154],"stable_saved_door_key":"village_doors"},
 "bogiston":{"display":"Чикал","stable_map_id":"bogiston","stable_marker_xyz_m":[-250,34,800],"stable_saved_door_key":"rural_world.doors.bogiston"},
 "chashmasor":{"display":"Дебланд","stable_map_id":"chashmasor","stable_marker_xyz_m":[280,92,1530],"stable_saved_door_key":"rural_world.doors.chashmasor"},
}

class Held(ValueError): pass
checks=[]
def need(x,why):
    if not x:raise Held(why)
def check(label,value):
    need(value,label);checks.append(label)
def refusal(label,fn):
    try: fn()
    except (Held,OSError,subprocess.SubprocessError): checks.append(label)
    else: raise Held("negative expected refusal "+label)
def sha(b):return hashlib.sha256(b).hexdigest()
def oid(kind,b):return hashlib.sha1(f"{kind} {len(b)}\0".encode()+b).hexdigest()
def pathparts(name):
    p=PurePosixPath(name); parts=p.parts
    need(parts and p.as_posix()==name and not p.is_absolute() and
         all(re.fullmatch(r"[A-Za-z0-9_.-]{1,128}",x) and not x.endswith(".")
          and x.casefold() not in {".","..",".git",".godot"} for x in parts),"untrusted source relative path")
    return parts
def read(p,digest=None,cap=12*1024*1024):
    fd=os.open(p,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK)
    try:
        before=os.fstat(fd)
        need(stat.S_ISREG(before.st_mode) and before.st_nlink==1 and 0<=before.st_size<=cap,
             "not unique bounded source file")
        with os.fdopen(os.dup(fd),"rb") as f:b=f.read(cap+1)
        after=os.fstat(fd)
        need(len(b)==before.st_size and (before.st_ino,before.st_dev,before.st_mtime_ns,before.st_ctime_ns)==
             (after.st_ino,after.st_dev,after.st_mtime_ns,after.st_ctime_ns),"nonstationary bytes")
    finally:os.close(fd)
    need(digest is None or sha(b)==digest,"source digest mismatch "+p.name)
    return b,stat.S_IMODE(before.st_mode)
def text(p,h=None):return read(p,h)[0]
def root(p):
    q=p.absolute()
    need(q.resolve(strict=True)==q and q.is_dir(),"aliased project root")
    return q
def payload(base,files):
    base=root(base)
    have={}
    work=[("",base)]
    domains={}
    while work:
        at,p=work.pop()
        for de in os.scandir(p):
            n=at+de.name;pathparts(n)
            need(n.casefold() not in domains,"casefold shadow")
            domains[n.casefold()]=n
            if de.is_dir(follow_symlinks=False):
                work.append((n+"/",Path(de.path)));continue
            need(de.is_file(follow_symlinks=False) and not de.is_symlink(),"nonregular project file")
            b,m=read(Path(de.path));need(m in (0o644,0o755),"unsupported source file mode")
            have[n]=("100644" if m==0o644 else "100755",b)
    need(set(have)==set(files) and set(domains.values())==set(have)|{d.as_posix() for p in have for d in PurePosixPath(p).parents if d.name},
         "missing/extra file or unused directory")
    rows={k:{"bytes":len(b),"mode":m,"sha256":sha(b),"git_blob":oid("blob",b)} for k,(m,b) in sorted(have.items())}
    need(rows==files,"source filesystem bytes/modes differ from manifest")
    return have
def git_tree(mapping):
    parents=defaultdict(list)
    dirs={""}
    for name,(mode,b) in mapping.items():
        p=PurePosixPath(name); parent=p.parent.as_posix()
        if parent==".":parent=""
        parents[parent].append((p.name,False,mode,oid("blob",b)))
        dirs.update("" if d.as_posix()=="." else d.as_posix() for d in p.parents)
    results={}
    for d in sorted(dirs,key=lambda name: (name.count("/")+(1 if name else 0),name),reverse=True):
        listing=sorted(parents[d],key=lambda e:(e[0]+("/" if e[1] else "")).encode("ascii"))
        raw=b"".join((mode+" "+name+"\0").encode()+bytes.fromhex(h) for name,_,mode,h in listing)
        results[d]=oid("tree",raw)
        if d:
            p=PurePosixPath(d)
            q=p.parent.as_posix()
            parents["" if q=="." else q].append((p.name,True,"40000",results[d]))
    return results[""]

def snapshot(a):
    up=root(a.parent);dur=root(a.root/"dry-project-v1")
    check("canonical_parent_three_entries",{p.name for p in up.iterdir()}=={"project","source-manifest.json","assembly-receipt.json"})
    check("canonical_dry_uses_distinct_metadata_names",{p.name for p in dur.iterdir()}==
          {"project","dry-source-manifest.json","dry-composition-receipt.json"})
    om=json.loads(text(up/"source-manifest.json",ORIGINAL_MF))
    dm=json.loads(text(dur/"dry-source-manifest.json",DRY_MF))
    ore=json.loads(text(up/"assembly-receipt.json",ORIGINAL_RECEIPT))
    dre=json.loads(text(dur/"dry-composition-receipt.json",DRY_RECEIPT))
    source=payload(up/"project",om["files"])
    dry=payload(dur/"project",dm["files"])
    check("source_tree_original_modes_and_raw_blobs_835",len(source)==835 and sum(len(b) for _,b in source.values())==23822169
          and git_tree(source)==om["tree"]==ore["stage_tree"]==ORIGINAL)
    check("source_tree_dry_modes_and_raw_blobs_836",len(dry)==836 and sum(len(b) for _,b in dry.values())==23827765
          and git_tree(dry)==dm["tree"]==dre["dry_tree"]==DRY_TREE and "dry source" in dm["role"])
    check("unchanged_parent_source_only_versus_dry_role",ore["source_only"] is True and ore["default_entry_changed"] is False
          and ore["desktop_continue_terminal_hold"] and ore["managed_writer_admitted"] is False
          and all(dre[x] is False for x in ("runtime_activation","godot_run","real_profile_access",
                  "device_apk_ci_or_remote_write","old_roster_or_other_world_merges","native_authority")))
    check("exact_one_addition_and_five_modified_sources_no_deletions",
          set(source)<=set(dry) and set(dry)-set(source)=={TRAVEL} and
          {p for p in source if source[p]!=dry[p]}==CHANGED and all(source[p][0]==dry[p][0] for p in source))
    return source,dry,dre

@dataclass(frozen=True)
class Atom:
    origin: str
    seq: int
    value: bytes
@dataclass(frozen=True)
class Hunk:
    start: int
    pre: int
    result_start: int
    result_count: int
    rows: tuple
@dataclass(frozen=True)
class Receipt:
    target: str
    added_file: bool
    before: tuple
    after: tuple

hunk_re=re.compile(rb"@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@(?: [^\r\n]*)?\n")
def parse(data,expected,allowed_new=()):
    lines=data.splitlines(keepends=True);i=0;sections={}
    while i<len(lines):
        diff=None
        if lines[i].startswith(b"diff --git "):
            diff=lines[i][len(b"diff --git "):].rstrip(b"\n").split(b" ");i+=1
            need(len(diff)==2,"malformed diff pair")
        need(i+1<len(lines) and lines[i].startswith(b"--- ") and lines[i+1].startswith(b"+++ b/"),"uncanonical unified patch header")
        old=lines[i][4:].decode().rstrip("\n"); new=lines[i+1][6:].decode().rstrip("\n")
        pathparts(new);need(new in expected and new not in sections,"unknown or duplicate patch target")
        add=old=="/dev/null"
        need((old=="a/"+new and new not in allowed_new) or (add and new in allowed_new),"incorrect existing/addition target")
        if diff:need(diff==[b"a/"+new.encode(),b"b/"+new.encode()],"mismatched diff pair")
        i+=2;hunks=[]
        while i<len(lines) and lines[i].startswith(b"@@"):
            m=hunk_re.fullmatch(lines[i]);need(m is not None,"bad hunk header")
            oldstart,oldn,newstart,newn=(int(n) if n is not None else 1 for n in m.groups())
            i+=1;counts=[0,0];rows=[]
            while counts[0]<oldn or counts[1]<newn:
                need(i<len(lines) and lines[i][:1] in (b"-",b"+",b" "),"malformed hunk")
                r=lines[i];k=r[:1];v=r[1:];i+=1
                counts[0]+=k!=b"+";counts[1]+=k!=b"-";rows.append((k,v))
            need(tuple(counts)==(oldn,newn) and (oldn>0 or (add and oldstart==0 and not hunks)),"hunk line counts not exact")
            hunks.append(Hunk(oldstart,oldn,newstart,newn,tuple(rows)))
        need(hunks,"missing hunk for patch target")
        sections[new]=(add,hunks)
    need(set(sections)==expected,"omitted patch target")
    return sections

def initial(source):
    return {k:tuple(Atom("base",i,line) for i,line in enumerate(source[k][1].splitlines(keepends=True),1)) for k in CHANGED}
def apply(state,layer,key,parent):
    updated=dict(state);receipts=[]
    for path,(add,hunks) in layer.items():
        if add:
            need(path not in updated,"already contains additive source")
            prior=()
        else:
            need(path in updated,"missing true original input")
            prior=updated[path]
        delta=0
        for hunk_no,h in enumerate(hunks):
            must_offset=h.start+delta if not add else 1
            need(h.result_start==must_offset,"invalid formal baseline-position hunk header")
            before_lines=tuple(line for label,line in h.rows if label!=b"+")
            indices=range(h.start,h.start+h.pre)
            before=tuple(Atom("base",i,line) for i,line in zip(indices,before_lines))
            original=tuple(parent[path][1].splitlines(keepends=True)[h.start-1:h.start-1+h.pre]) if not add else ()
            need(original==before_lines,"hunk does not have exact absolute original preimage")
            if before:
                starts=[i for i,a in enumerate(prior) if a==before[0]]
                need(len(starts)==1,"attached hunk lacks exact original coordinate anchor")
                start=starts[0]
                need(prior[start:start+len(before)]==before,"a prior overlay or source relocation touches exact context")
            else:
                start=0
            j=0
            after=[]
            for i,(label,line) in enumerate(h.rows):
                if label==b" ":
                    after.append(before[j]);j+=1
                elif label==b"-":
                    j+=1
                else:
                    after.append(Atom(key,hunk_no*10000+i,line))
            aft=tuple(after)
            need(after and len(aft)==h.result_count and j==len(before),"unreadable result interval")
            prior=prior[:start]+aft+prior[start+len(before):]
            receipts.append(Receipt(path,add,before,aft))
            delta+=len(after)-len(before)
        updated[path]=prior
    return updated,receipts

def reverse(state,receipt):
    out=dict(state)
    for edit in receipt[::-1]:
        need(edit.target in out,"array missing for inverse")
        a=out[edit.target]
        hits=[i for i,item in enumerate(a) if item==edit.after[0] and a[i:i+len(edit.after)]==edit.after]
        need(len(hits)==1,"inverse refuses an unperformed or subsequently drifted edit")
        x=hits[0]
        restored=a[:x]+edit.before+a[x+len(edit.after):]
        if edit.added_file:
            need(not restored,"added file now contains mixed bytes")
            del out[edit.target]
        else:out[edit.target]=restored
    return out
def full(source,line_files,extra=None):
    p=dict(source)
    for f,atoms in line_files.items():p[f]=(p[f][0] if f in p else "100644",b"".join(a.value for a in atoms))
    if extra is not None:p[TRAVEL]=("100644",extra)
    return p

def public_preimages(git_dir,source):
    env={"PATH":os.defpath,"LC_ALL":"C","GIT_ALLOW_PROTOCOL":"","GIT_CONFIG_NOSYSTEM":"1",
         "GIT_CONFIG_GLOBAL":"/dev/null","GIT_NO_REPLACE_OBJECTS":"1","GIT_NO_LAZY_FETCH":"1",
         "GIT_OPTIONAL_LOCKS":"0","GIT_TERMINAL_PROMPT":"0"}
    def run(*p):
        return subprocess.check_output(["git","--git-dir="+str(root(git_dir)),*p],env=env,timeout=15,stderr=subprocess.PIPE)
    check("immutable_public_commit_raw_root_matches_90",run("cat-file","commit",BASE).startswith(("tree "+BASE_TREE+"\n").encode()))
    result={}
    for file in sorted(CHANGED):
        pinned=run("rev-parse",BASE+":"+file).decode().strip()
        b=run("cat-file","blob",pinned)
        need(b==source[file][1] and oid("blob",b)==pinned,"stage inherited modified patch target "+file)
        result[file]=pinned
    check("all_five_stage_patch_targets_are_exact_90_objects",len(result)==5)
    return result

def compose(a,source,dry):
    name_raw=text(a.names/"handoff/labels-only.patch",NAME_PATCH)
    travel_raw=text(a.travel/"patch/lr106-travel-spine.patch",TRAVEL_PATCH)
    mod=text(a.travel/TRAVEL,TRAVEL_MODULE)
    combined=text(a.root/"source-composition-v1/combined-dry-overlay.patch",AUTHOR["combined-dry-overlay.patch"])
    alias=text(a.names/IDENTITY,"b35f32848abcc903dfba5b33d0c4fd880852e2a6d4c027df93dfa91dc45852b3")
    check("exact_long_term_identity_module_shared_no_reimport",source[IDENTITY]==dry[IDENTITY] and dry[IDENTITY][1]==alias)
    for n,h in OFFICIAL_NAME_BLOBS.items():
        check("official_naming_cut_contents_object_"+n,oid("blob",text(a.names/n))==h)
    canonical=public_preimages(a.stock_git,source)
    nam=parse(name_raw,NAMES);tra=parse(travel_raw,ROADS);combo=parse(combined,CHANGED|{TRAVEL},{TRAVEL})
    start=initial(source)
    named,rev_n=apply(start,nam,"name",source)
    traveled,rev_t=apply(start,tra,"travel",source)
    nm_then_tr,right=apply(named,tra,"travel",source)
    tr_then_nm,left=apply(traveled,nam,"name",source)
    check("original_coordinate_line_ids_commute_not_just_bytes",nm_then_tr==tr_then_nm)
    check("two_independent_compositions_equal_all_836_physical_files",full(source,nm_then_tr,mod)==full(source,tr_then_nm,mod)==dry)
    check("inverse_both_orders_restore_all_835_bytes_and_git_tree",
          reverse(reverse(nm_then_tr,right),rev_n)==reverse(reverse(tr_then_nm,left),rev_t)==start
          and full(source,reverse(reverse(nm_then_tr,right),rev_n))==source and git_tree(full(source,start))==ORIGINAL)
    united,u=apply(start,combo,"combined",source)
    check("third_combined_delta_compares_to_full_physical_and_reverses_exact",full(source,united)==dry and reverse(united,u)==start)
    refusal("patch_path_alias_rejected",lambda:parse(travel_raw.replace(b"+++ b/game/shore.gd",b"+++ b/game//shore.gd",1),ROADS))
    refusal("unsafe_parent_traversal_rejected",lambda:pathparts("game/../shore.gd"))
    x=tra[SHORE][1][0].start-1
    shifted={**start,SHORE:start[SHORE][:x]+(Atom("changed",x,b"changed exact owned context\n"),)+start[SHORE][x+1:]}
    refusal("context_intersecting_mutation_not_fuzzy",lambda:apply(shifted,tra,"travel",source))
    refusal("same_names_layer_replay_refused",lambda:apply(named,nam,"name",source))
    refusal("same_travel_layer_replay_refused",lambda:apply(traveled,tra,"travel",source))
    refusal("already_existing_combined_addition_refused",lambda:apply(united,combo,"combined",source))
    refusal("reverse_of_unapplied_layer_refused",lambda:reverse(start,rev_t))
    drift={**united,TRAVEL:united[TRAVEL]+(Atom("outside",0,b"foreign tail\n"),)}
    refusal("inverse_cannot_retire_added_file_with_foreign_tail",lambda:reverse(drift,u))
    return full(source,named),{
      "names_only_git_tree":git_tree(full(source,named)),"travel_only_git_tree":git_tree(full(source,traveled,mod)),
      "shared_rural_git_blob":oid("blob",dry[RURAL][1]),"five_old_public_blobs":canonical,
      "combined_line_delta_close_checks":len(u),"both_orders_full_equivalence":True,"exact_rollback_both_orders":True,
    }

def function(s,k):
    pattern=r"(?m)^(?:static )?func "+re.escape(k)+r"\([^\n]*\n"
    m=re.search(pattern,s);need(m is not None,"missing function "+k)
    d=s[m.start():]
    q=re.search(r"(?m)^(?:static )?func ",d[1:])
    return d[:1+q.start()] if q else d

def project_alias(src,name,params,constants):
    body=function(src,name).split("\n",1)[1]
    good=[l for l in body.rstrip().splitlines() if l.strip()]
    need(all(re.fullmatch(r'\t+(?:if site_id == "[a-z]+":|return (?:[A-Z_]+(?: \+ "[^"]+")?|""|fallback))',l) for l in good),
         "unexpected naming evaluator grammar")
    env={"__builtins__":{},**constants}
    exec(compile("def checked("+params+"):\n"+"\n".join(good)+"\n","<exact pinned display source>","exec"),env)
    return env["checked"]

def semantic_checks(a,source,dry,names_only,receipt):
    old={p:source[p][1].decode() for p in CHANGED|{LEASE,"game/world_save.gd","game/rural_world.gd","game/main.gd","game/model.gd"}}
    now={p:dry[p][1].decode() for p in CHANGED|{LEASE,IDENTITY,TRAVEL,"game/phone_map.gd"}}
    peer=json.loads(text(a.name_peer,NAME_PEER))
    tr=json.loads(text(a.travel_peer,TRAVEL_PEER))
    up=json.loads(text(a.stage_peer,ORIGINAL_PEER))
    hydr=json.loads(text(a.hydration,HYDRATION_PEER))
    check("accepted_owner_map_matches_accepted_name_peer",receipt["owner_name_map"]==ALIASES and
          {r["stable_site"]:{"display":r["display_exact"],"stable_map_id":r["stable_phone_tag"],
                              "stable_marker_xyz_m":r["world_marker"],"stable_saved_door_key":r["save_key"]}
           for r in peer["owner_mapping"]}==ALIASES)
    check("other_independent_peers_are_source_not_native_runtime",
          tr["frozen_sha256"]=="403ad4256ef91be3d1242eceb72b1dcc1b7224aa76d9ccf77dcad3fa66175bf6"
          and tr["actual_native_or_operator_activity"] is False and tr["stock_terrain_and_label_patch_equivalence"]
          and up["native"] is False and up["engine_executed"] is False)
    ids={k:v for k,v in re.findall(r'(?m)^const (SARBAND|BOGISTON|CHASHMASOR) := "([^"]+)"$',now[IDENTITY])}
    disp=project_alias(now[IDENTITY],"display_name","site_id",ids)
    sign=project_alias(now[IDENTITY],"service_sign","site_id,fallback",ids)
    for k,val in ALIASES.items():
        check("literal_alias_display_"+k,disp(k)==val["display"] and sign(k,"untouched").startswith(val["display"]+"\n"))
        check("display_never_reused_as_saved_route_id_"+k,disp(val["display"])=="" and sign(val["display"],"fallback")=="fallback")
    check("untouched_main_phone_map_and_both_save_providers",
          all(source[x]==dry[x] for x in ("project.godot","game/main.tscn","game/main.gd","game/phone_map.gd",
                                          "game/world_save.gd","game/rural_world.gd","game/model.gd")))
    check("old_phone_action_and_stable_map_targets_exact",
          'run/main_scene="res://game/main.tscn"' in dry["project.godot"][1].decode()
          and "_map.destination=id;_map.follow=false;_map.center=lives.sites[id].center" in now[PHONE]
          and "VillageIdentity.display_name(id)" in now[PHONE]
          and "Rural.road_path(_route_from, _route_to)" in now["game/phone_map.gd"])
    check("actual_label_constructor_is_a_display_not_collision_entity",
          "Label3D.new()" in function(old["game/model.gd"],"sign_text") and
          not re.search("Collision|StaticBody|add_to_group",function(old["game/model.gd"],"sign_text")) and
          'VillageIdentity.service_sign(site_id,service_name)' in function(now[SETTLEMENT],"_build_teahouse"))
    check("rural_keys_and_authored_centers_stable",
          all(re.search(r'\{"id":"'+k+r'","name":[^,]+,"center":Vector2\('+re.escape(str(x)+","+str(z))+r'\),"level":'+re.escape(str(float(y))),
                        s) for k,(x,y,z) in ((k,v["stable_marker_xyz_m"]) for k,v in ALIASES.items() if k!="sarband")
              for s in (old[RURAL],now[RURAL]))
          and all('{"id":"village", "name":' in s and '"position":Vector3(0,LEVEL,154)' in s for s in (old[VILLAGE],now[VILLAGE])))
    check("default_off_is_an_actually_uncalled_bounded_arm",
          re.search(r'(?m)^static var _armed := false$',now[TRAVEL]) is not None
          and sum(raw.count(b"arm_before_scene(") for k,(m,raw) in dry.items() if k.startswith("game/") and k.endswith(".gd"))==1
          and now[TRAVEL].count("_armed = true")==1 and "return []" in function(now[TRAVEL],"surveyed_graph")
          and "_armed" in function(now[TRAVEL],"is_armed"))
    for p,fn in ((SHORE,"open_ground"),(SHORE,"surface"),(RURAL,"road_sample")):
        base=function(old[p],fn)
        derivative=function(now[p],fn)
        diff=[l for l in derivative.splitlines(keepends=True) if "TravelSpine.is_armed()" not in l]
        check("default_off_original_predicate_byte_match_"+fn,"".join(diff)==base)
    for p,funcs in ((SHORE,("height","normal","track_distance","build_land")),
                    (RURAL,("height","normal","_landform","bridge_deck","walk_height","road_path","points"))):
        for fn in funcs:
            n=function(names_only[p][1].decode(),fn)
            g=function(now[p],fn)
            check("stock_geometry_map_functions_unchanged_"+str(p)+"_"+fn,n.rstrip()==g.rstrip())
    check("survey_graph_not_added_to_existing_router_while_off",
          "TravelSpine.surveyed_graph(ROADS) if TravelSpine.is_armed() else []" in function(now[RURAL],"lr106_surveyed_graph")
          and 'TravelSpine' not in function(now[RURAL],"road_path")
          and sum(raw.count(b"lr106_surveyed_graph(") for k,(m,raw) in dry.items() if k.startswith("game/") and k.endswith(".gd"))==1)
    m=re.search(r"(?s)const CRITICAL := \[(.*?)\]\n",old[LEASE]);need(m is not None,"missing Stage3 critical")
    exact=re.findall(r'"([^"]+)"',m[1])
    check("twenty_exact_installer_critical_bits_remain_byte_equal",len(set(exact))==len(exact)==20 and all(source[k]==dry[k] for k in exact))
    check("mandatory_visual_five_missing_with_exact_main_quit_path",
          all(f not in source and f not in dry for f in REQ_MEDIA) and hydr["startup_main_missing_code_2"]==list(REQ_MEDIA)
          and hydr["native_ready"] is False and hydr["real_output_bytes_verified"] is False
          and 'ResourceLoader.exists(VISUAL+name)' in old["game/main.gd"] and "get_tree().quit(2)" in old["game/main.gd"]
          and "assets/characters/player_arms.glb" not in dry and not any(n.startswith(".godot/") or n.endswith(".import") and n not in source for n in dry))
    check("no_extra_product_lanes_or_runner_in_dry",
          sorted(k for k in dry if k.startswith(("game/lr106_","assets/lr106_","qa/lr106_")))==[TRAVEL]
          and "qa/desktop_new_fixture.gd" not in dry)
    manifest_root=a.root/"dry-project-v1"
    check("actual_packaging_denies_exact_native_lease_namespace_without_guessing_valid_token",
          not str(manifest_root/"project").endswith("/orom-managed-desktop-source/project") and
          manifest_root.parent.parent!=Path("/tmp") and
          not (manifest_root/"assembly-receipt.json").exists() and not (manifest_root/"source-manifest.json").exists()
          and 'path.ends_with("/orom-managed-desktop-source/project")' in function(now[LEASE],"_candidate_root")
          and 'contents.get("schema")!="orom.lr103.exact-managed-desktop-source/1"' in function(now[LEASE],"_check_initial_candidate")
          and 'continue_proof_sha256.is_empty()' in function(now[LEASE],"open_from_desktop"))
    args=["--stage-peer",str(a.stage_peer),"--hydration-source",str(a.hydration)]
    vf=a.fixture_verifier
    check("current_graphical_source_verifier_exact_reviewed_bytes",
          sha(text(vf))=="9fa3520660e5987b55244caf0c63821501a4f6e07d5aefbde2b7d9aefa128e1f")
    def run(case,p):
        # Only source manifest verifier calls; never a runtime launcher and don't make a fake lease.
        return subprocess.run([sys.executable,"-IB",str(vf),case,"--stage",str(p),*args],check=False,
                              capture_output=True,timeout=16)
    p=run("source-check",a.parent)
    check("graphical_fixture_source_check_reference_positive",p.returncode==0 and json.loads(p.stdout)["native_accepted"] is False)
    p=run("source-check",manifest_root)
    check("graphical_fixture_refuses_dry_stage_despite_20_matching_critical_paths",p.returncode==1 and b"not an exact source-only stage root" in p.stderr)
    p=run("admission",manifest_root)
    check("graphical_fixture_native_admission_does_not_accept_dry_role",p.returncode==1 and b"not an exact source-only stage root" in p.stderr)
    return {
       "identities":ALIASES,"sha256_unchanged_installer_critical_paths":{k:sha(dry[k][1]) for k in exact},
       "five_missing_images_or_mesh":list(REQ_MEDIA),"mac_native_android_or_input":False,
       "exact_runtime_lease_candidate":False,"new_assets_hydrated":False,"presentation_effects_default_on_in_dry_source":True,
       "travel_call_site_in_game":False,"existing_route_provider_changed":False
    }

def main():
    p=argparse.ArgumentParser(description=__doc__)
    for s in ("root","parent","stock-git","names","name-peer","travel","travel-peer","stage-peer","hydration","fixture-verifier"):
        p.add_argument("--"+s,type=Path,required=True)
    a=p.parse_args()
    source,dry,receipt=snapshot(a)
    author=root(a.root/"source-composition-v1")
    check("exact_author_frozen_allowlist",{x.name for x in author.iterdir()}==set(AUTHOR) and
          sum(len(text(author/f,h)) for f,h in AUTHOR.items())==65348)
    check("packaged_dry_receipt_matches_private_physical_receipt",
          text(author/"composition-receipt.json",DRY_RECEIPT)==text(a.root/"dry-project-v1/dry-composition-receipt.json",DRY_RECEIPT))
    names_only,proof=compose(a,source,dry)
    m=semantic_checks(a,source,dry,names_only,receipt)
    final_old,final_dry,_=snapshot(a)
    check("original_and_dry_full_before_after_exact_without_real_edits",final_old==source and final_dry==dry)
    report={
       "schema":"orom.lr106.independent-first-dry-composition-peer/1",
       "verdict":"EXACT_DRY_SOURCE_COMPOSITION_ACCEPTED_ONLY_NOT_NATIVE_OR_TRAVEL_ACTIVATED",
       "owner_request_commit":OWNER,"owner_ledger_git_blob":OWNER_GIT_BLOB,"accepted_public_name_source":NAME_HEAD,
       "three_installed_name_official_contents_blob_readbacks":OFFICIAL_NAME_BLOBS,
       "baseline_public_commit":BASE,"baseline_public_tree":BASE_TREE,
       "parent":{"tree":ORIGINAL,"files":len(source),"bytes":sum(len(b) for _,b in source.values()),"manifest_sha256":ORIGINAL_MF},
       "dry":{"tree":DRY_TREE,"files":len(dry),"bytes":sum(len(b) for _,b in dry.values()),
               "manifest_sha256":DRY_MF,"receipt_sha256":DRY_RECEIPT,"changed_existing":sorted(CHANGED),"added":[TRAVEL]},
       "author_allowlist_sha256":AUTHOR,"independent_line_algebra":proof,"semantics_and_gate":m,
       "checks":sorted(set(checks)),"native_engine_or_loader_started":False,"apk_ci_or_remote_write":False,
       "read_real_profile":False,"traveler_or_world_join_observed":False,
    }
    print(json.dumps(report,sort_keys=True,indent=2,ensure_ascii=False))
    return 0

if __name__=="__main__":
    try:
        raise SystemExit(main())
    except (Held,OSError,subprocess.SubprocessError,KeyError,TypeError,ValueError) as e:
        print("REFUSED:",e,file=sys.stderr)
        raise SystemExit(1)

