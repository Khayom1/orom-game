#!/usr/bin/env python3
"""Preserve one exact-source rural ENet run with observational service traces.

The temporary instrumentation only reads request/result state and prints it.
It never changes service decisions, inventory, clocks, authority, QA assertions
or original peer/runner deadlines. The original runtime bytes are restored in
finally. This is diagnostic evidence, never a substitute for an uninstrumented
acceptance run. Supply an isolated source16 checkout and fresh evidence folder.
"""
from __future__ import annotations

import argparse
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import subprocess
import sys
import time

try:
    from . import recovery_profile as recovery
    from .recovery_owned_display import stop_group
except ImportError:
    import recovery_profile as recovery
    from recovery_owned_display import stop_group


def replace_once(source: str, old: str, new: str) -> str:
    if source.count(old) != 1:
        raise ValueError("Exact source16 diagnostic boundary differs")
    return source.replace(old, new, 1)


def instrument(source: str) -> str:
    source = replace_once(source,
        'func request_rural_service(site_id:String,action:String) -> void:\n',
        'func request_rural_service(site_id:String,action:String) -> void:\n'
        '\tprint("OROM_SERVICE_DIAG_CLIENT_REQUEST ",JSON.stringify({"site":site_id,"action":action,"client_clock":game.rural_life.clock_seconds,"bag":game.rural_life.inventory.duplicate(true),"lan_state":lan.state,"wall_msec":Time.get_ticks_msec()}))\n')
    source = replace_once(source,
        '\tvar result: Dictionary\n\tif action=="eat": result=game.rural_life.eat_for_peer(profile,remote_guests[sender])\n',
        '\tvar previous:Dictionary=game.rural_life._peer_inventories.get(profile,{}).duplicate(true)\n'
        '\tvar service_trace:Dictionary={"site":site_id,"action":action,"host_clock":game.rural_life.clock_seconds,"previous_bag":previous,"since_last_service":game.rural_life.clock_seconds-float(previous.get("last_service",-100.0)),"service":game.rural_life.service_status(site_id),"wall_msec":Time.get_ticks_msec()}\n'
        '\tif not site_id.is_empty():service_trace["actual_remote_distance"]=remote_guests[sender].global_position.distance_to(game.rural_life.anchors[site_id].goals[site_id+"_counter"].at)\n'
        '\tvar result: Dictionary\n\tif action=="eat": result=game.rural_life.eat_for_peer(profile,remote_guests[sender])\n')
    source = replace_once(source,
        '\t_rural_service_result.rpc_id(sender,result)\n',
        '\tservice_trace["result"]=result.duplicate(true)\n'
        '\tprint("OROM_SERVICE_DIAG_HOST_RESULT ",JSON.stringify(service_trace))\n'
        '\t_rural_service_result.rpc_id(sender,result)\n')
    source = replace_once(source,
        'func _rural_service_result(result:Dictionary) -> void:\n',
        'func _rural_service_result(result:Dictionary) -> void:\n'
        '\tprint("OROM_SERVICE_DIAG_CLIENT_RESULT ",JSON.stringify({"client_clock":game.rural_life.clock_seconds,"result":result,"wall_msec":Time.get_ticks_msec()}))\n')
    return source


