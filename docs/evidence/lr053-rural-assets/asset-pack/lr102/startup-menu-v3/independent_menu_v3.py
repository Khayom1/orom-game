#!/usr/bin/env python3
"""Restricted source-to-reference replay of pure startup_flow.gd; no Godot/engine invocation."""
import argparse
import ast
from copy import deepcopy
import hashlib
import io
import ipaddress
import json
from pathlib import Path
import re
import subprocess
import sys
import tokenize

BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
ADAPTER_12="2ed9bea347e782d2489d6d66cb9dd627f957f2bc290fa1b0ec66267242192a27"


def need(ok, message):
    if not ok: raise ValueError(message)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def git(raw):
    return hashlib.sha1(f"blob {len(raw)}\0".encode()+raw).hexdigest()


class GString(str):
    def is_empty(self):return not self
    def length(self):return len(self)
    def strip_edges(self):return GString(self.strip())
    def left(self,n):return GString(self[:n])
    def contains(self,part):return part in self
    def __mod__(self,other):return GString(str.__mod__(self,other))
    def __add__(self,other):return GString(str.__add__(self,other))


class GArray(list):
    def size(self):return len(self)
    def is_empty(self):return not self


class GDict(dict):
    def get(self,k,default=None):return wrap(super().get(k,default))
    def has(self,k):return k in self
    def size(self):return len(self)
    def is_empty(self):return not self
    def merge(self,x):
        for k,v in x.items():
            if k not in self:self[k]=v
    def __setitem__(self,k,v):super().__setitem__(k,wrap(v))


def wrap(x):
    if type(x) is dict:return GDict((k,wrap(v)) for k,v in x.items())
    if type(x) is list:return GArray(map(wrap,x))
    if type(x) is str:return GString(x)
    return x


def gis(x,typ):
    return type(x) is typ


def funcs(source):
    return dict((m[1],m[0]) for m in re.finditer(
        r"(?m)^(?:static )?func (\w+)\(.*?(?=^(?:static )?func |\Z)",source,re.S|re.M))


def parse_spec(source):
    return wrap(json.loads(re.search(r'const SPEC_JSON := """\s*([\s\S]*?)\s*"""',source)[1]))


