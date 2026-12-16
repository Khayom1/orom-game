import argparse,hashlib,json,re,subprocess,unicodedata
from pathlib import Path
BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
FILES = (
    "game/main.gd",
    "game/phone.gd",
    "game/phone_map.gd",
    "game/phone_store.gd",
    "game/interaction.gd",
    "game/touch_controls.gd",
    "game/lan_session.gd",
    "game/performance_meter.gd",
    "game/device_benchmark.gd",
    "game/world_save.gd",
    "game/vehicle_directory.gd",
    "game/product_world.gd",
    "game/shared_objects.gd",
    "game/climate.gd",
    "game/bird.gd",
    "game/npc.gd",
    "game/rural_life.gd",
)
LETTERS="ҒӢҚӮҲҶғӣқӯҳҷ"
GLOSSARY={"connection":("пайвастшавӣ","пайваст шуд","пайваст қатъ шуд","пайвасти lan"),"solo":("бозии танҳо","танҳо бозӣ"),"offline":("офлайн","берун аз шабака"),"settings":("танзимот","танзимҳо")}
TOKENS=re.compile(r'"""[\s\S]*?"""|"(?:\\[^\n]|[^"\\\n])*"|\'(?:\\[^\n]|[^\'\\\n])*\'|#[^\n]*')
def chars(s):return {c for c in s if 'CYRILLIC' in unicodedata.name(c,'')}
def extract(path,text):
    result=[]
    for m in TOKENS.finditer(text):
        token=m[0]
        if token.startswith('#') or not chars(token):continue
        if token.startswith('"""'):v=token[3:-3]
        elif token.startswith('"'):
            try:v=json.loads(token)
            except ValueError: v=token[1:-1]
        else:v=token[1:-1]
        line=text.count('\n',0,m.start())+1
        result.append({"path":path,"line":line,"text":v,"nfc":unicodedata.normalize('NFC',v)==v})
    return result
def terminology(rows):
    results={}
    for concept,terms in GLOSSARY.items():
        found={}
        for term in terms:
            pattern=re.compile(r'(?<!\w)'+re.escape(term)+r'(?!\w)')
            refs=[{"path":r["path"],"line":r["line"]} for r in rows if pattern.search(r["text"].casefold())]
            if refs:found[term]=refs
        results[concept]={"forms":found,"review":len(found)>1}
    return results
def report(repo,font):
    sources=[];rows=[]
    for path in FILES:
        b=subprocess.check_output(["git","-C",str(repo),"show",BASE+":"+path])
        hits=extract(path,b.decode("utf-8"));rows.extend(hits)
        sources.append({"path":path,"sha256":hashlib.sha256(b).hexdigest(),"candidate_count":len(hits)})
    observed=set().union(*(chars(r["text"]) for r in rows))
    missing=None; font_sha=None
    if font:
        from fontTools.ttLib import TTFont
        with TTFont(font) as f:supported={chr(x) for x in (f.getBestCmap() or {})}
        missing=sorted((observed|set(LETTERS))-supported);font_sha=hashlib.sha256(Path(font).read_bytes()).hexdigest()
    return {"baseline":BASE,"sources":sources,"candidates":rows,"terminology":terminology(rows),"observed_tajik_special":sorted(observed&set(LETTERS)),"missing_glyphs_in_selected_font":missing,"selected_font_sha256":font_sha,"coverage_limit":"Static quoted Cyrillic candidates in 17 pinned sources only; no escaped-only, English-only, dynamic label, runtime font or translation-completeness guarantee."}
if __name__=="__main__":
    p=argparse.ArgumentParser();p.add_argument("--repo",default=".");p.add_argument("--font");a=p.parse_args()
    r=report(a.repo,a.font);print(json.dumps(r,ensure_ascii=False,indent=2,sort_keys=True))
    raise SystemExit(bool(r["missing_glyphs_in_selected_font"] or any(not x["nfc"] for x in r["candidates"])))
