#!/usr/bin/env python3
"""Headless policy/source contract and loopback-only fixture. No Godot launch."""
import argparse
import ast
from copy import deepcopy
import hashlib
import io
import json
from pathlib import Path
import re
import socket
import tokenize
import unittest

HERE = Path(__file__).resolve().parents[1]
SUB = HERE / "game" / "lr099"
PIN = HERE / "baseline.lock.json"
ARGS = None


def require(ok, label):
    if not ok:
        raise ValueError(label)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def oid(raw):
    return hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()


class GString(str):
    def length(self):return len(self)
    def is_empty(self):return not self
    def to_lower(self):return GString(self.lower())
    def strip_edges(self):return GString(self.strip())
    def contains(self, other):return other in self
    def unicode_at(self, index):return ord(self[index])
    def __getitem__(self, item):return GString(super().__getitem__(item))


class GArray(list):
    def size(self):return len(self)
    def is_empty(self):return not self


class GDict(dict):
    def size(self):return len(self)
    def is_empty(self):return not self
    def erase(self, x):return self.pop(x, None)
    def has(self, x):return x in self
    def keys(self):return GArray(super().keys())
    def duplicate(self, deep):return wrap(deepcopy(self)) if deep else GDict(self)
    def __setitem__(self, k, v):super().__setitem__(k, wrap(v))
    def __getitem__(self, k):return wrap(super().__getitem__(k))
    def get(self, key):return wrap(super().get(key))


def wrap(x):
    if type(x) in (dict,GDict):
        return x if type(x) is GDict else GDict({key:wrap(v) for key,v in x.items()})
    if type(x) in (list,GArray):
        return x if type(x) is GArray else GArray(map(wrap,x))
    if type(x) is str:return GString(x)
    return x


def gdis(value, kind):
    return type(value) is kind