def flow_from_source(source,spec):
    # The flow is pure UI intent/representation. Late network and disk side effects are not emulated.
    need(not re.search(r'@rpc|FileAccess|DirAccess|OS\.|SceneTree|HTTPRequest|\.emit\(|load\(',
                        source.replace('preload(','')),"non-pure flow")
    logical=[]
    text=""
    depth=0
    for line in source.splitlines():
        if not text:
            text=line
        else:
            text+=" "+line.strip()
        body=re.sub(r'"[^"]*"',"",line.split("#",1)[0])
        depth+=sum(body.count(x) for x in "([{")-sum(body.count(x) for x in ")]}")
        if depth==0 and not line.rstrip().endswith("\\"):
            logical.append(text.replace("\\ "," "))
            text=""
    need(not text and depth==0,"unclosed expression")
    fields={};defs={};current=None;matches={}
    for line in logical:
        if not line.strip() or line.lstrip().startswith("#") or line.startswith(("extends ","const ")):
            continue
        if line.startswith("var "):
            m=re.fullmatch(r"var (\w+)(?:\s*:\s*[\w\[\]]+)?\s*:?=\s*(.*)",line)
            need(m is not None,"unsupported field "+line)
            fields[m[1]]=m[2]
            continue
        if m:=re.fullmatch(r"func (\w+)\((.*)\) -> \w+:",line):
            name,parameters=m.groups();params=[]
            for a in parameters.split(",") if parameters else []:
                q=re.fullmatch(r"\s*(\w+):\s*[\w\[\]]+(?:\s*=\s*(.*))?\s*",a)
                need(q is not None,"unsupported parameter "+a)
                params.append(q[1]+("="+q[2] if q[2] else ""))
            defs[name]=(params,[])
            current=name
            matches={}
            continue
        if not line.startswith("\t") or current is None:
            raise ValueError("unknown flow line "+line)
        ind=len(line)-len(line.lstrip("\t"))
        raw=line[ind:]
        if m:=re.fullmatch(r"var (\w+)(?:\s*:\s*[\w\[\]]+)?\s*:?=\s*(.*)",raw):
            raw=m[1]+" = "+m[2]
        raw=re.sub(r"^for (\w+): [\w\[\]]+ in ",r"for \1 in ",raw)
        if raw.startswith("match "):
            matches[ind]=True
            if not raw.endswith(":"):raw+=":"
        elif matches.get(ind-1) and re.match(r'^(?:"[^"]+"|_)(?:,"[^"]+")*:',raw):
            k,tail=raw.split(":",1)
            raw="case "+k.replace(","," | ")+":"+tail
        elif not raw.startswith("case "):
            matches={k:v for k,v in matches.items() if k<ind-1}
        defs[current][1].append((ind,raw))

    class Spec:
        def __init__(self):
            self.spec=spec
        def transitions(self,page,event):
            return wrap(spec["transitions"].get(page,{}).get(event,""))
        def bounded_room_name(self,name):
            return wrap(name.strip()[:24] or "Меҳмон")
        def local_endpoint(self,address,port):
            if type(port) is not int or not 1024<=port<=65535:return False
            try:
                p=ipaddress.IPv4Address(address)
                return any(p in ipaddress.IPv4Network(subnet) for subnet in
                           ("127.0.0.0/8","10.0.0.0/8","192.168.0.0/16","172.16.0.0/12","169.254.0.0/16"))
            except ValueError:
                return False

    members=set(fields)|set(defs)
    names={"true":"True","false":"False","str":"GString","mini":"min","maxi":"max",
           "String":"GString","Array":"GArray","Dictionary":"GDict","null":"None"}
    def expr(raw, scoped):
        raw=re.sub(r'([a-zA-Z_]\w*(?:\.get\("[^"]+"\)|\["[^"]+"\])?) is (String|Array|Dictionary|int|bool)\b',
                   r"gis(\1,\2)",raw)
        raw=re.sub(r'%\s*\[([^\[\]]+)\]',r'% (\1)',raw)
        prev="";tokens=[]
        for t in tokenize.generate_tokens(io.StringIO(raw).readline):
            name=t.string
            if t.type==tokenize.NAME and prev!=".":
                name="self."+name if name in scoped else names.get(name,name)
            tokens.append((t.type,name))
            prev=t.string
        return tokenize.untokenize(tokens).rstrip()
    out=["class SourceFlow:","    def __init__(self):"]
    for field,value in fields.items():
        x="Spec()" if value=="PolicyScript.new()" else expr(value,set())
        out.append("        self."+field+" = "+x)
    for method,(args,body) in defs.items():
        head=",".join(["self",*args])
        out.append("    def "+method+"("+head+"):")
        declared={a.split("=",1)[0] for a in args}
        declared.update(m[1] for _,r in body if (m:=re.match(r"for (\w+) in ",r)))
        declared.update(m[1] for _,r in body if (m:=re.match(r"(\w+)\s*=",r)) and m[1] not in members)
        for level,raw in body:
            out.append(" "*(4*(level+1))+expr(raw,members-declared))
    tree=ast.parse("\n".join(out))
    banned=(ast.Import,ast.ImportFrom,ast.With,ast.Try,ast.Global,ast.Nonlocal,ast.Lambda,ast.SetComp)
    need(not any(isinstance(n,banned) or
                 isinstance(n,ast.Attribute) and n.attr.startswith("__") or
                 isinstance(n,ast.Name) and n.id.startswith("__") for n in ast.walk(tree)),
         "unexpected translated syntax")
    class Rewrap(ast.NodeTransformer):
        def transform(self,n):
            return ast.copy_location(ast.Call(func=ast.Name(id="wrap",ctx=ast.Load()),args=[self.generic_visit(n)],keywords=[]),n)
        def visit_MatchValue(self,n):return n
        def visit_Dict(self,n):return self.transform(n)
        def visit_List(self,n):return self.transform(n)
        def visit_Constant(self,n):
            if type(n.value) is str:return self.transform(n)
            return n
    gl={"wrap":wrap,"GString":GString,"GArray":GArray,"GDict":GDict,"Spec":Spec,"gis":gis,
        "__name__":"reviewed_source_flow","__builtins__":{"__build_class__":__build_class__,"range":range,
                  "int":int,"bool":bool,"min":min,"max":max}}
    exec(compile(ast.fix_missing_locations(Rewrap().visit(tree)),"<restricted menu flow>","exec"),gl)
    return gl["SourceFlow"]


