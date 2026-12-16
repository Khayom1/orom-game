#!/usr/bin/env python3
"""Opt-in isolated OROM native fixture. Inspect mode and invalid runs launch nothing."""
import argparse, contextlib, datetime as dt, fcntl, hashlib, json, os, platform, re, secrets, selectors, shutil, signal, socket, stat, struct, subprocess, sys, time, unicodedata, zipfile
from pathlib import Path, PurePosixPath

FORMAT="orom.lr103.native-lease/1"
MANIFEST="orom.lr103.native-source-manifest/1"
CANDIDATE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
BASE_TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
OFFICIAL_MEMBER="Godot_v4.6.3-stable_linux.x86_64"
ARCHIVE_SHA="d0bc2113065e481c9c2c2b2c37daa4e8be3fe9e27f0ab9ab0b6096e9a37907f3"
ARCHIVE_SIZE=71_806_687
OFFICIAL_TAG_COMMIT="35e80b3a8822a9df9be390814b62f44c0a9c69e8"
ORIGINAL_APP_VERSION="4.6.3.stable.official.7d41c59c4"
HISTORICAL_LEDGER="3698a430fc7f8ff08ac03f7023f3a3198e061742"
MAX_LISTED=12000
MAX_BYTES=2*1024**3
MAX_ONE_FILE=512*1024**2
MAX_LOG=32*1024**2
FIXTURES={"cold-import":("import",None,None,480)}
for case in ("valid","quarantine","missing","timeout","guest"):
    FIXTURES["checkpoint-"+case]=("checkpoint","qa/checkpoint_gate_native.gd",case,150)
FIXTURES["lan-single-process-full-v1"]=("lan","qa/lr103_lan_native_fixture.gd","full-v1",85)
ALLOWED_HYDRATED=re.compile(r"assets/rural/baked/[a-z0-9_]+\.res|assets/visual/rock/rock_rock_07_nor_gl_1k\.jpg")
HELD_DRAWS=("private_J1_state","physical_A35","real_Wi-Fi_and_devices","gameplay","APK_CI_PR_release")
LAN_ASSEMBLY_MANIFEST_SHA = "2eb73a47fd5d6bdd783334b348abec77d86b323d148f5be424fa895fa119d46f"
LAN_ASSEMBLY_LOCAL_COMMIT = "5cc25ae3aea04a16fddec53878b2c5537bad31b3"
LAN_ASSEMBLY_TREE = "2f480c7eec4ff8a9703393e8fa7fda92741e0969"
LAN_ONLY_CASE = "lan-single-process-full-v1"
LAN_STDIO_MAX = 49152
LAN_RESULT_PREFIX = "OROM_LR103_LAN_NATIVE_RESULT_V1 "
LAN_RESULT_CASES = ("two_unanimous_held", "three_stale_revision_rejoin", "four_fifth_refused",
                    "partial_ack_then_disconnect", "partial_ack_route_aba_timeout")
ARTIFICIAL_MARKER=".orom-checkpoint-native-exclusive-fixture"
LEASE_FIELDS={"schema","approval_scope","owner_cut","lease_id","issued_utc","expires_utc","execution_authority",
    "authority_evidence_sha256","environment_fingerprint","namespace_fingerprint","shared_network_namespace_fingerprint",
    "shared_pid_namespace_fingerprint","shared_mount_namespace_fingerprint","uid",
    "private_root","root_device","root_inode","source_manifest_sha256","fixture","engine"}

class Hold(ValueError):pass
def need(a,b):
    if not a:raise Hold(b)
def canonical(x):return (json.dumps(x,sort_keys=True,indent=2,ensure_ascii=True,allow_nan=False)+"\n").encode("ascii")
def sha(x):return hashlib.sha256(x).hexdigest()
def valid_hex(x,n):
    return isinstance(x,str) and re.fullmatch(r"[0-9a-f]{%d}"%n,x) is not None and x!="0"*n
def require_hex(x,n,label):need(valid_hex(x,n),label+" exact nonzero lowercase digest required")
def strict_json(raw):
    def pairs(seq):
        z={}
        for k,v in seq:
            need(k not in z,"duplicate JSON field")
            z[k]=v
        return z
    def const(s):raise Hold("non-finite JSON")
    x=json.loads(raw,object_pairs_hook=pairs,parse_constant=const)
    need(canonical(x)==raw,"noncanonical receipt/manifest bytes")
    return x
def exact_path(p):
    p=Path(p)
    need(p.is_absolute() and p.as_posix()==p.resolve(strict=True).as_posix(),"symlink, relative or noncanonical physical path")
    return p
