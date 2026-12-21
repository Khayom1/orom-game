"""Read-only observation of the original 2-process room_local_menu_rejoin gate. No timeout edits."""
import argparse, hashlib, json, os, pathlib, re, subprocess, sys, tempfile, time, zipfile
from collections import defaultdict
Path=pathlib.Path
def shas(data):
 return hashlib.sha1(b"blob "+str(len(data)).encode()+b"\0"+data).hexdigest()
def verify_inputs(a):
 with zipfile.ZipFile(a.pack) as z:
  for path,sha in {"qa/room_local_menu_rejoin.gd":"a9f2f82519a2c3fa78156386da3fe71728f927fb","qa/yozgand_lan_replica_capsule_peer.gd":"a7209c08ef395d69a24b14564faca8e3a0cb7a70"}.items():
   data=z.read(path);assert shas(data)==sha and (path.endswith("capsule_peer.gd") or b"wait_for(ready_pair,85.)" in data)
  stamp=json.loads(z.read("assets/build_info.json"))["source_commit"]
 src=a.observer.read_text();assert src.startswith('extends "res://qa/room_local_menu_rejoin.gd"\n') and not re.search(r"^func (?:compare|ready_pair|wait_for|tap|touch_any|run|pilot|observe_guest)\(",src,re.M)
 assert a.expected==stamp
 return stamp
def sample(p):
 try:
  fields=Path(f"/proc/{p.pid}/stat").read_text().rsplit(')',1)[1].split()
  d=dict(cpu_ticks=int(fields[11])+int(fields[12]),rss_pages=int(fields[21]),threads=int(fields[17]),state=fields[0])
  sched=Path(f"/proc/{p.pid}/schedstat").read_text().split()
  d.update(main_run_ns=int(sched[0]),main_runnable_wait_ns=int(sched[1]));return d
 except (OSError,ValueError,IndexError): return {}
def read_role(log,r):
 s=log.read_text(errors="replace");rows=[json.loads(l[13:]) for l in s.splitlines() if l.startswith("REJOIN_TRACE ")]
 match=re.findall(r"^C9_NATIVE "+r+r" (\d+)/(\d+)$",s,re.M)
 errors=[l for l in s.splitlines() if re.match(r"^(FAIL |ERROR:|SCRIPT ERROR:|WARNING:.*leak)|CrashHandler|signal 11",l)]
 transitions=defaultdict(list); born={}
 by_world=defaultdict(list)
 for v in rows:
  w=v["world"]
  if w:
   born.setdefault(w,v["elapsed_ms"]);by_world[w].append(v)
   if not transitions[w] or transitions[w][-1][1]!=v["stage"]:transitions[w].append([v["elapsed_ms"],v["stage"]])
 out=[]
 joins=[x for x in rows if x["event"]=="stock_menu_join_requested"]
 for w,arr in by_world.items():
  first=born[w]; ext=[x for x in arr if x["stage"]=="exteriors"]; mounted=next((x for x in arr if x.get("mounted") and x.get("session_active")),None)
  mounted_rows=[x for x in arr if x.get("mounted") and x.get("remote")]
  beacon=mounted_rows[0] if mounted_rows else None
  # Distinguish actual new pose/car counter movement after this mounted world
  # from merely seeing an old nonzero value. No new observation => report null.
  received=next((x for x in mounted_rows[1:] if x.get("pose_rx",0)>beacon.get("pose_rx",0) and x.get("car_rx",0)>beacon.get("car_rx",0)),None) if beacon else None
  preceding=[x for x in joins if x["elapsed_ms"]<=first]
  origin=preceding[-1]["elapsed_ms"] if preceding else None
  out.append({"actual_guest_join_signal_ms":origin,"join_to_mount_ms":mounted["elapsed_ms"]-origin if mounted and origin is not None else None,"join_to_actual_new_pose_and_car_ms":received["elapsed_ms"]-origin if received and origin is not None else None,"world":w,"first_seen_ms":first,"stages_ms":transitions[w],"last_seen_ms":arr[-1]["elapsed_ms"],
     "successful_world_mount_ms":mounted["elapsed_ms"] if mounted else None,"mount_since_first_world_observed_ms":mounted["elapsed_ms"]-first if mounted else None,
     "postmount_new_pose_and_car_ms":received["elapsed_ms"] if received else None,"postmount_new_pose_and_car_since_world_ms":received["elapsed_ms"]-first if received else None,
     "exterior_observations":len(ext),"peak_exterior_cells":max((x.get("exterior_cells",-1) for x in arr),default=-1),
     "peak_exterior_built":max((x.get("exterior_buildings",-1) for x in arr),default=-1),"largest_observed_main_frame_gap_ms":max((x["max_frame_gap_since_row_ms"] for x in arr),default=0)})
 events=[x for x in rows if x["event"]=="stock_menu_join_requested" or x["event"].startswith("fail:") or "rejoin same running room using stock button" in x["event"] or "new counterpart and streams ready" in x["event"]]
 return {"verdict":match[-1] if match else None,"errors":errors,"worlds":out,"actual_rejoin_events":events,"sample_count":len(rows)}