def verify_source(root,ref):
    d=json.loads((root/"integration/lr099_startup_handoff.json").read_bytes())
    need(d["base_commit"]==BASE and d["base_tree"]==TREE and not d["active_runtime"] and not d["tested_native"],
         "wrong base or unverified runtime claim")
    require_add={"README.md","source-receipt.json","integration/lr099_startup_handoff.json",*d["overlay_adds"]}
    raw={r:(root/r).read_bytes() for r in require_add}
    for r,s in d["overlay_adds"].items():
        need(sha(raw[r])==s and not (root/r).is_symlink(),"authored file changed")
    for r,s in d["exact_public_preimages"].items():
        a=(ref/r).read_bytes()
        need((len(a),git(a),sha(a))==(s["bytes"],s["git_blob"],s["sha256"]) and not (root/r).exists(),r)
    return d,raw


def settings_layout(root,ref,policy,menu,flow,store):
    expect=json.loads(re.search(r"^var settings := (\{[^\n]+\})$", (ref/"game/main.gd").read_text(),re.M)[1])
    lookup={r[0]:r[2] for r in policy["settings"]}
    need(lookup.pop("locale")=="tg-TJ" and expect==lookup and len(expect)==14,"legacy/default mismatch")
    numbers={k:[float(lo),float(hi),float(step)] for k,lo,hi,step in re.findall(
        r'_slider\(&"([^"]+)","[^"]+",([.0-9]+),([.0-9]+),([.0-9]+)\)',(ref/"game/settings_panel.gd").read_text())}
    need({r[0]:r[4:7] for r in policy["settings"] if r[1]=="range"}==numbers,"legacy slider changes")
    for text in ("orom-life.cfg","OROM-village.json","OROM-world-v2.save","change_scene_to_file(",
                 "create_server(","create_client(","voice_requested","use_checkpoint"):
        need(all(text not in x for x in [menu,flow,store]),"source reaches existing runtime: "+text)
    f=funcs(store)
    need('const LEGACY := "user://orom.cfg"' in store and "config.load(LEGACY)" in f["_legacy"]
         and "config.save" not in store,"legacy must stay read-only")
    g=f["save_profile"]
    seq=["_inspect()","FileAccess.open(staged,FileAccess.WRITE)","file.flush()",
         "read_record(_read_small(staged))","state!=_inspect()","DirAccess.rename_absolute(staged,destination)",
         "read_record(_read_small(destination))"]
    ix=[g.index(i) for i in seq]
    need(ix==sorted(ix) and len(set(ix))==len(ix) and g.count("FileAccess.WRITE")==1,
         "settings write promotion ordering")
    need("folder.is_link(" in f["_probe_file"] and "bytes.size()!=length" in f["_probe_file"]
         and "raw.to_utf8_buffer()!=bytes" in f["_probe_file"],"link/invalid UTF8 not held")
    need('str(meta["schema"])!=FORMAT' in f["_inspect"] and "a[\"digest\"]!=b[\"digest\"]" in f["_inspect"],
         "foreign profile or split generation missing")
    u=funcs(menu)
    support={k:"MIN_TOUCH" in u[k] for k in ("_button","_field","_settings_page")}
    need(all(support.values()) and "follow_focus = true" in u["_build"] and "SCROLL_MODE_DISABLED" in u["_build"]
         and "focus_neighbor_bottom" in u["_link_focus"],"layout/focus missing")
    minheight=int(re.search(r"const MIN_TOUCH := (\d+)",menu)[1])
    # Nominal rectangle before label font metrics/scrollbar/safe insets, not rendered scene fit.
    widths={i:min(700,i-32)-24 for i in (320,360,412,720,1280)}
    need(minheight==54 and min(widths.values())>=250,"geometry intent insufficient")
    return {"legacy_settings_keys":len(expect),"legacy_slider_ranges":len(numbers),
            "verified_settings_source_scope":"same-directory inactive generation only",
            "nominal_inner_width_before_fonts_and_scrollbars":widths,"min_touch_layout_units":minheight,
            "room_button_text_clip":("clip_text" in u["_button"] or "text_overrun_behavior" in u["_button"]),
            "native_screen_fit_or_touch_verified":False}


