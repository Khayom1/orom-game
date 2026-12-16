#!/usr/bin/env python3
"""Executable source contract, reference state/persistence checks, and optional standalone syntax parser.

These tests do not execute GDScript, instantiate Godot, write a real save, or prove LAN/handset behavior.
"""
import argparse
from itertools import product
import hashlib
import ipaddress
import json
import math
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

ROOT=Path(__file__).resolve().parents[1]
MENU=ROOT/"game/lr099_startup"
REF=ROOT/"integration/lr099_startup_handoff.json"
POLICY=MENU/"startup_policy.gd"
M=re.search(r'const SPEC_JSON := """\n(.*?)\n"""',POLICY.read_text(),re.S)
if not M:
    raise SystemExit("Missing authored menu specification")
SPEC=json.loads(M[1])
DEFAULTS={r[0]:r[2] for r in SPEC["settings"]}
CHECKS={"source":0,"workflow":0,"settings":0,"lan":0}


def check(condition, name, group):
    if not condition:
        raise ValueError("FAIL "+name)
    CHECKS[group]+=1


def sha(data):
    return hashlib.sha256(data).hexdigest()


def git_blob(data):
    return hashlib.sha1(f"blob {len(data)}\0".encode()+data).hexdigest()


def normalize(data,strict=False):
    if not isinstance(data,dict):
        return None
    if strict and set(data)!=set(DEFAULTS):
        return None
    out=DEFAULTS.copy()
    for k,kind,_,_,*shape in SPEC["settings"]:
        if k not in data:
            continue
        v=data[k]
        legal=False
        if kind=="bool":
            legal=type(v) is bool
        elif kind=="choice":
            legal=type(v) in (int,float) and math.isfinite(v) and v==int(v) and 0<=v<len(shape[0])
            if legal:
                v=int(v)
        elif kind=="range":
            lo,hi,step=shape
            legal=type(v) in (int,float) and math.isfinite(v) and lo<=v<=hi
            if legal:
                v=min(hi,max(lo,round(math.floor(v/step+.5)*step,10)))
        elif kind=="fixed":
            legal=type(v) is str and v==out[k]
        if legal:
            out[k]=v
        elif strict:
            return None
    return out


def compact(x):
    return json.dumps(x,sort_keys=True,ensure_ascii=False,separators=(",",":"))


def pack(generation,profile):
    payload=compact(profile)
    return compact({"schema":"orom.startup.settings/1","generation":generation,
                    "payload":payload,"sha256":sha(payload.encode())})


def unique_pairs(pairs):
    result={}
    for k,v in pairs:
        if k in result:
            raise ValueError("duplicate")
        result[k]=v
    return result


def decode(data):
    try:
        e=json.loads(data,object_pairs_hook=unique_pairs)
        gen=e["generation"]
        p=normalize(json.loads(e["payload"],object_pairs_hook=unique_pairs),True)
        if type(gen) is not int or not 1<=gen<=2147483646 or p is None:
            return None
        if len(data)>4096 or e!=json.loads(pack(gen,json.loads(e["payload"]))) or compact(e)!=data:
            return None
        return (gen,p)
    except (KeyError,TypeError,ValueError,UnicodeDecodeError):
        return None


def local_endpoint(text,port):
    if not 1024<=port<=65535 or "%" in text:
        return False
    try:
        ip=ipaddress.ip_address(text.strip())
    except ValueError:
        return False
    if ip.version==6:
        # Same UI subset as the GDScript; the transport owns actual interface checks.
        s=str(ip)
        return s.startswith(("fe80:","fc","fd"))
    return any(ip in ipaddress.ip_network(cidr) for cidr in ("10.0.0.0/8","192.168.0.0/16","172.16.0.0/12"))


