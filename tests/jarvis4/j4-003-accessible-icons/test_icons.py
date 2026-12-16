import hashlib
import importlib.util
from pathlib import Path
import re
import tempfile
import unittest
from xml.etree import ElementTree as ET
ROOT = Path(__file__).resolve().parents[3]
ASSETS = ROOT / "assets/jarvis4/j4-003-accessible-icons"
NS = "{http://www.w3.org/2000/svg}"
spec = importlib.util.spec_from_file_location("generate", ROOT / "tools/jarvis4/j4-003-accessible-icons/generate.py")
g = importlib.util.module_from_spec(spec)
spec.loader.exec_module(g)
def luminance(hex_color):
    rgb = [int(hex_color[i:i+2], 16)/255 for i in (1,3,5)]
    rgb = [x/12.92 if x <= .04045 else ((x+.055)/1.055)**2.4 for x in rgb]
    return sum(a*b for a,b in zip(rgb, (.2126,.7152,.0722)))
def check(raw):
    if re.search(r'<!|href\s*=|url\s*\(', raw, re.I): raise ValueError("external or active content")
    root = ET.fromstring(raw)
    if root.tag != NS+"svg" or root.attrib != {"viewBox":"0 0 24 24","role":"img"}: raise ValueError("root")
    if [x.tag for x in root] != [NS+"title", NS+"rect", NS+"path"]: raise ValueError("unexpected element")
    title, rect, path = root
    if not title.text or list(title) or title.attrib: raise ValueError("missing accessible name")
    if set(rect.attrib) != {"width","height","rx","fill"} or set(path.attrib) != {"d","fill","stroke","stroke-width","stroke-linecap","stroke-linejoin"} or list(rect) or list(path): raise ValueError("attributes")
    d = path.get("d")
    if not re.fullmatch(r'(?:[MLAVHZ]|[0-9. ]+)+',d) or not d.startswith("M"): raise ValueError("path syntax")
    arity = dict(M=2,L=2,A=7,V=1,H=1,Z=0)
    for cmd, payload in re.findall(r'([MLAVHZ])([^MLAVHZ]*)',d):
        params = [float(x) for x in payload.split()]
        if len(params) != arity[cmd] or not all(0 <= x <= 24 for x in params): raise ValueError("path bounds or arity")
        if cmd == "A" and (params[0] <= 0 or params[1] <= 0 or any(flag not in (0,1) for flag in params[3:5])): raise ValueError("arc")
    colors = sorted(map(luminance,(rect.get("fill"),path.get("stroke"))))
    if (colors[1]+.05)/(colors[0]+.05) < 7: raise ValueError("contrast")
class TestIcons(unittest.TestCase):
    def test_set_and_names(self):
        svgs = sorted(ASSETS.glob("*.svg"))
        self.assertEqual(len(svgs),24)
        for p in svgs:
            with self.subTest(p=p.name): check(p.read_text())
    def test_reproducible(self):
        with tempfile.TemporaryDirectory() as tmp:
            g.generate(Path(tmp))
            for p in Path(tmp).iterdir(): self.assertEqual(p.read_bytes(), (ASSETS/p.name).read_bytes())
    def test_negative(self):
        raw=(ASSETS/"home-light.svg").read_text()
        for malformed in (raw.replace("</svg>","<script/></svg>"),raw.replace("<rect","<rect href=\"https://invalid.example/x\""),raw.replace("#17212c","#ffffff"),raw.replace("M3 11","M30 11"),raw.replace("M3 11","M3"),raw.replace("Хона","")):
            with self.subTest(case=malformed): 
                with self.assertRaises(ValueError): check(malformed)
    def test_manifest(self):
        manifest = ROOT / "docs/evidence/jarvis4/j4-003-accessible-icons/SHA256SUMS"
        for line in manifest.read_text().splitlines():
            digest,p = line.split("  ",1)
            self.assertEqual(hashlib.sha256((ROOT/p).read_bytes()).hexdigest(),digest)
        expected = {str(x.relative_to(ROOT)) for x in ASSETS.iterdir()} | {"tools/jarvis4/j4-003-accessible-icons/generate.py","tests/jarvis4/j4-003-accessible-icons/test_icons.py","docs/evidence/jarvis4/j4-003-accessible-icons/README.md"}
        self.assertEqual({x.split("  ",1)[1] for x in manifest.read_text().splitlines()}, expected)
if __name__ == "__main__": unittest.main()
