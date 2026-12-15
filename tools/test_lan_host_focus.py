#!/usr/bin/env python3
"""Bounded real two-peer host-background regression; never exports an APK."""
from __future__ import annotations
import argparse
from datetime import datetime, timezone
import hashlib
import importlib.util
import json
import math
import os
from pathlib import Path, PurePosixPath
import re
import signal
import socket
import stat
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
QA_RESOURCE = 'res://qa/lan_host_focus_peer.gd'
PEER_SECONDS, RUNNER_SECONDS, OUTER_SECONDS = 90, 105, 120
CLEANUP_TERM_SECONDS, CLEANUP_KILL_SECONDS = 2.5, 1.0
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
    path=Path(path); temporary=path.with_name(path.name+'.tmp')
    temporary.write_text(json.dumps(value, indent=2, ensure_ascii=False, allow_nan=False) + '\n')
    temporary.replace(path)


def controller_snapshot():
    commit=subprocess.check_output(['git','rev-parse','HEAD'],cwd=ROOT,text=True,timeout=15).strip()
    tree=subprocess.check_output(['git','rev-parse',commit+'^{tree}'],cwd=ROOT,text=True,timeout=15).strip()
    rows={}
    for name in ('tools/test_lan_host_focus.py','tools/host_focus_inputs.py',QA_RESOURCE.removeprefix('res://')):
        path=ROOT/name;data=path.read_bytes()
        mode,kind,oid,_=subprocess.check_output(['git','ls-tree',commit,'--',name],cwd=ROOT,text=True,timeout=15).split()
        require(kind=='blob' and mode in ('100644','100755') and not path.is_symlink() and
                hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()==oid and
                bool(path.stat().st_mode & stat.S_IXUSR)==(mode=='100755'),'Uncommitted controller/fixture input: '+name)
        rows[name]={'git_blob':oid,'mode':mode,'bytes':len(data),'sha256':hashlib.sha256(data).hexdigest()}
    return {'commit':commit,'tree':tree,'files':rows}


def local_inputs(project,source):
    # Lazy load only after controller_snapshot bound this pure checker to Git.
    path=ROOT/'tools/host_focus_inputs.py'
    spec=importlib.util.spec_from_file_location('orom_host_focus_inputs',path)
    checker=importlib.util.module_from_spec(spec);spec.loader.exec_module(checker)
    identity=checker.ci_identity(project,source['commit'],ROOT,os.environ)
    return checker.snapshot(project,source,identity)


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


def verify_readiness(report, role):
    """Require actual client input ownership before the first DRIVE command."""
    checks=report['checks']
    def index(label):
        found=[i for i,row in enumerate(checks) if row.get('label')==label]
        require(len(found)==1,'Missing/ambiguous driver-readiness assertion: '+label)
        return found[0]
    if role=='host':
        require(index('client ready for driver input acknowledged') <
                index('real phase message HF_CMD:host:1:DRIVE') <
                index('fresh authorized foreground packet drives initial'),
                'Host commanded driving before client input readiness')
        return
    ready=index('client input owns driver after boarding')
    acknowledged=index('real phase message HF_ACK:READY_DRIVER')
    detail=checks[ready].get('detail',{})
    require(isinstance(detail,dict) and detail.get('transition') is False and
            detail.get('enabled') is True and detail.get('vehicle_mode') is True and
            detail.get('driver_controls') is True and detail.get('phone_focus') is False and
            type(detail.get('seat')) in (int,float) and not isinstance(detail['seat'],bool) and
            detail['seat']==0 and ready<acknowledged,'Client readiness was not actual completed driver input ownership')
    keys=[(i,row.get('detail',{})) for i,row in enumerate(checks)
          if row.get('label')=='actual W key reaches normal driver controls']
    require(len(keys)==3 and all(isinstance(row,dict) and isinstance(row.get('command_id'),str)
                and re.fullmatch('[1-9][0-9]{0,3}',row['command_id']) for _,row in keys)
                and len({row['command_id'] for _,row in keys})==3,
            'Missing/ambiguous actual foreground key challenges')
    for i,row in keys:
        require(i>acknowledged and isinstance(row,dict) and row.get('keyboard_w') is True and
                type(row.get('throttle')) in (int,float) and math.isfinite(row['throttle']) and .5<row['throttle']<=1 and
                type(row.get('brake')) in (int,float) and math.isfinite(row['brake']) and 0<=row['brake']<.1,
                'Foreground challenge did not use a captured ordinary W input')