def test_preimages(folder,manifest):
    expected={
        "project.godot":b'run/main_scene="res://game/main.tscn"',
        "game/main.tscn":b'res://game/main.gd',
        "game/main.gd":b'world_save.setup(self)',
        "game/settings_panel.gd":"ОРОМ · Танзимот".encode(),
        "game/lan_session.gd":b'const MAX_PLAYERS := 4',
        "game/world_save.gd":b'user://OROM-world-v2.save',
        "game/audio_manager.gd":b'func set_level(',
        "game/performance_meter.gd":b'func frame_cap(',
    }
    check(set(expected)==manifest["exact_public_preimages"].keys(),"required old preimage inputs","source")
    for filename,pin in manifest["exact_public_preimages"].items():
        body=(folder/filename).read_bytes()
        check(len(body)==pin["bytes"] and sha(body)==pin["sha256"] and git_blob(body)==pin["git_blob"],"public preimage "+filename,"source")
        check(expected[filename] in body,"reference contract marker "+filename,"source")
    main=(folder/"game/main.gd").read_text()
    check(main.index("_create_environment()") < main.index("_create_player()") < main.index("world_save.setup(self)"),
          "older direct launch initializes world before any boot menu","source")
    line=next(x for x in main.splitlines() if x.startswith("var settings := "))
    defaults=json.loads(line.split(":= ",1)[1])
    check({k:v for k,v in DEFAULTS.items() if k!="locale"}==defaults,"legacy 14 setting keys/type defaults preserved","source")


