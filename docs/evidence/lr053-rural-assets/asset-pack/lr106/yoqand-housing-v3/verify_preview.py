#!/usr/bin/env python3
"""Exact author replay: standalone offline diagram; never an engine run."""
import ast
import base64
import copy
import hashlib
import json
from pathlib import Path
import re
import struct
import sys
import xml.etree.ElementTree as ET
import zlib

HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
import preview as pv

V2=HERE.parent/"housing-v2"
VIS=HERE.parents[1]/"orom-lr106-housing-v2-peer"
OLD=HERE.parents[1]/"orom-lr106-housing-peer"/"independent-evidence.json"
STOCK=HERE.parents[1]/"orom-lr102-village-candidate/stock"
NODE=HERE.parents[1]/"orom-lr103-stage3-peer/work/engine/scene/main/node.cpp"
SEAM="8ac485ce414f7aa01c738725340abf9be838318b33356a18603e165f713edc28"
EARLIER="4a17b0f2a75af5982d4bd7056869d86f713c1c010b6756bf35ff91aefc32c8bf"
V2_SCRIPT="8ea34327fe16e72e0b517dbf138a5704bf0600bdcf91abf050e18f9b7f598159"
EXPECTED_FILES=frozenset({"README.md",pv.GEOMETRY,pv.LAYOUT,"preview.py","verify_preview.py",
                          "handoff/contract.json","handoff/evidence.json","review/yoqand-preview.svg"})
EXPECTED_STOCK={
    "project.godot":"c90ac9d53b1f0496f0be56d97e7eeec7ee993338",
    "game/main.tscn":"4676d2643b5b667f8dfc82d6882ecb3563c3f86c",
    "game/main.gd":"19cb08a8cc8efce90be8ea46e725f059da5745bc",
    "game/phone_map.gd":"6c72f44c6e3fd3cc9e1b801cfb49e4099ebc913d",
    "game/world_save.gd":"18066e9479863defd7d6a8700a25ba9ec8f45153",
    "game/player.gd":"2d4d9fcf1b2c8595a1089927ac04b037b624cadd",
    "game/settlement.gd":"003078c16e148d8c7c7b2734e6f79cf93f2d4276",
}
EXACT_ENGINE={
    "node.cpp":(NODE,"d723df77185ac685c97fb42f63b90b01f874063f"),
    "node_3d.cpp":(VIS/"work/node_3d.cpp","67cde94a31cd02b699a233cc40a3728036775f66"),
    "soft_body_3d.h":(VIS/"work/soft_body_3d.h","05ea50cfe387d369d290d23507253d9bd23afafa"),
}
Q="{http://www.w3.org/2000/svg}"
SVG_ATTRS={
    "svg":{"viewBox","width","height","role","aria-labelledby"},
    "title":{"id"}, "desc":{"id"},
    "rect":{"x","y","width","height","rx","fill","stroke","opacity"},
    "text":{"x","y","font-family","font-size","font-weight","fill","text-anchor"},
    "image":{"x","y","width","height","href"},
    "polyline":{"points","fill","stroke","stroke-width","stroke-linejoin","stroke-linecap","stroke-dasharray"},
    "polygon":{"points","fill"},
    "circle":{"cx","cy","r","fill","stroke","stroke-width"},
}


def blob(raw):
    return hashlib.sha1(f"blob {len(raw)}\0".encode()+raw).hexdigest()


def official_inputs():
    exact={}
    for name,(path,pin) in EXACT_ENGINE.items():
        data=path.read_bytes()
        pv.require(blob(data)==pin,"wrong historical engine API source "+name)
        exact[name]=data.decode("utf-8")
    for rel,pin in EXPECTED_STOCK.items():
        raw=(STOCK/rel).read_bytes()
        pv.require(blob(raw)==pin and b"lr106_housing" not in raw and b"yoqand_preview" not in raw,
                   "changed/no longer unmatched #90 source "+rel)
    return exact


def _fn(text,anchor):
    a=text.index(anchor)
    end=text.index("\n}",a)
    return text[a:end]


