#!/usr/bin/env python3
"""Bounded real two-peer host-background regression; never exports an APK."""
from __future__ import annotations
import argparse
import hashlib
import json
import math
import os
from pathlib import Path, PurePosixPath
import re
import signal
import socket
import stat
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
ENGINE = 'f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3'
ENGINE_BUILD = '7d41c59c457bd5a245092b4e7eb2d833e3b3f8c3'
SOURCES = ('project.godot', 'game/main.gd', 'game/product_world.gd',
           'game/lan_session.gd', 'game/vehicle.gd')
PHASES = ('focus-out', 'resumed-but-unfocused', 'first-foreground-no-packet',
          'app-paused', 'focused-but-paused', 'second-foreground-no-packet')


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def write(path, value):
    Path(path).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')


def source_snapshot(project, commit):
    def git(*args):
        return subprocess.check_output(['git', *args], cwd=project, timeout=15)
    require(re.fullmatch('[0-9a-f]{40}', commit or '') and
            git('rev-parse', 'HEAD').decode().strip() == commit, 'Exact project commit required')
    files = {}
    for entry in git('ls-tree', '-r', '-z', commit).split(b'\0'):
        if not entry:
            continue
        metadata, name = entry.split(b'\t', 1)
        mode, kind, oid = metadata.decode().split(); name = name.decode()
        p = project / name
        require(kind == 'blob' and mode in ('100644', '100755') and not p.is_symlink(), 'Unsupported source entry')
        data = p.read_bytes()
        require(hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest() == oid and
                bool(p.stat().st_mode & stat.S_IXUSR) == (mode == '100755'), 'Changed tracked source: '+name)
        files[name] = {'git_blob': oid, 'mode': mode, 'bytes': len(data), 'sha256': hashlib.sha256(data).hexdigest()}
    for directory in ('game', 'shaders'):
        for p in (project/directory).rglob('*'):
            if p.is_file() and p.suffix in ('.gd', '.tscn', '.tres', '.gdshader', '.gdshaderinc'):
                require(p.relative_to(project).as_posix() in files, 'Extra production source')
    return {'commit': commit, 'tree': git('rev-parse', commit+'^{tree}').decode().strip(), 'files': files}


def input_snapshot(project, receipt_path, commit):
    receipt = json.loads(receipt_path.read_text())
    require(receipt.get('destination_commit') == commit and
            Path(receipt.get('destination', '')).resolve() == project.resolve(), 'Prepared receipt identifies a different consumer')
    donor = Path(receipt.get('source', ''))
    require(donor.is_dir() and donor.resolve() != project.resolve(), 'Independent prepared donor required')
    require(subprocess.check_output(['git','rev-parse','HEAD'],cwd=donor,text=True,timeout=15).strip() == receipt.get('source_commit'), 'Prepared donor commit changed')
    entries = receipt.get('entries')
    require(isinstance(entries,list) and 0 < len(entries) <= 8192, 'Complete bounded prepared inventory required')
    actual = {p.relative_to(project).as_posix() for p in (project/'assets').rglob('*') if p.is_file()}
    actual |= {p.relative_to(project).as_posix() for p in (project/'.godot/imported').iterdir() if p.is_file()}
    for name in ('uid_cache.bin','global_script_class_cache.cfg','extension_list.cfg'):
        if (project/'.godot'/name).is_file(): actual.add('.godot/'+name)
    names = [r.get('path') for r in entries]
    require(len(names) == len(set(names)) and set(names) == actual, 'Prepared inventory is incomplete or duplicated')
    rows = {}
    for row in entries:
        name = row['path']; relative = PurePosixPath(name)
        require(not relative.is_absolute() and '..' not in relative.parts and relative.as_posix() == name, 'Unsafe prepared path')
        p = project/name; original = donor/name; data = p.read_bytes()
        require(len(data) == row.get('bytes') and hashlib.sha256(data).hexdigest() == row.get('sha256') == sha(original), 'Prepared bytes changed: '+name)
        require(row.get('mode') in ('preserved_identical','read_only_consumer_link'), 'Unknown input binding')
        if row['mode'] == 'read_only_consumer_link':
            require(p.is_symlink() and p.resolve() == original.resolve(), 'Prepared link was rebound')
        rows[name] = {'bytes':len(data),'sha256':row['sha256']}
    return {'receipt_sha256':sha(receipt_path),'files':rows}