def verify_peer(report, raw_log, role, script_sha, expected_sources):
    require(isinstance(report,dict) and report.get('schema') == 'orom-lan-host-focus-v1' and
            report.get('role') == role and report.get('complete') is True and report.get('passed') is True,
            'Missing, partial or failed native report')
    checks = report.get('checks')
    require(isinstance(checks,list) and 1 <= len(checks) <= 200 and
            all(isinstance(row,dict) and row.get('passed') is True for row in checks), 'Native assertion failure')
    verify_readiness(report, role)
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


def verify_completion(report, role):
    """A queued final client message cannot count as actual host receipt."""
    checks = report.get('checks')
    require(report.get('role') == role and isinstance(checks, list), 'Invalid completion receipt role/checks')
    require(checks and all(isinstance(row, dict) and isinstance(row.get('label'), str) and
                          row.get('passed') is True for row in checks), 'Failed or malformed completion assertion')
    def index(label):
        found = [i for i, row in enumerate(checks) if row.get('label') == label]
        require(len(found) == 1, 'Missing/ambiguous completion assertion: ' + label)
        return found[0]
    def command_id(value):
        require(isinstance(value, str) and re.fullmatch('[1-9][0-9]{0,3}', value), 'Invalid final command identifier')
        return value
    retired = index('actual native audio retires during teardown')
    unchanged = index('runtime source unchanged during observation')
    if role == 'host':
        sent = [(i, re.fullmatch(r'real phase message HF_CMD:host:([1-9][0-9]{0,3}):DONE', row.get('label', '')))
                for i, row in enumerate(checks)]
        sent = [(i, match.group(1)) for i, match in sent if match is not None]
        require(len(sent) == 1, 'Missing/ambiguous final DONE command')
        sent_at, identifier = sent[0]
        acknowledged = index('acknowledged client DONE')
        require(command_id(checks[acknowledged].get('detail')) == identifier, 'Host ACK belongs to another command')
        released = index('real phase message HF_RELEASE:' + identifier)
        disconnected = index('real disconnect finally releases driver claim')
        require(sent_at < acknowledged < released < disconnected < retired < unchanged,
                'Host released or retired before actually receiving DONE acknowledgment')
    elif role == 'client':
        confirmed = index('host confirms DONE receipt before client disconnect')
        detail = checks[confirmed].get('detail')
        require(isinstance(detail, dict), 'Missing actual final host receipt details')
        identifier = command_id(detail.get('command_id'))
        require(command_id(detail.get('acknowledged_command_id')) == identifier,
                'Host receipt does not match the client DONE acknowledgment')
        queued = index('real phase message HF_ACK:' + identifier)
        completed = index('all host lifecycle phases complete')
        owned = index('host lifecycle never evicts driver')
        keys = [row['detail']['command_id'] for row in checks if row.get('label') == 'actual W key reaches normal driver controls']
        require(keys and all(int(command_id(value)) < int(identifier) for value in keys),
                'Final acknowledgment reused an earlier driving command')
        require(queued < confirmed < completed < owned < retired < unchanged,
                'Client retired before actual matching host receipt')
    else:
        raise ValueError('Unknown completion role')


class RunInterrupted(RuntimeError):
    pass


def group_present(process):
    try:
        os.killpg(process.pid,0)
        return True
    except ProcessLookupError:
        return False


def cleanup_peers(peers):
    """TERM both owned groups before one shared wait, then KILL/reap survivors.

    The total wait is2.5+1.0s, inside the original outer5s grace. A process
    that cannot be reaped is recorded as failed cleanup, never hidden.
    """
    started=time.monotonic();rows=[]
    for role,process,log,command in peers:
        row={'role':role,'pid':process.pid,'command':command,'timed_out':process.poll() is None,
             'term_sent':False,'kill_sent':False,'errors':[]}
        rows.append(row)
        try:
            os.killpg(process.pid,signal.SIGTERM);row['term_sent']=True
        except ProcessLookupError:pass
        except OSError as error:row['errors'].append(type(error).__name__+': '+str(error))
    def active():
        result=False
        for row,(_,process,_,_) in zip(rows,peers):
            process.poll()
            try:present=group_present(process)
            except OSError as error:
                present=True
                note=type(error).__name__+': '+str(error)
                if note not in row['errors']:row['errors'].append(note)
            result=result or present or process.returncode is None
        return result
    deadline=started+CLEANUP_TERM_SECONDS
    while active() and time.monotonic()<deadline:time.sleep(.01)
    for row,(_,process,_,_) in zip(rows,peers):
        try:
            if group_present(process):
                os.killpg(process.pid,signal.SIGKILL);row['kill_sent']=True
        except ProcessLookupError:pass
        except OSError as error:row['errors'].append(type(error).__name__+': '+str(error))
    deadline=started+CLEANUP_TERM_SECONDS+CLEANUP_KILL_SECONDS
    while active() and time.monotonic()<deadline:time.sleep(.01)
    for row,(_,process,log,_) in zip(rows,peers):
        row['returncode']=process.poll();row['reaped']=process.returncode is not None
        try:row['group_gone']=not group_present(process)
        except OSError as error:
            row['group_gone']=False;row['errors'].append(type(error).__name__+': '+str(error))
        try:
            if not log.closed:log.close()
        except OSError as error:row['errors'].append(type(error).__name__+': '+str(error))
    return {'peers':rows,'elapsed_seconds':time.monotonic()-started,
            'term_wait_seconds':CLEANUP_TERM_SECONDS,'kill_wait_seconds':CLEANUP_KILL_SECONDS,
            'all_reaped':all(r['reaped'] and r['group_gone'] and not r['errors'] for r in rows)}


