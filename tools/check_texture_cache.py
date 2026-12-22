#!/usr/bin/env python3
"""Reject missing/truncated Godot4 imported-texture headers before rendering.

This inexpensive check catches the observed all-zero .ctex cache corruption.
It is not a texture decoder or a substitute for actual rendering/import tests.
Only the pinned Godot4 GST2 stream format is accepted.
"""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path


def check_header(name: str, size: int, header: bytes) -> None:
    if size < 64 or len(header) < 32 or header[:4] != b'GST2':
        raise ValueError(f'Invalid Godot4 imported texture header: {name}; bytes={size}, prefix={header[:16].hex()}')


def inspect_cache(directory: Path) -> dict:
    if not directory.is_dir():
        raise ValueError('Imported texture directory is missing')
    files = sorted(directory.glob('*.ctex'))
    if not files:
        raise ValueError('No imported texture files were generated')
    rows = []
    for path in files:
        if path.is_symlink() or not path.is_file():
            raise ValueError('Imported texture must be a regular file: '+str(path))
        with path.open('rb') as stream:
            check_header(path.name, path.stat().st_size, stream.read(32))
            stream.seek(0)
            digest = hashlib.file_digest(stream,'sha256').hexdigest()
        rows.append({'file':path.name,'bytes':path.stat().st_size,'sha256':digest})
    return {'schema':'orom-imported-texture-header-v1','passed':True,'count':len(rows),'files':rows,
            'scope':'Actual GST2 headers and bytes; not decoded pixel or artistic acceptance'}


def main() -> None:
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--directory',type=Path,default=Path(__file__).resolve().parents[1]/'.godot/imported')
    p.add_argument('--report',type=Path)
    args=p.parse_args();result=inspect_cache(args.directory)
    if args.report:
        args.report.parent.mkdir(parents=True,exist_ok=True)
        args.report.write_text(json.dumps(result,indent=2)+'\n')
    print('OROM_TEXTURE_CACHE_OK '+str(result['count']))


if __name__=='__main__':main()