def verify_peer(report, raw_log, role, script_sha, expected_sources):
    require(isinstance(report,dict) and report.get('schema') == 'orom-lan-host-focus-v1' and
            report.get('role') == role and report.get('complete') is True and report.get('passed') is True,
            'Missing, partial or failed native report')
    checks = report.get('checks')
    require(isinstance(checks,list) and 1 <= len(checks) <= 200 and
            all(isinstance(row,dict) and row.get('passed') is True for row in checks), 'Native assertion failure')
    require(report.get('source_before') == expected_sources == report.get('source_after') and
            report.get('script_sha256') == script_sha, 'Native source/script identity mismatch')
    require(report.get('engine',{}).get('hash') == ENGINE_BUILD and
            report['engine'].get('major') == 4 and report['engine'].get('minor') == 6 and
            report['engine'].get('patch') == 3 and report['engine'].get('build') == 'official', 'Wrong native engine')
    require('Godot Engine v4.6.3.stable.official.7d41c59c4' in raw_log, 'Missing actual pinned-engine banner')
    require(not any(value in raw_log for value in ('SCRIPT ERROR','Parse Error','ERROR:',
            'above the MTU','ObjectDB instances leaked','resources still in use')), 'Native error/retirement failure')
    require(raw_log.count('OROM_HOST_FOCUS_PEER_OK') == 1 and 'OROM_HOST_FOCUS_PEER_FAILED' not in raw_log,
            'Missing/ambiguous native completion marker')
    logged = [json.loads(line.split('OROM_HOST_FOCUS_CHECK ',1)[1]) for line in raw_log.splitlines()
              if line.startswith('OROM_HOST_FOCUS_CHECK ')]
    require(logged == checks, 'Raw assertion log does not match report')
    labels = {row.get('label') for row in checks}
    common = {'full production world retains60Hz physics','actual native audio retires during teardown',
              'runtime source unchanged during observation'}
    require(common <= labels, 'Required native invariants were omitted')
    if role == 'host':
        require({'fresh authorized foreground packet drives initial',
                 'fresh authorized foreground packet drives after-first-release',
                 'fresh authorized foreground packet drives after-second-release',
                 'original foreground550ms watchdog still brakes silence',
                 'background tests never disconnect or revoke ownership',
                 'real disconnect finally releases driver claim'} <= labels, 'Required host phase missing')
        rows = report.get('observations',[]); packets = report.get('received_controls',[])
        require([r.get('phase') for r in rows] == list(PHASES) and isinstance(packets,list) and
                0 < len(packets) <= 4000, 'Incomplete lifecycle phases or packet trace')
        for row in rows:
            blocked = row['phase'] not in ('first-foreground-no-packet','second-foreground-no-packet')
            paused = row['phase'] in ('app-paused','focused-but-paused')
            focused = row['phase'] not in ('focus-out','resumed-but-unfocused')
            require(row.get('blocked') is blocked and row.get('product_paused') is blocked and
                    row.get('app_paused') is paused and row.get('app_focused') is focused and
                    row.get('frames',0) > 0 and row.get('peer',0) > 1 and row.get('owner') == row['peer'], 'Lifecycle/ownership observation disagrees')
            stamp=row.get('stamp_before')
            require(type(stamp) in (int,float) and math.isfinite(stamp) and stamp>=0 and stamp==int(stamp) and
                    stamp == row.get('stamp_after') and
                    all(type(row.get(k)) in (int,float) and math.isfinite(row[k]) for k in ('max_abs_throttle','minimum_brake')) and
                    0 <= row['max_abs_throttle'] <= .001 and .999 <= row['minimum_brake'] <= 1,
                    'Blocked input or quiet foreground replayed propulsion')
            begin, end = row.get('received_before'), row.get('received_after')
            require(type(begin) is int and type(end) is int and 0 <= begin <= end <= len(packets), 'Invalid actual packet interval')
            require((end > begin if blocked else end == begin), 'Phase lacks claimed packet/silence observation')
            require(all(packet.get('id') == row['peer'] for packet in packets[begin:end]), 'Another sender substituted for driver packets')
            if blocked:
                require(any(type(packet.get('gas')) in (int,float) and type(packet.get('brake')) in (int,float) and
                            .5 < packet['gas'] <= 1 and 0 <= packet['brake'] < .1
                            for packet in packets[begin:end]), 'No actual propulsion packet challenged the blocked host')
    else:
        require({'actual client connects over loopback','client uses actual driver door',
                 'client ownership matches correct fleet seat','all host lifecycle phases complete',
                 'host lifecycle never evicts driver'} <= labels, 'Required client phase missing')