def register_peer(peers,role,command,log,project,env,on_registered=None):
    # Defer the Python interruption until ownership and the launch receipt are
    # recorded. Do not block the OS signal mask: exec would pass that blocked
    # mask to the peer, preventing ordinary TERM cleanup.
    pending=[]
    def defer(signum,_frame):pending.append(signum)
    old={sig:signal.signal(sig,defer) for sig in (signal.SIGTERM,signal.SIGINT)}
    try:
        process=subprocess.Popen(command,stdout=log,stderr=subprocess.STDOUT,cwd=project,
                                 env=env,stdin=subprocess.DEVNULL,start_new_session=True)
        peers.append((role,process,log,command))
        if on_registered is not None:on_registered(process)
        return process
    finally:
        for sig,handler in old.items():signal.signal(sig,handler)
        if pending:signal.raise_signal(pending[0])


def parser():
    result=argparse.ArgumentParser(description=__doc__,allow_abbrev=False)
    result.add_argument('--godot',type=Path,required=True)
    result.add_argument('--project',type=Path,default=ROOT)
    result.add_argument('--commit',required=True)
    inputs=result.add_mutually_exclusive_group(required=True)
    inputs.add_argument('--prepared-receipt',type=Path)
    inputs.add_argument('--prepared-local',action='store_true')
    result.add_argument('--output',type=Path,required=True)
    return result


