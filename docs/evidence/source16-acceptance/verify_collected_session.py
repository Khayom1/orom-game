#!/usr/bin/env python3
"""Audit original connector-collected source16 artifacts; no builds or downloads."""
from pathlib import Path
import importlib.util
import json
import sys

ROOT = Path('/workspace/scratch/e1c0a20134c1')
REPO = ROOT / 'orom-restored'
CI = ROOT / 'recovery/source16-original-ci'
spec = importlib.util.spec_from_file_location('collected_source16_controller', REPO / 'tools/recovery_delivery.py')
controller = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = controller
spec.loader.exec_module(controller)
read = lambda name: json.loads((CI / name).read_text())

before = controller.validate_run(read('provider-run.json'))
after = controller.validate_run(read('provider-run-after.json'))
controller.require(before == after, 'Original completed run metadata changed')
jobs = controller.select_jobs(read('provider-jobs.json'), before['run_attempt'])
after_jobs = controller.select_jobs(read('provider-jobs-after.json'), after['run_attempt'])
controller.require(jobs == after_jobs, 'Original completed job metadata changed')
names = (*controller.ARTIFACTS, 'orom-prepared-assets')
original_rows = controller.select_artifacts(read('artifact-provider-index.json'), names=names)
after_rows = controller.select_artifacts(read('artifact-provider-index-after.json'), names=names)
controller.require(original_rows == after_rows, 'Artifact provider identities changed')
archives = {}
for row in after_rows:
    name = row['name']
    archive = CI / (name + '.zip')
    receipt = read(name + '-receipt.json')
    controller.check_download(archive, row)
    controller.require(receipt['id'] == row['id'] and receipt['name'] == name
                       and receipt['source_commit'] == controller.SOURCE_COMMIT
                       and receipt['workflow_run'] == {k: row['workflow_run'][k] for k in receipt['workflow_run']}
                       and receipt['crc_verified'] is True
                       and receipt['downloaded_zip_sha256'] == row['digest'].removeprefix('sha256:')
                       and receipt['downloaded_zip_bytes'] == row['size_in_bytes'],
                       'Collected archive receipt differs from actual final provider row')
    archives[name] = {'artifact_id': row['id'], 'bytes': row['size_in_bytes'],
                      'sha256': row['digest'].removeprefix('sha256:'), 'files': receipt['files']}
assembler, verifier = controller.exact_assembler(REPO)
audit = controller.audit_logs(assembler, CI, jobs)
controller.fresh_json(CI / 'workflow-job-audit.json', audit)
controller.fresh_json(CI / 'verified-run.json', {
    'id': controller.RUN_ID, 'source_commit': controller.SOURCE_COMMIT,
    'status': 'completed', 'conclusion': 'success', 'run_attempt': before['run_attempt'],
    'raw_runtime_logs_accepted': True, 'jobs': {k: v['id'] for k,v in jobs.items()},
    'verifier': verifier, 'artifact_bytes': archives,
    'provider_run_before_sha256': controller.sha256(CI / 'provider-run.json'),
    'provider_run_after_sha256': controller.sha256(CI / 'provider-run-after.json'),
    'provider_index_before_sha256': controller.sha256(CI / 'artifact-provider-index.json'),
    'provider_index_after_sha256': controller.sha256(CI / 'artifact-provider-index-after.json'),
    'workflow_job_audit_sha256': controller.sha256(CI / 'workflow-job-audit.json'),
    'scope': 'Actual original GitHub run/attempt and published immutable artifacts. Some already-finalized archives were collected while later steps ran; every original ID/size/digest was rechecked against identical completed-run indexes. Exact source16 scanner accepts both raw job logs and all artifact logs. Full APK/media/report assembly still runs separately; no artistic/audio/device approval is inferred.'
})
print(json.dumps({'raw_logs_accepted': True, 'source_commit': controller.SOURCE_COMMIT,
                  'run_id': controller.RUN_ID, 'archives': archives, 'verifier': verifier}, indent=2))