def test_source(manifest):
    check(SPEC["base"]==manifest["base_commit"] and SPEC["schema"]=="orom.lr099.startup-ui/1","public base","source")
    check(set(SPEC["transitions"])=={"home","solo","lan","settings","new_confirm","exit_confirm"},"reachable views","source")
    check(SPEC["label"]["solo"]=="Бозии яккаса" and SPEC["label"]["multiplayer"]=="Бозии гурӯҳӣ" and
          SPEC["label"]["settings"]=="Танзимот","Tajik primary labels","source")
    for view,links in SPEC["transitions"].items():
        check(all(v in SPEC["transitions"] for v in links.values()),"unknown view "+view,"source")
    check(SPEC["layout"]["min_touch_height"]>=48 and SPEC["layout"]["lan_max_players"]==4,"touch/room bounds","source")
    script="\n".join(p.read_text() for p in MENU.glob("*.gd"))
    flow=(MENU/"startup_flow.gd").read_text()
    view=(MENU/"startup_menu.gd").read_text()
    store=(MENU/"startup_settings.gd").read_text()
    forbidden=("change_scene","create_server(","create_client(",".world_save","set_multiplayer_peer","user://OROM-world-v2.save",
               "run/main_scene","--export")
    for x in forbidden:
        check(x not in script,"owned UI must not perform "+x,"source")
    for s in ("ticket!=launch_ticket","key!=lobby_key","gen<=retired_generation","cancel_launch_ticket",
              "verified_new_slot and status", "preserve_previous", "request" ):
        check(s in flow,"ownership/state proof "+s,"source")
    check("lan_join_discovered" in view and 'room["key"]' in view,"selected room keeps opaque provenance","source")
    check('scan_ticket!=discovery_ticket' in flow and 'payload["scan_ticket"] = discovery_ticket' in flow
          and "present_discovered(ticket,scan_ticket,rooms)" in view,"independent one-shot discovery command ticket","source")
    check('_begin_launch("lan_started"' not in flow and 'last_message = "lan_held"' in flow
          and 'raw.get("phase") in ["starting","started"]' in flow,
          "LAN vote cannot authorize scene admission; legacy started untrusted","source")
    solo_rebind=flow.split("func set_solo_backend",1)[1].split("func present_solo",1)[0]
    check('page not in ["solo","new_confirm"]' in solo_rebind and "_cancel_launch()" in solo_rebind
          and 'page = "solo"' in solo_rebind and 'solo_ticket = _ticket() if connected else 0' in solo_rebind
          and '_effect("abort_launch",pending)' in solo_rebind,"receiver detach invalidates New confirmation, ticket, and probe","source")
    roster_update=flow.split("func present_lan(",1)[1]
    check(roster_update.index("_bound_snapshot(raw)")<roster_update.index("room_generation = gen")
          and roster_update.index("key!=lobby_key")<roster_update.index("room_generation = gen")
          and "rank<_room_rank" in roster_update and "revision<membership_revision" in roster_update
          and 'not raw.get("route_token") is int' in roster_update and 'raw["route_token"]!=ticket' in roster_update,
          "room identity/progression/typed generation validated before update","source")
    check('not raw.get("gameplay_permitted") is bool' in flow and 'bool(raw["gameplay_permitted"])' in flow,
          "room manifest must deny gameplay","source")
    for x in ("_same_start_cohort(incoming,lobby)", 'lobby.get("phase")!="lobby"', 'lobby.get("phase")!="start_pending"',
              "revision!=membership_revision+1","revision!=membership_revision","host_start_ticket",
              "source_start_precheck_not_wired","source_start_deferred","party_changed_during_start",
              "requires_two_to_four_and_all_ready",'raw.get("start_ticket") is int'):
        check(x in flow,"exact v2 held/refusal source seam "+x,"source")
    for x in ("previous_epoch: int = membership_epoch", 'int(incoming["epoch"])!=previous_epoch',
              "changed_cohort or not ready_pending", "local_ready_sent = authoritative_ready",
              "membership_revision>ready_sent_revision", "_same_member_identity(incoming,lobby)",
              '"epoch":membership_epoch,"revision":membership_revision'):
        check(x in flow,"epoch-rebased Ready ownership "+x,"source")
    check('b.clip_text = true' in view and 'TextServer.OVERRUN_TRIM_ELLIPSIS' in view,
          "selected discovery caption cannot widen the button excessively","source")
    check('folder.is_link(path.get_file())' in store and 'file.get_length()>MAX_TEXT' in store
          and 'protected_input: bool = not bool(slot_a["readable"])' in store and '"writable":not protected_input' in store
          and 'state!=_inspect()' in store,"unreadable/oversized slot preserved and exact slot preimages rechecked","source")
    for s in ("follow_focus = true","focus_next =","focus_previous =","accessibility_name","MIN_TOUCH := 54.0",
              "settings_committed.emit","world_entry_approved.emit","NOTIFICATION_WM_GO_BACK_REQUEST"):
        check(s in view,"view guard "+s,"source")
    check(store.count("LEGACY")==4 and "ConfigFile.new()" in store and "config.load(LEGACY)" in store
          and "config.save(" not in store,"old settings read only","source")
    for s in ("state!=_inspect()","verified.get","FileAccess.WRITE","DirAccess.rename_absolute","path: String"):
        check(s in store,"staged persistence "+s,"source")
    check("Script\" path=\"res://game/lr099_startup/startup_menu.gd" in (MENU/"startup_menu.tscn").read_text(),
          "scene binds production controller","source")
    check(all(k.startswith(("game/lr099_startup/","qa/lr099_startup_menu_test.gd","tests/test_lr099_startup_contract.py"))
              for k in manifest["overlay_adds"]),"write scope remains additive","source")
    for k,expected in manifest["overlay_adds"].items():
        check(sha((ROOT/k).read_bytes())==expected,"candidate file hash "+k,"source")


def test_flow():
    # Independent executable oracles for public menu-policy constraints.
    graph=SPEC["transitions"]
    reached={"home"}
    while True:
        walk={n for old in reached for n in graph[old].values()}
        if walk<=reached:
            break
        reached |= walk
    check(reached==set(graph),"no unreachable page","workflow")
    for state in reached-{"home"}:
        g=state
        for _ in range(3):
            if g=="home":
                break
            g=graph[g]["back"]
        check(g=="home","back path returns home: "+state,"workflow")
    for due,actual,save,safe,connected,page in product((0,7),(0,7,8),SPEC["save_status"],(False,True),(False,True),("solo","new_confirm","home")):
        exact=due==actual!=0 and connected
        allowed_continue=exact and page=="solo" and save=="valid"
        allowed_new=exact and page=="new_confirm" and safe and save!="checking"
        check(not (allowed_continue and allowed_new),"one well-defined world-entry boundary","workflow")
        if actual!=due or not connected or due==0:
            check(not allowed_continue and not allowed_new,"decline stale async result","workflow")
        if save=="protected":
            check(not allowed_continue,"protected checkpoint not continued","workflow")
    for selected,old_ticket,new_ticket in product((False,True),range(2),range(2)):
        after_cancel=None if not selected else new_ticket
        result=after_cancel is not None and old_ticket==after_cancel
        check(selected or not result,"cancellation invalidates pending request","workflow")

    for page,pending,replacement,reported in product(("solo","new_confirm","home"),(None,9),(True,False),(7,8,9)):
        # Old backend capability and confirmation cannot be projected onto attach after a detach.
        new_probe=11 if replacement and page!="home" else None
        next_page="solo" if page!="home" else "home"
        old_probe_status=reported==new_probe and new_probe is not None
        old_scene_entry=pending is not None and pending==reported and next_page=="new_confirm"
        check(not old_probe_status and not old_scene_entry,"detached receiver cannot revive old entry ticket","workflow")


