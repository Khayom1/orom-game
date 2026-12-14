#!/usr/bin/env python3
import sys
from pathlib import Path
from zipfile import ZipFile
p = Path(sys.argv[1])
with ZipFile(p) as apk:
    assert apk.testzip() is None, 'Corrupted APK archive'
    names = apk.namelist()
    assert 'AndroidManifest.xml' in names, 'Missing Android manifest'
    assert any(n.startswith('lib/arm64-v8a/') and n.endswith('.so') for n in names), 'Missing native ARM64 library'
    assert not any(n.startswith(('lib/armeabi-v7a/', 'lib/x86/', 'lib/x86_64/')) for n in names), 'Unexpected ABI'
    assert any(n.startswith('assets/') for n in names), 'No game assets packaged'
print(f'Native APK archive verified: {p.stat().st_size / 1024**2:.1f} MiB')