def main():
 q=argparse.ArgumentParser()
 for k in ["pack","observer","godot","project","out"]: q.add_argument("--"+k,type=Path,required=True)
 q.add_argument("--expected",required=True);q.add_argument("--expected-pack-sha",required=True);q.add_argument("--preflight-only",action="store_true")
 a=q.parse_args();stamp=verify_inputs(a)
 if a.preflight_only:
  print("PASS SAME SOURCE-BOUND FIXTURE",stamp,"No native process started.");return 0
 with a.pack.open("rb") as packed: pack_sha=hashlib.file_digest(packed,"sha256").hexdigest()
 if not re.fullmatch(r"[0-9a-f]{64}",a.expected_pack_sha) or pack_sha!=a.expected_pack_sha:raise SystemExit("Refusing unmatched QA artifact: "+pack_sha)
 observer_sha=hashlib.sha256(a.observer.read_bytes()).hexdigest()
 a.out.mkdir(mode=0o700,parents=True,exist_ok=False);procs={};files=[]
 with tempfile.TemporaryDirectory(prefix="orom-gated-observation-") as td:
  work=Path(td);ev=work/"pair";ev.mkdir()
  start=time.monotonic(); utc=time.time();timedout=False;max_monitor=0
  try:
   for r in ["host","guest"]:
    e={**os.environ,"XDG_DATA_HOME":str(work/r/"data"),"XDG_CONFIG_HOME":str(work/r/"config"),"XDG_CACHE_HOME":str(work/r/"cache"),"GODOT_SILENCE_ROOT_WARNING":"1","CI":"true"}
    file=(a.out/(r+".log")).open("w");files.append(file)
    cmd=[str(a.godot),"--headless","--audio-driver","Dummy","--max-fps","60","--path",str(a.project),"--main-pack",str(a.pack),"--script",str(a.observer),"--",r,str(ev),"--android-safe-profile"]
    procs[r]=subprocess.Popen(cmd,env=e,stdout=file,stderr=file);time.sleep(.25)
   with (a.out/"clock.jsonl").open("w",buffering=1) as clock:
    last=time.monotonic()
    while any(p.poll() is None for p in procs.values()):
     now=time.monotonic();delta=now-last;last=now;max_monitor=max(max_monitor,delta)
     clock.write(json.dumps({"s":round(now-start,3),"utc":time.time(),"monitor_gap_s":round(delta,3),**{r:sample(p) for r,p in procs.items()}})+"\n")
     if now-start>=390:timedout=True;break # outer watchdog only; identical to previous ordinary run. Inherited inner threshold=85s.
     time.sleep(.25)
  finally:
   for p in procs.values():
    if p.poll() is None:p.terminate()
   for p in procs.values():
    try:p.wait(timeout=7)
    except subprocess.TimeoutExpired:p.kill();p.wait()
   for f in files:f.close()
  result={"source":stamp,"qa_pack_sha256":pack_sha,"passive_observer_sha256":observer_sha,"wall_start_unix":utc,"wall_duration_s":time.monotonic()-start,"outer_timeout":timedout,"max_monitor_gap_s":max_monitor,"roles":{}}
  for r,p in procs.items():result["roles"][r]={"exit":p.returncode,**read_role(a.out/(r+".log"),r)}
  (a.out/"result.json").write_text(json.dumps(result,indent=2));print(json.dumps({r:{"exit":x["exit"],"verdict":x["verdict"],"issues":x["errors"]} for r,x in result["roles"].items()}))
  return int(timedout or any(x["exit"]!=0 or x["errors"] or not x["verdict"] or x["verdict"][0]!=x["verdict"][1] for x in result["roles"].values()))
if __name__=="__main__":sys.exit(main())
