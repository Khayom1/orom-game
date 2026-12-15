#!/usr/bin/env python3
"""Restore only absent raw inputs from the immutable accepted source16 artifact.

This is neither a generator nor an import-cache restore. The exact provider
artifact, ZIP, every member and every retained Git file are checked before the
first write. Existing inputs, tracked metadata and generated sidecars are never
overwritten. A failed partial copy is retained and cannot be retried in place.
"""
from __future__ import annotations

import argparse
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import stat
import subprocess
import zipfile

ARTIFACT_ID = 16884718147
ARTIFACT_NAME = 'orom-prepared-assets'
RUN_ID = 49544759209
REPOSITORY_ID = 1496545339
SOURCE = '1cefb799ad4b6519b02ead0aded31d546c5cdf31'
ZIP_BYTES = 93677679
ZIP_SHA256 = '0a13ed9a6eaf72315304651e35d706911adf40b76fd0b91312968ee3e71fef79'
MEMBERS_SHA256 = '84d0974c29eecd1f657d1121f73279cf3287a3348451a808b1b12a7c46b5962a'
MEMBERS = 448
EXPANDED_BYTES = 130388726
COUNTS = {'raw': 94, 'tracked_identical': 136, 'skipped_import_sidecar': 218}
MAX_MEMBER_BYTES = 32 * 1024 * 1024
MAX_RATIO = 1000


def require(value, message):
    if not value:
        raise ValueError(message)


def sha(path):
    with Path(path).open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def canonical_hash(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True, separators=(',', ':'), allow_nan=False).encode()).hexdigest()


def now():
    return datetime.now(timezone.utc).isoformat()


def write_json(path, value):
    path = Path(path)
    temporary = path.with_suffix(path.suffix + '.tmp')
    with temporary.open('x', encoding='utf-8') as stream:
        json.dump(value, stream, indent=2, ensure_ascii=False, allow_nan=False)
        stream.write('\n')
    temporary.replace(path)


def private_path(path, root):
    """Refuse symlinked parents too; resolve() alone would hide their ownership."""
    path, root = Path(path).absolute(), Path(root).absolute()
    require(path.is_relative_to(root), 'Path escapes owned checkout')
    require(not root.is_symlink(), 'Checkout root is a symlink')
    for part in [path, *path.parents]:
        require(not part.is_symlink(), 'A destination/input path is a symlink: ' + str(part))
        if part == root:
            break
    return path


def source_inventory(root, commit):
    root = Path(root).absolute()
    require(re.fullmatch('[0-9a-f]{40}', commit) is not None, 'Exact checkout commit required')
    def git(*args):
        return subprocess.check_output(['git', *args], cwd=root, stderr=subprocess.PIPE)
    require(git('rev-parse', 'HEAD').decode().strip() == commit, 'Checkout HEAD differs from requested source')
    require(not git('status', '--porcelain', '--untracked-files=no').strip(), 'Tracked checkout is not clean')
    rows = {}
    for record in filter(None, git('ls-tree', '-rz', '--full-tree', commit).split(b'\0')):
        left, name = record.split(b'\t', 1)
        mode, kind, blob = left.decode().split()
        name = name.decode()
        require(kind == 'blob' and mode in ('100644', '100755'), 'Unsupported tracked object: ' + name)
        path = private_path(root / name, root)
        require(path.is_file(), 'Missing tracked file: ' + name)
        data = path.read_bytes()
        actual = hashlib.sha1(b'blob ' + str(len(data)).encode() + b'\0' + data).hexdigest()
        actual_mode = '100755' if path.stat().st_mode & 0o111 else '100644'
        require(actual == blob and actual_mode == mode, 'Tracked Git bytes/mode differ: ' + name)
        rows[name] = {'bytes': len(data), 'sha256': hashlib.sha256(data).hexdigest(), 'git_blob': blob, 'mode': mode}
    require(bool(rows), 'Empty tracked checkout')
    return rows


