#!/usr/bin/env python3
"""Do not pass good gameplay assertions with native errors, leaks, or incomplete output."""
import argparse, pathlib, re, sys
def check(data, cycles):
    bad = [s for s in data.splitlines() if re.search(r'^(?:(?:SCRIPT )?ERROR:|WARNING:.*leak|.*[Ss]egmentation fault|.*[Ss]ignal 11)',s)]
    if not re.search(r'^PACKED_REPEAT_RETURN (\d+)/\1 ', data,re.M): bad.append('missing final matching assertion result')
    if len(re.findall(r'^RETURN_CYCLE ',data,re.M)) != cycles:bad.append('wrong count of genuine returns')
    return bad
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('log',type=pathlib.Path);p.add_argument('--cycles',type=int,default=3);a=p.parse_args()
    issues=check(a.log.read_text(errors='replace'),a.cycles)
    print('NATIVE_RETURN_GATE', 'FAIL' if issues else 'PASS', *issues, sep='\n')
    sys.exit(bool(issues))