def baseline_lan(root):
    f=(root/"game/lr099/lan_group_session.gd").read_bytes()
    need(sha(f)==ADAPTER_12,"nonexact LAN v2 adapter")
    src=f.decode()
    need(all(x in src for x in ("source_start_precheck_not_wired","source_start_deferred",
                                "party_changed_during_start","requires_two_to_four_and_all_ready",
                                "waiting_for_source_start_votes","source_start_validated_gameplay_held")),
         "wrong adapter reason set")
    return src


def set_up(flow, host=True, start_ready=True):
    f=flow()
    f.set_lan_backend(True)
    open_=f.navigate(wrap("multiplayer"))
    route=open_["ticket"]
    def snap(phase="lobby",gen=1,revision=8,epoch=2,reason="",peers=None,token=None,start_ticket=None):
        if peers is None:peers=[
            {"peer_id":1,"name":"Мизбон","ready":start_ready},{"peer_id":33,"name":"Меҳмон","ready":start_ready}]
        result=wrap(dict(phase=phase,generation=gen,revision=revision,epoch=epoch,reason=reason,
            peers=peers,max_players=4,host_peer_id=1,local_peer_id=1 if host else 33,is_host=host,
            route_token=route if token is None else token,room_id="1234abcd1234abcd",gameplay_permitted=False))
        if start_ticket is not None:result["start_ticket"]=start_ticket
        return result
    need(f.present_lan(route,snap()).get("kind")=="refresh","cannot open valid LAN observation")
    return f,route,snap