def main(argv=None):
    args=parser().parse_args(argv)
    args.project=args.project.absolute();args.godot=args.godot.absolute();args.output=args.output.absolute()
    require(not args.output.exists(),'Fresh output required; failed evidence may not be overwritten')
    args.output.mkdir(parents=True)
    started=time.monotonic();peers=[];interrupted=False;cleaned=False
    before=inputs=controller=None
    proof={'schema':'orom-lan-host-focus-run-v1','passed':False,'native_started':False,
           'started_utc':datetime.now(timezone.utc).isoformat(),
           'input_mode':'ci-local-import' if args.prepared_local else 'external-prepared-receipt',
           'bounds':{'peer_seconds':PEER_SECONDS,'runner_seconds':RUNNER_SECONDS,'outer_seconds':OUTER_SECONDS,'outer_kill_grace_seconds':5},
           'scope':'New isolated host-background functional regression; not the original rural replay or a performance/device test'}
    script=ROOT/QA_RESOURCE.removeprefix('res://')
    def interrupt(signum,_frame):
        nonlocal interrupted
        interrupted=True
        raise RunInterrupted('Outer signal '+str(signum))
    old_handlers={sig:signal.signal(sig,interrupt) for sig in (signal.SIGTERM,signal.SIGINT)}
    def ignore_interrupts():
        for sig in old_handlers:signal.signal(sig,signal.SIG_IGN)
    def snapshots():
        current=source_snapshot(args.project,args.commit)
        prepared=local_inputs(args.project,current) if args.prepared_local else input_snapshot(args.project,args.prepared_receipt,args.commit)
        return current,prepared
    try:
        require(sha(args.godot)==ENGINE,'Wrong official engine')
        controller=controller_snapshot()
        before,inputs=snapshots()
        script_sha=sha(script)
        if args.prepared_local:
            require(controller['commit']==args.commit and controller['tree']==before['tree'],'CI controller must be selected source')
            require(script_sha==before['files'][QA_RESOURCE.removeprefix('res://')]['sha256'],'CI fixture must be selected source')
        proof.update(source_before=before,inputs_before=inputs,controller_before=controller,
                     engine_before=ENGINE,script_sha256=script_sha)
        write(args.output/'proof.json',proof)
        with socket.socket(socket.AF_INET,socket.SOCK_DGRAM) as reservation:
            reservation.bind(('127.0.0.1',0));port=reservation.getsockname()[1]
        with tempfile.TemporaryDirectory(prefix='orom-host-focus-') as data:
            try:
                proof['launches']=[]
                for role in ('host','client'):
                    log=(args.output/(role+'.log')).open('x')
                    env=os.environ.copy()
                    env['XDG_DATA_HOME']=str(Path(data)/role/'data')
                    env['XDG_CONFIG_HOME']=str(Path(data)/role/'config')
                    command=[str(args.godot),'--headless','--verbose','--path',str(args.project),
                             '--script',str(script),'--',role,str(port),str(args.output)]
                    def registered(process):
                        proof['native_started']=True
                        proof['launches'].append({'role':role,'pid':process.pid,'command':command,'utc':datetime.now(timezone.utc).isoformat()})
                        write(args.output/'proof.json',proof)
                    try:process=register_peer(peers,role,command,log,args.project,env,registered)
                    except BaseException:
                        if not any(entry[2] is log for entry in peers):log.close()
                        raise
                    if role=='host':time.sleep(.8)
                deadline=time.monotonic()+RUNNER_SECONDS
                while any(p.poll() is None for _,p,_,_ in peers) and time.monotonic()<deadline:time.sleep(.1)
            finally:
                if interrupted:ignore_interrupts()
                cleanup=cleanup_peers(peers);cleaned=True
                proof['cleanup']=cleanup['peers'];proof['cleanup_summary']=cleanup
                proof['native_started']=bool(peers)
                write(args.output/'proof.json',proof)
        require(len(proof['cleanup'])==2 and proof['cleanup_summary']['all_reaped'] and
                all(r['returncode']==0 and not r['timed_out'] for r in proof['cleanup']), 'Native peer failed or timed out')
        expected={name:before['files'][name]['sha256'] for name in SOURCES}
        for role in ('host','client'):
            report=json.loads((args.output/(role+'.json')).read_text())
            verify_peer(report,(args.output/(role+'.log')).read_text(),role,script_sha,expected)
            verify_completion(report,role)
        proof['passed']=True
    except Exception as error:
        proof['failure']=type(error).__name__+': '+str(error)
    finally:
        ignore_interrupts()
        if not cleaned:
            cleanup=cleanup_peers(peers);proof['cleanup']=cleanup['peers'];proof['cleanup_summary']=cleanup
        proof['native_started']=bool(peers)
        proof['interrupted']=interrupted
        if interrupted:
            proof['passed']=False
            proof['post_integrity']='Not attempted after outer interruption; owned cleanup takes priority inside original5s grace.'
        else:
            try:
                if before is not None:
                    proof['source_after'],proof['inputs_after']=snapshots()
                    require(proof['source_after']==before and proof['inputs_after']==inputs,'Source/prepared inputs changed')
                if controller is not None:
                    proof['controller_after']=controller_snapshot()
                    require(proof['controller_after']==controller,'Controller/fixture source changed')
                proof['engine_after']=sha(args.godot)
                require(proof['engine_after']==ENGINE,'Official engine changed')
                require(proof['cleanup_summary']['all_reaped'],'Owned peer cleanup failed')
            except Exception as error:
                proof['passed']=False;proof['integrity_failure']=type(error).__name__+': '+str(error)
        proof['wall_seconds']=time.monotonic()-started
        proof['finished_utc']=datetime.now(timezone.utc).isoformat()
        proof['outputs']={p.name:{'bytes':p.stat().st_size,'sha256':sha(p)} for p in args.output.iterdir()
                          if p.is_file() and p.name not in ('proof.json','proof.json.tmp')}
        try:write(args.output/'proof.json',proof)
        finally:
            for sig,handler in old_handlers.items():signal.signal(sig,handler)
    print('OROM_LAN_HOST_FOCUS_OK' if proof['passed'] else 'OROM_LAN_HOST_FOCUS_FAILED')
    if not proof['passed']:print(json.dumps({'failure':proof.get('failure'),'integrity_failure':proof.get('integrity_failure')}))
    return 0 if proof['passed'] else 1


if __name__=='__main__':raise SystemExit(main())
