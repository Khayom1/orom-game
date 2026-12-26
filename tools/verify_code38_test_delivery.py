#!/usr/bin/env python3
"""Inspect exact separate package, signer, private-track exclusion and district resources."""
from pathlib import Path
from zipfile import ZipFile
import hashlib
import re
import sys

PACKAGE = "com.orom.stillwaters.optimizedworld.code38test"
LABEL = "VEYLROAD Code38 TEST"
apk, badging, perms, manifest, signature, cert = map(Path, sys.argv[1:])
b = badging.read_text()
assert re.search(r"^package: name='" + re.escape(PACKAGE) + r"' versionCode='38' versionName='0\.5\.8'", b, re.M), "wrong package/version"
assert re.search(r"^application-label(?:-en)?:'" + re.escape(LABEL) + r"'$", b, re.M), "wrong test application label"
assert re.search(r"^native-code: 'arm64-v8a'\s*$", b, re.M), "not ARM64-only"
p = perms.read_text()
assert re.findall(r"^package:\s+([^\s]+)\s*$", p, re.M) == [PACKAGE], "permission package mismatch"
declared = set(re.findall(r"^uses-permission(?:-sdk-\d+)?:\s+name='([^']+)'", p, re.M))
assert declared == {"android.permission.INTERNET", "android.permission.RECORD_AUDIO"}, f"unexpected permission set {declared}"
m = manifest.read_text()
assert re.search(r'\bpackage(?:\(0x[0-9a-fA-F]+\))?="' + re.escape(PACKAGE) + '"', m), "manifest package mismatch"
authorities = []
for group in re.findall(r'authorities(?:\(0x[0-9a-fA-F]+\))?="([^"]+)"', m):
    authorities.extend(group.split(";"))
assert len(set(authorities)) == len(authorities), "duplicate content provider"
assert all(a.startswith(PACKAGE + ".") for a in authorities), f"content provider not isolated: {authorities}"
s = signature.read_text()
digests = re.findall(r"Signer #\d+ certificate SHA-256 digest: ([0-9a-fA-F]+)", s)
assert digests == [hashlib.sha256(cert.read_bytes()).hexdigest()], "APK signer differs from separate preview signer"
assert "340ad30aeded5f27e2b780a9c542f18499d603b7842bf02ea3244697639a1f2a" not in digests, "unexpected original signing identity"
assert re.search(r"Verified using v[23] scheme.*:\s*true", s), "modern APK signature not verified"
with ZipFile(apk) as z:
    names = set(z.namelist())
    assert not any("menu_theme" in n.lower() or "for-game.mp3" in n.lower() or "keystore" in n.lower() for n in names), "private music or key in APK"
    def actual(resource):
        root = "assets/" + resource
        assert any(x in names for x in (root, root + ".import", root + ".remap", root.removesuffix(".gd") + ".gdc")), f"missing Code38 resource {resource}"
    for model in ("astra_lod1.orom", "astra_lod2.orom", "corolla_lod1.orom", "corolla_lod2.orom"):
        actual("assets/yozgand_fleet/" + model)
    for model in ("daewoo_nexia", "vaz_2107", "lada_niva", "mercedes_c_class_w202", "mercedes_sprinter"):
        for tier in ("near", "far"):
            actual(f"assets/traffic_fleet/{model}_{tier}.scn")
    for resource in (
        "assets/panj_bmw/BMW-M5-CS.gltf",
        "assets/panj_porsche/Porsche-GT3-RS-near.gltf",
        "assets/panj_porsche/Porsche-GT3-RS-far.gltf",
        "assets/panj_service_bodies/clinic_near.scn",
        "assets/panj_service_bodies/market_near.scn",
        "assets/panj_housing/H06/far.glb",
        "assets/traffic_fleet/taxi_panj.svg",
        "assets/traffic_fleet/taxi_yozgand.svg",
        "game/yozgand/district_reflection_bank.gd",
        "game/yozgand/district_main.tscn",
    ):
        actual(resource)
    slides = [n for n in names if n.startswith("assets/assets/ui/cinema_art_") and n.endswith(".webp.import")]
    assert len(slides) == 10, f"expected 10 menu image imports, found {len(slides)}"
print("CODE38_TEST_DELIVERY_OK: separate package, permissions, signer, private menu sound exclusion, native scene and fleet assets")
