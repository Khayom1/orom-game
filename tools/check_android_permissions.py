#!/usr/bin/env python3
"""Validate aapt2's actual manifest permission dump against implemented features."""
from __future__ import annotations
import argparse
import json
from pathlib import Path
import re


PRODUCTION_ID = "com.orom.stillwaters"
PREVIEW_ID = "com.orom.stillwaters.preview"


def inspect_permissions(text: str, lan: bool = False, microphone: bool = False, *, preview: bool = False) -> dict:
    expected_id = PREVIEW_ID if preview else PRODUCTION_ID
    packages = re.findall(r'^package:[ \t]+([^\s]+)[ \t]*$', text, re.MULTILINE)
    if packages != [expected_id]:
        raise ValueError('Unexpected or missing OROM package identifier')
    declared = set(re.findall(r"^uses-permission(?:-sdk-\d+)?:\s+name='([^']+)'", text, re.MULTILINE))
    required = set()
    if lan:
        required.add('android.permission.INTERNET')
    if microphone:
        required.add('android.permission.RECORD_AUDIO')
    if microphone and not lan:
        raise ValueError('Microphone permission requires the implemented LAN calling feature')
    if declared != required:
        raise ValueError(f'Manifest permissions do not match features: missing={sorted(required - declared)}, unexpected={sorted(declared - required)}')
    return {
        'package': expected_id, 'permissions': sorted(declared), 'lan_enabled': lan, 'microphone_declared': microphone,
        'microphone_runtime_gate': 'Not measured by a manifest check',
        'runtime_verified': False,
        'scope': 'Actual APK manifest inspected through aapt2; runtime prompts require separate device verification',
    }


def inspect_provider_tree(text: str, *, preview: bool = False) -> dict:
    """Check actual aapt2 dump xmltree output, not a source manifest template."""
    expected_id = PREVIEW_ID if preview else PRODUCTION_ID
    elements = []
    records = []
    packages = []
    attr = re.compile(r'^A: (?:http://schemas\.android\.com/apk/res/android:)?'
                      r'(package|name|authorities)(?:\(0x[0-9a-fA-F]+\))?="([^"]*)"')
    for line in text.splitlines():
        value = line.lstrip()
        indent = len(line) - len(value)
        if value.startswith('E: '):
            while elements and elements[-1][0] >= indent:
                elements.pop()
            kind = value.split()[1]
            row = None
            if kind == 'provider' and [e[1] for e in elements] == ['manifest', 'application']:
                row = {}
                records.append(row)
            elements.append((indent, kind, row))
        elif elements and (match := attr.match(value)):
            key, val = match.groups()
            _, kind, row = elements[-1]
            if kind == 'manifest' and key == 'package':
                packages.append(val)
            if row is not None and key in ('name', 'authorities'):
                if key in row:
                    raise ValueError('Duplicate provider attribute: ' + key)
                row[key] = val
    if packages != [expected_id]:
        raise ValueError('Provider tree has a missing or incorrect package identifier')
    required = {'androidx.core.content.FileProvider', 'androidx.startup.InitializationProvider'}
    if not required.issubset({row.get('name') for row in records}):
        raise ValueError('Provider tree lacks the expected file or initialization provider')
    owners = {}
    for row in records:
        owner = row.get('name')
        names = row.get('authorities', '').split(';')
        if not owner or not all(names):
            raise ValueError('Provider must name its class and authorities')
        for authority in names:
            if authority in owners:
                raise ValueError(f'Duplicate provider authority {authority}: {owners[authority]} and {owner}')
            owners[authority] = owner
    return {'provider_authorities': owners, 'provider_runtime_verified': False}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('permissions_dump', type=Path)
    parser.add_argument('--lan', action='store_true')
    parser.add_argument('--microphone', action='store_true')
    parser.add_argument('--preview', action='store_true', help='Require the side-by-side OROM Preview identifier instead of the regular app identifier')
    parser.add_argument('--manifest-tree', type=Path,
                        help='Also require distinct provider authorities using the actual aapt2 dump xmltree APK --file AndroidManifest.xml')
    parser.add_argument('--report', type=Path)
    args = parser.parse_args()
    report = inspect_permissions(args.permissions_dump.read_text(), args.lan, args.microphone, preview=args.preview)
    if args.manifest_tree:
        report.update(inspect_provider_tree(args.manifest_tree.read_text(), preview=args.preview))
    if args.report:
        args.report.write_text(json.dumps(report, indent=2) + '\n')
    print('OROM_ANDROID_PERMISSIONS_OK', ', '.join(report['permissions']) or '(none)')


if __name__ == '__main__':
    main()
