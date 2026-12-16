#!/usr/bin/env python3
"""LR-103 independent readback and synthetic custody/source-only checks; no real media/engine."""
import argparse
from copy import deepcopy
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import re
import stat
import struct
import subprocess
import sys
import tempfile

MANIFEST="8a4649272984965119de27d6d7ca639d70b65b40def62379e9b75f8ad87aa6f4"
HEAD="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
PILLOW="676b2815362456b5b3216b4fd5bd89d362100dc6f4945154ff172e206a22c024"
ROOT_VIS="assets/visual/"
REQUIRED=tuple(ROOT_VIS+x for x in ["lighting.hdr","ground_diff.jpg","ground_normal.jpg","ground_rough.jpg","rock/rock.glb"])
ROCK=REQUIRED[-1];NORMAL=ROOT_VIS+"rock/rock_rock_07_nor_gl_1k.jpg"; NORMAL_NAME=NORMAL.rsplit("/",1)[-1]
AUTHOR_FILES={"README.md","glb_shape.py","new-cc0-baseline.NON_RUNNABLE.json","review_hydration.py",
              "source-receipt.json","source.lock.json","test_hydration.py"}
ARMS="assets/characters/player_arms.glb";BODY="assets/characters/player.glb"
ORIGINAL="reviewed_original_current_90_artifact"
NEW="new_cc0_baseline_for_90_compatibility_not_recovery"
def need(p,m):
    if not p:raise RuntimeError(m)
def ps(x):
    return json.dumps(x,ensure_ascii=False,sort_keys=True,indent=2,allow_nan=False).encode()+b"\n"
def sha(x):
    return hashlib.sha256(x).hexdigest()
def blob(x):
    return hashlib.sha1(f"blob {len(x)}\0".encode()+x).hexdigest()
def pin(data):
    return {"bytes":len(data),"sha256":sha(data)}
def regular(p):
    s=p.lstat()
    need(stat.S_ISREG(s.st_mode) and s.st_nlink==1 and p.resolve()==p,"unexpected author file alias")
    return p.read_bytes()
def authority(author, repo):
    raw=regular(author/"freeze-manifest.json");need(sha(raw)==MANIFEST,"wrong exact author freeze")
    f=json.loads(raw);need(set(f["files"])==AUTHOR_FILES and f["base"]==HEAD and f["tree"]==TREE,"wrong author file set or cut")
    keep={p:regular(author/p) for p in f["files"]}
    need(all(pin(data)==f["files"][p] for p,data in keep.items()),"one or more author files not frozen")
    def git(*args):
        return subprocess.run(["git","--no-optional-locks","--git-dir",str(repo),*args],check=True,capture_output=True,
                              env={**os.environ,"GIT_TERMINAL_PROMPT":"0","GIT_NO_LAZY_FETCH":"1"}).stdout
    need(git("rev-parse",HEAD+"^{tree}").decode().strip()==TREE,"inexact public Git tree")
    listing={}
    for row in git("ls-tree","-r","-z",HEAD).split(b"\x00"):
        if not row:continue
        fields,name=row.split(b"\t")
        _,kind,oid=fields.split();need(kind==b"blob","unexpected Git tree input")
        listing[name.decode()]=oid.decode()
    need(len(listing)==812 and not set(REQUIRED+(NORMAL,ARMS,BODY,ROOT_VIS+"asset_manifest.json"))&set(listing),
         "a supposedly generated output actually exists in public #90")
    r=json.loads(keep["source.lock.json"])["tracked_preimages"]
    need(len(r)==20,"wrong author count")
    ref={p:regular(author/"reference"/p) for p in r}
    for p,data in ref.items():
        q=r[p];need(listing[p]==q["git_blob"]==blob(data) and pin(data)=={k:q[k] for k in ("bytes","sha256")} and
                    data==git("cat-file","blob",listing[p]),"actual public Git preimage differs: "+p)
    return ref,keep,r,len(listing)