def test_lan(flow,adapter):
    blocked=[]
    for reason in ("source_start_precheck_not_wired","source_start_deferred",
                   "party_changed_during_start","requires_two_to_four_and_all_ready"):
        f,route,snap=set_up(flow)
        req=f.lan_intent(wrap("lan_start"))
        need(req.get("kind")=="lan_start","valid host start intent refused")
        token=req["payload"]["start_ticket"]
        need(not f.present_lan(route,snap(reason=reason,start_ticket=token+1)) and f.room_wait,
             "unmatched start reason mutated current wait")
        f.present_lan(route,snap(reason=reason,start_ticket=token))
        if not f.allow_lan_command(wrap("lan_start")) or not f.allow_lan_command(wrap("lan_set_ready")):
            blocked.append(reason)
        else:
            retry=f.lan_intent(wrap("lan_start"))["payload"]["start_ticket"]
            need(retry>token and not f.present_lan(route,snap(reason=reason,start_ticket=token))
                 and f.room_wait,"old attempt canceled new attempt")
            need(f.present_lan(route,snap(reason=reason,start_ticket=retry)).get("kind")=="refresh"
                 and not f.room_wait,"retry does not recover")
    held_leaks=[]
    f,route,snap=set_up(flow,False)
    changed=[{"peer_id":1,"name":"Мизбон","ready":True},{"peer_id":33,"name":"Меҳмон","ready":True},
             {"peer_id":44,"name":"Иловагӣ","ready":True}]
    for sample in (snap("start_held",revision=900,epoch=7,peers=changed),
                   snap("start_held",revision=9,reason="source_start_validated_gameplay_held"),
                   snap("start_pending",revision=8,reason="waiting_for_source_start_votes")):
        f,route,_=set_up(flow,False)
        if f.present_lan(route,sample):
            held_leaks.append([str(sample["phase"]),sample["revision"],sample["epoch"]])
        need(not f.committed and not f.launch_ticket,"bad lobby escaped world gate")
    for host in (False,True):
        f,route,snap=set_up(flow,host)
        token=None
        if host:
            req=f.lan_intent(wrap("lan_start"))
            need(req.get("kind")=="lan_start","real host request")
            token=req["payload"]["start_ticket"]
        for phase,reason in [("start_pending","waiting_for_source_start_votes"),
                             ("start_held","source_start_validated_gameplay_held")]:
            if host:
                need(not f.present_lan(route,snap(phase=phase,revision=9,reason=reason,start_ticket=token+1)),
                     "wrong host attempt accepted")
            read=f.present_lan(route,snap(phase=phase,revision=9,reason=reason,start_ticket=token))
            need(read.get("kind")=="refresh" and f.lobby.get("phase")==phase and not f.committed and f.launch_ticket==0,
                 "exact held receipt missing or entered game")
        need(not f.allow_lan_command(wrap("lan_start")) and not f.allow_lan_command(wrap("lan_set_ready")),
            "held state enabled work")
        need(f.allow_lan_command(wrap("lan_leave")),"cannot depart held")
        need(not f.present_lan(route,snap("start_held",revision=9,
                 reason="source_start_validated_gameplay_held",start_ticket=token)),"duplicate held event redisplayed")
        leave=f.lan_intent(wrap("lan_leave"))
        need(leave["ticket"]==route and f.lan_ticket>route and not f.present_lan(route,snap("lobby")),
             "old route retained")
        need(not f.present_lan(f.lan_ticket,snap("lobby")),"bridge can bless old embedded route")
        need(not f.present_lan(f.lan_ticket,snap("started",token=f.lan_ticket)),"old protocol promoted")
    h=flow();h.set_lan_backend(True);r=h.navigate(wrap("multiplayer"))["ticket"]
    first=h.lan_intent(wrap("lan_discover"))["payload"]["scan_ticket"]
    rows=wrap([dict(room_id="1234abcd1234abcd",address="192.168.46.2",port=24565,
                    player_count=3,name="Мизбон",key="opaque exact per-room key")])
    need(not h.present_discovered(r,first+1,rows),"different scan contaminated")
    need(h.present_discovered(r,first,rows) and not h.present_discovered(r,first,rows),"scan token not unique")
    second=h.lan_intent(wrap("lan_discover"))["payload"]["scan_ticket"]
    need(not h.present_discovered(r,first,rows) and h.present_discovered(r,second,rows),"old scan callback")
    join=h.lan_intent(wrap("lan_join_discovered"),wrap({"key":"opaque exact per-room key","name":"Меҳмон"}))
    need(join["payload"].get("key")=="opaque exact per-room key" and "address" not in join["payload"],
         "discovery dropped exact-room binding")
    f,route,snap=set_up(flow,False,False)
    # Actual LAN adapter must not accept an old Ready after admission resets the cohort's consent.
    first=f.lan_intent(wrap("lan_set_ready"),wrap({"ready":True}))
    need(first.get("kind")=="lan_set_ready" and first["payload"]==dict(ready=True,generation=1,
         room_id="1234abcd1234abcd",epoch=2,revision=8,local_peer_id=33),"ready dispatch lacks exact cohort/slot")
    need(f.ready_pending and not f.allow_lan_command(wrap("lan_set_ready")),"pending request should block duplicate until response")
    keep=[{"peer_id":1,"name":"Мизбон","ready":False},{"peer_id":33,"name":"Меҳмон","ready":False}]
    rb=f.present_lan(route,snap(revision=8,epoch=2,reason="lobby_updated",peers=keep))
    need(rb.get("kind")=="refresh" and f.ready_pending,"same-epoch unconfirmed response consumed pending Ready")
    fresh=[*keep,{"peer_id":44,"name":"Иловагӣ","ready":False}]
    rb=f.present_lan(route,snap(revision=9,epoch=3,reason="peer_joined",peers=fresh))
    need(rb.get("kind")=="refresh" and f.membership_epoch==3,"membership changed callback not delivered")
    ready_stuck=f.ready_pending or not f.allow_lan_command(wrap("lan_set_ready"))
    ready_checks=0
    old_yes=[*keep[:1],{"peer_id":33,"name":"Меҳмон","ready":True}]
    need(not f.present_lan(route,snap(revision=10,epoch=2,reason="lobby_updated",peers=old_yes))
         and f.membership_epoch==3,"older epoch with newer revision took effect")
    ready_checks+=1
    renewed=f.lan_intent(wrap("lan_set_ready"),wrap({"ready":True}))
    need(renewed.get("kind")=="lan_set_ready" and renewed["payload"]==dict(ready=True,generation=1,
         room_id="1234abcd1234abcd",epoch=3,revision=9,local_peer_id=33),"new cohort not independently ready-able")
    ready_checks+=1
    approvals=[fresh[0],{"peer_id":33,"name":"Меҳмон","ready":True},fresh[2]]
    need(not f.present_lan(route,snap(revision=9,epoch=3,reason="lobby_updated",peers=approvals)) and f.ready_pending,
         "same exact revision with modified Ready became an acknowledgement")
    ready_checks+=1
    illegal_members=[fresh[0],fresh[1],{"peer_id":45,"name":"Дигар","ready":False}]
    need(not f.present_lan(route,snap(revision=10,epoch=3,reason="lobby_updated",peers=illegal_members))
         and f.ready_pending,"changed membership accepted without epoch change")
    ready_checks+=1
    fake_local=snap(revision=10,epoch=3,reason="lobby_updated",peers=fresh)
    fake_local["local_peer_id"]=44
    need(not f.present_lan(route,fake_local) and f.ready_pending,"guest ID changed under same cohort")
    ready_checks+=1
    need(f.present_lan(route,snap(revision=10,epoch=3,reason="lobby_updated",peers=approvals)).get("kind")=="refresh"
         and not f.ready_pending and f.allow_lan_command(wrap("lan_set_ready")),
         "genuine next authoritative revision did not acknowledge Ready")
    ready_checks+=1
    need(not f.lan_intent(wrap("lan_set_ready"),wrap({"ready":True})),"unchanged Ready re-requested")
    ready_checks+=1
    ghost=f.lan_intent(wrap("lan_set_ready"),wrap({"ready":False}))
    need(ghost.get("kind")=="lan_set_ready" and ghost["payload"]["revision"]==10,"actual Not Ready unavailable")
    need(f.present_lan(route,snap("error",revision=11,epoch=3,reason="host_disconnected")).get("kind")=="refresh"
         and not f.ready_pending and not f.present_lan(route,snap(revision=13,epoch=3)),
         "closed generation resurrected by late Ready")
    ready_checks+=1
    return {"blocked_after_real_veto_reasons":blocked,"invalid_display_only_phase_accepted":held_leaks,
            "stuck_ready_after_membership_epoch_changed":ready_stuck,"ready_rebase_revision_mutation_checks":ready_checks,
            "held_never_has_world_authority":True,"real_host_and_guest_pending_then_held":2,
            "old_route_scan_and_protocol_are_rejected":True,"keyed_selection_retains_exact_hint":True}