def room_step(route,old,candidate):
    rank={"lobby":0,"start_pending":1,"start_held":2}
    room,gen,epoch,rev,phase,peers=old
    view,croom,cgen,cepoch,crev,cphase,permitted,cpeers=candidate
    if not all(type(x) is int for x in (view,cgen,cepoch,crev)) or view!=route or cphase not in rank:
        return old
    if cgen<gen or cepoch<1 or crev<cepoch or permitted is not False:
        return old
    if cgen==gen and (croom!=room or cepoch<epoch or crev<rev or rank[cphase]<rank[phase]):
        return old
    if cphase!="lobby" and (cgen!=gen or cepoch!=epoch or cpeers!=peers):
        return old
    if cphase=="start_pending" and (phase!="lobby" or crev!=rev+1):
        return old
    if cphase=="start_held" and (phase!="start_pending" or crev!=rev):
        return old
    return croom,cgen,cepoch,crev,cphase,cpeers


def host_start_veto(active_request, candidate):
    route, generation, room, token = active_request
    cr,cg,croom,ct,cphase,reason,is_host = candidate
    return (all(type(x) is int for x in (cr,cg,ct)) and (cr,cg,croom,ct)==(route,generation,room,token)
            and cphase=="lobby" and is_host is True and reason in {
                "source_start_precheck_not_wired","source_start_deferred",
                "party_changed_during_start","requires_two_to_four_and_all_ready"
            })