def source_witness(ref,keep):
    main=ref["game/main.gd"].decode()
    head=main[main.index("func _ready()"):].split("\nfunc ",1)[0]
    marks=re.search(r'(?m)^\tfor name in (\[.*?\]):\n\t\tif not ResourceLoader.exists\(VISUAL\+name\):\n\t\t\tpush_error\("Missing licensed world asset: "\+name\)\n\t\t\tget_tree\(\).quit\(2\)\n\t\t\treturn',head)
    need(marks and tuple(ROOT_VIS+x for x in json.loads(marks[1]))==REQUIRED and
         head.index('rock_scene = load(VISUAL+"rock/rock.glb")')>marks.end() and
         head.index("_create_environment()")>marks.end(),"wrong exact early startup refusal")
    base=main[:main.index("func _ready()")]
    need('const VISUAL := "res://assets/visual/"' in base,"unrelated root")
    refs=ref["game/character_visual.gd"].decode()
    load=refs.index('var arm_scene := load("res://assets/characters/player_arms.glb") as PackedScene')
    need(load<refs.index("if arm_scene != null:",load)<refs.index("\n\tready_for_animation = true",load) and
         "_first_person = enabled and arms != null" in refs,"optional arm is mandatory now")
    r=ref["tools/fetch_assets.py"].decode()
    for x in ("asset = 'lakeside_dawn'","entries['hdri']['2k']","OUT / 'lighting.hdr'","asset = 'forrest_ground_01'",
              "('Diffuse', 'diff', 'ground_diff')","('nor_gl', 'nor_gl', 'ground_normal')", "('Rough', 'rough', 'ground_rough')",
              "['jpg', 'png']", "im.convert('RGB').save", "quality=95, subsampling=0",
              "asset = 'rock_07'", "entries['gltf']['1k']", "model.get('buffers', []) + model.get('images', [])",
              "matches[0]","tools/optimize_rock.py", "'source_license': 'CC0 1.0'"):
        need(x in r,"stock selection/transformation witness differs")
    r2=ref["tools/optimize_rock.py"].decode()
    need(all(x in r2 for x in ("bpy.ops.import_scene.gltf", "triangles > 4200", "4200 / triangles", "export_format='GLB'", "export_apply=True")),
         "stock rock recipe not verified")
    plan=json.loads(keep["new-cc0-baseline.NON_RUNNABLE.json"]); tc=plan["toolchain"]
    need(plan["proposed_review_lineage"]==NEW and all(plan[k] is False for k in ("is_original_current_90_recovery",
         "network_media_or_tool_archive_fetched","generation_or_native_started","runtime_or_assembly_authorization",
         "retained_optional_arms_in_scope_of_this_plan")),"future plan rose above source")
    rows={k:v for a in plan["assets"] for k,v in a["outputs"].items()}
    need(set(rows)==set(REQUIRED) and all(x=={"bytes":None,"sha256":None} for x in rows.values()),"unverified real output pin")
    need(all(a["vendor_files_revision"] is None and all(x[q] is None for x in a["selected_inputs"]
             for q in ("exact_url","vendor_md5","size","input_sha256")) for a in plan["assets"]) and
         plan["assets"][-1]["exact_dependency_closure"] is None,"future acquisition unknowns disguised")
    need(tc["environment_manifest_sha256"] is None and tc["python"]["selected_hermetic_interpreter_and_library_closure_sha256"] is None
         and tc["pillow"]["official_wheel_sha256"]==PILLOW and tc["pillow"]["selected_jpeg_codec_and_dynamic_closure_sha256"] is None
         and tc["blender"]["official_archive_sha256"] is None and tc["blender"]["official_archive_bytes"]==368852356
         and tc["blender"]["selected_executable_python_gltf_addon_and_shared_library_closure_sha256"] is None,
         "toolchain claims do not match evidence boundaries")
    need(tc["stock_selection_recipe_sha256"]==sha(ref["tools/fetch_assets.py"]) and
         tc["stock_rock_transform_sha256"]==sha(ref["tools/optimize_rock.py"]),"future plan recipe drift")
    return {"main_loop_first_line":main[:main.index(marks.group(0))].count("\n")+1,
            "required_outputs":list(REQUIRED),"optional_rock_dependency":NORMAL,"arms_optional_nonblocking":True,
            "startup_guard_precedes_main_environment":True,"owner_plan_is_unexecutable":True}