def stop(process):
    if process.poll() is None:
        os.killpg(process.pid,signal.SIGTERM)
        try: process.wait(timeout=3)
        except subprocess.TimeoutExpired:
            os.killpg(process.pid,signal.SIGKILL);process.wait(timeout=3)
    return {'pid':process.pid,'returncode':process.returncode,'reaped':process.poll() is not None}


def main(argv=None):
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot',type=Path,required=True)
    parser.add_argument('--project',type=Path,default=ROOT)
    parser.add_argument('--commit',required=True)
    parser.add_argument('--prepared-receipt',type=Path,required=True)
    parser.add_argument('--output',type=Path,required=True)
    args=parser.parse_args(argv)
    require(not args.output.exists(),'Fresh output required; failed evidence may not be overwritten')
    args.output.mkdir(parents=True)
    started=time.monotonic(); peers=[]; proof={'passed':False,'native_started':False,'scope':'New isolated host-background functional regression; not the original rural replay or a performance/device test'}
    script=ROOT/'qa/lan_host_focus_peer.gd'
    try:
        require(sha(args.godot)==ENGINE,'Wrong official engine')
        before=source_snapshot(args.project,args.commit)
        inputs=input_snapshot(args.project,args.prepared_receipt,args.commit)
        script_sha=sha(script)
        proof.update(source_before=before,inputs_before=inputs,engine_before=ENGINE,script_sha256=script_sha)
        write(args.output/'proof.json',proof)
        with socket.socket(socket.AF_INET,socket.SOCK_DGRAM) as reservation:
            reservation.bind(('127.0.0.1',0));port=reservation.getsockname()[1]
        with tempfile.TemporaryDirectory(prefix='orom-host-focus-') as data:
            try:
                for role in ('host','client'):
                    log=(args.output/(role+'.log')).open('x')
                    env=os.environ.copy()
                    env['XDG_DATA_HOME']=str(Path(data)/role/'data')
                    env['XDG_CONFIG_HOME']=str(Path(data)/role/'config')
                    command=[str(args.godot),'--headless','--verbose','--path',str(args.project),
                             '--script',str(script),'--',role,str(port),str(args.output)]
                    process=subprocess.Popen(command,stdout=log,stderr=subprocess.STDOUT,cwd=args.project,env=env,start_new_session=True)
                    peers.append((role,process,log,command));proof['native_started']=True
                    if role=='host':time.sleep(.8)
                deadline=time.monotonic()+105
                while any(p.poll() is None for _,p,_,_ in peers) and time.monotonic()<deadline:time.sleep(.1)
            finally:
                proof['cleanup']=[]
                for role,process,log,command in peers:
                    timed_out=process.poll() is None
                    proof['cleanup'].append({'role':role,'timed_out':timed_out,'command':command,**stop(process)})
                    log.close()
        proof['source_after']=source_snapshot(args.project,args.commit)
        proof['inputs_after']=input_snapshot(args.project,args.prepared_receipt,args.commit)
        proof['engine_after']=sha(args.godot)
        require(proof['source_after']==before and proof['inputs_after']==inputs and
                proof['engine_after']==ENGINE and sha(script)==script_sha,'Source, inputs, fixture or engine mutated')
        require(len(proof['cleanup'])==2 and all(r['returncode']==0 and not r['timed_out'] and r['reaped'] for r in proof['cleanup']), 'Native peer failed or timed out')
        expected={name:before['files'][name]['sha256'] for name in SOURCES}
        for role in ('host','client'):
            report=json.loads((args.output/(role+'.json')).read_text())
            verify_peer(report,(args.output/(role+'.log')).read_text(),role,script_sha,expected)
        proof['passed']=True
    except Exception as error:
        proof['failure']=str(error)
    finally:
        for _,process,log,_ in peers:
            stop(process)
            if not log.closed:log.close()
        proof['wall_seconds']=time.monotonic()-started
        proof['outputs']={p.name:{'bytes':p.stat().st_size,'sha256':sha(p)} for p in args.output.iterdir()
                          if p.is_file() and p.name!='proof.json'}
        write(args.output/'proof.json',proof)
    print('OROM_LAN_HOST_FOCUS_OK' if proof['passed'] else 'OROM_LAN_HOST_FOCUS_FAILED')
    if not proof['passed']: print(json.dumps({'failure':proof.get('failure')}))
    return 0 if proof['passed'] else 1


if __name__=='__main__':
    raise SystemExit(main())