def restore_runtime(runtime: Path, original: bytes, report: dict) -> bool:
    """Record a real disk failure without replacing the original diagnostic.

    The source checkout is quarantined if restoration cannot be proved. Never
    report a green result merely because the engine subprocess exited cleanly.
    """
    try:
        runtime.write_bytes(original)
        restored = runtime.read_bytes() == original
        report['original_runtime_restored'] = restored
        if not restored:
            report['restoration_error'] = 'Runtime bytes differ after restoration'
    except OSError as error:
        restored = False
        report['original_runtime_restored'] = False
        report['restoration_error'] = str(error)
        report['restoration_errno'] = error.errno
    report['checkout_quarantined'] = not restored
    if not restored:
        report['passed'] = False
    return restored


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--project', type=Path, required=True)
    parser.add_argument('--godot', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--prepare', action='store_true')
    args = parser.parse_args()
    project, output = args.project.resolve(), args.output.resolve()
    if output.exists():
        parser.error('Evidence folder must be fresh')
    tree = recovery.tree_entries(project, recovery.CURRENT)
    before = recovery.tracked_snapshot(project, tree)
    engine = recovery.engine_identity(args.godot.resolve())
    output.mkdir(parents=True)
    runtime = project / 'game/product_world.gd'
    original = runtime.read_bytes()
    changed = instrument(original.decode('utf-8')).encode('utf-8')
    report = {'schema':'orom-rural-service-diagnostic-v1',
              'source_commit':recovery.CURRENT, 'engine':engine,
              'started_utc':datetime.now(timezone.utc).isoformat(),
              'diagnostic_only':True, 'acceptance':False,
              'original_runtime_sha256':recovery.sha_bytes(original),
              'instrumented_runtime_sha256':recovery.sha_bytes(changed),
              'original_assertions_and_deadlines_unchanged':True,
              'preparation':[], 'events':[], 'passed':False}
    env = os.environ.copy()
    env['XDG_DATA_HOME'] = str(output / 'preparation-userdata')
    code = 2
    try:
        if args.prepare:
            for label, command in recovery.preparation_commands(project, recovery.CURRENT, args.godot.resolve()):
                start = time.monotonic()
                raw = recovery.logged_run(command, output / (label+'.log'), env, 420, args.godot.resolve())
                if recovery.tracked_snapshot(project, tree) != before:
                    raise ValueError('Preparation changed original source bytes')
                report['preparation'].append({'stage':label, 'seconds':time.monotonic()-start})
            report['baked_resources'] = recovery.baked_inventory(project)
        runtime.write_bytes(changed)
        (output/'instrumented-product_world.gd.txt').write_bytes(changed)
        with (output/'launcher.log').open('wb') as log:
            process = subprocess.Popen([sys.executable,str(project/'tools/test_rural_lan.py'),'--godot',str(args.godot.resolve())],
                                       cwd=project,env=env,stdin=subprocess.DEVNULL,stdout=log,stderr=subprocess.STDOUT,
                                       start_new_session=True)
            try:
                code = process.wait(timeout=280)
            finally:
                report['owned_process_cleanup'] = stop_group(process)
        report['launcher_exit_code'] = code
        results = project/'build/rural-lan'
        for path in sorted(results.glob('*')):
            if not path.is_file():
                continue
            data = path.read_bytes()
            (output/path.name).write_bytes(data)
            if path.suffix == '.log':
                for line in data.decode('utf-8',errors='replace').splitlines():
                    if line.startswith('OROM_SERVICE_DIAG_'):
                        prefix, payload = line.split(' ',1)
                        report['events'].append({'peer':path.stem,'kind':prefix,'event':json.loads(payload)})
        report['passed'] = code == 0
    except (OSError,ValueError,TypeError,RuntimeError,subprocess.SubprocessError) as error:
        report['error'] = str(error)
        code = 2
    finally:
        restored = restore_runtime(runtime, original, report)
        try:
            report['original_source_restored'] = restored and recovery.tracked_snapshot(project,tree) == before
        except (OSError, ValueError, subprocess.SubprocessError) as error:
            report['original_source_restored'] = False
            report['source_verification_error'] = str(error)
        if not report['original_source_restored']:
            report['checkout_quarantined'] = True
            report['passed'] = False
            code = 2
        report['finished_utc'] = datetime.now(timezone.utc).isoformat()
        try:
            report['files'] = {p.name:{'bytes':p.stat().st_size,'sha256':recovery.sha256(p)} for p in output.iterdir() if p.is_file()}
            recovery.write_json(output/'diagnostic.json',report)
        except OSError as error:
            report['evidence_write_error'] = str(error)
            report['passed'] = False
            code = 2
            # stdout is owned by the caller and may still be writable even if
            # the project's underlying device entered emergency read-only mode.
            print('OROM_DIAGNOSTIC_PRESERVATION_FAILURE '+json.dumps(report),file=sys.stderr)
    print(json.dumps({'diagnostic_exit':code,'events':len(report['events']),'original_source_restored':report['original_source_restored'],'output':str(output)}))
    return code


if __name__ == '__main__':
    raise SystemExit(main())