def previous_review():
    engine=official_inputs()
    geometry=pv.parse_json(pv.exact_file(OLD,EARLIER,30_000))
    seam=pv.parse_json(pv.exact_file(VIS/"independent-housing-v2-seam.json",SEAM,30_000))
    old=pv.exact_file(V2/"game/lr106_housing/yoqand_preview.gd",V2_SCRIPT,30_000).decode()
    add=_fn(engine["node.cpp"],"void Node::_add_child_nocheck")
    change=_fn(engine["node_3d.cpp"],"void Node3D::_propagate_visibility_changed()")
    eff=_fn(engine["node_3d.cpp"],"bool Node3D::is_visible_in_tree()")
    collision=engine["soft_body_3d.h"]
    historical={
        "engine_synchronously_emits_detached_child_order_change":
            'p_child->notification(NOTIFICATION_PARENTED);' in add and
            add.index("if (data.tree)") < add.index('emit_signal(SNAME("child_order_changed"))'),
        "engine_synchronously_emits_effective_visibility_change":
            "emit_signal(SceneStringName(visibility_changed))" in change and
            "s = s->data.parent" in eff,
        "engine_actual_SoftBody3D_inherits_MeshInstance3D_with_nonzero_collision":
            "class SoftBody3D : public MeshInstance3D" in collision and
            "uint32_t collision_mask = 1;" in collision and "uint32_t collision_layer = 1;" in collision,
        "superseded_v2_staged_after_same_stack_child_callback":
            'add_child(capsule)\n\t_state = "staged"\n\treturn true' in old,
        "superseded_v2_accepts_after_visible_callback_without_recheck":
            '\tvisible = true\n\tset_process(true)\n\treturn true' in old,
        "superseded_v2_local_visibility_could_admit_hidden_ancestor_map": 
            "not visible or not _valid_mount()" in old and "is_visible_in_tree()" not in old,
        "superseded_v2_process_inheritance_can_starve_held_lease":
            "set_process(true)" in old and "PROCESS_MODE_ALWAYS" not in old,
    }
    pv.require(all(historical.values()) and seam["portable_interleavings"]==256 and
               all(n>0 for n in seam["modeled_events"].values()),"wrong comparator historical findings")
    pv.require(geometry["sat_source_intervals_both_ways"]==5304 and not geometry["real_scene_mounted"],
               "wrong independent geometry-only acceptance")
    return historical,geometry,seam


def enforce_file_set(got):
    pv.require(frozenset(got)==EXPECTED_FILES,"incomplete or unsafe evidence-only file set")


def boundary_source():
    entries=list(HERE.rglob("*"))
    pv.require(all(not p.is_symlink() and (p.is_file() or p.is_dir()) for p in entries),
               "indirect package file or directory")
    enforce_file_set(p.relative_to(HERE).as_posix() for p in entries if p.is_file())
    source=(HERE/"preview.py").read_text()
    tree=ast.parse(source)
    imports={i.name for node in ast.walk(tree) if isinstance(node,ast.Import) for i in node.names}
    imports|={node.module for node in ast.walk(tree) if isinstance(node,ast.ImportFrom)}
    pv.require(imports=={"__future__","array","base64","dataclasses","hashlib","html","json","math",
                         "pathlib","re","struct","zlib"},"offline renderer imported executable/reentrant runtime")
    allowed_write_calls={"write_bytes","write_text","write","rename","replace","unlink","mkdir","rmdir","open"}
    pv.require(not {n.attr for n in ast.walk(tree) if isinstance(n,ast.Attribute)} &
               (allowed_write_calls-{"replace"}),"generator can open/mutate output or stock paths")
    names={node.name for node in ast.walk(tree) if isinstance(node,(ast.FunctionDef,ast.ClassDef))}
    pv.require(not names&{"_process","_notification","_enter_tree","_exit_tree","_ready","Node","ResourceLoader",
                          "map_points","prepare_detached_preview","confirm_mounted_preview","_revoke"},
               "native package interface was resurrected")
    for n in ("PackedScene","add_child(","FileAccess","res://","user://","Godot --","collision_layer =","collision_mask ="):
        pv.require(n not in source,"unexpected runtime path, mount or physics object code "+n)
    contract=pv.parse_json((HERE/"handoff/contract.json").read_bytes())
    pv.require(contract["engine_paths_admitted"]==[] and contract["active_project_paths_delta"]==[]
               and contract["render_importable_by_stage"] is False and contract["native_integration"]=="HOLD"
               and frozenset(contract["exact_publication_evidence_only_paths"])==EXPECTED_FILES,
               "wrong immutable evidence-only allowlist/holder")
    return {
        "offline_static_nodes_only":True,"gdscript_scene_project_or_glb_exports":0,
        "has_engine_process_visibility_lease_or_native_map_interface":False,
        "engine_placement_collider_objects":0,"any_collision_layer_or_mask_written":False,
        "no_godot_or_cached_resource_import":True,
        "actual_project_root_never_read_by_renderer":True,
        "engine_mount_gate_not_reimplemented_or_called":True,
        "native_world_homes_added":0,"save_profiles_read_or_modified":False,
    }


