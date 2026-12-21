#!/usr/bin/env python3
"""Compare the exact Godot 4.6.3 Android-preset PCK with the APK, offline.

Check Android resource-table references too: a valid signature, or readable
asset notices, do not prove that all packaged content and launcher XML exist.
This is a package-content gate, not a signature/install/performance test.
"""
import argparse
import hashlib
import json
import re
import struct
import subprocess
from pathlib import Path
from zipfile import ZipFile


def read_exact(stream, count):
    data = stream.read(count)
    if len(data) != count:
        raise ValueError('Incomplete Godot PCK')
    return data


def packed_entries(stream):
    stream.seek(0, 2)
    total = stream.tell()
    stream.seek(0)
    magic, version, major, minor, patch, flags, base, table = struct.unpack(
        '<4sIIIIIQQ', read_exact(stream, 40))
    if (magic, version, major, minor, patch, flags) != (b'GDPC', 3, 4, 6, 3, 2):
        raise ValueError('Only a stock, unencrypted Godot 4.6.3 Android-preset PCK is supported')
    if not 40 <= base <= table <= total-4:
        raise ValueError('Invalid PCK data or table position')
    stream.seek(table)
    count, = struct.unpack('<I', read_exact(stream, 4))
    if not (0 < count <= (total-table-4)//41):
        raise ValueError('Empty/invalid resource table')
    seen = set()
    for _ in range(count):
        length, = struct.unpack('<I', read_exact(stream, 4))
        if not 0 < length <= 16384:
            raise ValueError('Invalid PCK resource name length')
        key = read_exact(stream, length).rstrip(b'\0').decode('utf-8')
        rel, size, _legacy_md5, entry_flags = struct.unpack('<QQ16sI', read_exact(stream, 36))
        if (entry_flags or key in seen or '\x00' in key or '\\' in key or
                any(part in ('', '.', '..') for part in key.split('/')) or
                rel + size > table-base):
            raise ValueError('Invalid PCK resource entry: '+repr(key))
        seen.add(key)
        yield key, base+rel, size


def digest_range(stream, size):
    digest = hashlib.sha256()
    while size:
        chunk = read_exact(stream, min(size, 1024*1024))
        digest.update(chunk)
        size -= len(chunk)
    return digest.digest()


def compare(pck, apk, expected_pck_sha256):
    if not re.fullmatch('[0-9a-f]{64}', expected_pck_sha256):
        raise ValueError('Expected a recorded SHA256 for this PCK')
    with open(pck, 'rb') as raw, ZipFile(apk) as package:
        if hashlib.file_digest(raw, 'sha256').hexdigest() != expected_pck_sha256:
            raise ValueError('Wrong source PCK')
        rows = list(packed_entries(raw))
        infos = package.infolist()
        entries = {i.filename:i for i in infos}
        if len(entries) != len(infos):
            raise ValueError('Ambiguous duplicate APK entry')
        total_bytes = 0
        for key, start, size in rows:
            path = 'assets/'+key
            if path not in entries or entries[path].file_size != size:
                raise ValueError('APK missing expected resource or size differs: '+key)
            raw.seek(start)
            with package.open(entries[path]) as other:
                if digest_range(raw, size) != hashlib.file_digest(other, 'sha256').digest():
                    raise ValueError('APK bytes differ from source PCK: '+key)
            total_bytes += size
    return {'matching_pck_resources':len(rows), 'matching_uncompressed_bytes':total_bytes}


def resource_files(aapt_resource_dump, filenames):
    refs = set(re.findall(r'\(file\) (res/[^\s]+)', aapt_resource_dump))
    if not refs:
        raise ValueError('Empty/unrecognized Android resource file table')
    missing = sorted(refs-set(filenames))
    if missing:
        raise ValueError('Missing Android resource-table file(s): '+', '.join(missing))
    return len(refs)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('pck', type=Path)
    parser.add_argument('apk', type=Path)
    parser.add_argument('--pck-sha256', required=True)
    parser.add_argument('--aapt2', required=True, help='Android SDK aapt2 executable')
    args=parser.parse_args()
    report=compare(args.pck, args.apk, args.pck_sha256)
    dump=subprocess.run([args.aapt2,'dump','resources',str(args.apk)], check=True,
                        text=True, capture_output=True, timeout=120)
    with ZipFile(args.apk) as z:
        report['resolved_android_file_refs']=resource_files(dump.stdout,z.namelist())
    report['pck_sha256']=args.pck_sha256
    with args.apk.open('rb') as fd:
        report['apk_sha256']=hashlib.file_digest(fd,'sha256').hexdigest()
    report['scope']='Static package contents; not installation, FPS, or network play.'
    print(json.dumps(report, sort_keys=True))


if __name__=='__main__':
    main()