def synth_jpeg(n,seed):
    frame=struct.pack(">BHH",8,n,n)+b"\x03\x01\x11\x00\x02\x11\x00\x03\x11\x00"
    scan=b"\x03\x01\x00\x02\x11\x03\x11\x00\x3f\x00"
    # Deliberate shape-only fixture with unique entropy-placeholder byte, never decoded.
    return b"\xff\xd8\xff\xc0"+struct.pack(">H",len(frame)+2)+frame+b"\xff\xda"+struct.pack(">H",len(scan)+2)+scan+bytes([seed])*24+b"\xff\xd9"
def synth_hdr():
    return b"#?RGBE\nFORMAT=32-bit_rle_rgbe\n\n-Y 1024 +X 2048\n"+b"synthetic-finite-shape-only-test-record"
def rock(uri=None, mode="normal", selected=True):
    data=struct.pack("<9f3H",0,0,0,2,0,0,0,2,0,0,1,2)
    data+=b"\0"*(-len(data)%4)
    d={"asset":{"version":"2.0","generator":"independent_synthetic_only"},"scene":0,
       "scenes":[{"nodes":[0] if selected else []}],"nodes":[{"mesh":0}],
       "meshes":[{"primitives":[{"attributes":{"POSITION":0},"indices":1}]}],
       "bufferViews":[{"buffer":0,"byteOffset":0,"byteLength":36},{"buffer":0,"byteOffset":36,"byteLength":6}],
       "accessors":[{"bufferView":0,"componentType":5126,"count":3,"type":"VEC3"},
                    {"bufferView":1,"componentType":5123,"count":3,"type":"SCALAR"}],
       "buffers":[{"byteLength":len(data)}]}
    if uri is not None: d["images"]=[{"uri":uri}]
    if mode=="extra_uri": d["asset"]["extras"]={"uri":NORMAL_NAME}
    if mode=="duplicate_image":d["images"]=[{"uri":NORMAL_NAME},{"uri":NORMAL_NAME}]
    if mode=="external_buffer":d["buffers"][0]["uri"]="from-another-file.bin"
    if mode=="range": d["bufferViews"][0]["byteLength"]=20
    if mode=="degenerate":
        data=struct.pack("<9f3H",0,0,0,0,0,0,0,0,0,0,1,2)+b"\0\0"
    j=json.dumps(d,separators=(",",":")).encode();j+=b" "*(-len(j)%4)
    return struct.pack("<4sII",b"glTF",2,28+len(j)+len(data))+struct.pack("<I4s",len(j),b"JSON")+j+struct.pack("<I4s",len(data),b"BIN\0")+data

def synthetic(h, rows, *, ext=False, selected=True, same_role=False):
    image=[synth_jpeg(2048,i) for i in (27,28,29)] if not same_role else [synth_jpeg(2048,29)]*3
    content={REQUIRED[0]:synth_hdr(), **dict(zip(REQUIRED[1:4],image)),ROCK:rock(NORMAL_NAME if ext else None,selected=selected)}
    if ext:content[NORMAL]=synth_jpeg(1024,40)
    orig={}; original=[]
    roles=[("lakeside_dawn","lakeside_dawn_2k.hdr"),("forrest_ground_01","forrest_ground_01_diff_2k.jpg"),
           ("forrest_ground_01","forrest_ground_01_nor_gl_2k.jpg"),("forrest_ground_01","forrest_ground_01_rough_2k.jpg"),
           ("rock_07","rock_07.gltf"),("rock_07","rock_07_nor_gl_1k.jpg")]
    for i,(path,b) in enumerate(content.items()):
        asset,name=roles[i]
        origin=b if i==0 else ("synthetic vendor-role only "+str(i)).encode()
        orig[path]=sha(origin)
        original.append({"asset":asset,"sha256":sha(origin),"md5":hashlib.md5(origin).hexdigest(),"bytes":len(origin),
                         "url":"https://dl.polyhaven.org/this-test-never-fetches/"+name})
    manifest={"source_license":"CC0 1.0","provider":"Poly Haven","files":original,"processed_files":{p:sha(b) for p,b in content.items()}}
    doc=ps(manifest)
    a={"schema":h.PKG,"scope":"main_visuals","source_commit":HEAD,"source_tree":TREE,
       "source_lock_sha256":h.LOCK_SHA,"local_only":True,"native_seat_approval":False,
       "owner_attestation_sha256":"1"*64,"toolchain_attestation_sha256":"2"*64,
       "recipe_sha256":{p:rows[p]["sha256"] for p in ["tools/fetch_assets.py","tools/optimize_rock.py","tools/tonemap.py"]},
       "license_evidence_sha256":{"docs/TERRAIN_QUALITY_01.md":rows["docs/TERRAIN_QUALITY_01.md"]["sha256"]},
       "origin":{"provider":"Poly Haven","license":"CC0 1.0","lineage":ORIGINAL},
       "outputs":{p:pin(b) for p,b in content.items()},
       "extra":{"manifest_sha256":sha(doc),"generation_and_lineage_review_sha256":"3"*64,"path_to_source_sha256":orig}}
    return a,{**content,h.VIS_MANIFEST:doc}