def _glb_source(geo,name):
    for pieces in geo["resources"].values():
        for val in pieces.values():
            if val["mount_name"]==name:
                d=pv.HOUSES if val["source"]=="houses" else pv.THRESHOLD
                return pv.exact_file(d/val["leaf"],val["sha256"],240_000)
    raise ValueError("GLB not in accepted geometry")


def _glb_chunks(raw):
    n=struct.unpack_from("<I",raw,12)[0]
    return json.loads(raw[20:20+n]),raw[28+n:]


def _mut_glb(d,b):
    j=json.dumps(d,ensure_ascii=False,sort_keys=True,separators=(",",":")).encode()
    j+=b" "*(-len(j)%4)
    return struct.pack("<4sII",b"glTF",2,28+len(j)+len(b))+struct.pack("<I4s",len(j),b"JSON")+j+\
           struct.pack("<I4s",len(b),b"BIN\0")+b


def decode_png(px):
    pv.require(len(px)<120_000 and px[:8]==b"\x89PNG\r\n\x1a\n","not bounded static embedded PNG")
    chunks=[]
    offset=8
    while offset<len(px):
        pv.require(offset+12<=len(px),"truncated PNG chunk")
        size,tag=struct.unpack_from(">I4s",px,offset)
        off=offset+8
        pv.require(size<=len(px)-off-4,"PNG overflow")
        contents=px[off:off+size]
        pv.require(zlib.crc32(tag+contents)==struct.unpack_from(">I",px,off+size)[0],"PNG CRC mismatch")
        chunks.append((tag,contents))
        offset=off+size+4
    pv.require([t for t,_ in chunks]==[b"IHDR",b"IDAT",b"IEND"] and not chunks[2][1],
               "only uncompressed-color single PNG, no metadata/animation")
    shape=struct.unpack(">IIBBBBB",chunks[0][1])
    pv.require(shape==(558,310,8,2,0,0,0),"wrong PNG dimensions/type")
    n=(558*3+1)*310
    dec=zlib.decompressobj()
    raw=dec.decompress(chunks[1][1],n+1)
    pv.require(len(raw)==n and not dec.unconsumed_tail and not dec.unused_data and dec.eof,
               "unbounded/truncated PNG data")
    rows=(raw[i:i+558*3+1] for i in range(0,len(raw),558*3+1))
    rgb=[]
    for v in rows:
        pv.require(v[0]==0,"unexpected decoded PNG filter")
        rgb.append(v[1:])
    return pv.digest(b"".join(rgb))


def svg_safe(raw):
    pv.require(len(raw)<280_000 and b"<!" not in raw and b"<?" not in raw and b"\0" not in raw,
               "SVG unsupported markup, processing instruction or external document")
    tree=ET.fromstring(raw)
    pv.require(tree.tag==Q+"svg" and len(tree)>100 and tree.get("viewBox")=="0 0 1280 1504","wrong static plate shape")
    PNGs=[]
    for el in tree.iter():
        pv.require(el.tag.startswith(Q),"foreign SVG namespace")
        tag=el.tag[len(Q):]
        pv.require(tag in SVG_ATTRS and set(el.attrib)<=SVG_ATTRS[tag] and
                   not any("url(" in v.casefold() or "script:" in v.casefold() for v in el.attrib.values()),
                   "SVG callback, external link, style or disallowed graphic")
        pv.require(el==tree or not len(el),"only flat SVG records")
        if tag=="image":
            href=el.get("href","")
            prefix="data:image/png;base64,"
            pv.require(href.startswith(prefix),"SVG only literal embedded PNG")
            PNGs.append(decode_png(base64.b64decode(href[len(prefix):],validate=True)))
        else:
            pv.require("href" not in el.attrib,"external image or SVG pointer")
    pv.require(len(PNGs)==len(set(PNGs))==4,"duplicate/missing independent LOD pixels")
    return PNGs


def negative(rejections,name,test):
    try:
        test()
    except (ValueError,TypeError,ET.ParseError):
        rejections.append(name)
    else:
        raise ValueError("required refusal was accepted: "+name)


