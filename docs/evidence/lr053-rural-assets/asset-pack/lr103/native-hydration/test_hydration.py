#!/usr/bin/env python3
"""Read-only fixture data in memory; no artist assets, asset preparation, or Godot."""
from copy import deepcopy
import json
import os
from pathlib import Path
import struct
from subprocess import run
import sys
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch
import zlib

import glb_shape as g
import review_hydration as h

ROOT=Path(__file__).resolve().parent
REF=Path(os.environ.get("LR103_HYDRATION_REFERENCE",str(ROOT/"reference"))).resolve()

def packed(d,bin):
    data=bytes(bin)+b"\0"*((-len(bin))%4)
    head=deepcopy(d);head["buffers"]=[{"byteLength":len(data)}]
    raw=json.dumps(head,separators=(",",":")).encode()
    raw+=b" "*((-len(raw))%4)
    return struct.pack("<4sII",b"glTF",2,28+len(raw)+len(data))+struct.pack("<I4s",len(raw),b"JSON")+raw+struct.pack("<I4s",len(data),b"BIN\0")+data

def pair(*,arm_indices=(0,1,2),offset=0.0,morph=False,wrong_matrix=False,arm_uri="textures/player_Fix.png",
         keep_animation=False,key_weight=0.6):
    both={"asset":{"version":"2.0","generator":"in_memory_test_only"},"scene":0,"scenes":[{"nodes":[0]}],
          "nodes":[{"name":"Fake Player","mesh":0,"skin":0,"children":[1,2]},
                   {"name":"Bip01 R Hand"},{"name":"Bip01 Spine"}],
          "skins":[{"joints":[1,2]}],"images":[{"uri":"textures/player_Fix.png","mimeType":"image/png"}],
          "textures":[{"source":0}],"meshes":[{"name":"synthetic","primitives":[{"attributes":{},"material":0}]}],
          "materials":[{"name":"synthetic base material","pbrMetallicRoughness":{"baseColorTexture":{"index":0}}}]}
    base=deepcopy(both);arms=deepcopy(both)
    base["animations"]=[{"name":"NOT_A_REAL_AUTHORED_CLIP"}]
    arms["images"][0]["uri"]=arm_uri
    if keep_animation: arms["animations"]=deepcopy(base["animations"])
    def data(d,is_arm):
        b=bytearray();d["accessors"]=[];d["bufferViews"]=[]
        def add(rows,tag,typ):
            fk=g.FORMATS[typ]
            rows=[list(struct.unpack("<"+fk*len(v),struct.pack("<"+fk*len(v),*v))) for v in rows]
            start=(len(b)+3)&~3
            b.extend(b"\0"*(start-len(b)))
            payload=b"".join(struct.pack("<"+fk*len(v),*v) for v in rows)
            view=len(d["bufferViews"])
            d["bufferViews"].append({"byteOffset":start,"buffer":0,"byteLength":len(payload)})
            b.extend(payload)
            d["accessors"].append({"count":len(rows),"type":tag,"componentType":typ,"bufferView":view,
                "min":list(map(min,zip(*rows))),"max":list(map(max,zip(*rows)))})
            return len(d["accessors"])-1
        p=d["meshes"][0]["primitives"][0]
        p["attributes"]={
          "POSITION":add([[offset if is_arm else 0,0,0],[1,0,0],[0,1,0],[0,0,1],[1,0,1],[0,1,1]],"VEC3",5126),
          "JOINTS_0":add([[0,1,0,0]]*6,"VEC4",5121),
          "WEIGHTS_0":add([[key_weight,1-key_weight,0,0]]*3+[[0,1,0,0]]*3,"VEC4",5126),
          "NORMAL":add([[0,0,1]]*6,"VEC3",5126)}
        p["targets"]=[{"POSITION":add([[0,0,.1 if is_arm and morph else 0]]*6,"VEC3",5126)}]
        p["indices"]=add([[i] for i in (arm_indices if is_arm else (0,1,2,3,4,5))],"SCALAR",5125 if is_arm else 5123)
        identity=[float(i in (0,5,10,15)) for i in range(16)]
        inverse=list(identity)
        if is_arm and wrong_matrix:inverse[12]=.1
        d["skins"][0]["inverseBindMatrices"]=add([identity,inverse],"MAT4",5126)
        return packed(d,b)
    return data(base,False),data(arms,True)

