#!/usr/bin/env python3
"""LR-103 narrowly scoped local native-visual hydration review. Read-only."""
import argparse
from hashlib import sha1,sha256
import json
import os
from pathlib import Path
import re
import stat
import sys
from urllib.parse import urlsplit,unquote

from glb_shape import (Refused,decoded,integer,need,rock_dependencies,shape_hdr,shape_jpeg,shape_png,verify_player_pair)

HERE=Path(__file__).resolve().parent
BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
LOCK_SHA="6752ea14860d9c2d12cbb65b506c2f9dc843c1eba03246d98d1fd25bde4092f2"
ARMS="assets/characters/player_arms.glb"
PLAYER="assets/characters/player.glb"
HISTORICAL_COMPARISON_BASE="1cefb799ad4b6519b02ead0aded31d546c5cdf31"
OLD_ARCHIVE="0a13ed9a6eaf72315304651e35d706911adf40b76fd0b91312968ee3e71fef79"
OLD={"archive_sha256":OLD_ARCHIVE,"artifact_id":"16884718147","run_id":"49544759209",
     "documented_comparison_base":HISTORICAL_COMPARISON_BASE}
OLD_PINS={PLAYER:"9164a3a41b60a4abbf3f8777f07b953f721d250a26ff1de95cba00f5b4b8cb76",
          ARMS:"7027587b9eb0dbf989b21aab5ae101ce45455adafd2341ac07d62af33ff721b8"}
HARD=("assets/visual/lighting.hdr","assets/visual/ground_diff.jpg","assets/visual/ground_normal.jpg",
      "assets/visual/ground_rough.jpg","assets/visual/rock/rock.glb")
VIS_MANIFEST="assets/visual/asset_manifest.json"
ROCK=HARD[-1]
ROCK_NORMAL="assets/visual/rock/rock_rock_07_nor_gl_1k.jpg"
LICENSES={
 "rocketbox_arms":("assets/characters/LICENSE-MICROSOFT.md","assets/characters/LICENSE-CONVERSION.md",
                   "assets/characters/LICENSE-MESHOPTIMIZER.md","assets/characters/sources.json"),
 "main_visuals":("docs/TERRAIN_QUALITY_01.md",)}
RECIPES={
 "rocketbox_arms":("tools/fetch_character.py","tools/convert_character_run.py","tools/decode_character.mjs"),
 "main_visuals":("tools/fetch_assets.py","tools/optimize_rock.py","tools/tonemap.py")}
MAX_FILE=16*1024*1024
HEX64=re.compile(r"[0-9a-f]{64}\Z")
HEX40=re.compile(r"[0-9a-f]{40}\Z")
HEX32=re.compile(r"[0-9a-f]{32}\Z")
PATH=re.compile(r"[A-Za-z0-9_.-]+(?:/[A-Za-z0-9_.-]+){0,7}\Z")
PKG="orom.lr103.optional-native-hydration-review/1"

def sha(b): return sha256(b).hexdigest()
def blob(b): return sha1(f"blob {len(b)}\0".encode()+b).hexdigest()
def sha_ok(x): return type(x) is str and HEX64.fullmatch(x) is not None and x!="0"*64

def shape(d,keys,reason):
    need(type(d) is dict and set(d)==set(keys),reason)

def canonical(obj):
    return (json.dumps(obj,sort_keys=True,ensure_ascii=False,indent=2,allow_nan=False)+"\n").encode()

def split(path):
    need(type(path) is str and PATH.fullmatch(path) and all(k not in (".","..",".git",".godot") and not k.endswith(".")
         for k in path.split("/")),"unsafe or ambiguous relative name")
    return path.split("/")

def root_path(root):
    q=Path(os.path.abspath(root))
    need(q.is_dir() and not q.is_symlink() and q.resolve()==q,"local root must be an authorized real non-aliased directory")
    return q

def _read_fd(fd,cap,empty=False):
    prev=os.fstat(fd)
    need(stat.S_ISREG(prev.st_mode) and prev.st_nlink==1 and int(not empty)<=prev.st_size<=cap,
         "not unique regular bounded input")
    with os.fdopen(os.dup(fd),"rb") as f:
        data=f.read(cap+1)
    after=os.fstat(fd)
    need(len(data)==prev.st_size and (prev.st_dev,prev.st_ino,prev.st_size,prev.st_mtime_ns,prev.st_ctime_ns)==
         (after.st_dev,after.st_ino,after.st_size,after.st_mtime_ns,after.st_ctime_ns),
         "input changed while reading")
    return data