def write_root(root,data):
    root.mkdir()
    for p,b in data.items():
        k=root/p;k.parent.mkdir(parents=True,exist_ok=True);k.write_bytes(b)
    return root

def review(author, repo):
    result={}; boundaries={}
    def pass_(name,yes=True):
        need(yes,name);result[name]="PASS"
    def deny(name,fn):
        try:fn()
        except (OSError,ValueError,TypeError,KeyError,IndexError):pass_(name)
        else:raise RuntimeError("unexpected positive control: "+name)
    r,keep,rows,n=authority(author,repo)
    witness=source_witness(r,keep)
    pass_("copied_replay_inputs_match_actual_public_blobs_and_complete_tree")
    pass_("actual_main_diagnostic_precedes_world_and_arm_is_optional")
    pass_("future_cc0_plan_is_distinct_and_has_zero_fake_real_outputs")
    sys.dont_write_bytecode=True
    sys.path.insert(0,str(author))
    import review_hydration as h
    import glb_shape as g
    pass_("verify_author_public_source_receipt_exact",h.canonical(h.audit(author/"reference"))==keep["source-receipt.json"])
    pass_("author_source_receipt_zero_native_or_asset_approval",
          json.loads(keep["source-receipt.json"])["real_output_bytes_verified"] is False and
          json.loads(keep["source-receipt.json"])["native_ready"] is False)
    def checked(root,approval, sig=None, raw=None):
        receipt=ps(approval) if raw is None else raw
        return h.check_boot(author/"reference",root,receipt,sha(receipt) if sig is None else sig)
    with tempfile.TemporaryDirectory(prefix="orom-lr103-hydration-peer-synthetic-") as temp:
        base=Path(temp)
        approval,files=synthetic(h,rows)
        embedded=write_root(base/"valid-shape-only",files)
        observed=checked(embedded,approval)
        pass_("digest_pinned_separate_posix_inputs_yield_inert_rows_only",
              set(observed["output_rows_for_separate_owner_review"])==set(REQUIRED) and not any(observed[k] for k in
               ("asset_bytes_written","automatic_assembly_admission","automatic_launcher_admission","runtime_ready","engine_started")))
        need(observed["photo_lineage_claim_from_separately_trusted_review"]==ORIGINAL and
             observed["new_baseline_is_not_current_original"] is False,"original label reporting drift")
        different=deepcopy(approval); different["origin"]["lineage"]=NEW
        b=checked(embedded,different)
        pass_("new_provenance_label_never_native_or_original",b["new_baseline_is_not_current_original"] and not b["runtime_ready"])
        deny("changed_lineage_fails_original_exact_review_digest",lambda:checked(embedded,different,sig=sha(ps(approval))))
        boundaries["lineage_is_externally_asserted_not_inferred"]=(
          "The same synthetic manifest and bytes can be separately labeled reviewed-original or new with a different exact approval digest; "
          "the checker does not verify a producer head/run/archive or the two raw deterministic-run attestations.")
        deny("approval_zero_digest",lambda:checked(embedded,approval,sig="0"*64))
        deny("approval_nonmatching_digest",lambda:checked(embedded,approval,sig="a"*64))
        broken_raw=ps(approval).replace(b'"scope": "main_visuals"',b'"scope":"first","scope":"main_visuals"')
        deny("approval_duplicate_json_key",lambda:checked(embedded,approval,raw=broken_raw))
        for key,change in [
          ("native_flag",lambda a:a.update(native_seat_approval=True)),
          ("wrong_ref",lambda a:a.update(source_commit="1cefb799ad4b6519b02ead0aded31d546c5cdf31")),
          ("wrong_license",lambda a:a["origin"].update(license="unknown")),
          ("wrong_recipe",lambda a:a["recipe_sha256"].update({"tools/fetch_assets.py":"9"*64})),
          ("wrong_compared_role",lambda a:a["extra"]["path_to_source_sha256"].update({REQUIRED[1]:a["extra"]["path_to_source_sha256"][REQUIRED[2]]})),
          ("added_nonapproved_body",lambda a:a["outputs"].update({BODY:pin(b"remote stand-in disallowed")})),
          ("added_output_case_alias",lambda a:a["outputs"].update({REQUIRED[0].upper():pin(b"forbidden alias")})),
          ("boolean_size",lambda a:a["outputs"][ROCK].update(bytes=True)),
          ("missing_manifest_bind",lambda a:a["extra"].update(manifest_sha256="0"*64)),
          ("unselected_lineage",lambda a:a["origin"].update(lineage="other")),
        ]:
            a=deepcopy(approval);change(a);deny(key,lambda a=a:checked(embedded,a))
        for name in REQUIRED:
            leaf=embedded/name; old=leaf.read_bytes()
            leaf.unlink()
            deny("missing_physical_exact_slot:"+name,lambda:checked(embedded,approval))
            leaf.write_bytes(old)
            changed=old[:4]+bytes([old[4]^1])+old[5:];leaf.write_bytes(changed)
            deny("equal_length_byte_drift:"+name,lambda:checked(embedded,approval))
            leaf.write_bytes(old)
        check_a,check_f=synthetic(h,rows,ext=True)
        external=write_root(base/"glb-declared-jpeg",check_f)
        rr=checked(external,check_a)
        pass_("known_local_rock_jpeg_only_when_actual_glb_names_it",
              rr["known_rock_dependency_paths"]==[NORMAL] and set(rr["output_rows_for_separate_owner_review"])==set(REQUIRED)|{NORMAL})
        a=deepcopy(check_a);a["outputs"].pop(NORMAL)
        deny("actual_glb_jpeg_needs_ledger_entry",lambda:checked(external,a))
        one=external/NORMAL;raw_data=one.read_bytes();one.unlink()
        deny("actual_glb_jpeg_needs_physical_bytes",lambda:checked(external,check_a))
        one.write_bytes(raw_data)
        extra=deepcopy(approval);extra["outputs"][NORMAL]=check_a["outputs"][NORMAL]
        deny("embedded_glb_refuses_unrequested_extra_even_with_hash",lambda:checked(embedded,extra))
        for name, cl in [("nested URI",rock("textures/"+NORMAL_NAME)),("wrong case URI",rock(NORMAL_NAME.upper())),
                         ("data URI",rock("data:image/jpeg;base64,AA==")),("URI outside images",rock(mode="extra_uri")),
                         ("duplicate known image",rock(mode="duplicate_image")),("external buffer",rock(mode="external_buffer")),
                         ("invalid geometry accessor span",rock(mode="range"))]:
            deny(name,lambda cl=cl:g.rock_dependencies(cl))
        pass_("declared_but_unreachable_mesh_is_not_a_native_assertion_witness",
              g.rock_dependencies(rock(selected=False))==set())
        pass_("degenerate_triangle_is_not_a_drawable_rock_assertion_witness",
              g.rock_dependencies(rock(mode="degenerate"))==set())
        no_scene=synthetic(h,rows,selected=False);unused=write_root(base/"unreachable-mesh-shape-probe",no_scene[1])
        rr=checked(unused,no_scene[0])
        pass_("unreachable_mesh_remains_inert_but_rows_are_exported",
              ROCK in rr["output_rows_for_separate_owner_review"] and not rr["runtime_ready"])
        boundaries["rock_geometry_probe_does_not_verify_selected_scene_or_nonzero_triangle_area"]=(
           "Exact URI closure and typed/accessor bounds are checked, but meshes in nodes unreachable from the selected scene and all-degenerate "
           "triangles still produce inert review rows. Never promote these rows as scene compatibility.")
        identical=synthetic(h,rows,same_role=True);ident=write_root(base/"three-identical-image-shapes",identical[1])
        rr=checked(ident,identical[0])
        pass_("matching_header_is_not_material_role_pixel_identity",
              len({rr["output_rows_for_separate_owner_review"][p]["sha256"] for p in REQUIRED[1:4]})==1 and not rr["runtime_ready"])
        boundaries["header_sanity_is_not_decoding_or_material_channel_verification"]=(
           "Three identically hashed synthetic JPEG header shapes in different approved slots pass output matching, even with distinct upstream role rows. "
           "A later explicit full output review must verify each decoded channel, not only width and recipe.")
        file_name=embedded/REQUIRED[0]; signed=file_name.read_bytes()
        separate=base/"known-synthetic.dat";separate.write_bytes(signed)
        file_name.unlink();file_name.symlink_to(separate)
        deny("final_output_symlink_refused_before_read",lambda:checked(embedded,approval))
        file_name.unlink();os.link(separate,file_name)
        deny("shared_hardlink_refused",lambda:checked(embedded,approval))
        file_name.unlink();os.mkfifo(file_name)
        deny("fifo_refused_nonblocking",lambda:checked(embedded,approval))
        file_name.unlink();file_name.write_bytes(signed)
        alias=base/"synthetic-dir-symlink";alias.symlink_to(embedded,target_is_directory=True)
        deny("physical_root_symlink_refused",lambda:checked(alias,approval))
        target=embedded/ROOT_VIS/"rock";actual=target.with_name("rock-retained-test-copy")
        target.rename(actual);target.symlink_to(actual,target_is_directory=True)
        deny("symlink_in_local_asset_ancestor_refused",lambda:checked(embedded,approval))
        target.unlink();actual.rename(target)
        unsupported=base/"nonexistent-path"/".."/embedded.name
        pass_("lexically_normalized_root_is_not_a_distinct_real_input_proof",h.read_local(unsupported,REQUIRED[0])==signed)
        boundaries["path_reader_anchors_regular_unique_inodes_but_requires_caller_custody"]=(
          "Descriptor-anchored no-follow and exact file digest protect reads from alias substitution, but root_path normalizes caller-provided dot-dot, "
          "and does not independently verify owner, a shared mount, or that the caller used a dedicated authorized root rather than a prior checkout.")
        pass_("no_assets_written_outside_temporary_synthetic_scope",checked(embedded,approval)["asset_bytes_written"] is False)
    return {"schema":"orom.lr103.native-hydration-independent-source-only/1","frozen_author_manifest_sha256":MANIFEST,
            "exact_public_head":HEAD,"public_tree":TREE,"public_paths_read":n,"verified_author_payload_files":len(keep),
            "actual_public_reference_blobs":len(r),"public_reference_bytes":sum(len(b) for b in r.values()),
            "source_witness":witness,"controls":len(result),"results":result,"explicit_limits":boundaries,
            "disposition":"ACCEPT_EXACT_SOURCE_FACTS_AND_INERT_PORTABLE_REVIEW_ONLY_HOLD_ALL_REAL_HYDRATION",
            "official_metadata":{"poly_haven_asset_license":"https://polyhaven.com/license","poly_haven_api_terms":"https://github.com/Poly-Haven/Public-API/blob/master/ToS.md",
             "pillow_project_file":"https://pypi.org/project/pillow/11.3.0/#files","official_pillow_cp312_x64_sha256":PILLOW,
             "pillow_publishing_source_commit":"89f1f4626a2aaf5f3d5ca6437f41def2998fbe09",
             "blender_official_index":"https://download.blender.org/release/Blender4.3/","blender_archive_index_bytes":368852356,
             "blender_official_archive_sha256":None,"vendor_per_file_metadata_received":False},
            "real_generated_outputs_admitted":0,"original_current_90_producer_verified":False,
            "new_compatibility_baseline_built":False,"arm_or_body_pair_opened":False,"media_downloaded":False,
            "tool_binary_downloaded":False,"engine_started":False,"stock_or_author_files_changed":False}

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--author",type=Path,required=True);p.add_argument("--public-git",type=Path,required=True);a=p.parse_args()
    sys.stdout.buffer.write(ps(review(a.author.resolve(),a.public_git.resolve())))
if __name__=="__main__":main()