def jpeg(size=2048):
    sof=struct.pack(">BHH",8,size,size)+b"\x03\x01\x11\x00\x02\x11\x01\x03\x11\x01"
    sos=b"\x03\x01\x00\x02\x11\x03\x11\x00\x3f\x00"
    return b"\xff\xd8\xff\xc0"+struct.pack(">H",len(sof)+2)+sof+b"\xff\xda"+struct.pack(">H",len(sos)+2)+sos+b"\x20"*20+b"\xff\xd9"

def hdr(): return b"#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y 1024 +X 2048\n"+b"test_data_never_decoded"

def rock(external=None,*,nonfinite=False,out_of_range=False):
    imgs=[{"uri":external,"mimeType":"image/jpeg"}] if external else []
    bos=struct.pack("<9f",0,0,0,1,0,0,0,1,float("nan") if nonfinite else 0)+struct.pack("<3H",0,1,37 if out_of_range else 2)
    return packed({"asset":{"version":"2.0","generator":"in_memory_test_only"},
                   "meshes":[{"primitives":[{"attributes":{"POSITION":0},"indices":1}]}],
                   "nodes":[{"mesh":0}],"scenes":[{"nodes":[0]}],"scene":0,
                   "images":imgs,"bufferViews":[{"buffer":0,"byteLength":36},{"buffer":0,"byteOffset":36,"byteLength":6}],
                   "accessors":[{"type":"VEC3","componentType":5126,"count":3,"bufferView":0},
                                {"type":"SCALAR","componentType":5123,"count":3,"bufferView":1}]},bos)

def png():
    def chunk(k,v):return struct.pack(">I4s",len(v),k)+v+struct.pack(">I",zlib.crc32(k+v)&0xffffffff)
    return b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",1,1,8,2,0,0,0))+chunk(b"IDAT",zlib.compress(b"\0\0\0\0"))+chunk(b"IEND",b"")

def boot_trial(external=False):
    lead={h.HARD[0]:hdr(),h.HARD[1]:jpeg(),h.HARD[2]:jpeg(),h.HARD[3]:jpeg(),h.ROCK:rock(g.ROCK_TEXTURE if external else None)}
    if external: lead[h.ROCK_NORMAL]=jpeg(1024)
    raw_records=[]; map_={}
    labels=[("lakeside_dawn","lakeside_dawn_2k.hdr"),
            ("forrest_ground_01","forrest_ground_01_diff_2k.jpg"),
            ("forrest_ground_01","forrest_ground_01_nor_gl_2k.jpg"),
            ("forrest_ground_01","forrest_ground_01_rough_2k.jpg"),
            ("rock_07","rock_07.gltf"),("rock_07","rock_07_nor_gl_1k.jpg")]
    for i,(path,data) in enumerate(lead.items()):
        label,name=labels[i]
        src=data if i==0 else ("synthetic original test marker"+str(i)).encode()
        digest=h.sha(src)
        map_[path]=digest
        raw_records.append({"asset":label,"url":"https://dl.polyhaven.org/never_request/"+name,
             "sha256":digest,"md5":"7"*32,"bytes":len(src)})
    manifests={"source_license":"CC0 1.0","provider":"Poly Haven","files":raw_records,
               "processed_files":{p:h.sha(b) for p,b in lead.items()}}
    data=h.canonical(manifests)
    files=lead|{h.VIS_MANIFEST:data}
    pins=h.lock()
    approval={"schema":h.PKG,"scope":"main_visuals","source_commit":h.BASE,"source_tree":h.TREE,
              "source_lock_sha256":h.LOCK_SHA,"local_only":True,"native_seat_approval":False,
              "owner_attestation_sha256":"1"*64,"toolchain_attestation_sha256":"2"*64,
              "recipe_sha256":{k:pins[k]["sha256"] for k in h.RECIPES["main_visuals"]},
              "license_evidence_sha256":{k:pins[k]["sha256"] for k in h.LICENSES["main_visuals"]},
              "origin":{"provider":"Poly Haven","license":"CC0 1.0","lineage":"reviewed_original_current_90_artifact"},
              "outputs":{p:{"bytes":len(b),"sha256":h.sha(b)} for p,b in lead.items()},
              "extra":{"manifest_sha256":h.sha(data),"generation_and_lineage_review_sha256":"3"*64,"path_to_source_sha256":map_}}
    return approval,files