def read_local(root,path,cap=MAX_FILE,empty=False):
    q=root_path(root); pieces=split(path)
    directory_flags=os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW|os.O_CLOEXEC
    d=os.open(q.anchor,directory_flags)
    try:
        for part in (*q.parts[1:], *pieces[:-1]):
            n=os.open(part,directory_flags,dir_fd=d)
            os.close(d);d=n
        fd=os.open(pieces[-1],os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK|os.O_CLOEXEC,dir_fd=d)
        try:return _read_fd(fd,cap,empty)
        finally:os.close(fd)
    finally:os.close(d)

def lock():
    raw=read_local(HERE,"source.lock.json",30000)
    need(sha(raw)==LOCK_SHA,"wrong independently pinned source lock")
    d=decoded(raw)
    need((d["source_commit"],d["source_tree"])==(BASE,TREE),"wrong actual #90 source family")
    return d["tracked_preimages"]

def audit(source):
    pins=lock()
    texts={}
    for f,q in pins.items():
        b=read_local(source,f,cap=max(1,q["bytes"]),empty=q["bytes"]==0)
        need([len(b),sha(b),blob(b)]==[q["bytes"],q["sha256"],q["git_blob"]],"source preimage differs: "+f)
        texts[f]=b.decode("utf-8")
    def check(f,*items):
        t=texts[f]
        for w in items: need(w in t,"exact source witness missing: "+f+": "+w)
        return t
    m=check("game/main.gd",'const VISUAL := "res://assets/visual/"','get_tree().quit(2)',
            'rock_scene = load(VISUAL+"rock/rock.glb")','rock_scene.instantiate()')
    listed=re.search(r'(?ms)^\tfor name in (\[.*?\]):\n\t\tif not ResourceLoader.exists\(VISUAL\+name\):\n\t\t\tpush_error\("Missing licensed world asset: "\+name\)\n\t\t\tget_tree\(\)\.quit\(2\)\n\t\t\treturn',m)
    need(listed is not None and tuple("assets/visual/"+x for x in decoded(listed[1].encode()))==HARD,"different startup hard gate")
    c=check("game/character_visual.gd",'var scene := load(MODELS[model_index]) as PackedScene',
            'var arm_scene := load("res://assets/characters/player_arms.glb") as PackedScene',
            'if arm_scene != null:', 'ready_for_animation = true','_first_person = enabled and arms != null',
            'SHADOW_CASTING_SETTING_SHADOWS_ONLY if _first_person else GeometryInstance3D.SHADOW_CASTING_SETTING_ON',
            'arms_skeleton.set_bone_pose(bone, skeleton.get_bone_pose(_arm_pose_map[bone]))')
    a=c.index('var arm_scene := load(')
    need(a<c.index('if arm_scene != null:',a)<c.index("\n\tready_for_animation = true",a),"arm no longer optional at source")
    check("tools/fetch_character.py","def arms_only(doc", "doc.pop('animations', None)",
          "faces = faces[np.all(arm_weight[faces] >= 0.6, axis=1)]", "save_glb(OUT / 'player_arms.glb'",
          "image['uri'] = 'textures/' + file_name")
    check("tests/test_character_assets.py","test_first_person_hands_use_the_same_skin_without_duplicate_motion",
          "self.assertNotIn('animations', hands)", "self.assertLess(triangles, 3000)")
    check("docs/HAND_QUALITY_16_FOLLOWUP.md",HISTORICAL_COMPARISON_BASE,OLD_ARCHIVE,OLD["artifact_id"],OLD["run_id"],*OLD_PINS.values())
    for f in LICENSES["rocketbox_arms"][:-1]:
        check(f,"MIT License","Permission is hereby granted")
    s=decoded(texts["assets/characters/sources.json"].encode())
    need(s["license"]=="MIT" and s["upstream"]["repository"]=="microsoft/Microsoft-Rocketbox" and
         s["upstream"]["commit"]=="0943055db6ec570bcef9f2c8b41c9e5467c808f9" and
         s["conversion"]["repository"]=="ch-bas/rocketbox-threejs" and
         s["conversion"]["commit"]=="2ab4d4908ca0ec177dc9ff1c1b867de57c997c6f","wrong exact original/converted licensing")
    player=[x for x in s["models"] if x["name"]=="player"]
    need(len(player)==1 and player[0]["id"]=="Male_Adult_09" and player[0]["triangles"]==7426,"wrong authored player donor")
    records=[player[0],next(x for x in s["animations"] if x["skeleton"]=="male"),*s["build_inputs"].values()]
    check("tools/fetch_assets.py","'source_license': 'CC0 1.0'", "'provider': 'Poly Haven'", "'processed_files':",
          "asset = 'lakeside_dawn'", "asset = 'forrest_ground_01'", "asset = 'rock_07'")
    check("tools/optimize_rock.py","bpy.ops.export_scene.gltf(","export_format='GLB'")
    check(".github/workflows/android.yml","python tools/fetch_assets.py","python tools/fetch_character.py")
    check("docs/TERRAIN_QUALITY_01.md","Poly Haven CC0")
    return {"schema":PKG,"status":"SOURCE_FACTS_ONLY_NO_HYDRATION_ADMITTED","source_commit":BASE,"source_tree":TREE,
            "audited_stock_files":len(pins),"audited_stock_bytes":sum(x["bytes"] for x in pins.values()),
            "startup_main_missing_code_2":list(HARD),
            "optional_generated_arms":ARMS,"stock_if_arms_absent":"raw resource load may log; full body remains enabled, no rendered FP arms shell",
            "authored_player_requires":PLAYER,"other_dependency_scope":"Not a complete runtime/source/import inventory.",
            "arms_source_pin_theory_only":{"documented_historical_archive":OLD,"documented_historical_outputs":OLD_PINS,
               "historical_not_exact_current_acceptance":True,"original_mit_sources":{x["file"]:{"sha256":x["sha256"],"bytes":x["bytes"]} for x in records},
               "source_id":"Male_Adult_09","documented_arm_triangles":2195,"documented_body_triangles":7426},
            "real_output_bytes_verified":False,"native_ready":False,"engine_started":False,"artist_binary_exposed":False,
            "missing_arms_proves_grip_defect":False}

