#!/usr/bin/env python3
"""Finish and inspect a Godot 4.6.3 project-only export; never sign, upload or install."""
import argparse
import json
import plistlib
import shutil
import struct
import subprocess
from pathlib import Path
from prepare_ios_preview import BUNDLE, LOCAL, MIC, TEAM_SETTING, arm64_device


def framework_id(blob):
    arm64_device(blob)
    i=32
    for _ in range(struct.unpack_from('<I',blob,16)[0]):
        cmd,n=struct.unpack_from('<II',blob,i)
        if cmd==13:
            off=struct.unpack_from('<I',blob,i+8)[0]
            return blob[i+off:i+n].split(b'\0',1)[0].decode()
        i+=n
    raise ValueError('Missing install name')


def check(folder, finish):
    pbx,=folder.glob('*.xcodeproj/project.pbxproj')
    data=pbx.read_text()
    # Godot substitutes its Team setting into unquoted PBX fields. Empty default +
    # Xcode automatic signing lets the owner select their own Team, without ever
    # embedding another user's team or an ambiguous, unquoted Xcode variable.
    expected_keys=('DevelopmentTeam','DEVELOPMENT_TEAM')
    for k in expected_keys:
        data=data.replace(k+' = '+TEAM_SETTING+';',k+' = "";')
    if finish and data!=pbx.read_text(): pbx.write_text(data)
    if TEAM_SETTING in pbx.read_text(): raise ValueError('Run --finish first to clear deferred Team.')
    if BUNDLE not in data: raise ValueError('Wrong bundle.')
    pack,=folder.glob('*.pck')
    with pack.open('rb') as f:
        if f.read(4)!=b'GDPC': raise ValueError('Invalid Godot pack.')
    info,=folder.glob('*/*-Info.plist')
    with info.open('rb') as f: info=plistlib.load(f)
    if info.get('NSLocalNetworkUsageDescription')!=LOCAL or info.get('NSMicrophoneUsageDescription')!=MIC: raise ValueError('Missing iOS privacy usage strings.')
    if info['CFBundleShortVersionString']!='$(MARKETING_VERSION)' or 'MARKETING_VERSION = 0.5.8;' not in data: raise ValueError('Wrong marketing version.')
    if info['CFBundleVersion']!='$(CURRENT_PROJECT_VERSION)' or 'CURRENT_PROJECT_VERSION = 24;' not in data: raise ValueError('Wrong build number.')
    if info['CFBundleIdentifier']!='$(PRODUCT_BUNDLE_IDENTIFIER)' or f'PRODUCT_BUNDLE_IDENTIFIER = {BUNDLE};' not in data: raise ValueError('Wrong bundle ID.')
    frameworks=list(folder.glob('*/dylibs/**/libwebrtc_native.ios.*.arm64.framework'))
    if len(frameworks)!=1: raise ValueError(f'Expected one device WebRTC framework, got {len(frameworks)}')
    fw=frameworks[0]; binary=fw/fw.stem
    target='@rpath/'+fw.name+'/'+binary.name
    ready=framework_id(binary.read_bytes())==target
    if finish and not ready:
        tool=shutil.which('install_name_tool') or shutil.which('llvm-install-name-tool')
        if tool:
            subprocess.run([tool,'-id',target,str(binary)],check=True)
            ready=framework_id(binary.read_bytes())==target
            if not ready: raise ValueError('Framework install name did not update')
    report=dict(bundle=BUNDLE,version='0.5.8',build='24',pck_bytes=pack.stat().st_size,
                usage=['NSLocalNetworkUsageDescription','NSMicrophoneUsageDescription'],
                ios_device_framework=fw.name,framework_install_name_ready=ready,
                signing='not configured',xcode_build='not verified',handset='not tested')
    print(json.dumps(report,indent=2))
    if not ready: raise SystemExit('Framework install name deferred to Mac: run this again with --finish before Xcode signs.')


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('folder',type=Path)
    parser.add_argument('--finish',action='store_true',help='Clear the deferred Team and normalize the framework rpath (Apple/LLVM install_name_tool).')
    args=parser.parse_args()
    check(args.folder,args.finish)