class Checks(unittest.TestCase):
    def test_exact_boot_source_distinction(self):
        stock=h.audit(REF)
        self.assertEqual(stock["audited_stock_files"],20)
        self.assertEqual(stock["startup_main_missing_code_2"],list(h.HARD))
        self.assertEqual(stock["optional_generated_arms"],h.ARMS)
        self.assertFalse(stock["native_ready"])
        self.assertFalse(stock["missing_arms_proves_grip_defect"])
        self.assertTrue(stock["arms_source_pin_theory_only"]["historical_not_exact_current_acceptance"])
        path=str(ROOT/"review_hydration.py")
        for flags in ("-B","-OB"):
            q=run([sys.executable,flags,path,"audit-source","--reference",str(REF)],capture_output=True,check=True)
            self.assertEqual(q.stdout,(ROOT/"source-receipt.json").read_bytes())
        refused=run([sys.executable,"-B",path,"review-original-arms","--reference",str(REF)],capture_output=True)
        self.assertEqual(refused.returncode,1)
        self.assertIn(b"HOLD",refused.stderr)
    def test_arms_portable_submesh_and_lock(self):
        a,b=pair()
        r=g.verify_player_pair(a,b)
        self.assertEqual((r["body_triangles"],r["arm_triangles"],r["arms_animations"]),(2,1,0))
        self.assertEqual(r["matching_texture_refs"],["assets/characters/textures/player_Fix.png"])
        self.assertTrue(r["unchanged_retained_attribute_bytes"])
        with self.assertRaises(g.Refused):g.verify_player_pair(a,b,historical=True)
        variants=[
            {"arm_indices":(0,2,1)},{"arm_indices":(0,1,2,3,4,5)},{"arm_indices":(1,2,3)},
            {"wrong_matrix":True},{"morph":True},{"offset":.0001},{"keep_animation":True},
            {"arm_uri":"../artist/arm.png"},{"arm_uri":"textures/player_other.png"},
            {"arm_uri":"https://example.invalid/arm.png"},{"key_weight":.59},
        ]
        for v in variants:
            with self.subTest(v=v):
                a,b=pair(**v)
                with self.assertRaises(g.Refused):g.verify_player_pair(a,b)
        a,b=pair()
        for bad in (b[:-1],b"xx"+b[2:],b[:20]+b"bad"+b[23:]):
            with self.assertRaises((g.Refused,ValueError)):g.verify_player_pair(a,bad)
    def test_portable_hdri_images_and_rock_dependency_closure(self):
        self.assertEqual(g.shape_hdr(hdr()),[2048,1024])
        self.assertEqual(g.shape_jpeg(jpeg()),[2048,2048])
        self.assertEqual(g.shape_png(png()),[1,1])
        self.assertEqual(g.rock_dependencies(rock()),set())
        self.assertEqual(g.rock_dependencies(rock(g.ROCK_TEXTURE)),{h.ROCK_NORMAL})
        for f,b in [(g.shape_hdr,hdr().replace(b"+X 2048",b"+X 512 ")),(g.shape_jpeg,jpeg()[:-2]),
                    (g.shape_png,png()[:-1]),(g.rock_dependencies,rock("../other.jpg")),
                    (g.rock_dependencies,rock("https://x.invalid/sample.jpg")),(g.rock_dependencies,rock("other.jpg")),
                    (g.rock_dependencies,rock(nonfinite=True)),(g.rock_dependencies,rock(out_of_range=True))]:
            with self.assertRaises(g.Refused):f(b)
    def test_review_hard_gate_only_with_exact_local_ledger(self):
        saved=h.read_local
        fake_root=Path("/bounded-in-memory-fixture-only")
        for ext in (False,True):
            a,files=boot_trial(ext)
            def fake_read(root,k,cap=h.MAX_FILE,empty=False):
                if root==fake_root:
                    if k not in files:raise FileNotFoundError(k)
                    data=files[k]
                    if len(data)>cap:raise h.Refused("bounded fixture input")
                    return data
                return saved(root,k,cap,empty)
            with patch.object(h,"read_local",fake_read):
                r=h.check_boot(REF,fake_root,h.canonical(a),h.sha(h.canonical(a)))
                self.assertEqual(set(r["output_rows_for_separate_owner_review"]),set(h.HARD)|({h.ROCK_NORMAL} if ext else set()))
                self.assertFalse(r["automatic_launcher_admission"]);self.assertFalse(r["engine_started"])
                self.assertFalse(r["new_baseline_is_not_current_original"])
                alternate=deepcopy(a);alternate["origin"]["lineage"]="new_cc0_baseline_for_90_compatibility_not_recovery"
                alternate_bytes=h.canonical(alternate)
                self.assertTrue(h.check_boot(REF,fake_root,alternate_bytes,h.sha(alternate_bytes))["new_baseline_is_not_current_original"])
                with self.assertRaises(h.Refused):h.check_boot(REF,fake_root,alternate_bytes,h.sha(h.canonical(a)))
                for bad in ("wrong-approval","wrong-license","one-missing","extra-path","unknown-hash","old-commit","wrong-lineage",
                            "wrong-source-role","recipe-replaced","runtime-approved","visual-manifest-replaced"):
                    form=deepcopy(a);sig=None
                    if bad=="wrong-approval":sig="4"*64
                    elif bad=="wrong-license":form["origin"]["license"]="invented"
                    elif bad=="wrong-lineage":form["origin"]["lineage"]="recovered_or_new_both_allowed"
                    elif bad=="one-missing":form["outputs"].pop(h.HARD[0])
                    elif bad=="extra-path":form["outputs"][h.PLAYER]=form["outputs"][h.HARD[0]]
                    elif bad=="unknown-hash":form["outputs"][h.HARD[0]]["sha256"]="c"*64
                    elif bad=="old-commit":form["source_commit"]=h.HISTORICAL_COMPARISON_BASE
                    elif bad=="wrong-source-role":form["extra"]["path_to_source_sha256"][h.HARD[1]]=form["extra"]["path_to_source_sha256"][h.HARD[2]]
                    elif bad=="recipe-replaced":form["recipe_sha256"]["tools/fetch_assets.py"]="a"*64
                    elif bad=="runtime-approved":form["native_seat_approval"]=True
                    elif bad=="visual-manifest-replaced":form["extra"]["manifest_sha256"]="b"*64
                    payload=h.canonical(form)
                    with self.subTest(ext=ext,bad=bad):
                        with self.assertRaises(h.Refused):h.check_boot(REF,fake_root,payload,sig or h.sha(payload))
                files.pop(h.HARD[1])
                with self.assertRaises(FileNotFoundError):h.check_boot(REF,fake_root,h.canonical(a),h.sha(h.canonical(a)))
    def test_exact_arms_pin_will_not_accept_structural_standin(self):
        facts=h.audit(REF);pins=h.lock()
        approval={"schema":h.PKG,"scope":"rocketbox_arms","source_commit":h.BASE,"source_tree":h.TREE,
                  "source_lock_sha256":h.LOCK_SHA,"local_only":True,"native_seat_approval":False,
                  "owner_attestation_sha256":"1"*64,"toolchain_attestation_sha256":"2"*64,
                  "recipe_sha256":{k:pins[k]["sha256"] for k in h.RECIPES["rocketbox_arms"]},
                  "license_evidence_sha256":{k:pins[k]["sha256"] for k in h.LICENSES["rocketbox_arms"]},
                  "origin":h.OLD,"outputs":{k:{"sha256":v,"bytes":11111} for k,v in h.OLD_PINS.items()},
                  "extra":{"original_input_rows":facts["arms_source_pin_theory_only"]["original_mit_sources"],
                           "current_source_preflight_attested":True,"derivative_rebind_receipt_sha256":"3"*64,"original_artifact_provenance_receipt_sha256":"4"*64}}
        original=deepcopy(approval)
        a,b=pair();bind={h.PLAYER:a,h.ARMS:b}
        for p in bind:
            approval["outputs"][p]={"bytes":len(bind[p]),"sha256":h.sha(bind[p])}
        z=h.canonical(approval)
        with self.assertRaisesRegex(h.Refused,"stand-in"):h.check_arms(REF,Path("/no-media-read"),z,h.sha(z))
        original["extra"]["current_source_preflight_attested"]=False
        z=h.canonical(original)
        with self.assertRaisesRegex(h.Refused,"not a current exact"):h.check_arms(REF,Path("/no-media-read"),z,h.sha(z))
    def test_future_plan_is_unarmed_and_not_original(self):
        plan=g.decoded((ROOT/"new-cc0-baseline.NON_RUNNABLE.json").read_bytes())
        self.assertEqual(plan["compatible_source_base"],{"commit":h.BASE,"tree":h.TREE})
        self.assertIn(plan["proposed_review_lineage"],h.ORIGIN_LINEAGES)
        self.assertIn("not_recovery",plan["proposed_review_lineage"])
        self.assertEqual(set().union(*(a["outputs"] for a in plan["assets"])),set(h.HARD))
        for flag in ("is_original_current_90_recovery","network_media_or_tool_archive_fetched",
                     "generation_or_native_started","runtime_or_assembly_authorization","retained_optional_arms_in_scope_of_this_plan"):
            self.assertIs(plan[flag],False)
        for asset in plan["assets"]:
            self.assertIsNone(asset["vendor_files_revision"])
            for item in asset["selected_inputs"]:
                self.assertTrue(all(item[k] is None for k in ("exact_url","vendor_md5","size","input_sha256")))
            self.assertTrue(all(r=={"bytes":None,"sha256":None} for r in asset["outputs"].values()))
        self.assertIsNone(plan["assets"][-1]["exact_dependency_closure"])
        l=h.lock()
        self.assertEqual(plan["toolchain"]["stock_rock_transform_sha256"],l["tools/optimize_rock.py"]["sha256"])
        self.assertEqual(plan["toolchain"]["stock_selection_recipe_sha256"],l["tools/fetch_assets.py"]["sha256"])
        self.assertIsNone(plan["toolchain"]["environment_manifest_sha256"])
        self.assertIsNone(plan["toolchain"]["blender"]["official_archive_sha256"])
    def test_secure_file_refusal(self):
        with TemporaryDirectory() as d:
            q=Path(d)
            original=q/"metadata.json";original.write_bytes(b'{"scope":"metadata only"}')
            self.assertEqual(h.read_local(q,"metadata.json"),original.read_bytes())
            hard=q/"hard.json";os.link(original,hard)
            with self.assertRaises(h.Refused):h.read_local(q,"metadata.json")
            hard.unlink()
            sym=q/"alias.json";sym.symlink_to(original)
            with self.assertRaises(OSError):h.read_local(q,"alias.json")
            alias=q/"directory";alias.symlink_to(q,target_is_directory=True)
            with self.assertRaises(h.Refused):h.read_local(alias,"metadata.json")
            child=q/"child";child.mkdir()
            (child/"metadata.json").write_bytes(b"ancestor alias only")
            with self.assertRaises(h.Refused):h.read_local(alias/"child","metadata.json")
            for name in ("../artist.glb","https://example.invalid/a","assets/.git/config","assets/a%2fb"):
                with self.assertRaises(h.Refused):h.read_local(q,name)
            with self.assertRaises(h.Refused):h.read_local(q,"metadata.json",2)
            with self.assertRaises(g.Refused):g.decoded(b'{"a":1,"a":2}')

if __name__=="__main__":unittest.main(verbosity=2)