def exact_approval(raw,trusted,kind,pre):
    need(sha_ok(trusted) and sha(raw)==trusted,"separate independently supplied local owner review digest required")
    base=decoded(raw)
    shape(base,("schema","scope","source_commit","source_tree","source_lock_sha256","local_only",
                "native_seat_approval","owner_attestation_sha256","recipe_sha256","license_evidence_sha256",
                "toolchain_attestation_sha256","origin","outputs","extra"),"wrong exact local approval form")
    need(base["schema"]==PKG and base["scope"]==kind and base["source_commit"]==BASE and base["source_tree"]==TREE and
         base["source_lock_sha256"]==LOCK_SHA and base["local_only"] is True and
         base["native_seat_approval"] is False and sha_ok(base["owner_attestation_sha256"]) and
         sha_ok(base["toolchain_attestation_sha256"]),"wrong checkout, approval scope, or review/source-only authority")
    need(base["recipe_sha256"]=={p:pre[p]["sha256"] for p in RECIPES[kind]} and
         base["license_evidence_sha256"]=={p:pre[p]["sha256"] for p in LICENSES[kind]},"recipe/license preimage differs")
    need(type(base["outputs"]) is dict and 1<=len(base["outputs"])<=32,"unbounded output list")
    for path,pin in base["outputs"].items():
        split(path);shape(pin,("sha256","bytes"),"invalid byte pin entry")
        need(sha_ok(pin["sha256"]) and integer(pin["bytes"],1,MAX_FILE),"missing exact output byte/SHA")
        if kind=="rocketbox_arms":
            need(path in (ARMS,PLAYER) or re.fullmatch(r"assets/characters/textures/player_[A-Za-z0-9_]{1,96}\.png",path),
                 "arm review cannot admit another generated family")
        else:
            need(path in (*HARD,ROCK_NORMAL),"boot visual review cannot admit another generated family")
    return base

def output(media,k,pin):
    b=read_local(media,k,pin["bytes"])
    need(len(b)==pin["bytes"] and sha(b)==pin["sha256"],"wrong approved local bytes: "+k)
    return b