def open_regular(path,max_bytes,*,trusted_uid=True):
    fd=os.open(path,os.O_RDONLY|os.O_NOFOLLOW|os.O_CLOEXEC|os.O_NONBLOCK)
    try:
        m=os.fstat(fd)
        need(stat.S_ISREG(m.st_mode) and m.st_nlink==1 and 0<m.st_size<=max_bytes,"nonregular, linked or oversized input")
        need(not (m.st_mode&0o022) and (not trusted_uid or m.st_uid==os.getuid()),"input custody/mode mismatch")
        return os.fdopen(fd,"rb"),m
    except BaseException:
        os.close(fd);raise
def input_bytes(p,limit):
    f,m=open_regular(p,limit)
    with f: b=f.read(limit+1); m2=os.fstat(f.fileno())
    need(len(b)==m.st_size and (m.st_ino,m.st_mtime_ns,m.st_ctime_ns)==(m2.st_ino,m2.st_mtime_ns,m2.st_ctime_ns),
         "input changed while reading")
    return b
def regular_output(path,data=None,mode=0o600):
    fd=os.open(path,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW|os.O_CLOEXEC,mode)
    f=os.fdopen(fd,"wb")
    if data is None:return f
    with f:
        f.write(data);f.flush();os.fsync(f.fileno())
def current_utc():
    return dt.datetime.now(dt.timezone.utc)