def candidate_policy():
    """Execute a deliberately small compatibility subset of the exact GDScript policy."""
    source = (SUB/"lan_lobby_policy.gd").read_text()
    require(not any(word in source for word in ("FileAccess","OS.","preload(","@rpc","load(","import ")),
            "non-policy operation in executable fixture source")
    source=re.sub(r"\\\s*\n[ \t]*"," ",source)
    constants=dict(re.findall(r"^const (\w+) := ([0-9]+)$",source,re.M))
    fields=[]
    methods=[]
    blocks=[]
    current=None
    logical=[]
    pending=""
    level=0
    for l in source.splitlines():
        if pending:
            pending+=" "+l.strip()
        else:
            pending=l
        neutral=re.sub(r'"[^"]*"', '""',l.split("#",1)[0])
        level+=sum(neutral.count(x) for x in "{([")-sum(neutral.count(x) for x in "})]")
        if not level:
            logical.append(pending)
            pending=""
    require(level==0 and not pending,"unclosed policy expression")
    for l in logical:
        if not l.strip() or l.lstrip().startswith("#") or l.startswith(("extends ","const ")):
            continue
        if l.startswith("var "):
            m=re.fullmatch(r"var (\w+)(?:\s*:\s*\w+)?\s*:?=\s*(.*)",l)
            require(m is not None,"unsupported member declaration")
            fields.append(m.groups())
        elif m:=re.fullmatch(r"(static )?func (\w+)\((.*)\) -> \w+:",l):
            static,name,params=m.groups()
            args=[]
            for a in params.split(",") if params else []:
                q=re.fullmatch(r"\s*(\w+):\s*\w+(?:\s*=\s*(.*))?\s*",a)
                require(q is not None,"unsupported argument declaration")
                args.append(q[1]+("="+q[2] if q[2] else ""))
            current=(static,name,args,[])
            blocks.append(current)
            methods.append(name)
        else:
            require(current is not None and l.startswith("\t"),"unsupported policy statement")
            raw=l.lstrip("\t")
            m=re.fullmatch(r"var (\w+)(?:\s*:\s*\w+)?\s*:?=\s*(.*)",raw)
            if m:raw=m[1]+" = "+m[2]
            current[3].append(" "*(4*(len(l)-len(l.lstrip("\t"))+1))+raw)
    scoped=set(constants)|{k for k,v in fields}|set(methods)

    def convert(raw, scoped_names):
        # Single-expression type guards used by the Godot policy, not an arbitrary GDScript parser.
        raw = re.sub(r'(\w+(?:\.get\("[^"]+"\))?) is (String|Dictionary|Array|int|bool)\b',
                     r"gdis(\1,\2)",raw)
        tokens=[]
        previous=""
        for t in tokenize.generate_tokens(io.StringIO(raw.lstrip()).readline):
            name=t.string
            if t.type==tokenize.NAME and previous!=".":
                if name in scoped_names:name="self."+name
                else:name={"true":"True","false":"False","String":"GString","Dictionary":"GDict","Array":"GArray",
                           "str":"GString","mini":"min"}.get(name,name)
            tokens.append((t.type,name))
            previous=t.string
        return tokenize.untokenize(tokens).rstrip()

    py=["class LobbyPolicy:"]+["    "+k+" = "+v for k,v in constants.items()]+["    def __init__(self):"]
    for name,val in fields:
        init="GDict()" if val=="{}" else convert(val,set())
        py.append("        self."+name+" = "+init)
    for static,name,args,lines in blocks:
        if static:py.append("    @classmethod")
        py.append("    def "+name+"(self"+(","+",".join(args) if args else "")+"):")
        declared={x.split("=",1)[0] for x in args}|{
            m[1] for l in lines if (m:=re.match(r"\s*(\w+)\s*=",l)) and m[1] not in scoped}
        declared.update(m[1] for l in lines if (m:=re.match(r"\s*for (\w+) in ",l)))
        for l in lines:
            space=l[:len(l)-len(l.lstrip())]
            py.append(space+convert(l,scoped-declared))
    joined="\n".join(py)+"\n"
    tree=ast.parse(joined)
    # Constrain the translator to checked policy logic only.
    require(not any(isinstance(x,(ast.Import,ast.ImportFrom,ast.With,ast.Try,ast.Lambda,ast.Global,
                                   ast.Nonlocal,ast.ListComp,ast.DictComp))
                    or isinstance(x,ast.Attribute) and x.attr.startswith("_")
                    or isinstance(x,ast.Name) and x.id.startswith("_") for x in ast.walk(tree)),
            "unexpected operations in translated policy")
    class Values(ast.NodeTransformer):
        def visit_Dict(self,x):
            return ast.copy_location(ast.Call(func=ast.Name(id="wrap",ctx=ast.Load()),args=[self.generic_visit(x)],keywords=[]),x)
        def visit_List(self,x):
            return ast.copy_location(ast.Call(func=ast.Name(id="wrap",ctx=ast.Load()),args=[self.generic_visit(x)],keywords=[]),x)
        def visit_Constant(self,x):
            return ast.copy_location(ast.Call(func=ast.Name(id="GString",ctx=ast.Load()),args=[x],keywords=[]),x) if type(x.value) is str else x
    tree=ast.fix_missing_locations(Values().visit(tree))
    env={"wrap":wrap,"GString":GString,"GArray":GArray,"GDict":GDict,"gdis":gdis,
         "__builtins__":{"__build_class__":__build_class__,"classmethod":classmethod,"range":range,
                         "min":min,"bool":bool,"int":int},"__name__":"checked_lobby_policy"}
    exec(compile(tree,"<checked GDScript policy subset>","exec"),env)
    return env["LobbyPolicy"]


def exact_base():
    d=json.loads(PIN.read_text())
    require(d["commit"]=="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
            and d["tree"]=="c22088d6472efbd1a9651ac522fd330dc6aa524b","wrong exact #90 head")
    for name,v in d["files"].items():
        b=(ARGS.baseline/name).read_bytes()
        require(len(b)==v["bytes"] and sha(b)==v["sha256"] and oid(b)==v["git_blob"],name+" differs")
    return d


def game_source(name):
    return (SUB/name).read_text()


def gd_func(s,name):
    m=re.search(r"(?m)^func "+re.escape(name)+r"\(.*$",s)
    require(m is not None,"function not found: "+name)
    return s[m.start():].split("\nfunc ",1)[0].split("\n@rpc",1)[0]