def negatives(geo, svg, historical):
    rejects=[]
    source, data=_glb_chunks(_glb_source(geo,"havlii_bogh_near.glb"))
    pv.require(historical["engine_actual_SoftBody3D_inherits_MeshInstance3D_with_nonzero_collision"],
               "not the actual comparator inheritance")
    def check(name,alter):
        j=copy.deepcopy(source)
        alter(j)
        negative(rejects,"glb/"+name,lambda:pv.naked_glb(_mut_glb(j,data)))
    vals=[
        ("actual_SoftBody3D_import_hint",lambda j:j["nodes"][1].update(extras={"godot_class":"SoftBody3D","collision_layer":1,"collision_mask":1})),
        ("mesh_subclass_name_not_static_palette",lambda j:j["nodes"][1].update(name="SoftBody3D")),
        ("script_binding",lambda j:j["nodes"][0].update(script="res://side-effect.gd")),
        ("static_body_physics",lambda j:j["nodes"][0].update(physics={"type":"StaticBody3D","shape":"BoxShape3D"})),
        ("collision_shape_child",lambda j:j["nodes"][0].update(children=[1])),
        ("node_game_signal",lambda j:j["nodes"][0].update(extras={"signals":{"visibility_changed":"approve"}})),
        ("skinned_mesh",lambda j:j.update(skins=[{"joints":[0]}])),
        ("animation",lambda j:j.update(animations=[{"name":"resume"}])),
        ("extensions",lambda j:j.update(extensionsUsed=["GODOT_physics"])),
        ("uri_buffer",lambda j:j["buffers"][0].update(uri="user://save")),
        ("texture_or_external_resource",lambda j:j["materials"][0]["pbrMetallicRoughness"].update(baseColorTexture={"index":0})),
        ("extra_scene",lambda j:j["scenes"].append({"nodes":[0]})),
        ("nonidentity_mounted_transform",lambda j:j["nodes"][0].update(translation=[4,0,0])),
        ("hidden_node_override",lambda j:j["nodes"][0].update(visible=False)),
        ("shader_attribute",lambda j:j["meshes"][0]["primitives"][0]["attributes"].update(TEXCOORD_0=0)),
        ("truncated_vertex_range",lambda j:j["bufferViews"][0].update(byteLength=4)),
        ("nontriangle_primitive",lambda j:j["meshes"][0]["primitives"][0].update(mode=1)),
        ("nonliteral_node_pointer",lambda j:j["scenes"][0].update(nodes=[False,1,2,3])),
        ("nonopaque_geometry",lambda j:j["accessors"][2].update(normalized=False)),
    ]
    for name,alter in vals:
        check(name,alter)
    wrong=bytearray(data)
    struct.pack_into("<I",wrong,0,0x7f800000)
    negative(rejects,"glb/nonfinite_float",lambda:pv.naked_glb(_mut_glb(source,bytes(wrong))))
    wrong=bytearray(data)
    wrong[source["bufferViews"][2]["byteOffset"]+3]=1
    negative(rejects,"glb/nonopaque_alpha_byte",lambda:pv.naked_glb(_mut_glb(source,bytes(wrong))))
    negative(rejects,"glb/truncated_bin",lambda:pv.naked_glb(_mut_glb(source,data)[:-1]))
    negative(rejects,"glb/duplicate_object_key",lambda:pv.parse_json(b'{"node":1,"node":2}'))
    for choice in ("game/main.gd","game/site.tscn","project.godot","game/maps.cfg",
                   "game/lr106_housing/old_preview.pck","old_v2/yoqand_preview.gd","templates/any.glb"):
        negative(rejects,"allowlist/refuse_"+choice,lambda c=choice:enforce_file_set(EXPECTED_FILES|{c}))
    variants={
        "script":svg.replace(b"</svg>",b"<script>accept()</script></svg>"),
        "child_order_changed_callback":svg.replace(b'role="img"',b'role="img" onload="reuse()"'),
        "visibility_changed_callback":svg.replace(b'role="img"',b'role="img" onclick="resume()"'),
        "foreign_widget":svg.replace(b"</svg>",b"<foreignObject>mount</foreignObject></svg>"),
        "namespace_link":svg.replace(b"</svg>",b"<a href='https://example.invalid'>unsafe</a></svg>"),
        "external_raster":re.sub(rb'data:image/png;base64,[^"]+',b"https://example.invalid/untrusted.png",svg,count=1),
        "svg_as_raster":svg.replace(b"data:image/png;base64,",b"data:image/svg+xml;base64,",1),
        "external_paint":svg.replace(b'fill="#14342d"',b'fill="url(https://example.invalid/paint)"',1),
        "doctype":b'<!DOCTYPE svg SYSTEM "https://example.invalid/a">'+svg,
        "asset_pointer":svg.replace(b'role="img"',b'role="img" href="file:///untrusted/example.glb"'),
    }
    for name,b in variants.items():
        pv.require(b!=svg,"dead diagram test mutation")
        negative(rejects,"svg/"+name,lambda v=b:svg_safe(v))
    for command in ("--prepare-detached-preview","--mount-new","--map-pin","--resume-after-child-signal",
                    "--approve-after-visibility-signal","--restore-hidden-ancestor","--poll-paused-lease",
                    "--activate-collision","--continue","--lan-guest","--profile","--stage-assets"):
        negative(rejects,"interface/"+command,lambda v=command:mode([v]))
    pv.require(len(rejects)==len(set(rejects)) and len(rejects)>=49,"too few distinct failure tests")
    return rejects