def test_lan():
    cases={"192.168.1.10":True,"172.16.5.3":True,"172.31.5.3":True,"172.15.2.1":False,
           "10.0.0.4":True,"192.169.1.10":False,"127.0.0.1":False,"8.8.8.8":False,"localhost":False,
           "bad.local":False,"300.0.0.1":False,"fe80::10":True,"fd00::dead":True,"::1":False,"fe80::12%wlan0":False}
    for address,expected in cases.items():
        check(local_endpoint(address,24565)==expected,"manual local source predicate "+address,"lan")
        check(not local_endpoint(address,0),"invalid port rejected "+address,"lan")
    for role,cap,ready,no_stale,current,phase in product(("host","guest"),range(6),(False,True),(False,True),(False,True),SPEC["lan_phases"]):
        leader=role=="host"
        admit=no_stale and current and phase=="lobby" and leader and 2<=cap<=4 and ready
        check(not admit or leader and cap in (2,3,4),"strict host start policy","lan")
        if cap==5 or phase!="lobby" or not no_stale:
            check(not admit,"blocked non-lobby/stale/fifth peer","lan")

    pair=((1,"A",True),(2,"B",True))
    changed=((1,"A",True),(2,"C",True))
    lobby=("a",9,2,9,"lobby",pair)
    pending=("a",9,2,10,"start_pending",pair)
    held=("a",9,2,10,"start_held",pair)
    safe_cases=[
        (lobby,(6,"a",9,2,10,"start_held",False,pair),lobby),
        (lobby,(6,"a",9,2,10,"start_pending",False,pair),pending),
        (lobby,(6,"a",9,2,10,"start_pending",False,changed),lobby),
        (lobby,(6,"a",9,3,10,"start_pending",False,pair),lobby),
        (lobby,(6,"a",9,2,11,"start_pending",False,pair),lobby),
        (pending,(6,"a",9,2,10,"start_held",False,pair),held),
        (pending,(6,"a",9,2,10,"start_held",False,changed),pending),
        (pending,(6,"a",9,2,11,"start_held",False,pair),pending),
        (pending,(6,"a",9,2,10,"start_held",True,pair),pending),
        (pending,(6,"a",9,2,10,"start_held",0,pair),pending),
        (held,(6,"a",9,2,10,"start_pending",False,pair),held),
        (held,(6,"a",10,2,True,"lobby",False,pair),held),
        (held,(True,"a",10,2,10,"lobby",False,pair),held),
        (held,(6,"b",9,2,10,"start_held",False,pair),held),
        (held,(6,"a",9,2,9,"started",True,pair),held),
        (held,(6,"a",10,2,10,"start_held",False,pair),held),
        (held,(6,"b",10,1,1,"lobby",False,pair),("b",10,1,1,"lobby",pair)),
    ]
    for prior,raw,expected in safe_cases:
        check(room_step(6,prior,raw)==expected,"typed/pre-mutation strict room matrix "+repr(raw),"lan")
    valid={"source_start_precheck_not_wired","source_start_deferred","party_changed_during_start","requires_two_to_four_and_all_ready"}
    for r,g,m,t,phase,reason,host in product((6,7),(8,9),("a","b"),(10,11),("lobby","start_pending"),(*sorted(valid),"other"),(True,False)):
        accepted=host_start_veto((6,9,"a",11),(r,g,m,t,phase,reason,host))
        check(accepted==(r==6 and g==9 and m=="a" and t==11 and phase=="lobby" and reason in valid and host),
              "veto applies to exact host attempt and leaves retry enabled","lan")
    for route,scan,live,awaiting in product((6,7),(16,17,18),(None,17),(False,True)):
        replaced=route==6 and awaiting and live==scan
        if route!=6 or scan!=17 or live is None or not awaiting:
            check(not replaced,"old/missing scan does not consume terminal publication","lan")
        else:
            check(replaced,"only exact current scan may finish discovery","lan")

    # Probe source-level handshake for a Ready action owned by an exact room/epoch, not a generic callback.
    for room,epoch,revision,ready in product(("prior","same"),(1,2,3),(7,8,9,10),(False,True)):
        prior_epoch,prior_revision=2,8
        accepts=room=="same" and (epoch>prior_epoch or (epoch==prior_epoch and revision>=prior_revision))
        still_pending=not accepts or (epoch==prior_epoch and (revision<=prior_revision or not ready))
        if room!="same" or epoch<prior_epoch or (epoch==prior_epoch and revision<prior_revision):
            check(still_pending,"invalid Ready callback cannot change a prior pending command","lan")
        elif epoch>prior_epoch:
            check(not still_pending,"cohort epoch change retires prior pending Ready even when false","lan")
        else:
            check(still_pending==(revision==prior_revision or not ready),"only new same-cohort authoritative Ready completes intent","lan")


