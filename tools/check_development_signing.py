#!/usr/bin/env python3
"""Refuse silent development-key replacement; inspect public certificate data only."""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re

# Independently verified APK v2/v3 signer of 15aa5d2 / Actions 49500119146.
# This public fingerprint is not a private signing key or a production identity.
EXPECTED_CERTIFICATE_SHA256 = "f7f91fe09624813a3974e320ddbd7a2f888a5b1363fe5097b1621bff351c8162"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--certificate", type=Path, help="Public X.509 DER exported by keytool")
    source.add_argument("--signature-report", type=Path, help="Actual successful apksigner --print-certs output")
    parser.add_argument("--report", type=Path, required=True)
    args = parser.parse_args()
    if args.certificate:
        identities = [hashlib.sha256(args.certificate.read_bytes()).hexdigest()]
        kind = "public DER certificate"
    else:
        identities = re.findall(r"^Signer #\d+ certificate SHA-256 digest:\s*([0-9a-f]{64})\s*$", args.signature_report.read_text(), re.MULTILINE)
        kind = "actual apksigner output"
    passed = identities == [EXPECTED_CERTIFICATE_SHA256]
    report = {"passed": passed, "expected_certificate_sha256": EXPECTED_CERTIFICATE_SHA256,
              "observed_certificates_sha256": identities, "source": kind,
              "scope": "Development signer continuity only. No private key is read, created, copied or published by this checker."}
    args.report.parent.mkdir(parents=True, exist_ok=True)
    args.report.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    if not passed:
        raise SystemExit("Development signing identity differs or is missing. Restore the existing key securely; do not silently replace it or uninstall a user's app.")
    print("OROM_DEVELOPMENT_SIGNING_OK " + EXPECTED_CERTIFICATE_SHA256)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