def test_save_actions(flow):
    count=0
    for status in ("checking","empty","protected","valid"):
        for verified in (False,True):
            f=flow()
            need(not f.navigate(wrap("solo")) and not f.solo_intent(wrap("continue_game"))
                 and not f.solo_intent(wrap("new_game")),"menu self-authorized save")
            probe=f.set_solo_backend(True)["ticket"]
            need(not f.present_solo(probe+1,wrap(status),verified),"stale solo ticket")
            need(f.present_solo(probe,wrap(status),verified),"verified receiver observation rejected")
            need(f.can_continue()==(status=="valid") and f.can_new()==(verified and status!="checking"),
                 "unsafe slot/continue authorization")
            if f.can_new():
                need(not f.solo_intent(wrap("new_game")),"confirm bypassed")
                f.navigate(wrap("new_game"))
                start=f.solo_intent(wrap("new_game"))
                need(start["payload"]["save_mode"]=="create_distinct_new_slot"
                     and start["payload"]["preserve_previous"],"unsafe new slot")
            elif f.can_continue():
                start=f.solo_intent(wrap("continue_game"))
                need(start["payload"]["save_mode"]=="continue_exact_verified_existing","unsafe continue")
            else:
                count+=1
                continue
            old=start["ticket"]
            need(not f.present_launch(old+1,wrap("accepted")),"different launch ticket used")
            detach=f.set_solo_backend(False)
            need(detach.get("kind")=="abort_launch" and detach["ticket"]==old
                 and not f.present_launch(old,wrap("accepted")) and not f.committed,"detached receiver can launch")
            f.set_solo_backend(True)
            need(not f.present_solo(probe,wrap("valid"),True) and not f.present_launch(old,wrap("accepted")),
                 "old backend capability replayed")
            count+=1
    return count


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--candidate",type=Path,required=True)
    p.add_argument("--reference",type=Path,required=True)
    p.add_argument("--lan",type=Path,required=True)
    p.add_argument("--parser-dir",type=Path,required=True)
    args=p.parse_args()
    root=args.candidate.resolve();ref=args.reference.resolve()
    d,a=verify_source(root,ref)
    pre="game/lr099_startup/"
    flow=a[pre+"startup_flow.gd"].decode()
    menu=a[pre+"startup_menu.gd"].decode()
    specs=parse_spec(a[pre+"startup_policy.gd"].decode())
    state=flow_from_source(flow,specs)
    replay={}
    for i in ("-IB","-OB"):
        u=subprocess.run([sys.executable,i,"tests/test_lr099_startup_contract.py","--reference",str(ref),
                           "--parser-dir",str(args.parser_dir)],cwd=root,capture_output=True,check=True)
        need(u.stdout==a["source-receipt.json"],"official receipts differ")
        replay[i]=sum(json.loads(u.stdout)["checks"].values())
    out={"base_exact":d["base_commit"],"preimages":len(d["exact_public_preimages"]),
         "source_file_hashes":{r:sha(raw) for r,raw in a.items()},"candidate_files":len(a),
         "candidate_bytes":sum(map(len,a.values())),"source_controls_by_mode":replay,"flow_directly_translated":True,
         "settings_layout":settings_layout(root,ref,specs,menu,flow,a[pre+"startup_settings.gd"].decode()),
         "combined_lan_source":ADAPTER_12,"lan":test_lan(state,baseline_lan(args.lan)),
         "save_presence_authority_combinations":test_save_actions(state),
         "native_execution":False,"physics_menu_integration":False,"apk_or_release_allowed":False}
    out["rating"]="HOLD" if out["lan"]["blocked_after_real_veto_reasons"] or out["lan"]["invalid_display_only_phase_accepted"] or out["lan"]["stuck_ready_after_membership_epoch_changed"] else "PASS"
    need(a==verify_source(root,ref)[1],"candidate files changed during review")
    print(json.dumps(out,ensure_ascii=False,sort_keys=True,indent=2))


if __name__=="__main__":
    main()