def hold_result(kind,source_plan):
    return {"schema":PKG,"scope":kind,"status":"EXACT_LOCAL_RECEIPT_REVIEW_REQUIRED_NO_STAGE_OR_RUN",
            "source_commit":BASE,"source_tree":TREE,"source_lock_sha256":LOCK_SHA,
            "external_owner_review_digest":source_plan,"asset_bytes_written":False,"automatic_assembly_admission":False,
            "automatic_launcher_admission":False,"runtime_ready":False,"engine_started":False,
            "native_import_or_scene_verified":False,"actual_pose_visual_or_grip_verified":False,
            "media_published":False}

def check_arms(source,media,raw,approved):
    facts=audit(source); p=exact_approval(raw,approved,"rocketbox_arms",lock())
    need(p["origin"]==OLD,"not the independently documented retained original pair")
    shape(p["extra"],("original_input_rows","current_source_preflight_attested","derivative_rebind_receipt_sha256","original_artifact_provenance_receipt_sha256"),
          "missing approved historical-to-current rebind")
    need(p["extra"]["original_input_rows"]==facts["arms_source_pin_theory_only"]["original_mit_sources"] and
         p["extra"]["current_source_preflight_attested"] is True and sha_ok(p["extra"]["derivative_rebind_receipt_sha256"]) and
         sha_ok(p["extra"]["original_artifact_provenance_receipt_sha256"]),
         "historical original is not a current exact recipe rebind")
    l=p["outputs"]
    need(all(name in l and l[name]["sha256"]==value for name,value in OLD_PINS.items()),"stand-in body or arms rejected")
    d=verify_player_pair(output(media,PLAYER,l[PLAYER]),output(media,ARMS,l[ARMS]),historical=True)
    refs=d.pop("matching_texture_refs")
    need(set(l)==set(refs)|{ARMS,PLAYER},"missing or excess external player PNG preimages")
    dims={path:shape_png(output(media,path,l[path])) for path in refs}
    r=hold_result("rocketbox_arms",approved)
    r.update(original_historical_pins=OLD_PINS, pair_structure=d,
             verified_shared_texture_count=len(dims),
             sole_optional_candidate_row={ARMS:{**l[ARMS],"mode":"100644"}},
             supporting_existing_player_and_textures={k:l[k] for k in [PLAYER,*refs]},
             absent_disposition="retain stock full-body visual fallback; no injection or grip diagnosis")
    return r

ORIGIN_LINEAGES={
    "reviewed_original_current_90_artifact",
    "new_cc0_baseline_for_90_compatibility_not_recovery",
}
HOSTS={"api.polyhaven.com","dl.polyhaven.org","dl.polyhaven.com","cdn.polyhaven.com","polyhaven.com"}

def digest_record(row):
    shape(row,("asset","url","md5","sha256","bytes"),"unrecognized visual source record")
    need(row["asset"] in ("lakeside_dawn","forrest_ground_01","rock_07") and sha_ok(row["sha256"]) and
         type(row["md5"]) is str and HEX32.fullmatch(row["md5"]) and integer(row["bytes"],1,512*1024*1024),
         "invalid original captured visual source record")
    u=urlsplit(row["url"])
    need(u.scheme=="https" and u.hostname in HOSTS and u.username is None and u.password is None and
         u.port in (None,443) and not u.fragment and isinstance(u.path,str) and u.path.startswith("/") and
         "\\" not in u.path and ".." not in unquote(u.path).split("/"),"wrong expected first-party provenance URL (never fetched)")
    return unquote(u.path.rsplit("/",1)[-1]).casefold()