def validate_provider(artifact, run):
    require(artifact.get('id') == ARTIFACT_ID and artifact.get('name') == ARTIFACT_NAME
            and artifact.get('size_in_bytes') == ZIP_BYTES and artifact.get('expired') is False
            and artifact.get('digest') == 'sha256:' + ZIP_SHA256, 'Original artifact provider identity differs')
    expected = {'id': RUN_ID, 'repository_id': REPOSITORY_ID, 'head_repository_id': REPOSITORY_ID, 'head_sha': SOURCE}
    require(all(artifact.get('workflow_run', {}).get(k) == v for k, v in expected.items()),
            'Artifact belongs to another run/source/repository')
    require(run.get('id') == RUN_ID and run.get('head_sha') == SOURCE
            and run.get('status') == 'completed' and run.get('conclusion') == 'success'
            and run.get('run_attempt') == 1 and run.get('repository', {}).get('id') == REPOSITORY_ID,
            'Original source16 run is not the successful first attempt')


def member_name(info):
    name = info.filename
    pure = PurePosixPath(name)
    require(name and '\\' not in name and '\x00' not in name and not pure.is_absolute()
            and str(pure) == name and all(x not in ('', '.', '..') for x in pure.parts)
            and ':' not in pure.parts[0], 'Unsafe ZIP member path')
    mode = info.external_attr >> 16
    require(stat.S_IFMT(mode) in (0, stat.S_IFREG) and not info.is_dir() and not (info.flag_bits & 1),
            'ZIP member is encrypted, special, a symlink or directory')
    require(0 <= info.file_size <= MAX_MEMBER_BYTES and info.compress_size >= 0
            and info.file_size <= max(1, info.compress_size) * MAX_RATIO, 'ZIP member expansion limit exceeded')
    require('.godot' not in pure.parts and not name.startswith('assets/') and 'baked' not in pure.parts,
            'Unexpected imported cache or prefixed/baked artifact member')
    return name


def archive_plan(archive, root, sources):
    """Bound/CRC/hash all members and all destinations before writing anything."""
    archive, root = Path(archive), Path(root).absolute()
    require(archive.is_file() and not archive.is_symlink() and archive.stat().st_size == ZIP_BYTES
            and sha(archive) == ZIP_SHA256, 'Original prepared ZIP size/SHA256 differs')
    members, decisions, total, counts = {}, [], 0, dict.fromkeys(COUNTS, 0)
    with zipfile.ZipFile(archive) as zipped:
        infos = zipped.infolist()
        require(len(infos) == MEMBERS, 'Original448 ZIP members missing or added')
        for info in infos:
            name = member_name(info)
            require(name not in members, 'Duplicate ZIP member')
            total += info.file_size
            require(total <= EXPANDED_BYTES, 'ZIP total expansion limit exceeded')
            data = zipped.read(info)  # zipfile validates each original CRC here.
            require(len(data) == info.file_size, 'ZIP member length mismatch')
            row = {'bytes': len(data), 'sha256': hashlib.sha256(data).hexdigest()}
            members[name] = row
            target_name = 'assets/' + name
            destination = private_path(root / target_name, root)
            if name.endswith('.import'):
                kind = 'skipped_import_sidecar'
                require(target_name not in sources, 'Archive sidecar is unexpectedly tracked')
            elif target_name in sources:
                kind = 'tracked_identical'
                require(row['bytes'] == sources[target_name]['bytes'] and row['sha256'] == sources[target_name]['sha256'],
                        'Original archive differs from tracked candidate metadata: ' + target_name)
            else:
                kind = 'raw'
                require(not destination.exists(), 'Raw destination already exists; no overwrite or in-place retry: ' + target_name)
            counts[kind] += 1
            decisions.append({'member': name, 'destination': target_name, 'disposition': kind, **row})
    require(total == EXPANDED_BYTES and canonical_hash(members) == MEMBERS_SHA256,
            'Original expanded bytes/canonical member inventory differs')
    require(counts == COUNTS, 'Expected94 raw/136 tracked/218 skipped imports differs')
    return {'members': members, 'decisions': decisions, 'counts': counts, 'expanded_bytes': total,
            'members_sha256': canonical_hash(members), 'crc_verified': True}


