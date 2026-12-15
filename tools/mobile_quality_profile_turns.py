#!/usr/bin/env python3
"""Bounded exact-source native CPU diagnostic with actual RSS and script profiler log."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import time
from mobile_quality_profile import SOURCE16, ENGINE_SHA256, digest, inventory, require, write


def memory(pid):
    row = {"monotonic_seconds": time.monotonic(), "rss_kib": None, "hwm_kib": None, "threads": None}
    try:
        values = dict(line.split(":", 1) for line in Path(f"/proc/{pid}/status").read_text().splitlines() if ":" in line)
        for field, key in (("rss_kib", "VmRSS"), ("hwm_kib", "VmHWM"), ("threads", "Threads")):
            if key in values: row[field] = int(values[key].split()[0])
    except (FileNotFoundError, ProcessLookupError): pass
    mem = dict(line.split(":", 1) for line in Path("/proc/meminfo").read_text().splitlines())
    row["host_mem_available_kib"] = int(mem["MemAvailable"].split()[0])
    row["host_shmem_kib"] = int(mem["Shmem"].split()[0])
    return row


def main():
    p = argparse.ArgumentParser(allow_abbrev=False)
    p.add_argument("--project", type=Path, required=True);p.add_argument("--godot", type=Path, required=True);p.add_argument("--output", type=Path, required=True)
    p.add_argument("--capsule-candidate", action="store_true", help="Disclosed exact3-file capsule experiment, never original-source acceptance")
    a = p.parse_args();root=a.project.resolve();out=a.output.resolve()
    require(not out.exists(), "Use fresh output")
    require(digest(a.godot)==ENGINE_SHA256,"Official engine mismatch")
    require(subprocess.check_output(["git","rev-parse","HEAD"],cwd=root).decode().strip()==SOURCE16,"Wrong baseline source")
    changed=subprocess.check_output(["git","diff","--name-only",SOURCE16,"--","game","shaders","project.godot","assets"],cwd=root).decode().splitlines()
    require(set(changed)==({"game/swim_motion.gd","game/npc.gd","game/player.gd"} if a.capsule_candidate else set()),"Unexpected production changes")
    out.mkdir(parents=True);before=inventory(root);write(out/"source-before.json",before)
    if a.capsule_candidate:(out/"candidate.diff").write_bytes(subprocess.check_output(["git","diff",SOURCE16,"--","game/swim_motion.gd","game/npc.gd","game/player.gd"],cwd=root))
    command=[str(a.godot.resolve()),"--headless","--path",str(root),"--audio-driver","Dummy","--debug","--profiling","--script","res://qa/mobile_quality_profile_turns.gd","--","--mq-turn-output="+str(out/"turns.jsonl")]
    env=dict(os.environ,XDG_DATA_HOME=str(out/"user-data"),XDG_CACHE_HOME=str(out/"cache"))
    started=time.monotonic();samples=[]
    with (out/"engine.log").open("wb") as log:
        proc=subprocess.Popen(command,cwd=root,env=env,stdout=log,stderr=subprocess.STDOUT)
        with (out/"process-memory.jsonl").open("w") as handle:
            while proc.poll() is None and time.monotonic()-started<130:
                row=memory(proc.pid);samples.append(row);handle.write(json.dumps(row)+"\n");handle.flush();time.sleep(.25)
        timed_out=proc.poll() is None
        if timed_out:proc.kill()
        code=proc.wait()
    after=inventory(root);write(out/"source-after.json",after)
    log=(out/"engine.log").read_text(errors="replace")
    passed=code==0 and "OROM_MOBILE_QUALITY_TURNS_OK" in log and not any(x in log for x in ("SCRIPT ERROR:","ERROR:","Parse Error:","ObjectDB instances leaked","resources still in use")) and before==after and digest(a.godot)==ENGINE_SHA256
    receipt={"source_commit":None if a.capsule_candidate else SOURCE16,"base_source_commit":SOURCE16,"capsule_candidate":a.capsule_candidate,"changed_runtime_files":changed,"command":command,"exit_code":code,"wall_seconds":time.monotonic()-started,"timed_out":timed_out,"passed":passed,"source_unchanged":before==after,"engine_sha256":digest(a.godot),"maximum_child_rss_kib":max((r["rss_kib"] or 0 for r in samples),default=0),"minimum_host_available_kib":min((r["host_mem_available_kib"] for r in samples),default=0),"scope":"Actual headless ordinary game/physics callbacks and native script profiler. No renderer or A35 FPS claim; profiler overhead included. Host memory pressure observed; no unavailable OOM counter invented. Other-chat native workload isolation was unconfirmed."}
    receipt["outputs"]={x.name:{"sha256":digest(x),"bytes":x.stat().st_size} for x in out.iterdir() if x.is_file()}
    write(out/"proof.json",receipt)
    print(json.dumps(receipt|{"outputs":"recorded in proof.json"},indent=2))
    return 0 if passed else 1


if __name__=="__main__":raise SystemExit(main())