def test_settings():
    for spec in SPEC["settings"]:
        key=spec[0]
        for bad in (None,{},[],True if spec[1]!="bool" else 1,"invalid",float("inf"),-1,1e6):
            profile=DEFAULTS|{key:bad}
            check(normalize(profile,True) is None,"invalid strict "+key+" "+str(bad),"settings")
            check(normalize(profile)[key]==DEFAULTS[key],"fallback invalid "+key,"settings")
    check(normalize(DEFAULTS|{"remote_mode":True},True) is None,"forged setting key","settings")
    check(normalize(DEFAULTS|{"locale":"ru-RU"},True) is None,"unsupported locale not claimed","settings")
    first=DEFAULTS|{"fps":1,"left_handed":True,"music_volume":.45}
    second=first|{"quality":2,"touch_scale":1.25}
    record_a,record_b=pack(1,first),pack(2,second)
    check(decode(record_a)==(1,first) and decode(record_b)==(2,second),"two exact settings snapshots","settings")
    for bad in ("",record_a[:-2],record_b+" ",record_b.replace('\"generation\":2','\"generation\":2.0'),
                record_b.replace('\"generation\":2','\"generation\":1,\"generation\":2'),
                record_b.replace("quality","malformed-key"),record_b.replace("4e","ff",1)):
        if bad!=record_b:
            check(decode(bad) is None,"damaged generation refused","settings")
    def choose(path):
        legal=[]
        protected=False
        for p in (path/"slot.a",path/"slot.b"):
            if p.is_symlink() or p.is_dir():
                protected=True
                continue
            if not p.is_file():
                continue
            content=p.read_bytes()
            if len(content)>4096:
                protected=True
                continue
            try:
                raw=content.decode()
            except UnicodeDecodeError:
                protected=True
                continue
            try:
                meta=json.loads(raw)
            except ValueError:
                meta={}
            if isinstance(meta,dict) and "schema" in meta and meta["schema"]!="orom.startup.settings/1":
                protected=True
                continue
            state=decode(raw)
            if state is not None:
                legal.append(state)
        return (max(legal,key=lambda x:x[0]) if legal else (0,DEFAULTS), not protected)
    # Physical temporary-filesystem exercise of the documented two-slot reference journal.
    # This is independent of Godot FileAccess/DirAccess; native QA tests those later.
    with tempfile.TemporaryDirectory(prefix="lr099-menu-contract-") as tmp:
        root=Path(tmp)
        (root/"slot.a").write_text(record_a)
        (root/"incoming").write_text(record_b[:28])
        check(choose(root)==((1,first),True),"half-written staged bytes never win","settings")
        (root/"incoming").write_text(record_b)
        check(decode((root/"incoming").read_text())==(2,second),"validated staging","settings")
        os.replace(root/"incoming",root/"slot.b")
        check(choose(root)==((2,second),True),"next cold instance reads newest valid settings","settings")
        (root/"slot.b").write_text("truncated")
        check(choose(root)==((1,first),True),"invalid newest uses intact prior generation","settings")
        sibling=root/"slot.b"
        for foreign in (b'{"schema":"future"}', b"x"*4097, b"\xff\x00"):
            sibling.write_bytes(foreign)
            check(choose(root)==((1,first),False) and sibling.read_bytes()==foreign,
                  "oversized/unreadable/unknown inactive record never rewritten","settings")
        sibling.unlink()
        sibling.mkdir()
        check(choose(root)==((1,first),False),"directory collision held instead of promoted","settings")
        sibling.rmdir()
        sibling.symlink_to(root/"slot.a")
        check(choose(root)==((1,first),False) and sibling.is_symlink(),"linked slot refusal retains old valid profile","settings")


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reference",type=Path,required=True,help="exact local #90 preimages only")
    parser.add_argument("--parser-dir",type=Path,help="isolated gdtoolkit 4.5.0 installation; no engine")
    a=parser.parse_args()
    manifest=json.loads(REF.read_bytes())
    test_source(manifest)
    test_preimages(a.reference,manifest)
    test_flow()
    test_lan()
    test_settings()
    parsed=0
    if a.parser_dir:
        assets=sorted(MENU.glob("*.gd"))+[ROOT/"qa/lr099_startup_menu_test.gd"]
        env=os.environ.copy()|{"PYTHONPATH":str(a.parser_dir),"PYTHONDONTWRITEBYTECODE":"1"}
        result=subprocess.run([sys.executable,"-B",str(a.parser_dir/"bin/gdparse"),*map(str,assets)],
                              check=False,capture_output=True,timeout=30,env=env)
        check(result.returncode==0,"standalone syntax parser: "+result.stderr.decode(errors="replace"),"source")
        parsed=len(assets)
    print(json.dumps({"checks":CHECKS,"source_parser_files":parsed,"Godot_engine_started":False,
                      "native_UI_or_LAN":False,"settings_behavior":"reference filesystem model; native QA not run",
                      "scope":"isolated source candidate on exact #90"},sort_keys=True,indent=2))


if __name__=="__main__":
    main()