class LoopFixture:
    """Real 127.0.0.1 UDP queue, deterministic peer identity provided by test socket.

    This tiny test frame is deliberately not Godot RPC wire format or game runtime.
    """
    def __init__(self, policy):
        self.host=socket.socket(socket.AF_INET,socket.SOCK_DGRAM)
        self.host.bind(("127.0.0.1",0));self.host.settimeout(1)
        self.ips={}
        self.sockets=[]
        self.policy=policy()
        self.room=GString("a0a1a2a3a4a5a6a7")
        require(self.policy.begin(self.room,GString("Мизбон")),"start fixture")
    def close(self):
        for s in self.sockets:s.close()
        self.host.close()
    def connect(self, peer):
        s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM)
        s.bind(("127.0.0.1",0));s.settimeout(1)
        self.sockets.append(s)
        self.ips[s.getsockname()]=peer
        return s
    def exchange(self, client, verb, **data):
        client.sendto(json.dumps({"verb":verb,**data}).encode(),self.host.getsockname())
        packet,source=self.host.recvfrom(512)
        require(source[0]=="127.0.0.1" and source in self.ips,"unknown fixture identity")
        actor=self.ips[source]
        f=wrap(json.loads(packet))
        if verb=="admit":
            result=self.policy.admit(actor,f["name"])
        elif verb=="ready":
            result=self.policy.ready(actor,f["value"],f["token"],f["epoch"])
        elif verb=="start":
            result=self.policy.start(actor,f["token"],f["epoch"],f["revision"])
        elif verb=="ack":
            result=self.policy.ack_start(actor,f["token"],f["epoch"],f["revision"])
        else:
            result=self.policy.remove(actor)
        self.host.sendto(json.dumps({"accepted":result,"snapshot":self.policy.snapshot()}).encode("utf-8"),source)
        answer,remote=client.recvfrom(1200)
        require(remote==self.host.getsockname(),"wrong loopback sender")
        return json.loads(answer)


def beacon_validate(raw,sender):
    # The real passive beacon is deliberately private IPv4, no hostnames or external traffic.
    source=game_source("lan_beacon.gd")
    find=lambda tag:int(re.search(r"const "+tag+r" := (\d+)",source)[1])
    prefix=re.search(r'const PREFIX := "([^"]+)"',source)[1]
    protocol=re.search(r"const PROTOCOL := (\d+)",game_source("lan_lobby_policy.gd"))[1]
    fields=sender.split(".")
    if len(fields)!=4 or any(re.fullmatch(r"0|[1-9][0-9]{0,2}",p) is None for p in fields):
        return {}
    a,b,c,d=map(int,fields)
    if max(a,b,c,d)>255 or not (a in (10,127) or a==192 and b==168 or a==172 and 16<=b<=31 or a==169 and b==254):
        return {}
    if not 0<len(raw)<=find("MAX_BYTES") or not all(33<=p<=126 for p in raw):
        return {}
    s=raw.decode().split("|")
    if len(s)!=5 or s[0]!=prefix or s[1]!=protocol or re.fullmatch("[0-9a-f]{16}",s[2]) is None:
        return {}
    if re.fullmatch("[1-9][0-9]{3,4}",s[3]) is None or not 1024<=int(s[3])<=65535 \
        or int(s[3])==find("DISCOVERY_PORT") or s[4] not in "1234" or len(s[4])!=1:
        return {}
    return {"address":sender,"port":int(s[3]),"room_id":s[2],"players":int(s[4])}


class LobbyTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.policy=candidate_policy()
        cls.pins=exact_base()
    def setUp(self):
        self.host=self.policy()
        self.t=GString("1234abcd1234abcd")
        self.assertTrue(self.host.begin(self.t,GString("Мизбон")))

    def ready_all(self,host):
        for id in host.members.keys():
            self.assertTrue(host.ready(id,True,host.room_id,host.epoch))

    def test_host_identity_and_selection_version(self):
        self.assertEqual(self.host.members.keys(),[1])
        self.assertEqual(self.host.PROTOCOL,12)
        self.assertIn("const PROTOCOL_VERSION := 10",(ARGS.baseline/"game/lan_session.gd").read_text())
        self.assertFalse(self.host.begin(self.t,GString("reset")))
        self.assertFalse(self.host.admit(1,GString("duplicate")))

    def test_two_three_four_actual_socket_fixture(self):
        for n in (2,3,4):
            fixture=LoopFixture(self.policy)
            try:
                # Unpredictable/stable existing positive ENet-style identities, not slot indexes.
                actors=[(id,fixture.connect(id)) for id in (41,813,27)[:n-1]]
                for peer,s in actors:
                    self.assertTrue(fixture.exchange(s,"admit",name="Меҳмон")["accepted"])
                self.assertEqual(len(fixture.policy.members),n)
                self.assertFalse(fixture.exchange(actors[0][1],"start",token=fixture.room,
                    epoch=fixture.policy.epoch,revision=fixture.policy.revision)["accepted"])
                self.assertFalse(fixture.policy.start(1,fixture.room,fixture.policy.epoch,fixture.policy.revision))
                epoch=fixture.policy.epoch
                for peer,s in actors:
                    self.assertTrue(fixture.exchange(s,"ready",token=fixture.room,epoch=epoch,value=True)["accepted"])
                self.assertTrue(fixture.policy.ready(1,True,fixture.room,epoch))
                self.assertTrue(fixture.policy.start(1,fixture.room,epoch,fixture.policy.revision))
                self.assertEqual(fixture.policy.phase,"started")
                self.assertEqual(set(fixture.policy.members),{1,*[p for p,_ in actors]})
                self.assertFalse(fixture.policy.all_start_acked())
                for i,(_,sock) in enumerate(actors):
                    yes=fixture.exchange(sock,"ack",token=fixture.room,epoch=epoch,
                                         revision=fixture.policy.revision)["accepted"]
                    self.assertTrue(yes)
                    self.assertEqual(fixture.policy.all_start_acked(),i==len(actors)-1)
            finally:fixture.close()

    def test_rejected_fifth_before_and_after_start(self):
        f=LoopFixture(self.policy)
        try:
            for id in (7,8,9):
                self.assertTrue(f.exchange(f.connect(id),"admit",name=str(id))["accepted"])
            outsider=f.connect(77)
            self.assertFalse(f.exchange(outsider,"admit",name="extra")["accepted"])
            self.assertFalse(f.exchange(outsider,"ready",token=f.room,epoch=f.policy.epoch,value=True)["accepted"])
            self.ready_all(f.policy)
            self.assertTrue(f.policy.start(1,f.room,f.policy.epoch,f.policy.revision))
            self.assertFalse(f.exchange(outsider,"admit",name="late")["accepted"])
            self.assertEqual(f.policy.members.size(),4)
        finally:f.close()

    def test_all_30_readiness_combinations(self):
        observed = {True: 0, False: 0}
        for count in range(1, 5):
            for mask in range(1 << count):
                h = self.policy()
                self.assertTrue(h.begin(self.t, GString("host")))
                for offset in range(1, count):
                    self.assertTrue(h.admit(100 + offset, GString("guest")))
                ids = h.members.keys()
                ids.sort()
                for i, peer in enumerate(ids):
                    self.assertTrue(h.ready(peer, bool(mask & (1 << i)), self.t, h.epoch))
                yes = h.start(1, self.t, h.epoch, h.revision)
                self.assertEqual(yes, count >= 2 and mask == (1 << count) - 1)
                observed[yes] += 1
        self.assertEqual(observed, {True: 3, False: 27})

    def test_prestart_membership_change_invalidates_ready(self):
        self.assertTrue(self.host.admit(2,GString("A")))
        self.ready_all(self.host)
        e=self.host.epoch
        self.assertTrue(self.host.admit(6,GString("B")))
        self.assertFalse(self.host.ready(2,True,self.t,e))
        self.assertFalse(self.host.start(1,self.t,self.host.epoch,self.host.revision))
        self.assertTrue(self.host.remove(6))
        self.assertFalse(self.host.start(1,self.t,self.host.epoch,self.host.revision))
        self.ready_all(self.host)
        self.assertTrue(self.host.ready_to_start())

    def test_disconnect_cleanup_after_start(self):
        self.assertTrue(self.host.admit(2,GString("A")))
        self.ready_all(self.host)
        self.assertTrue(self.host.start(1,self.t,self.host.epoch,self.host.revision))
        self.assertTrue(self.host.remove(2))
        self.assertFalse(self.host.remove(2))
        self.assertFalse(self.host.remove(1))
        self.assertFalse(self.host.admit(43,GString("late")))
        self.host.clear()
        self.assertEqual(self.host.phase,"offline")
        self.assertFalse(self.host.snapshot_current)
        self.assertFalse(self.host.members)
        self.assertTrue(self.host.begin(GString("9999999999999999"),GString("new")))

    def test_wrong_room_nonhost_and_stale_revision_do_not_start(self):
        self.assertTrue(self.host.admit(2,GString("A")))
        self.ready_all(self.host)
        wrong=GString("9999999999999999")
        for actor,token,epoch,q in ((2,self.t,self.host.epoch,self.host.revision),
                                   (1,wrong,self.host.epoch,self.host.revision),
                                   (1,self.t,self.host.epoch+1,self.host.revision),
                                   (1,self.t,self.host.epoch,self.host.revision-1)):
            self.assertFalse(self.host.start(actor,token,epoch,q))
        self.assertEqual(self.host.phase,"lobby")

    def test_client_requires_valid_prior_lobby_and_transition(self):
        self.assertTrue(self.host.admit(2,GString("B")))
        self.ready_all(self.host)
        client=self.policy()
        before=self.host.snapshot()
        self.assertFalse(client.accept_snapshot(2,before,2))
        self.assertFalse(client.accept_snapshot(1,before,77))
        self.assertFalse(client.accept_snapshot(1,before,2,GString("0000000000000000")))
        self.assertTrue(self.host.start(1,self.t,self.host.epoch,self.host.revision))
        after=self.host.snapshot()
        self.assertFalse(client.accept_snapshot(1,after,2))
        self.assertTrue(client.accept_snapshot(1,before,2))
        self.assertFalse(client.accept_snapshot(1,before,2))
        wrong=wrap(deepcopy(after));wrong["revision"]+=1
        self.assertFalse(client.accept_snapshot(1,wrong,2))
        wrong=wrap(deepcopy(after));wrong["peers"][0]["ready"]=False
        self.assertFalse(client.accept_snapshot(1,wrong,2))
        self.assertTrue(client.accept_snapshot(1,after,2))
        self.assertFalse(client.accept_snapshot(1,before,2))

    def test_type_and_uniqueness_fail_closed(self):
        self.assertTrue(self.host.admit(3,GString("A")))
        data=wrap(self.host.snapshot())
        for key,wrong in (("revision",True),("epoch","2"),("host_peer_id","1"),("phase","running"),
                          ("room_id","+000000000000000"),("max_players",5)):
            q=wrap(deepcopy(data));q[key]=wrong
            self.assertFalse(self.policy.valid_snapshot(q,3),key)
        q=wrap(deepcopy(data));q["peers"][1]["peer_id"]=1
        self.assertFalse(self.policy.valid_snapshot(q,3))
        self.assertFalse(self.policy.profile_valid(GString("-"+"a"*31)))
        self.assertTrue(self.policy.profile_valid(GString("A"*32)))

    def test_packet_discovery_real_loopback_parser(self):
        host=socket.socket(socket.AF_INET,socket.SOCK_DGRAM)
        client=socket.socket(socket.AF_INET,socket.SOCK_DGRAM)
        try:
            host.bind(("127.0.0.1",0));client.bind(("127.0.0.1",0));client.settimeout(1)
            raw=b"OROM-LR099|12|1234abcd1234abcd|24565|3"
            host.sendto(raw,client.getsockname())
            data,ip=client.recvfrom(256)
            self.assertEqual(beacon_validate(data,ip[0]),{"address":"127.0.0.1","port":24565,
                  "room_id":"1234abcd1234abcd","players":3})
        finally:
            client.close();host.close()

    def test_no_dns_public_ipv6_or_malformed_discovery(self):
        r=b"OROM-LR099|12|1234abcd1234abcd|24565|3"
        for ip in ("orom.example","198.51.100.1","8.8.8.8","::1","001.1.1.1","1.2.3.4.5","172.32.0.1"):
            self.assertFalse(beacon_validate(r,ip))
        for bad in (r+b"|ip",r.replace(b"|12|",b"|11|"),r.replace(b"24565",b"24566"),
                    r.replace(b"24565",b"09999"),r[:-1]+b"5", b"x"*65,r+b"\0",b""):
            self.assertFalse(beacon_validate(bad,"127.0.0.1"))
        self.assertEqual(beacon_validate(r[:-1]+b"4","192.168.43.8")["players"],4)

    def test_no_network_side_effects_in_phone_menu_or_native_project(self):
        group=game_source("lan_group_session.gd");beacon=game_source("lan_beacon.gd")
        self.assertIn('extends "res://game/lan_session.gd"',group)
        self.assertNotRegex(group+beacon,r"HTTP|UPNP|URL|Thread|begin_save|restore_world")
        self.assertEqual(group.count("create_server("),1)
        self.assertEqual(group.count("create_client("),1)
        self.assertNotIn("255.255.255.255",group)
        host=gd_func(group,"group_host")
        self.assertLess(host.index("owned_address"),host.index("create_server"))
        self.assertLess(host.index("set_bind_ip(interface_ip)"),host.index("create_server"))
        self.assertIn("MAX_PLAYERS - 1",host)
        manual=gd_func(group,"_group_join")
        self.assertLess(manual.index("not BEACON.literal_lan(address)"),manual.index("create_client"))
        self.assertNotIn("leave()",manual)
        self.assertNotRegex(gd_func(beacon,"tick_scan"),r"put_packet|create_client|connect_to_host")

    def test_authority_boundaries_statically_match_parent_rpc(self):
        child=game_source("lan_group_session.gd");base=(ARGS.baseline/"game/lan_session.gd").read_text()
        annot=lambda s:dict((m[2],m[1]) for m in re.finditer(r"(@rpc\([^\n]*\))\nfunc (\w+)\(",s))
        old,new=annot(base),annot(child)
        for key,new_annotation in new.items():
            if key in old:self.assertEqual(old[key],new_annotation,key)
        self.assertNotRegex(child,r"@rpc[^\n]*\nfunc group_start")
        self.assertIn("multiplayer.get_remote_sender_id()",gd_func(child,"_group_ready_rpc"))
        for key in ("_transmit_world","_accept_player","_accept_world","_receive_player","_receive_seats","_receive_chat","_receive_call","_receive_voice"):
            self.assertIn("_game_data_allowed()",gd_func(child,key),key)
        self.assertIn('var storage_path := "user://OROM-lan.json"',base)
        self.assertNotIn("storage_path =",child)

    def test_no_activation_without_hook_or_pending_registration(self):
        child=game_source("lan_group_session.gd")
        launch=gd_func(child,"group_start")
        self.assertLess(launch.index("before_lobby_play.is_valid()"),launch.index("_lobby.start("))
        self.assertLess(launch.index("_lobby.start("),launch.index('_group_snapshot_rpc.rpc_id'))
        self.assertNotIn("_set_status(",launch)
        self.assertLess(launch.index("before_lobby_play.call"),launch.index("if not _group_live(mark)"))
        self.assertIn("not _pending.is_empty()",launch)
        self.assertIn("party_changed_during_start",launch)
        self.assertIn('value["revision"]',game_source("lan_lobby_policy.gd"))

    def test_exact_ack_actor_token_epoch_revision_and_unique_votes(self):
        self.assertTrue(self.host.admit(2,GString("A")))
        self.assertTrue(self.host.admit(3,GString("B")))
        self.ready_all(self.host)
        room,epoch=self.t,self.host.epoch
        rev=self.host.revision
        self.assertFalse(self.host.ack_start(2,room,epoch,rev))
        self.assertTrue(self.host.start(1,room,epoch,rev))
        rev+=1
        for who,token,party,seq in ((1,room,epoch,rev),(77,room,epoch,rev),(2,"0"*16,epoch,rev),
                                   (2,room,epoch-1,rev),(2,room,epoch,rev-1),(2,room,epoch,rev+1)):
            self.assertFalse(self.host.ack_start(who,GString(token),party,seq))
        self.assertTrue(self.host.ack_start(2,room,epoch,rev))
        self.assertFalse(self.host.ack_start(2,room,epoch,rev))
        self.assertFalse(self.host.all_start_acked())
        self.assertTrue(self.host.ack_start(3,room,epoch,rev))
        self.assertTrue(self.host.all_start_acked())
        self.host.clear()
        self.assertFalse(self.host.all_start_acked())
        self.assertFalse(self.host.ack_start(2,room,epoch,rev))

    def test_lost_or_changed_member_cannot_complete_start(self):
        self.assertTrue(self.host.admit(2,GString("A")))
        self.assertTrue(self.host.admit(3,GString("B")))
        self.ready_all(self.host)
        self.assertTrue(self.host.start(1,self.t,self.host.epoch,self.host.revision))
        epoch,rev=self.host.epoch,self.host.revision
        self.assertTrue(self.host.ack_start(2,self.t,epoch,rev))
        self.assertTrue(self.host.remove(2))
        self.assertFalse(self.host.ack_start(3,self.t,epoch,rev))
        self.assertFalse(self.host.all_start_acked())
        self.assertFalse(self.host.start_votes)
        self.assertFalse(self.host.ack_start(3,self.t,self.host.epoch,self.host.revision))
        self.assertFalse(self.host.all_start_acked())
        group=game_source("lan_group_session.gd")
        cleanup=gd_func(group,"_peer_disconnected")
        self.assertLess(cleanup.index('source_start_party_lost'),cleanup.index('_lobby.remove(id)'))
        self.assertIn('source_start_vote_timeout',gd_func(group,"_process"))

    def test_reentrant_leave_room_replace_and_route_aba_block_ack_or_receipt(self):
        initial=wrap({"active":True,"transport":15,"generation":8,"route":17,"route_revision":3,
                      "room":"1234abcd1234abcd","owner":False})
        self.assertTrue(self.policy.emission_live(initial,wrap(dict(initial))))
        for observed in (dict(initial,active=False),dict(initial,transport=7),dict(initial,generation=9),
                         dict(initial,room="a"*16),dict(initial,route=18),dict(initial,route_revision=5),
                         dict(initial,owner=True),{}):
            effects=[]
            # Callbacks run synchronously. Only the unchanged context can continue.
            def observed_callback():return wrap(observed)
            if self.policy.emission_live(initial,observed_callback()):effects.append("ack_or_receipt")
            self.assertEqual(effects,[],observed)
        group=game_source("lan_group_session.gd")
        for key,signal,action in (
            ("group_host",'_set_status("lobby_host"',"_discovery.start_advertising"),
            ("group_start",'_emit_group("waiting_for_source_start_votes")',"_group_snapshot_rpc.rpc_id"),
            ("_group_join",'_set_status("connecting"','_emit_group("joining")'),
            ("_group_snapshot_rpc",'_emit_group("waiting_for_source_start_votes")',"_group_start_ack.rpc_id"),
            ("_group_start_ack",'_emit_group("source_start_validated_gameplay_held")',"_group_start_commit.rpc_id"),
            ("_group_start_commit",'_emit_group("source_start_validated_gameplay_held")',"lobby_start_held.emit"),
            ("_group_publish","peers_changed.emit()","_emit_group(reason)"),
        ):
            f=gd_func(group,key)
            self.assertIn("_group_live(mark)",f[f.index(signal):f.index(action)],key)
        group_close=gd_func(group,"_group_close_as_error")
        self.assertLess(group_close.index("leave()"),group_close.index("_idle_live("))
        self.assertIn("_idle_live(",group_close[group_close.index("_set_status("):])

    def test_legacy_gameplay_status_and_broad_broadcast_stay_closed_permanently(self):
        child=game_source("lan_group_session.gd")
        base=(ARGS.baseline/"game/lan_session.gd").read_text()
        self.assertNotRegex(child,r'(?:state\s*=|_set_status\()\s*"(?:hosting|connected)"')
        self.assertNotIn("lobby_started",child)
        self.assertIn('snapshot["gameplay_permitted"] = false',child)
        self.assertNotRegex(child,r"_receive_\w+\.rpc\(")
        for key in ("is_host","is_connected_session"):
            self.assertIn("not _group_mode",gd_func(child,key))
            self.assertIn("super."+key,gd_func(child,key))
        for key in ("publish_world_state","_submit_player","_drive","_submit_voice","_request_sharing",
                    "_send_chat","_call_request","_request_seat","_release_seat"):
            self.assertIn("is_host()",gd_func(base,key),key)
        self.assertIn("not is_connected_session()",gd_func(base,"publish_player_state"))
        self.assertIn("not _group_mode and not _closing_group",gd_func(child,"_game_data_allowed"))
        self.assertIn("if not _group_mode:",gd_func(child,"_receive_roster"))
        self.assertNotIn("_transmit_world(",gd_func(child,"_group_start_ack"))
        self.assertIn("not _group_live(_start_context)",gd_func(child,"_group_start_commit"))
        self.assertIn("not _client_ack_sent",gd_func(child,"_group_start_commit"))


if __name__ == "__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--baseline",type=Path,required=True)
    ARGS=p.parse_args()
    unittest.main(argv=[__file__],verbosity=2)