def mode(args):
    pv.require(type(args) is list and all(type(v) is str for v in args),"only literal static options")
    pv.require(args in ([],["--emit-svg"]),"offline-only: no mount, map, physics, profile, or staging options")
    return "diagram" if args else "receipt"


def receipt(data,details,asset_proof,geo):
    boundary=boundary_source()
    historical,old,seam=previous_review()
    pix=svg_safe(data)
    pv.require(pix==[d[t]["pixel_sha256"] for d in details.values() for t in ("near","far")],
               "PNG bytes not bound to actual z-buffer output")
    negatives_run=negatives(geo,data,historical)
    for key,d in details.items():
        pair=old["plots"][key]["paired_source"]
        pv.require(pair["gate_m"]==d["gate_world_m"],"planned gate differs from exact prior independent gate")
        d["footprint_with_approach_world_xz_m"]=pair["including_proxies_and_plaque_m"]
        d["no_read_actual_saves_analytical_old_pose_in_wall_m"]=old["plots"][key]["old_stock_ground_pose_new_in_wall_counterexample_m"]
        d["prior_authored_future_native_pin_only"]=True
    return {
        "schema":"orom.lr106.yoqand-offline-proxy-render/1",
        "verdict":"OFFLINE_DIAGRAM_ONLY__RUNTIME_PREVIEW_REMOVED__NATIVE_ACTIVATION_AND_EXISTING_SAVE_COMPATIBILITY_HOLD",
        "authorizing_ledger_commit":"7b36ad06126304417e9453978838509971eb0a41",
        "base_head":"b4b69a392ca76e466fcdce5cdce02d6bed38a5a1",
        "base_tree":"c22088d6472efbd1a9651ac522fd330dc6aa524b",
        "unchanged_geometry_sha256":pv.SOURCE,
        "stock_exact_reference_git_blobs":EXPECTED_STOCK,
        "figure_sha256":pv.digest(data),"raster_pixel_proof_png_idat_validated":True,
        "source_assets_identity":asset_proof,"plots":details,"boundary":boundary,
        "prior_review":{"v2_same_stack_seam_sha256":SEAM,"prior_geometry_sha256":EARLIER,
                        "inert_historical_model_interleavings":seam["portable_interleavings"],
                        "carried_not_reclaimed_independent_source_swept_intervals":old["sat_source_intervals_both_ways"],
                        "actual_official_source_observations":historical},
        "negative_checks":len(negatives_run),"negative_cases":negatives_run,
        "engine_started":False,"native_called":False,"import_cache_accessed":False,
        "project_or_data_written":False,"actual_render_context":"offline z-buffered mesh/proxy diagram, not Godot replay",
    }


def main(args):
    try:
        output=mode(args)
    except ValueError as err:
        print(err,file=sys.stderr)
        return 2
    g,layout,faces,asset_proof=pv.inputs()
    image,details=pv.render(g,layout,faces)
    out=receipt(image,details,asset_proof,g)
    if output=="diagram":
        sys.stdout.buffer.write(image)
    else:
        pv.require((HERE/"review/yoqand-preview.svg").read_bytes()==image,"frozen diagram differs from render")
        sys.stdout.write(json.dumps(out,indent=2,ensure_ascii=False,sort_keys=True)+"\n")
    return 0


if __name__=="__main__":
    raise SystemExit(main(sys.argv[1:]))