def restore(archive, root, commit, output, artifact_before, artifact_after, run):
    root, output, archive = Path(root).absolute(), Path(output).absolute(), Path(archive).absolute()
    require(not output.exists() and not output.is_symlink(), 'Asset proof output must be fresh')
    require(output.is_relative_to(root / 'build'), 'Proof output must be inside the excluded build directory')
    private_path(output, root)
    output.mkdir(parents=True)
    result = {'schema': 'orom-original-raw-restore-v1', 'started_utc': now(), 'passed': False,
              'checkout_commit': commit, 'original_source_commit': SOURCE, 'original_run_id': RUN_ID,
              'artifact_id': ARTIFACT_ID, 'zip_sha256': ZIP_SHA256, 'zip_bytes': ZIP_BYTES,
              'helper_sha256': sha(__file__), 'written': [], 'native_or_import_started': False}
    before = None
    try:
        validate_provider(artifact_before, run)
        validate_provider(artifact_after, run)
        require(artifact_before == artifact_after, 'Provider artifact changed during download')
        before = source_inventory(root, commit)
        write_json(output / 'source-before.json', before)
        plan = archive_plan(archive, root, before)
        write_json(output / 'original-members.json', plan['members'])
        write_json(output / 'extraction-plan.json', {k: v for k, v in plan.items() if k != 'members'})
        with zipfile.ZipFile(archive) as zipped:
            for row in plan['decisions']:
                if row['disposition'] != 'raw':
                    continue
                path = private_path(root / row['destination'], root)
                path.parent.mkdir(parents=True, exist_ok=True)
                private_path(path, root)
                descriptor = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, 'O_NOFOLLOW', 0), 0o644)
                with os.fdopen(descriptor, 'wb') as stream:
                    data = zipped.read(row['member'])
                    require(len(data) == row['bytes'] and hashlib.sha256(data).hexdigest() == row['sha256'],
                            'ZIP changed after complete preflight')
                    stream.write(data)
                require(sha(path) == row['sha256'] and path.stat().st_size == row['bytes'], 'Written raw bytes differ')
                result['written'].append(row)
        after = source_inventory(root, commit)
        write_json(output / 'source-after.json', after)
        require(before == after and len(result['written']) == COUNTS['raw'], 'Source changed or raw restoration incomplete')
        result.update(passed=True, source_unchanged=True, counts=plan['counts'],
                      members_sha256=plan['members_sha256'], expanded_bytes=plan['expanded_bytes'], crc_verified=True)
        write_json(output / 'raw-inputs.json', {row['destination']: {'bytes': row['bytes'], 'sha256': row['sha256']}
                                               for row in result['written']})
    except Exception as error:
        result['failure'] = type(error).__name__ + ': ' + str(error)
    finally:
        if before is not None and not result['passed']:
            try:
                after = source_inventory(root, commit)
                write_json(output / 'source-after-failure.json', after)
                result['source_unchanged'] = before == after
            except Exception as error:
                result['source_check_failure'] = str(error)
        result['ended_utc'] = now()
        result['helper_unchanged'] = sha(__file__) == result['helper_sha256']
        result['passed'] = result['passed'] and result['helper_unchanged']
        write_json(output / 'receipt.json', result)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument('--repo', type=Path, required=True)
    parser.add_argument('--checkout-commit', required=True)
    parser.add_argument('--archive', type=Path, required=True)
    parser.add_argument('--artifact-before', type=Path, required=True)
    parser.add_argument('--artifact-after', type=Path, required=True)
    parser.add_argument('--run-proof', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    load = lambda p: json.loads(p.read_text())
    result = restore(args.archive, args.repo, args.checkout_commit, args.output,
                     load(args.artifact_before), load(args.artifact_after), load(args.run_proof))
    print(('OROM_VERIFIED_RAW_ASSETS_OK ' if result['passed'] else 'OROM_VERIFIED_RAW_ASSETS_FAILED ')
          + json.dumps({'counts': result.get('counts'), 'failure': result.get('failure'), 'receipt': str(args.output / 'receipt.json')}))
    return 0 if result['passed'] else 1


if __name__ == '__main__':
    raise SystemExit(main())
