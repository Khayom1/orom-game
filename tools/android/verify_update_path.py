#!/usr/bin/env python3
"""Offline Android update continuity check from two known public APKs. No signing/key access."""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys

PACKAGES={"com.orom.stillwaters","com.orom.stillwaters.internetpreview"}
PACKAGE="com.orom.stillwaters"
def parse_verification(report):
    if "Verifies" not in report.splitlines():
        raise ValueError("SDK apksigner did not verify this APK")
    if not re.search(r"(?m)^Verified using v(?:2|3) scheme \([^\n]+\): true$",report):
        raise ValueError("At least one verified v2/v3 APK signature is required")
    certs=re.findall(r"(?m)^Signer #\d+ certificate SHA-256 digest:\s*([0-9a-f]{64})\s*$",report)
    if len(certs)!=1 or not re.search(r"(?m)^Number of signers:\s*1\s*$",report):
        raise ValueError("Missing or multiple signers: inspect authorized update lineage separately")
    return certs[0]

def parse_badging(report):
    p=re.search(r"(?m)^package: name='([^']+)' versionCode='(\d+)' versionName='([^']*)'",report)
    if not p or p[1] not in PACKAGES:
        raise ValueError("Expected the OROM stock or identified Internet Preview package")
    return {"package":p[1],"version_code":int(p[2]),"version_name":p[3]}

def continuity(old,new):
    if old["apk_sha256"]==new["apk_sha256"]:return False,"Identical artifact, not a new release."
    if old["package"]!=new["package"]:return False,"Different package: not an update."
    if old["certificate_sha256"]!=new["certificate_sha256"]:
        return False,"Different signer; verify authorized Android key-rotation lineage separately. Do not replace keys or uninstall app."
    if new["version_code"]<old["version_code"]:return False,"Android version code went backwards."
    return True,("Same public signer/package, newer version code." if new["version_code"]>old["version_code"] else
                 "Same public signer/package and same version code; distinct build, not a higher store version.")

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("previous",type=Path,help="Last delivered or known installed APK, not a CI sample")
    p.add_argument("candidate",type=Path)
    p.add_argument("--apksigner",required=True,help="Trusted Android SDK apksigner program or SDK apksigner.jar")
    p.add_argument("--aapt2",required=True,help="Trusted Android SDK aapt2 executable")
    p.add_argument("--out",type=Path,required=True)
    a=p.parse_args()
    if a.out.exists():p.error("Output exists")
    sign=["java","-jar",a.apksigner] if a.apksigner.endswith(".jar") else [a.apksigner]
    def read_apk(file):
        f=file.resolve(strict=True)
        def cmd(args):return subprocess.run(args,check=True,capture_output=True,text=True,timeout=90).stdout
        cert=parse_verification(cmd(sign+["verify","--verbose","--print-certs",str(f)]))
        meta=parse_badging(cmd([a.aapt2,"dump","badging",str(f)]))
        with f.open("rb") as src:digest=hashlib.file_digest(src,"sha256").hexdigest()
        return {**meta,"apk_sha256":digest,"certificate_sha256":cert}
    try:
        old=read_apk(a.previous);new=read_apk(a.candidate)
        ok,reason=continuity(old,new)
        report={"previous":old,"candidate":new,"same_signer_update_path":ok,"note":reason,
                "scope":"Public package/signature continuity only, not successful installation or hardware performance."}
    except (OSError,ValueError,subprocess.SubprocessError) as e:
        report={"same_signer_update_path":False,"incomplete":str(e)}
    a.out.write_text(json.dumps(report,indent=2)+"\n")
    print(json.dumps(report));return int(not report["same_signer_update_path"])
if __name__=="__main__":sys.exit(main())
