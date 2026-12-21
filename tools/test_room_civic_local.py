#!/usr/bin/env python3
"""Two independent native OROM clients. No production endpoint/deployment.
Run from a prepared, imported Godot checkout; or pass --pack with a replay pack
containing qa/*.gd and use --project pointing to the desktop extension folder.
Internet flows require an installed Wrangler binary and OpenSSL, but make no
Cloudflare account, change, purchase, or live cloud request.
"""
import argparse
import asyncio
import os
from pathlib import Path
import re
import shutil
import signal
import ssl
import subprocess
import tempfile
import time
import json

ROOT = Path(__file__).resolve().parents[1]
SCENARIOS = {
    'lan': 'room_civic_peer', 'road': 'room_road_commuter_peer', 'pause': 'room_pause_resume_peer', 'contact': 'yozgand_lan_replica_capsule_peer',
    'internet': 'room_civic_code_peer', 'journey': 'room_civic_journey_peer',
    'rejoin': 'room_civic_rejoin_peer', 'soak': 'room_civic_soak_peer', 'lan-rejoin': 'room_local_menu_rejoin', 'weather': 'room_civic_weather_peer',
}


def local_certificate(work):
    """Generate test-only CA + server cert (validated loopback IP SAN, no insecure TLS)."""
    def ssltool(*args):
        subprocess.run(['openssl', *args], cwd=work, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    ssltool('req', '-x509', '-newkey', 'rsa:2048', '-sha256', '-nodes', '-days', '1', '-subj', '/CN=OROM Test CA',
            '-addext', 'basicConstraints=critical,CA:TRUE', '-keyout', 'root.key', '-out', 'root.pem')
    ssltool('req', '-new', '-newkey', 'rsa:2048', '-nodes', '-subj', '/CN=127.0.0.1', '-keyout', 'server.key', '-out', 'server.csr')
    (work/'server.ext').write_text('subjectAltName=IP:127.0.0.1\nextendedKeyUsage=serverAuth\nbasicConstraints=critical,CA:FALSE\n')
    ssltool('x509','-req','-in','server.csr','-CA','root.pem','-CAkey','root.key','-CAcreateserial','-days','1',
            '-sha256','-extfile','server.ext','-out','server.crt')
    ssltool('verify','-CAfile','root.pem','-verify_ip','127.0.0.1','server.crt')


async def run(args, work):
    files=[]; procs=[]; broker=None; tls=None
    evidence=work/'pair';evidence.mkdir()
    env=dict(os.environ,WRANGLER_SEND_METRICS='false',CLOUDFLARE_CF_FETCH_ENABLED='false',NO_UPDATE_NOTIFIER='1',WRANGLER_HIDE_BANNER='true',GODOT_SILENCE_ROOT_WARNING='1',CI='true')
    timing = {'samples': 0, 'max_interval_s': 0.0, 'intervals_over_3s': 0}
    async def observe_scheduler():
        prev = time.monotonic()
        while True:
            await asyncio.sleep(.25)
            now = time.monotonic()
            span = now - prev
            timing['samples'] += 1
            timing['max_interval_s'] = max(timing['max_interval_s'], round(span, 3))
            timing['intervals_over_3s'] += int(span >= 3)
            prev = now
    monitor = asyncio.create_task(observe_scheduler()) if args.flow == 'soak' else None
    try:
        if args.flow in {'internet','journey','rejoin','weather'}:
            if not args.wrangler: raise ValueError('Supply the preinstalled executable via --wrangler')
            local_certificate(work)
            env['OROM_ROOM_QA_CA']=str(work/'root.pem')
            env['XDG_CONFIG_HOME']=str(work/'worker-config')
            worker=work/'worker'; worker.mkdir()
            for name in ('worker.mjs','wrangler.toml'):shutil.copy2(ROOT/'online_signal'/name,worker/name)
            blog=(work/'broker.log').open('w');files.append(blog)
            broker=await asyncio.create_subprocess_exec(args.wrangler,'dev','--local','--ip','127.0.0.1','--port','28743',
                '--inspector-port','28746','--persist-to',str(work/'local-state'),
                '--var','ENABLE_SIGNALING:1','--var','ENABLE_RELAY:1','--var','MAX_GUESTS:2',
                cwd=worker,env=env,stdout=blog,stderr=blog,start_new_session=True)
            # A cold local workerd process can take longer than the game's join timeout
            # under a shared build machine. No OROM connection exists at this point.
            for _ in range(480):
                if broker.returncode is not None: raise RuntimeError('Local worker did not start')
                try: _,conn=await asyncio.open_connection('127.0.0.1',28743);conn.close();break
                except OSError: await asyncio.sleep(.25)
            else: raise RuntimeError('Local worker startup timed out')
            async def copy(reader,writer):
                try:
                    while data:=await reader.read(65536):writer.write(data);await writer.drain()
                except (ConnectionError,asyncio.CancelledError):pass
                finally:writer.close()
            async def bridge(reader,writer):
                try: r,w=await asyncio.open_connection('127.0.0.1',28743)
                except OSError:writer.close();return
                tasks=[asyncio.create_task(copy(reader,w)),asyncio.create_task(copy(r,writer))]
                _,waiting=await asyncio.wait(tasks,return_when=asyncio.FIRST_COMPLETED)
                for task in waiting:task.cancel()
                await asyncio.gather(*tasks,return_exceptions=True)
            context=ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER);context.load_cert_chain(work/'server.crt',work/'server.key')
            tls=await asyncio.start_server(bridge,'127.0.0.1',28744,ssl=context)

        for role,pack in [('host',args.old_host_pack or args.pack),('guest',args.old_guest_pack or args.pack)]:
            data=evidence/role
            pe=dict(env, XDG_DATA_HOME=str(data/'data'),XDG_CONFIG_HOME=str(data/'config'),XDG_CACHE_HOME=str(data/'cache'))
            output=(evidence/(role+'.log')).open('w'); files.append(output)
            command=[args.godot,'--headless','--audio-driver','Dummy','--max-fps','60','--path',str(args.project)]
            if pack:command+=['--main-pack',str(pack.resolve())]
            command+=['--script','res://qa/'+SCENARIOS[args.flow]+'.gd','--',role,str(evidence),'--android-safe-profile']
            if args.old_host_pack or args.old_guest_pack:command+=['mixed']
            procs.append(await asyncio.create_subprocess_exec(*command,env=pe,stdout=output,stderr=output))
            await asyncio.sleep(.25)
        await asyncio.wait_for(asyncio.gather(*(p.wait() for p in procs)),args.timeout)
        for role,p in zip(('host','guest'),procs):
            log=(evidence/(role+'.log')).read_text(errors='replace')
            failures=[x for x in log.splitlines() if x.startswith(('FAIL ','SCRIPT ERROR:', 'ERROR:'))]
            verdict=re.findall(r'^(?:C9_NATIVE|ROOM_CIVIC_WSS) '+role+r' (\d+)/(\d+)\s*$',log,re.M)
            leaks = [x for x in log.splitlines() if ('ObjectDB instances leaked at exit' in x or re.search(r'\bRIDs? (?:of type .+ )?(?:were )?leaked', x, flags=re.I))]
            failures += leaks
            if p.returncode or failures or len(verdict)!=1 or verdict[0][0]!=verdict[0][1]:
                raise RuntimeError(f'{role}: exit {p.returncode}, verdict {verdict} '+str(failures[-3:]))
            print(role,f'{verdict[0][0]}/{verdict[0][1]}')
            for line in log.splitlines():
                if line.startswith(('COOP_CIVIC_MEASURE','ROOM_JOURNEY_METRICS','ROOM_SOAK_MEASURE','C9_GUEST_CAPSULE_CONTINUITY')):print(line)
    finally:
        if monitor is not None:
            monitor.cancel()
            await asyncio.gather(monitor,return_exceptions=True)
            print('ROOM_SOAK_MONITOR',json.dumps(timing,sort_keys=True))
        for p in procs:
            if p.returncode is None:p.terminate();await p.wait()
        if tls:tls.close();await tls.wait_closed()
        if broker and broker.returncode is None:os.killpg(broker.pid,signal.SIGTERM);await broker.wait()
        for f in files:f.close()
        # Safe evidence can optionally be retained. Never copy the room code,
        # per-client private profiles, test CA keys, or persisted broker state.
        if args.logs:
            args.logs.mkdir(parents=True,exist_ok=True)
            if monitor is not None:
                (args.logs/'launcher-timing.json').write_text(json.dumps(timing,sort_keys=True)+'\n')
            for side in ('host','guest'):
                source=evidence/(side+'.log')
                if source.exists():
                    content=source.read_text(errors='replace')
                    content=re.sub(r'OR2-[A-Fa-f0-9-]{32,}', '[private invite]',content)
                    (args.logs/(side+'.log')).write_text(content)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('flow',choices=SCENARIOS)
    p.add_argument('--godot',default='godot')
    p.add_argument('--wrangler')
    p.add_argument('--project',type=Path,default=ROOT)
    p.add_argument('--pack',type=Path)
    p.add_argument('--old-host-pack',type=Path)
    p.add_argument('--old-guest-pack',type=Path)
    p.add_argument('--logs',type=Path)
    p.add_argument('--timeout',type=int,default=None)
    a=p.parse_args();a.project=a.project.resolve()
    if a.timeout is None:a.timeout=950 if a.flow=='soak' else 240
    if (a.old_host_pack or a.old_guest_pack) and (a.flow!='lan' or not a.pack or (a.old_host_pack and a.old_guest_pack)):
        p.error('One legacy pack may accompany --pack only in the LAN compatibility test.')
    with tempfile.TemporaryDirectory(prefix='orom-room-qa-') as d:asyncio.run(run(a,Path(d)))
if __name__=='__main__':main()
