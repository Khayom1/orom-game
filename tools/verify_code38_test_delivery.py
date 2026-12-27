#!/usr/bin/env python3
"""Inspect exact separate package, signer, authorized menu soundtrack inclusion and district resources."""
from pathlib import Path
from zipfile import ZipFile
import hashlib
import re
import sys

if sys.argv[1:2] == ["--lan-parity"]:
    del sys.argv[1]
    PACKAGE = "com.orom.stillwaters.optimizedworld.lanparity"
    LABEL = "VEYLROAD LAN PARITY"
else:
    PACKAGE = "com.orom.stillwaters.optimizedworld.code38music"
    LABEL = "VEYLROAD Code38 MUSIC"
def verify_provider_tree(text):
    """Only direct application providers register Android authorities.

    AAPT also reports provider-shaped package visibility queries, which do
    not register providers. Preserve strict checks for the actual application.
    """
    elements = []
    records = []
    packages = []
    attr = re.compile(r'^A: (?:http://schemas\.android\.com/apk/res/android:|android:)?'
                      r'(package|name|authorities)(?:\(0x[0-9a-fA-F]+\))?="([^"]*)"')
    for line in text.splitlines():
        value = line.lstrip()
        indent = len(line) - len(value)
        if value.startswith("E: "):
            while elements and elements[-1][0] >= indent:
                elements.pop()
            kind = value.split()[1]
            row = None
            if kind == "provider" and [e[1] for e in elements] == ["manifest", "application"]:
                row = {}
                records.append(row)
            elements.append((indent, kind, row))
        elif elements and (match := attr.match(value)):
            key, val = match.groups()
            _, kind, row = elements[-1]
            if kind == "manifest" and key == "package":
                packages.append(val)
            if row is not None and key in ("name", "authorities"):
                assert key not in row, f"duplicate provider attribute: {key}"
                row[key] = val
    assert packages == [PACKAGE], "manifest package mismatch"
    assert records, "manifest has no application provider records"
    authorities = {}
    for row in records:
        owner = row.get("name")
        names = row.get("authorities", "").split(";")
        assert owner and all(names), f"incomplete provider {row}"
        for authority in names:
            assert authority not in authorities, f"duplicate registered content provider {authority}: {authorities.get(authority)} and {owner}"
            assert authority.startswith(PACKAGE + "."), f"content provider not isolated: {authority}"
            authorities[authority] = owner
    required = {"androidx.core.content.FileProvider", "androidx.startup.InitializationProvider"}
    assert required.issubset(set(authorities.values())), f"expected file/initialization providers missing: {authorities}"
    print("Registered application providers:", authorities)
    return authorities


def test_provider_tree():
    def fixture(second):
        return f'''E: manifest (line=1)
  A: package="{PACKAGE}"
  E: queries (line=2)
    E: provider (line=3)
      A: android:authorities(0x01010018)="{PACKAGE}.fileprovider"
    E: provider (line=4)
      A: android:authorities(0x01010018)="com.example.external"
  E: application (line=5)
    E: provider (line=6)
      A: android:name(0x01010003)="androidx.core.content.FileProvider"
      A: android:authorities(0x01010018)="{PACKAGE}.fileprovider"
    E: provider (line=7)
      A: http://schemas.android.com/apk/res/android:name(0x01010003)="androidx.startup.InitializationProvider"
      A: http://schemas.android.com/apk/res/android:authorities(0x01010018)="{second}"'''
    assert len(verify_provider_tree(fixture(PACKAGE + ".androidx-startup"))) == 2
    for invalid in [PACKAGE + ".fileprovider", "com.orom.stillwaters.optimizedworld.androidx-startup"]:
        try:
            verify_provider_tree(fixture(invalid))
        except AssertionError:
            pass
        else:
            raise AssertionError("invalid registered provider was accepted")
    print("PROVIDER_PARSER_OK: query-only authorities ignored, duplicate/foreign registrations rejected")


if sys.argv[1:] == ["--test-provider-parser"]:
    test_provider_tree()
    raise SystemExit(0)

apk, badging, perms, manifest, signature, cert = map(Path, sys.argv[1:])
b = badging.read_text()
assert re.search(r"^package: name='" + re.escape(PACKAGE) + r"' versionCode='38' versionName='0\.5\.8'", b, re.M), "wrong package/version"
assert re.search(r"^application-label(?:-en)?:'" + re.escape(LABEL) + r"'$", b, re.M), "wrong test application label"
assert re.search(r"^native-code: 'arm64-v8a'\s*$", b, re.M), "not ARM64-only"
p = perms.read_text()
assert re.findall(r"^package:\s+([^\s]+)\s*$", p, re.M) == [PACKAGE], "permission package mismatch"
declared = set(re.findall(r"^uses-permission(?:-sdk-\d+)?:\s+name='([^']+)'", p, re.M))
assert declared == {"android.permission.INTERNET", "android.permission.RECORD_AUDIO"}, f"unexpected permission set {declared}"
verify_provider_tree(manifest.read_text())
s = signature.read_text()
digests = re.findall(r"Signer #\d+ certificate SHA-256 digest: ([0-9a-fA-F]+)", s)
assert digests == [hashlib.sha256(cert.read_bytes()).hexdigest()], "APK signer differs from separate preview signer"
assert "340ad30aeded5f27e2b780a9c542f18499d603b7842bf02ea3244697639a1f2a" not in digests, "unexpected original signing identity"
assert re.search(r"Verified using v[23] scheme.*:\s*true", s), "modern APK signature not verified"
with ZipFile(apk) as z:
    names = set(z.namelist())
    assert not any("for-game.mp3" in n.lower() or "keystore" in n.lower() for n in names), "unconverted source or key in APK"
    def actual(resource):
        root = "assets/" + resource
        assert any(x in names for x in (root, root + ".import", root + ".remap", root.removesuffix(".gd") + ".gdc")), f"missing Code38 resource {resource}"
    actual("assets/audio/menu_theme.ogg")
    theme_imports = [n for n in names if n.startswith("assets/.godot/imported/menu_theme.ogg-") and n.endswith(".oggvorbisstr")]
    assert len(theme_imports) == 1 and z.getinfo(theme_imports[0]).file_size > 1000000, "authorized menu stream missing or empty"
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
print("CODE38_TEST_DELIVERY_OK: separate package, permissions, signer, authorized menu audio included, native scene and fleet assets")