def check_boot(source,media,raw,approved):
    audit(source); p=exact_approval(raw,approved,"main_visuals",lock())
    shape(p["origin"],("provider","license","lineage"),"wrong exact photographic origin format")
    lineage=p["origin"]["lineage"]
    need((p["origin"]["provider"],p["origin"]["license"])==("Poly Haven","CC0 1.0") and
         type(lineage) is str and lineage in ORIGIN_LINEAGES,"wrong or ambiguous original/new photographic provenance")
    shape(p["extra"],("manifest_sha256","generation_and_lineage_review_sha256","path_to_source_sha256"),"wrong photographic review")
    need(sha_ok(p["extra"]["manifest_sha256"]) and sha_ok(p["extra"]["generation_and_lineage_review_sha256"]),
         "generated output/hash/lineage bind absent")
    data=read_local(media,VIS_MANIFEST,256000)
    need(sha(data)==p["extra"]["manifest_sha256"],"actual generated manifest differs")
    manifest=decoded(data)
    shape(manifest,("source_license","provider","files","processed_files"),"wrong exact prepared manifest format")
    need((manifest["source_license"],manifest["provider"])==("CC0 1.0","Poly Haven") and
         type(manifest["files"]) is list and 1<=len(manifest["files"])<=100 and
         type(manifest["processed_files"]) is dict and 1<=len(manifest["processed_files"])<=50,
         "manifest declares wrong photography license/provider or unbounded fields")
    origins={}
    for row in manifest["files"]:
        name=digest_record(row)
        need(row["sha256"] not in origins or origins[row["sha256"]]==(row["asset"],name,row["bytes"]),
             "conflicting original source record")
        origins[row["sha256"]]=(row["asset"],name,row["bytes"])
    pins=p["outputs"]
    need(set(HARD)<=set(pins),"one or more stock Main hard-gate visual files missing")
    fetched=output(media,ROCK,pins[ROCK])
    extra=rock_dependencies(fetched)
    need(set(pins)==set(HARD)|extra,"exact rock external-image closure mismatch")
    roles={HARD[0]:("lakeside_dawn",r"lakeside_dawn_2k[.]hdr"),
           HARD[1]:("forrest_ground_01",r"forrest_ground_01_diff_2k[.](?:jpg|png)"),
           HARD[2]:("forrest_ground_01",r"forrest_ground_01_nor_gl_2k[.](?:jpg|png)"),
           HARD[3]:("forrest_ground_01",r"forrest_ground_01_rough_2k[.](?:jpg|png)"),
           ROCK:("rock_07",r"rock_07(?:_1k)?[.]gltf")}
    if extra: roles[ROCK_NORMAL]=("rock_07",r"rock_07_nor_gl_1k[.]jpg")
    mapping=p["extra"]["path_to_source_sha256"]
    need(type(mapping) is dict and set(mapping)==set(roles),"photography source role mapping incomplete")
    shapes={}
    for k,role in roles.items():
        digest=mapping[k]
        need(sha_ok(digest) and digest in origins,"unknown original photography record")
        which,name,size=origins[digest]
        need(which==role[0] and re.fullmatch(role[1],name),"original asset/role/format wrong for slot")
        need(manifest["processed_files"].get(k)==pins[k]["sha256"],"generated file not output from reviewed manifest: "+k)
        b=fetched if k==ROCK else output(media,k,pins[k])
        if k==HARD[0]:
            need(pins[k]=={"sha256":digest,"bytes":size},"lighting HDR must be exact original approved output")
            shapes[k]=shape_hdr(b)
            need(shapes[k]==[2048,1024],"wrong exact 2K lighting header")
        elif k!=ROCK:
            shapes[k]=shape_jpeg(b)
            need(shapes[k]==([1024,1024] if k==ROCK_NORMAL else [2048,2048]),"wrong exact reviewed texture header dimensions")
    r=hold_result("main_visuals",approved)
    r.update(hard_gate_slots=list(HARD),known_rock_dependency_paths=sorted(extra),
             observed_image_shape_headers=shapes,
             photo_lineage_claim_from_separately_trusted_review=lineage,
             new_baseline_is_not_current_original=(lineage=="new_cc0_baseline_for_90_compatibility_not_recovery"),
             output_rows_for_separate_owner_review={k:{**pins[k],"mode":"100644"} for k in sorted(pins)},
             outside_scope="remaining source/asset import inventory and native seat are still unverified")
    return r

def main():
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("mode",choices=("audit-source","review-original-arms","review-main-hard-gate"))
    cli.add_argument("--reference",type=Path,required=True)
    cli.add_argument("--media-root",type=Path)
    cli.add_argument("--approval",type=Path)
    cli.add_argument("--approved-sha256")
    args=cli.parse_args()
    if args.mode=="audit-source":
        need(args.media_root is None and args.approval is None and args.approved_sha256 is None,"audit-source never reads media")
        print(canonical(audit(args.reference)).decode(),end="")
        return
    need(args.media_root is not None and args.approval is not None and sha_ok(args.approved_sha256),
         "no authorized local output and exact review ledger")
    form=read_local(args.approval.parent,args.approval.name,48000)
    f=check_arms if args.mode=="review-original-arms" else check_boot
    print(canonical(f(args.reference,args.media_root,form,args.approved_sha256)).decode(),end="")

if __name__=="__main__":
    try: main()
    except (Refused,OSError,ValueError,TypeError,KeyError,IndexError,AttributeError,OverflowError) as e:
        sys.exit("HOLD: "+str(e))