def parse_utc(t):
    need(isinstance(t,str) and re.fullmatch(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ",t) is not None,"timezone/time must be canonical UTC")
    return dt.datetime.strptime(t,"%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=dt.timezone.utc)
def exact_shape(d,keys):
    need(isinstance(d,dict) and set(d)==set(keys),"unexpected/missing fields")
def parse_lease(raw,approved,now,host,root,st,shared):
    require_hex(approved,64,"externally approved lease SHA‑256")
    need(sha(raw)==approved,"lease bytes do not match external approval")
    o=strict_json(raw);exact_shape(o,LEASE_FIELDS)
    need(o["schema"]==FORMAT and o["approval_scope"]=="allow_one_isolated_native_fixture" and o["owner_cut"]==HISTORICAL_LEDGER,
         "wrong owner or scope; prep is not authority to run")
    for k in ("lease_id","authority_evidence_sha256","environment_fingerprint","namespace_fingerprint",
              "shared_network_namespace_fingerprint","shared_pid_namespace_fingerprint",
              "shared_mount_namespace_fingerprint","source_manifest_sha256"):require_hex(o[k],64,k)
    need(o["execution_authority"] in ("verified_dedicated_execution_domain","verified_same_host_exclusive_writer_lease"),
         "no positive independently attested execution authority")
    a,b=parse_utc(o["issued_utc"]),parse_utc(o["expires_utc"])
    need(a<=now<b and b-a<=dt.timedelta(minutes=45),"lease not current, or longer than bounded scope")
    need(host and host["environment_fingerprint"]==o["environment_fingerprint"] and host["namespace_fingerprint"]==o["namespace_fingerprint"],
         "unverified current Linux execution identity")
    for k in ("network_namespace_fingerprint","pid_namespace_fingerprint","mount_namespace_fingerprint"):
        need(shared and shared.get(k)==o["shared_"+k],"lease does not bind the recorded shared reference")
        need(valid_hex(host.get(k),64) and host[k]!=o["shared_"+k],"shared "+k.replace("_fingerprint","")+" is ineligible")
    need((o["uid"],o["root_device"],o["root_inode"],o["private_root"])==(os.getuid(),st.st_dev,st.st_ino,str(root)),
         "owner-controlled isolated parent is not the approved inode")
    need(o["fixture"] in FIXTURES,"fixture not in command allowlist")
    e=o["engine"]
    exact_shape(e,{"kind","archive_sha256","release","member_sha256","expected_version","independent_basis_sha256"})
    need(e["release"]=="4.6.3-stable" and e["archive_sha256"]==ARCHIVE_SHA,"do not substitute PATH or another release")
    require_hex(e["member_sha256"],64,"separate independently approved binary SHA‑256")
    require_hex(e["independent_basis_sha256"],64,"engine attestation provenance")
    need(isinstance(e["expected_version"],str) and re.fullmatch(r"4\.6\.3\.stable\.official\.[a-f0-9]{9,40}",e["expected_version"]),
         "exact approved 4.6.3 build string required")
    if e["kind"]=="historical_exact_binary_attestation":
        need(e["expected_version"]==ORIGINAL_APP_VERSION,"historical receipt mismatch; require separate official rebaseline")
    else:
        need(e["kind"]=="official_4_6_3_independently_reviewed_rebaseline","source tag/version text alone is not exact engine authority")
    return o
def host_witness():
    try:
        ns={k:os.readlink("/proc/self/ns/"+k) for k in ("pid","mnt","net","user")}
        boot=Path("/proc/sys/kernel/random/boot_id").read_text().strip()
        need(boot and all(ns.values()),"namespace data is incomplete")
        return {"environment_fingerprint":sha(canonical({"boot":boot,"uid":os.getuid(),"arch":platform.machine(),"os":sys.platform})),
                "namespace_fingerprint":sha(canonical({"boot":boot,"ns":ns,"uid":os.getuid()})),
                "network_namespace_fingerprint":sha(canonical({"boot":boot,"net":ns["net"]})),
                "pid_namespace_fingerprint":sha(canonical({"boot":boot,"pid":ns["pid"]})),
                "mount_namespace_fingerprint":sha(canonical({"boot":boot,"mnt":ns["mnt"]}))}
    except (OSError,Hold):return {}
def local_observation():
    seen=0; hits=[]
    for p in Path("/proc").iterdir():
        if not p.name.isdecimal():continue
        try:
            if p.stat().st_uid!=os.getuid():continue
            comm=(p/"comm").read_text().strip();seen+=1
            if re.match(r"(?i)^(godot|adb\b)",comm):
                hits.append(comm)
        except OSError:continue
    ifaces=[];routes=[]
    try:
        ifaces=[l.split(":",1)[0].strip() for l in Path("/proc/net/dev").read_text().splitlines()[2:] if ":" in l]
        routes=[l.split()[0] for l in Path("/proc/net/route").read_text().splitlines()[1:] if l.split()]
    except OSError:pass
    return {"state":"HOLD_NO_EXTERNAL_NATIVE_SEAT_AUTHORITY","platform":platform.machine(),
            "visible_same_uid_count":seen,"visible_same_uid_godot_adb":sorted(hits),
            "visible_network_interface_names":sorted(ifaces),"visible_ipv4_route_interfaces":sorted(routes),
            "host_namespace_witness":host_witness(),"not_hostwide_process_inventory":True,"native_launched":False}
def validate_net(ifnames,routes4,routes6,leased_ns,shared_ns):
    need(set(ifnames)=={"lo"} and len(ifnames)==1,"not a strictly loopback-only independent network namespace")
    need(leased_ns!=shared_ns and valid_hex(leased_ns,64) and valid_hex(shared_ns,64),"network namespace is not independently isolated")
    for l in routes4:
        f=l.split()
        if f and f[0]!="Iface":need(f[0]=="lo","IPv4 egress route refused")
    for l in routes6:
        f=l.split()
        if f:need(f[-1]=="lo","IPv6 egress route refused")
def runtime_loopback(host,o):
    n=[p[1] for p in socket.if_nameindex()]
    validate_net(n,Path("/proc/net/route").read_text().splitlines(),
                 Path("/proc/net/ipv6_route").read_text().splitlines(),host.get("network_namespace_fingerprint"),
                 o["shared_network_namespace_fingerprint"])
    # Bind only an ephemeral private UDP/TCP loopback address; close immediately.
    for typ in (socket.SOCK_STREAM,socket.SOCK_DGRAM):
        with socket.socket(socket.AF_INET,typ) as s:s.bind(("127.0.0.1",0))
    return True
def validated_parent(path):
    p=exact_path(path)
    need(re.fullmatch(r"orom-lr103-native-private-[a-z0-9-]{8,64}",p.name),"dedicated named private root required")
    need(str(p).startswith("/workspace/scratch/"),"native execution may not use the shared files or an active worktree")
    m=p.lstat()
    need(stat.S_ISDIR(m.st_mode) and m.st_uid==os.getuid() and m.st_mode&0o777==0o700,"private root owner/mode mismatch")
    return p,m
def clean_rel(p):
    q=PurePosixPath(p)
    need(isinstance(p,str) and q.as_posix()==p and not q.is_absolute() and 1<=len(q.parts)<=20 and len(p)<=300,
         "noncanonical relative path")
    for k in q.parts:
        need(k not in (".","..") and k.casefold() not in {".git",".godot","override.cfg"} and
             not k.endswith(("."," ")) and "\\" not in k and "\0" not in k and
             all(ord(c)>=32 and ord(c)!=127 for c in k) and unicodedata.normalize("NFC",k)==k,"unsafe source path")
    return q
def load_manifest(raw,pin,fixture):
    require_hex(pin,64,"source manifest pin")
    need(sha(raw)==pin,"source manifest differs from trusted lease")
    x=strict_json(raw)
    exact_shape(x,{"schema","source_kind","commit","tracked_tree","hydration_approval_sha256","tracked","hydrated"})
    need(x["schema"]==MANIFEST and x["source_kind"] in ("public_historical_90","reviewed_reconciled_candidate"),
         "unknown source scope")
    require_hex(x["commit"],40,"source commit");require_hex(x["tracked_tree"],40,"tracked SHA-1 tree")
    if x["source_kind"]=="public_historical_90":
        need(x["commit"]==CANDIDATE and x["tracked_tree"]==BASE_TREE,"wrong public #90")
    else: need(x["commit"]!=CANDIDATE and x["tracked_tree"]!=BASE_TREE,"candidate must have independently approved distinct tree")
    t,h=x["tracked"],x["hydrated"]
    need(isinstance(t,dict) and isinstance(h,dict) and len(t)+len(h)<=MAX_LISTED and not (t.keys()&h.keys()),"invalid source coverage")
    need("project.godot" in t and "game/main.tscn" in t,"actual exact Godot project source required")
    if h:
        require_hex(x["hydration_approval_sha256"],64,"independent exact hydration ledger")
        need(all(ALLOWED_HYDRATED.fullmatch(p) for p in h),"unapproved hydration path outside exact bake/media scope")
    else:need(x["hydration_approval_sha256"] is None,"unneeded hydration approval")
    case=FIXTURES[fixture]
    if case[1]:need(x["source_kind"]=="reviewed_reconciled_candidate" and case[1] in t,
                    "fixture must be tracked in independently reconciled source")
    known={};total=0
    for p,e in {**t,**h}.items():
        q=clean_rel(p)
        for i in range(1,len(q.parts)+1):
            k="/".join(q.parts[:i])
            need(known.setdefault(k.casefold(),k)==k,"case-ambiguous source namespace")
        exact_shape(e,{"sha256","bytes","mode"}); require_hex(e["sha256"],64,"source byte pin")
        need(type(e["bytes"]) is int and 0<=e["bytes"]<=MAX_ONE_FILE and e["mode"] in ("100644","100755"),"source byte/mode scope")
        total+=e["bytes"]
    need(0<total<=MAX_BYTES,"source size budget")
    return x
def git_blob(data):
    return hashlib.sha1(f"blob {len(data)}\0".encode()+data).hexdigest()
def git_tree(records):
    root={}
    for path,(mode,oid) in records.items():
        d=root;q=clean_rel(path)
        for part in q.parts[:-1]:
            d=d.setdefault(part,{})
            need(isinstance(d,dict),"file shadows directory")
        need(q.name not in d,"duplicate or obstructed path")
        d[q.name]=(mode,oid)
    def tree(d):
        items=sorted(d.items(),key=lambda kv:kv[0].encode()+ (b"/" if isinstance(kv[1],dict) else b""))
        content=b"".join(("40000" if isinstance(v,dict) else v[0]).encode()+b" "+name.encode()+b"\0"+
                         bytes.fromhex(tree(v) if isinstance(v,dict) else v[1]) for name,v in items)
        return hashlib.sha1(f"tree {len(content)}\0".encode()+content).hexdigest()
    return tree(root)
def files_below(root):
    out={}
    for directory,dirs,files in os.walk(root,followlinks=False):
        for name in dirs+files:
            p=Path(directory)/name;q=p.relative_to(root).as_posix();clean_rel(q);m=p.lstat()
            if name in dirs:need(stat.S_ISDIR(m.st_mode),"aliased source directory")
            else:need(stat.S_ISREG(m.st_mode) and m.st_nlink==1,"symlink/special/shared inode refused")
            need(m.st_uid==os.getuid() and not m.st_mode&0o022,"unowned or shared source path")
            if name not in dirs:out[q]=p
    return out
def stage_source(raw_root,dest,m):
    t,h=m["tracked"],m["hydrated"]; allrows={**t,**h}
    got=files_below(raw_root)
    need(set(got)==set(allrows),"untracked overlay, absent dependency, cache or changed source inventory")
    framed={}
    for p,e in sorted(allrows.items()):
        source=got[p];mode=e["mode"]
        need(exact_path(source).is_relative_to(raw_root),"source changed to alias")
        dest_path=dest/p;dest_path.parent.mkdir(mode=0o700,parents=True,exist_ok=True)
        fd=os.open(source,os.O_RDONLY|os.O_NOFOLLOW|os.O_CLOEXEC|os.O_NONBLOCK)
        with os.fdopen(fd,"rb") as f,regular_output(dest_path) as out:
            st=os.fstat(f.fileno())
            need(stat.S_ISREG(st.st_mode) and st.st_nlink==1 and st.st_uid==os.getuid() and not st.st_mode&0o022 and
                 st.st_size==e["bytes"] and ("100755" if st.st_mode&stat.S_IXUSR else "100644")==mode,"input framing/mode differs")
            sh=hashlib.sha256(); g=hashlib.sha1(f"blob {st.st_size}\0".encode()); count=0
            while buf:=f.read(1024*1024):
                count+=len(buf);need(count<=st.st_size,"source grew during stage")
                sh.update(buf);g.update(buf);out.write(buf)
            after=os.fstat(f.fileno())
            need(count==st.st_size and sh.hexdigest()==e["sha256"] and (st.st_ino,st.st_mtime_ns,st.st_ctime_ns)==
                 (after.st_ino,after.st_mtime_ns,after.st_ctime_ns),"source bytes drift")
            if p in t:framed[p]=(mode,g.hexdigest())
        if mode=="100755":dest_path.chmod(0o700)
    need(git_tree(framed)==m["tracked_tree"],"complete tracked tree reconstruction refused")
    return len(t),len(h)
def elf_header(x):
    return len(x)==64 and x[:7]==b"\x7fELF\x02\x01\x01" and struct.unpack_from("<HHI",x,16) in ((2,62,1),(3,62,1))
def archive_identity(archive,dest=None,engine=None):
    f,a=open_regular(archive,ARCHIVE_SIZE)
    with f:
        need(a.st_size==ARCHIVE_SIZE,"wrong official archive size")
        need(hashlib.file_digest(f,"sha256").hexdigest()==ARCHIVE_SHA,"official ZIP SHA‑256 mismatch")
        f.seek(0)
        with zipfile.ZipFile(f) as z:
            entries=z.infolist()
            need(len(entries)==1 and entries[0].filename==OFFICIAL_MEMBER and not entries[0].is_dir() and
                 1_000_000<entries[0].file_size<=320*1024*1024 and
                 (entries[0].external_attr>>16)&0o170000 in (0,stat.S_IFREG),"unexpected official archive member")
            h=hashlib.sha256()
            markers={name:False for name in ("4.6.3.stable.official",OFFICIAL_TAG_COMMIT,ORIGINAL_APP_VERSION.split(".")[-1])}
            tail=b""
            output=regular_output(dest) if dest is not None else contextlib.nullcontext(None)
            with z.open(entries[0],"r") as s,output as w:
                hdr=s.read(64);need(elf_header(hdr),"archive member not Linux x86_64 executable")
                h.update(hdr)
                if w:w.write(hdr)
                bytes_seen=len(hdr)
                while b:=s.read(1024*1024):
                    bytes_seen+=len(b);need(bytes_seen<=entries[0].file_size,"archive expanded past pin")
                    h.update(b)
                    if w:w.write(b)
                    scan=tail+b
                    for key in markers:markers[key]=markers[key] or key.encode() in scan
                    tail=scan[-128:]
            need(bytes_seen==entries[0].file_size,"archive member size differs")
            if engine is not None:
                need(h.hexdigest()==engine["member_sha256"],
                     "archive verified, but extracted executable differs from independent exact engine SHA")
        after=os.fstat(f.fileno())
        need((a.st_ino,a.st_mtime_ns,a.st_ctime_ns)==(after.st_ino,after.st_mtime_ns,after.st_ctime_ns),"archive drift")
    if dest is not None:dest.chmod(0o700)
    return {"state":"OFFICIAL_ARCHIVE_STATIC_IDENTITY_ONLY","release":"4.6.3-stable","archive_sha256":ARCHIVE_SHA,
            "archive_bytes":ARCHIVE_SIZE,"member":OFFICIAL_MEMBER,"member_sha256":h.hexdigest(),"member_bytes":bytes_seen,
            "observable_binary_string_markers":markers,"marker_is_not_a_version_execution":True,
            "engine_not_executed":True,"historical_exact_match_claimed":False,"native_seat_granted":False}
def fresh_env(base):
    base.mkdir(mode=0o700)
    dirs={s:base/d for s,d in {"HOME":"home","XDG_DATA_HOME":"xdg-data","XDG_CONFIG_HOME":"xdg-config",
                 "XDG_CACHE_HOME":"xdg-cache","XDG_STATE_HOME":"xdg-state","XDG_RUNTIME_DIR":"xdg-runtime","TMPDIR":"tmp"}.items()}
    for p in dirs.values():p.mkdir(mode=0o700)
    return {**{k:str(v) for k,v in dirs.items()},"PATH":"/usr/bin:/bin","LANG":"C.UTF-8","LC_ALL":"C.UTF-8"}
def fixture_profile(run,project,lease_id,fixture):
    env=fresh_env(run/"fixture-profile")
    suffix="orom-checkpoint-native-fixture-"+lease_id[:20]
    user=Path(env["XDG_DATA_HOME"])/suffix;user.mkdir(mode=0o700)
    nonce=secrets.token_hex(32)
    regular_output(user/ARTIFICIAL_MARKER,nonce.encode())
    # This private test override never changes the validated inputs. Godot's
    # desktop default file logger otherwise populates the marker-only app home.
    scoped_lan=FIXTURES[fixture][0]=="lan"
    text=('[application]\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir_name="'+suffix+'"\n'+
          ('run/main_scene=""\n' if scoped_lan else '')+
          '\n[debug]\nfile_logging/enable_file_logging=false\nfile_logging/enable_file_logging.pc=false\n')
    regular_output(project/"override.cfg",text.encode())
    return {**env,"OROM_CHECKPOINT_NATIVE_FIXTURE_HOME":str(user),"OROM_CHECKPOINT_NATIVE_FIXTURE_NONCE":nonce,
            "OROM_LR103_NATIVE_FIXTURE":fixture},user
def profile_generation(user):
    evidence={}
    for directory,dirs,files in os.walk(user,followlinks=False):
        need(len(evidence)+len(dirs)+len(files)<=500,"too many private fixture profile entries")
        for name in dirs+files:
            q=Path(directory)/name; k=q.relative_to(user).as_posix(); clean_rel(k)
            st=q.lstat()
            need(st.st_uid==os.getuid(),"non-owned fixture profile entry")
            if name in dirs:
                need(stat.S_ISDIR(st.st_mode),"fixture profile directory alias")
                evidence[k]={"kind":"directory"}
                continue
            need(stat.S_ISREG(st.st_mode) and st.st_nlink==1 and st.st_size<=64*1024**2,"unsafe fixture output inode")
            fd=os.open(q,os.O_RDONLY|os.O_NOFOLLOW|os.O_CLOEXEC|os.O_NONBLOCK)
            with os.fdopen(fd,"rb") as f:
                real=os.fstat(f.fileno())
                need((st.st_dev,st.st_ino,st.st_size)==(real.st_dev,real.st_ino,real.st_size),"profile output raced")
                evidence[k]={"kind":"file","bytes":st.st_size,"sha256":hashlib.file_digest(f,"sha256").hexdigest()}
    return sha(canonical(evidence))
def native_argv(binary,project,fixture):
    mode,script,case,seconds=FIXTURES[fixture]
    argv=[str(binary),"--headless","--path",str(project)]
    return (argv+(["--import"] if mode=="import" else ["--script","res://"+script,"--",case]),seconds)
def child(argv,log,env,cwd,deadline):
    # Invoked only after external receipt, isolation, hash, slot and lease consumption.
    # Kill only our launched session group on timeout; never inspect/stop foreign jobs.
    with regular_output(log) as out:
        with subprocess.Popen(argv,stdin=subprocess.DEVNULL,stdout=out,stderr=subprocess.STDOUT,
                              env=env,cwd=cwd,start_new_session=True) as p:
            try:
                start=time.monotonic()
                while p.poll() is None:
                    if time.monotonic()-start>deadline or os.fstat(out.fileno()).st_size>MAX_LOG:
                        os.killpg(p.pid,signal.SIGKILL);p.wait()
                        raise Hold("only authorized child hit time/log limit")
                    time.sleep(0.1)
                need(os.fstat(out.fileno()).st_size<=MAX_LOG,"authorized child exceeded log budget")
                return p.returncode
            except BaseException:
                if p.poll() is None:
                    os.killpg(p.pid,signal.SIGKILL);p.wait()
                raise
def require_this_lan_stage(o):
    need(o["fixture"] == LAN_ONLY_CASE and o["source_manifest_sha256"] == LAN_ASSEMBLY_MANIFEST_SHA,
         "LAN successor requires this one exact independent fixture project/manifest")


def bounded_lan_chunk(out,data,used):
    need(type(used) is int and 0 <= used <= LAN_STDIO_MAX, "LAN bounded capture state invalid")
    left = LAN_STDIO_MAX - used
    # The retained transcript can never exceed the classifier limit even if
    # the authorized child writes faster than the monitoring loop.
    out.write(data[:left])
    need(len(data) <= left, "LAN native transcript exceeded exactly 49152 bytes")
    return used + len(data)


def bounded_lan_child(argv,log,env,cwd,deadline):
    with regular_output(log) as out:
        with subprocess.Popen(argv,stdin=subprocess.DEVNULL,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,
                              env=env,cwd=cwd,start_new_session=True) as p:
            fd = p.stdout.fileno()
            os.set_blocking(fd,False)
            used = 0
            start = time.monotonic()
            try:
                with selectors.DefaultSelector() as waiting:
                    waiting.register(fd,selectors.EVENT_READ)
                    while waiting.get_map() or p.poll() is None:
                        left = deadline - (time.monotonic() - start)
                        need(left > 0, "only authorized LAN child reached its deadline")
                        if not waiting.get_map():
                            time.sleep(min(left,0.025))
                            continue
                        for key,_ in waiting.select(min(0.1,left)):
                            try:
                                chunk = os.read(key.fd,min(65536,LAN_STDIO_MAX-used+1))
                            except BlockingIOError:
                                continue
                            if not chunk:
                                waiting.unregister(key.fd)
                            else:
                                used = bounded_lan_chunk(out,chunk,used)
                out.flush()
                return p.returncode
            except BaseException:
                # Never signal an unrelated process: this is only the newly
                # launched, still-running session leader in the attested seat.
                if p.poll() is None:
                    os.killpg(p.pid,signal.SIGKILL)
                    p.wait()
                raise


def inspect_lan_transcript(raw):
    need(type(raw) is bytes and 0 < len(raw) <= LAN_STDIO_MAX, "bounded LAN transcript required")
    lines = raw.decode("utf-8",errors="strict").splitlines()
    matches = [line[len(LAN_RESULT_PREFIX):] for line in lines if line.startswith(LAN_RESULT_PREFIX)]
    need(len(matches) == 1, "exactly one LAN result banner")
    def pairs(items):
        result = {}
        for k,v in items:
            need(k not in result,"duplicate LAN result field")
            result[k]=v
        return result
    def bad(value):
        raise Hold("nonfinite LAN result")
    x=json.loads(matches[0],object_pairs_hook=pairs,parse_constant=bad)
    exact_shape(x,{"schema","fixture","base","lobby_release","source_guarded","scope","engine_processes",
                   "device_count","cases","failures","gameplay_verified","physical_device_verified","external_network"})
    need(x["schema"]=="orom.lr103.lan-loopback-result/1" and x["fixture"]==LAN_ONLY_CASE and
         x["base"]==CANDIDATE and x["lobby_release"]=="8ed819de6afc63da540a7e416cab421b20fa8bd9" and
         x["scope"]=="single_process_real_loopback","LAN result semantic identity mismatch")
    need(type(x["engine_processes"]) is int and x["engine_processes"]==1 and type(x["device_count"]) is int
         and x["device_count"]==0 and all(x[k] is False for k in
             ("gameplay_verified","physical_device_verified","external_network")),"LAN transcript overclaim")
    need(x["source_guarded"] is True and x["failures"]==[] and isinstance(x["cases"],list)
         and len(x["cases"])==len(LAN_RESULT_CASES),"bounded transcript is incomplete or reports failures")
    for case,wanted in zip(x["cases"],LAN_RESULT_CASES):
        exact_shape(case,{"id","ok"})
        need(case["id"]==wanted and case["ok"] is True,"ordered successful LAN cases required")
    return {"reported_cases":list(LAN_RESULT_CASES),"transcript_bytes":len(raw),"native_claim_scope":"one_process_private_loopback_only",
            "device_or_gameplay_approval":False}


def actual_run(root,lease_pin):
    need(sys.platform=="linux" and platform.machine()=="x86_64" and os.getuid()!=0,"unsupported or root runtime")
    root,m=validated_parent(root)
    inst=exact_path(root/"inputs")
    for item in ("lease.json","source-manifest.json","Godot_v4.6.3-stable_linux.x86_64.zip","project"):
        need(exact_path(inst/item).is_relative_to(inst),"approved local staging only")
    host=host_witness()
    lease_raw=input_bytes(inst/"lease.json",128*1024)
    known=Path(__file__).with_name("initial-shared-reference.json").read_bytes()
    shared=strict_json(known)["host_namespace_witness"]
    o=parse_lease(lease_raw,lease_pin,current_utc(),host,root,m,shared)
    require_this_lan_stage(o)
    source=load_manifest(input_bytes(inst/"source-manifest.json",8*1024**2),o["source_manifest_sha256"],o["fixture"])
    need(source["commit"]==LAN_ASSEMBLY_LOCAL_COMMIT and source["tracked_tree"]==LAN_ASSEMBLY_TREE
         and len(source["tracked"])==816 and not source["hydrated"] and source["hydration_approval_sha256"] is None,
         "LAN standalone stage tree or exact source-only asset inventory changed")
    required_space=4*1024**3
    need(shutil.disk_usage(root).free>=required_space,"verified private workspace does not have four GiB free")
    need(not local_observation()["visible_same_uid_godot_adb"],"already visible native/adb runtime; do not stop/reuse it")
    need(runtime_loopback(host,o),"verified loopback-only seat unavailable")
    lease_path=root/"cooperative-native.lock"
    fd=os.open(lease_path,os.O_RDWR|os.O_CREAT|os.O_NOFOLLOW|os.O_CLOEXEC,0o600)
    with os.fdopen(fd,"rb+") as f:
        fst=os.fstat(f.fileno())
        need(stat.S_ISREG(fst.st_mode) and fst.st_nlink==1 and fst.st_uid==os.getuid() and fst.st_mode&0o777==0o600,
             "private runtime lock inode is unsafe")
        fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB)
        run=root/("run-"+o["lease_id"])
        run.mkdir(mode=0o700) # one-shot lease; never remove/reuse even after refusal
        work=run/"project"; work.mkdir(mode=0o700)
        binary=run/OFFICIAL_MEMBER
        try:
            cnt,hyd=stage_source(exact_path(inst/"project"),work,source)
            bh=archive_identity(inst/(OFFICIAL_MEMBER+".zip"),binary,o["engine"])["member_sha256"]
            check=parse_lease(lease_raw,lease_pin,current_utc(),host_witness(),root,root.lstat(),shared)
            need(runtime_loopback(host_witness(),check),"runtime network changed before launch")
            version_env=fresh_env(run/"version-profile")
            expiry=parse_utc(o["expires_utc"])
            remaining=lambda: (expiry-current_utc()).total_seconds()
            need(remaining()>10 and not local_observation()["visible_same_uid_godot_adb"],"lease expired or competing visible runtime")
            version_log=run/"version.log"
            rc=child([str(binary),"--version"],version_log,version_env,run,min(10,remaining()))
            observed=input_bytes(version_log,2048).decode("ascii").strip()
            need(rc==0 and observed==o["engine"]["expected_version"],"exact executable version mismatch; fixture not run")
            env,user=fixture_profile(run,work,o["lease_id"],o["fixture"])
            before=profile_generation(user)
            need(set(k.name for k in user.iterdir())=={ARTIFICIAL_MARKER},"user-data root no longer marker-only")
            argv,seconds=native_argv(binary,work,o["fixture"])
            need(os.fstat(f.fileno()).st_nlink==1 and remaining()>seconds,"lease cannot cover full allowed fixture deadline")
            rc=bounded_lan_child(argv,run/"fixture.log",env,work,min(seconds,remaining()))
            raw_lan = (run/"fixture.log").read_bytes()
            need(len(raw_lan) <= LAN_STDIO_MAX, "captured LAN transcript exceeded hard bound")
            lan_report = inspect_lan_transcript(raw_lan) if rc == 0 else None
            status="FIXTURE_EXIT_0_REVIEW_REQUIRED" if rc==0 else "FIXTURE_FAILED"
            after=profile_generation(user)
            receipt={"state":status,"lease_consumed":True,"source_tree":source["tracked_tree"],"source_commit":source["commit"],
                     "fixture_profile_before_sha256":before,"fixture_profile_after_sha256":after,
                     "version_log_sha256":sha(input_bytes(version_log,2048)),
                     "fixture_log_sha256":sha(raw_lan),"lan_report":lan_report,
                     "source_admission":"exact_local_LAN_fixture_source_manifest_only",
                     "input_tracked_files":cnt,"input_approved_hydration_files":hyd,"fixture":o["fixture"],"exit":rc,
                     "source_manifest_sha256":o["source_manifest_sha256"],"engine_binary_sha256":bh,"version":observed,
                     "independent_engine_basis_sha256":o["engine"]["independent_basis_sha256"],
                     "lock_and_namespace_rechecked":True,"pending":list(HELD_DRAWS),
                     "native_fixture_ran":True,"device_or_release_certificate":False}
            regular_output(run/"receipt.json",canonical(receipt))
            return receipt,0 if rc==0 else 4
        except (OSError,Hold,ValueError,zipfile.BadZipFile) as exc:
            regular_output(run/"receipt.json",canonical({"state":"HOLD_AFTER_LEASE_CONSUMED",
                           "reason":str(exc),"lease_consumed":True,"scope":o["fixture"],
                           "native_version_invoked":(run/"version.log").exists(),
                           "native_fixture_may_have_started":(run/"fixture.log").exists(),
                           "device_or_release_certificate":False}))
            raise
def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--root",type=Path);p.add_argument("--approved-lease-sha256");p.add_argument("--archive",type=Path)
    p.add_argument("mode",choices=("inspect","audit-archive","run"))
    a=p.parse_args()
    try:
        if a.mode=="inspect":
            need(a.root is None and a.approved_lease_sha256 is None and a.archive is None,"inspect takes no trusted/active inputs")
            out=local_observation();rc=0
        elif a.mode=="audit-archive":
            need(a.archive is not None and a.approved_lease_sha256 is None and a.root is None,
                 "source audit accepts a local archive only, not runtime authority")
            out=archive_identity(exact_path(a.archive));rc=0
        else:
            need(a.root is not None and a.archive is None and valid_hex(a.approved_lease_sha256,64),"verified lease and private root are required; no process launched")
            out,rc=actual_run(a.root,a.approved_lease_sha256)
        sys.stdout.buffer.write(canonical(out));return rc
    except (Hold,OSError,ValueError,TypeError,KeyError,zipfile.BadZipFile) as exc:
        print("HOLD: "+str(exc),file=sys.stderr);return 2
if __name__=="__main__":sys.exit(main())
