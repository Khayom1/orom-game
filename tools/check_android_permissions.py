#!/usr/bin/env python3
"""Validate aapt2's actual manifest permission dump against implemented features."""
from __future__ import annotations
import argparse
import json
from pathlib import Path
import re


def inspect_permissions(text: str, lan: bool = False, microphone: bool = False) -> dict:
    if not re.search(r'^package:\s+com\.orom\.stillwaters\s*$', text, re.MULTILINE):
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
        'permissions': sorted(declared), 'lan_enabled': lan, 'microphone_declared': microphone,
        'microphone_runtime_gate': 'Permission requested only by a user initiated in-game call; capture is absent at cold start',
        'external_service_required': False,
        'scope': 'Actual APK manifest inspected through aapt2; runtime prompts require separate device verification',
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('permissions_dump', type=Path)
    parser.add_argument('--lan', action='store_true')
    parser.add_argument('--microphone', action='store_true')
    parser.add_argument('--report', type=Path)
    args = parser.parse_args()
    report = inspect_permissions(args.permissions_dump.read_text(), args.lan, args.microphone)
    if args.report:
        args.report.write_text(json.dumps(report, indent=2) + '\n')
    print('OROM_ANDROID_PERMISSIONS_OK', ', '.join(report['permissions']) or '(none)')


if __name__ == '__main__':
    main()
