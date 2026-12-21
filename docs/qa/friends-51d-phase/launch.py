"""Run the established private Godot fixture; sample only its two native child processes and OS-wide aggregate pressure."""
from datetime import datetime,timezone
import argparse, asyncio, json, os, pathlib, re, shutil, subprocess, tempfile, time
P=pathlib.Path; ticks=os.sysconf('SC_CLK_TCK')
def machine():
    out={}
    for key in ['cpu','memory','io']:
        try:
            s=P('/proc/pressure',key).read_text().splitlines()
            out[key]={l.split()[0]:int(l.split('total=')[-1]) for l in s}
        except (OSError,ValueError):pass
    try:out['loadavg_1min']=float(P('/proc/loadavg').read_text().split()[0])
    except (OSError,ValueError):pass
    return out
def sample(pid):
    out={}
    try:
        s=P('/proc',str(pid),'stat').read_text().rsplit(')',1)[1].split()
        out={'state':s[0],'all_cpu_ms':round((int(s[11])+int(s[12]))*1000/ticks),'threads':int(s[17]),'rss_mb':round(int(s[21])*os.sysconf('SC_PAGE_SIZE')/1048576,1)}
    except (OSError,IndexError,ValueError):return out
    out.update(minor_faults=int(s[7]),major_faults=int(s[9]))
    if len(s)>39:out['main_io_delay_ticks']=int(s[39])
    try:
        io=dict(line.split(': ',1) for line in P('/proc',str(pid),'io').read_text().splitlines())
        for k in ('rchar','syscr','read_bytes','write_bytes'):
            if k in io:out['io_'+k]=int(io[k])
    except (OSError,ValueError):pass
    try:
        run,wait,dispatch=map(int,P('/proc',str(pid),'schedstat').read_text().split())
        out.update(main_running_ms=round(run/1e6),main_runnable_wait_ms=round(wait/1e6),main_dispatches=dispatch)
    except (OSError,ValueError):pass
    return out
async def main(args):
    args.output.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='orom-closed-soak-') as td:
        home=P(td);e=home/'pair';e.mkdir();procs={};handles=[];reads={}
        started_utc=datetime.now(timezone.utc).isoformat()
        start=time.monotonic()
        wall=lambda: round((time.monotonic()-start)*1000)
        try:
            for role in ['host','guest']:
                file=args.output/(role+'.log');writer=file.open('w');handles.append(writer)
                env={**os.environ,'XDG_DATA_HOME':str(home/role/'data'),'XDG_CONFIG_HOME':str(home/role/'config'),'XDG_CACHE_HOME':str(home/role/'cache'),'GODOT_SILENCE_ROOT_WARNING':'1','CI':'true'}
                cmd=[str(args.godot),'--headless','--audio-driver','Dummy','--max-fps','60','--path',str(args.stripped),'--main-pack',str(args.pack),'--script',str(args.script),'--',role,str(e),'--android-safe-profile']
                procs[role]=await asyncio.create_subprocess_exec(*cmd,env=env,stdout=writer,stderr=writer)
                reads[role]=file.open('r')
                await asyncio.sleep(.25)
            def sample_once():
                out={'wall_ms':wall(),'events':{}}
                for role in ('host','guest'):
                    before=wall(); proc=sample(procs[role].pid); proc.update(read_begin_ms=before,read_end_ms=wall()); out[role]=proc
                out['aggregate']=machine(); out['events_read_ms']={}
                for role,r in reads.items():
                    lines=r.read().splitlines(); out['events_read_ms'][role]=wall()
                    marks=[x[:1500] for x in lines if x.startswith(('PHASE_SLOW ','PHASE_SNAPSHOT ','ROOM_SOAK ','ROOM_SOAK_GAP ','ROOM_SOAK_MEASURE ','C9_NATIVE ','FAIL ')) or x.startswith('PASS ') and 'during long session' in x]
                    if marks:out['events'][role]=marks
                out['capture_end_ms']=wall()
                return out
            prev=time.monotonic();peak=0.;late=0;count=0;next_os=0.
            with (args.output/'scheduler.jsonl').open('w') as out:
                while any(p.returncode is None for p in procs.values()):
                    now=time.monotonic()
                    gap=now-prev;peak=max(peak,gap);late+=int(gap>=3.);count+=1;prev=now
                    if now>=next_os:
                        out.write(json.dumps(sample_once(),separators=(',',':'))+'\n');out.flush();next_os=now+.95
                    if now-start>1140:raise asyncio.TimeoutError('local native pair exceeded safety stop, no acceptance')
                    await asyncio.sleep(.25)
                out.write(json.dumps(sample_once(),separators=(',',':'))+'\n')
            result={'started_utc':started_utc,'finished_utc':datetime.now(timezone.utc).isoformat(),'launcher_max_gap_s':round(peak,3),'launcher_steps':count,'launcher_gaps_ge_3s':late,'roles':{}}
            for role,p in procs.items():
                text=(args.output/(role+'.log')).read_text(errors='replace')
                measure=re.findall(r'^ROOM_SOAK_MEASURE '+role+r' (.+)$',text,re.M)
                verdict=re.findall(r'^C9_NATIVE '+role+r' (\d+/\d+)$',text,re.M)
                err=[x for x in text.splitlines() if x.startswith(('FAIL ','ERROR:','SCRIPT ERROR:')) or 'leaked at exit' in x]
                result['roles'][role]={'exit':p.returncode,'verdict':verdict,'measure':json.loads(measure[0]) if len(measure)==1 else {},'errors':err}
            (args.output/'result.json').write_text(json.dumps(result,indent=2));print(json.dumps(result),flush=True)
        finally:
            for p in procs.values():
                if p.returncode is None:
                    p.terminate();await p.wait()
            for h in handles:h.close()
            for r in reads.values():r.close()
if __name__=='__main__':
    parser=argparse.ArgumentParser()
    for arg in ['godot','stripped','pack','output','script']:parser.add_argument('--'+arg,type=P,required=True)
    asyncio.run(main(parser.parse_args()))
