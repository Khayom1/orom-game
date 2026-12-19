#!/usr/bin/env python3
"""Stage an isolated, hydrated OROM iPhone export; no signing, uploads or credentials."""
import argparse
import hashlib
import json
import platform
import re
import shutil
import struct
import sys
import tempfile
import zipfile
from pathlib import Path

import prepare_orom_webrtc_native as rtc

PRESET = 'iPhone Preview'
# A standard Xcode build-setting reference, not an Apple account/team ID.
TEAM_SETTING = '$(OROM_DEVELOPMENT_TEAM)'
BUNDLE = 'com.orom.stillwaters.preview'
LOCAL = 'OROM uses your local network to play with a friend on the same Wi-Fi or hotspot.'
MIC = 'OROM uses the microphone only for voice chat when you choose to speak.'
SCOPE = ('game', 'shaders', 'world', 'assets', 'addons', 'project.godot', 'THIRD_PARTY_NOTICES.md')
HASH = lambda x: hashlib.sha256(x).hexdigest()


def cfgval(s, k):
    return re.search(r'^' + re.escape(k) + r'=(.*)$', s, re.M)[1]


def selected(android):
    header = android.split('[preset.0.options]', 1)[0]
    if cfgval(header, 'platform') != '"Android"' or cfgval(header, 'export_filter') != '"resources"':
        raise ValueError('Expected the shipping Android resource-selection preset.')
    return '\n'.join(f'{k}={cfgval(header,k)}' for k in
                     ('export_filter', 'export_files', 'include_filter', 'exclude_filter'))


def preset(selection, template):
    opts = {
        'application/app_store_team_id': TEAM_SETTING,
        'application/bundle_identifier': BUNDLE,
        'application/short_version': '0.5.8',
        'application/version': '24',
        'application/targeted_device_family': 0, # iPhone
        'application/min_ios_version': '15.0',
        'application/export_project_only': True,
        'application/export_method_debug': 1,
        'architectures/arm64': True,
        'privacy/microphone_usage_description': MIC,
        'application/additional_plist_content':
            '<key>NSLocalNetworkUsageDescription</key><string>' + LOCAL + '</string>',
    }
    if template:
        for mode in ('debug','release'):
            opts['custom_template/' + mode] = str(template.resolve())
    return ('[preset.0]\nname="'+PRESET+'"\nplatform="iOS"\nrunnable=true\n'
            'dedicated_server=false\ncustom_features=""\n' + selection +
            '\nexport_path=""\nencrypt_pck=false\nencrypt_directory=false\n\n[preset.0.options]\n'
            + ''.join(k+'='+json.dumps(v, ensure_ascii=False)+'\n' for k,v in opts.items()))


def arm64_device(data):
    # Require a thin 64-bit ARM iOS device dylib, not an ARM64 simulator slice.
    hdr = struct.unpack_from('<8I', data)
    if hdr[0]!=0xfeedfacf or hdr[1]!=0x0100000c or hdr[3]!=6 or 32+hdr[5]>len(data):
        raise ValueError('Not an arm64 Mach-O dynamic library.')
    i, platforms = 32, []
    for _ in range(hdr[4]):
        cmd, size = struct.unpack_from('<II', data, i)
        if size < 8 or i+size>32+hdr[5]: raise ValueError('Invalid Mach-O metadata.')
        if cmd==0x32: platforms.append(struct.unpack_from('<I',data,i+8)[0])
        i+=size
    if i != 32+hdr[5] or platforms!=[2]: raise ValueError('Not an iOS device library.')


def native(stage, archive):
    rtc.verified(archive)
    host = platform.system()
    if host not in ('Linux','Darwin'): raise ValueError('Use macOS or Linux to stage this project.')
    with zipfile.ZipFile(archive) as z:
        names = z.namelist()
        if len(set(names))!=len(names): raise ValueError('Duplicate pinned archive members.')
        prefix = rtc.ADDON + '/lib/libwebrtc_native.'
        files = [f'{prefix}ios.template_{m}.arm64.dylib' for m in ('debug','release')]
        if host=='Darwin':
            files += [n for n in names if n.startswith(prefix+'macos.') and not n.endswith('/')]
        else:
            if platform.machine()!='x86_64': raise ValueError('Desktop staging requires x86_64 Linux or macOS.')
            files += [f'{prefix}linux.template_{m}.x86_64.so' for m in ('debug','release')]
        verified={}
        for n in files:
            data=z.read(n)
            if '.ios.' in n: arm64_device(data)
            if '.linux.' in n: rtc.check_elf(data,'linux')
            p=stage/n
            p.parent.mkdir(parents=True,exist_ok=True)
            p.write_bytes(data)
            if '.ios.' in n: verified[n]=HASH(data)
        return verified


def run(args):
    p=args.project.resolve(); target=args.stage.resolve()
    if p==target or target.is_relative_to(p) or target.exists(): raise ValueError('Stage must be a new folder outside the project.')
    if any(not (p/n).exists() for n in SCOPE): raise ValueError('Missing source project directories.')
    android=(p/'export_presets.cfg').read_text()
    sel=selected(android)
    resources=re.findall(r'"res://([^"]+)"',cfgval(sel,'export_files'))
    missing=[n for n in resources if not (p/n).is_file()]
    if missing: raise ValueError(f'Hydrate shipping resources first ({len(missing)} missing, first {missing[0]}).')
    if not re.search('^config/version="0.5.8"$',(p/'project.godot').read_text(),re.M): raise ValueError('Not the requested 0.5.8 source.')
    if not re.search('^const VERSION := "orom-panj-yozgand/11"$',(p/'game/yozgand/district_lan.gd').read_text(),re.M): raise ValueError('Incompatible LAN wire version.')
    target.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='ios-stage-',dir=target.parent) as tmp:
        stage=Path(tmp)/'project'; stage.mkdir()
        # Do not copy credentials, editor caches, Android build files or desktop binaries.
        for n in SCOPE:
            src=p/n; out=stage/n
            if src.is_dir():
                ignored=shutil.ignore_patterns('.git', '__pycache__', *(['lib'] if n=='addons' else []))
                shutil.copytree(src,out,ignore=ignored)
            else: shutil.copy2(src,out)
        if args.archive:
            deps=native(stage,args.archive)
        else:
            archive=Path(tmp)/'upstream.zip'
            rtc.download(archive); deps=native(stage,archive)
        (stage/'export_presets.cfg').write_text(preset(sel,args.template))
        infofile=stage/'assets/build_info.json'
        info=json.loads(infofile.read_text()) if infofile.exists() else {}
        info.update(version='0.5.8',engine='4.6.3',build_kind='development',
                    target='iOS arm64',package=BUNDLE,variant='unsigned iPhone preview source')
        infofile.write_text(json.dumps(info,indent=2)+'\n')
        stage.rename(target)
    print(json.dumps(dict(stage=str(target),payload_items=len(resources),selection_sha256=HASH(sel.encode()),
                         upstream_webrtc_sha256=rtc.ARCHIVE_SHA,device_libraries=deps,wire='orom-panj-yozgand/11'),indent=2))


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--project',type=Path,default=Path(__file__).resolve().parents[1],help='Hydrated source; never written.')
    parser.add_argument('--stage',type=Path,required=True)
    parser.add_argument('--archive',type=Path,help='Upstream pinned WebRTC release ZIP (offline).')
    parser.add_argument('--template',type=Path,help='Optional official 4.6.3 ios.zip if not installed.')
    try: run(parser.parse_args())
    except (ValueError,OSError) as e: sys.exit(str(e))
