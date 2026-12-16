import argparse
from collections import Counter
import hashlib
import json
import re
import subprocess
import unicodedata
from pathlib import Path

BASE = "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
SOURCE = ("game/settings_panel.gd", "game/phone_ui.gd")
TAJIK = "ҒӢҚӮҲҶғӣқӯҳҷ"
TOKEN = re.compile(r'#[^\n]*|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\'')
SIMPLE_KEY = re.compile(r'_(?:choice|toggle|slider)\(\s*&"([a-z_][a-z0-9_]*)"\s*,\s*("(?:\\.|[^"\\])*")')
PLACEHOLDER = re.compile(r'%%|\{\{|\}\}|\{([A-Za-z_]\w*|\d+)\}|%(?:\d+\$)?[-+ #0]*(?:\d+)?(?:\.\d+)?[sdif]')
def glyph_gaps(chars, supported):
    return sorted(set(chars) - set(supported))
def placeholders(s):
    tokens = [m.group() for m in PLACEHOLDER.finditer(s) if m.group() not in {"%%","{{","}}"}]
    return (Counter(x for x in tokens if x.startswith("{") or "$" in x),
            [x[-1] for x in tokens if x.startswith("%") and "$" not in x])
def ordered_pairs(pairs):
    out = {}
    for key, value in pairs:
        if key in out: raise ValueError("duplicate key: "+key)
        out[key] = value
    return out
def load_table(path):
    obj = json.loads(Path(path).read_text(encoding="utf-8"), object_pairs_hook=ordered_pairs)
    if not isinstance(obj, dict) or not all(k.strip() and isinstance(v,str) for k,v in obj.items()):
        raise ValueError("expected nonempty keys and string values")
    return obj
def validate_tables(reference, locale):
    return {"missing":sorted(reference.keys()-locale.keys()),
            "unexpected":sorted(locale.keys()-reference.keys()),
            "placeholder_mismatches":[k for k in sorted(reference.keys() & locale.keys()) if placeholders(reference[k])!=placeholders(locale[k])]}
def cyrillic(s):
    return any("CYRILLIC" in unicodedata.name(c,"") for c in s)
def width(s):
    return max((sum(0 if unicodedata.combining(c) else 2 if unicodedata.east_asian_width(c) in {"W","F"} else 1 for c in line)
                for line in s.splitlines()),default=0)
def issues(s, limit=42):
    findings=[]
    if not s.strip() or "\ufffd" in s or any(unicodedata.category(c) in {"Cc","Cf","Cs"} and c not in "\n\t" for c in s):
        findings.append("empty_or_malformed")
    if unicodedata.normalize("NFC",s)!=s: findings.append("non_nfc")
    if width(s)>limit: findings.append("truncation_risk_heuristic")
    return findings
def scan(path, raw):
    if raw.startswith(b"\xef\xbb\xbf"): raise ValueError(f"{path}: UTF-8 BOM")
    src=raw.decode("utf-8",errors="strict")
    rows=[]
    for m in TOKEN.finditer(src):
        token=m.group()
        if token.startswith("#") or not cyrillic(token): continue
        line=src.count("\n",0,m.start())+1
        try:
            label=json.loads(token) if token[0]=='"' else token[1:-1]
        except ValueError as e: raise ValueError(f"{path}:{line}: unsupported string escape") from e
        rows.append(dict(path=path,line=line,text=label,issues=issues(label)))
    masked=TOKEN.sub(lambda m: " "*len(m.group()) if m.group().startswith("#") else m.group(),src)
    keys=Counter(m[1] for m in SIMPLE_KEY.finditer(masked))
    return rows, sorted(k for k,v in keys.items() if v>1)
def audit(repo, font=None):
    rows=[]; sources=[]
    for path in SOURCE:
        raw=subprocess.check_output(["git","-C",str(repo),"show",BASE+":"+path])
        matches, duplicates=scan(path,raw)
        sources.append(dict(path=path,sha256=hashlib.sha256(raw).hexdigest(),count=len(matches),duplicate_setting_keys=duplicates))
        rows.extend(matches)
    if not rows: raise ValueError("no source labels found")
    actual={c for row in rows for c in row["text"] if cyrillic(c)}
    glyphs={"observed_special":sorted(set(TAJIK)&actual),"not_observed_special":glyph_gaps(TAJIK,actual),"font_checked":False}
    if font:
        from fontTools.ttLib import TTFont
        with TTFont(font) as f:
            glyphs.update(font_checked=True,font_sha256=hashlib.sha256(Path(font).read_bytes()).hexdigest(),
                          missing_from_font=glyph_gaps(set(TAJIK)|actual,map(chr,f.getBestCmap() or {})))
    return dict(baseline=BASE,sources=sources,glyphs=glyphs,rows=rows,
                keyed_translation_coverage="unverified; direct GDScript literals, no parallel locale catalog in this scan")
def main():
    a=argparse.ArgumentParser(description="Audit two pinned OROM Tajik UI surfaces or compare JSON catalogs.")
    a.add_argument("--repo",default=".")
    a.add_argument("--font",help="Optional chosen TTF/OTF; requires fontTools. Not necessarily the game runtime font.")
    a.add_argument("--catalogs",nargs=2,metavar=("BASE","LOCALE"))
    o=a.parse_args()
    try:
        if o.catalogs:
            result=validate_tables(*map(load_table,o.catalogs))
            failure=any(result.values())
        else:
            result=audit(o.repo,o.font)
            failure=bool(result["glyphs"].get("missing_from_font") or any(s["duplicate_setting_keys"] for s in result["sources"]) or any(set(r["issues"])-{"truncation_risk_heuristic"} for r in result["rows"]))
        print(json.dumps(result,ensure_ascii=False,indent=2,sort_keys=True))
        return int(failure)
    except (ValueError, OSError, subprocess.CalledProcessError, ImportError) as e:
        a.exit(2,f"lint: {e}\n")
if __name__=="__main__": raise SystemExit(main())
