#!/usr/bin/env python3
"""Cold-build only new fictional 24-vehicle yard; no old registry, map, or historical raw receipt."""
from __future__ import annotations
from collections import Counter
from hashlib import sha256
from pathlib import Path
import argparse
import json
import shutil
import subprocess
import sys
import tempfile

HERE=Path(__file__).resolve().parent
LANES=HERE.parent/"lanes"
ART_SHA="221e79bcb614a50713a6397302c5c8c8dece62bdecea93dc0b7ff1a3696634e1"
ART_BUILDER_SHA="a01ea7719a7b53483755b259c7bbcea3653466fdaa1769d6c0fcf0cb401cc7fc"
ART_V1_SHA="bc80059408b869bbfa015ce10c9bd19fac52e02aa950419f054cd356b8a62e4f"
MODELS={
 "opel_astra_g":"astra_g_classic2_2007_pl_z16xep_mt5",
 "mercedes_s_class_1999":"s320_w220_065_1999_de_m112_at5",
 "lada_niva_4x4":"niva_21214_2019_ru_mt5_h4",
 "toyota_prado_120":"prado120_lc5_2006_uk_1grfe_at5_h4",
 "vaz_2107":"vaz21074_30_2010_ru_21067_20_mt5",
 "vaz_2110":"vaz21103_2004_ru_2112_mt5",
 "vaz_2106":"vaz2106_1985_su_2106_mt4",
 "daewoo_nexia":"nexia_n100_1996_eu_g15mf_mt5",
}
ART_ROLES=("body_near","body_far","interior_near","wheel_near","wheel_far")
PAINT=("gray","dark_blue","muted_green","white","silver","dark_red","beige","black")
SOURCE_PINS={
 "powertrain/powertrain.gd":"73ba7e849c821fefc4f89669d4c87a5065564df5fc4de2c570cb00311274f066",
 "powertrain/powertrain_input.gd":"37a6238f811e8a010523858e6a432b10af18affd06eea61a549ec92c460d9092",
 "powertrain/powertrain_output.gd":"6bfd2725ff5647b5acceadf0f69ccd6e8340df13bb3e6f9da4a3b905782a49ea",
 "powertrain/powertrain_specs.json":"9369998b28a6bca2a8fb8d2a2fbb7035af93878aa5019e24db34ff866bfcb64f",
 "chassis/chassis_catalog.gd":"fad2e30c558a4c5ba9c8f93bba2b97f21b463feeb156c097504b8db7db79644b",
 "chassis/road_chassis_3d.gd":"f20fa35b986d1af21b9a2465f464e3fda7986d35f90895985d7f319746075bcf",
 "condition/runtime/condition_math.gd":"1ced4934220f567978fb8852525ae4bcc2b2175df946228ef1d1fd5e38bf2380",
 "condition/runtime/exterior_cue.gd":"c6782e4a712a6ae4963d95afefaa221e629a899b30043c9e86d026d195c00d51",
 "condition/runtime/vehicle_condition.gd":"2c5d8a0ad24b3fffb72bdb1f9f1b01ea7b85823f1c42347f43a65bc73ad616e0",
}
STAGE_SOURCES=("stage_visual.gd","stage_vehicle.gd","stage_adapter.gd","driver_demo.gd","driver_demo.tscn","seat_gate.gd","interaction_probe.gd")
PUBLIC_TRIM_SHA="97e19d72b4ccc33bf50477ebb92962bb3819c041a0e75a3a89127d7d17e81032"
REFERENCES={
 "lr127_release_sha":"757eb5434166654449dc61034b00a911a39a969e",
 "lr128_release_sha":"74423f35fd3206495471b92bef25c56729616ec0",
 "previous_source_reference_tree":"3526d7b054fc7a373b76285d54b793f4a68f9497",
 "prior_unshipped_source_rows":21,
 "prior_unshipped_source_artifact_sha256":"7c60ebfbebbcbd53bb7f5b4486405d935f7abe1754bb019766bb2aa9bf342c37",
 "any_old_row_used_as_runtime_input":False,
 "named_condition_profile_source_sha256":"5df59f1771075dac51a6de373ea169184a40e057ccc5f74b75752130c107269f",
}

def digest(b):
    return sha256(b).hexdigest()

def need(ok,why):
    if not ok:
        raise ValueError(why)

def read(path,expected=None):
    need(path.is_file() and not path.is_symlink(),"missing ordinary approved producer file "+str(path))
    raw=path.read_bytes()
    need(0<len(raw)<=8_000_000,"artifact volume "+str(path))
    need(expected is None or digest(raw)==expected,"exact approved producer hash drift "+str(path))
    return raw

def canonical(value):
    return (json.dumps(value,sort_keys=True,indent=2,allow_nan=False,ensure_ascii=True)+"\n").encode()

def registry(palette):
    rows=[]
    for i in range(24):
        model=list(MODELS)[i%8]
        paint=PAINT[(i+i//8)%8]
        rows.append({"instance_id":f"lr127_detached_demo{i+1:02}","fictional_plate":f"OROM-YARD-{i+1:03}",
                     "model_key":model,"trim_id":MODELS[model],"paint":paint,"paint_rgb_hex":palette[paint],
                     "position_xz_m":[(i%8-3.5)*12.0,float(i//8)*25.0],"yaw_rad":0.0,"scope":"synthetic_yard"})
    need(Counter(r["model_key"] for r in rows)==dict.fromkeys(MODELS,3),"exact three fictional examples per model")
    return {"schema":"orom.lr127.public-synthetic-yard/1","scope":"new_fictional_flat_yard",
            "stock_authority":False,"instances":rows}

def stage(out):
    need(not out.exists() and out.parent.is_dir(),"output must not exist and parent must exist")
    files={}
    def add(n,b,role):
        need(n not in files,"duplicate runtime path "+n)
        files[n]=(b,role)
    for src,h in SOURCE_PINS.items():
        role=src.split("/")[0]
        dest="runtime/"+src.replace("condition/runtime/","condition/")
        add(dest,read(LANES/src,h),role)
    add("runtime/condition/trim_profiles.gd",read(HERE/"src/profiles/trim_profiles.gd",PUBLIC_TRIM_SHA),"condition")
    spec=json.loads(files["runtime/powertrain/powertrain_specs.json"][0])
    need({i:r["trim_id"] for i,r in spec["models"].items()}==MODELS,"exact producer trim matches")
    artv1=LANES/"art"
    artv2=LANES/"art_revision"
    vetted=read(artv2/"vehicle-art-manifest.json",ART_SHA)
    read(artv2/"build_revision.py",ART_BUILDER_SHA)
    with tempfile.TemporaryDirectory(prefix=".lr127-public-",dir=out.parent) as t:
        work=Path(t)
        generated=work/"generated"
        cmd=[sys.executable,"-B",str(artv2/"build_revision.py"),"--art-v1",str(artv1),
             "--chassis",str(LANES/"chassis/chassis_catalog.gd"),"--output",str(generated)]
        p=subprocess.run(cmd,cwd=work,capture_output=True,timeout=80)
        need(p.returncode==0,"fresh public art generation: "+p.stderr.decode(errors="replace")[-700:])
        raw=read(generated/"manifest.json",ART_SHA)
        need(raw==vetted,"frozen reviewed art bytes differ")
        art=json.loads(raw)
        need(art["geometry_revision"]=="orom.lr127.vehicle-art/2-swept-opening" and
             art["based_on_v1_manifest_sha256"]==ART_V1_SHA and
             set(art["models"])==set(MODELS) and art["external_textures"]==0 and
             art["no_engines_bays_or_mechanical_internals"] is True,"only revised untextured evidence art")
        add("generated/manifest.json",raw,"art_manifest")
        for model,r in art["models"].items():
            need(set(r["files"])==set(ART_ROLES),"required art roles "+model)
            for role,f in r["files"].items():
                name=f"generated/{model}/{role}.gltf"
                payload=read(generated/model/(role+".gltf"),f["sha256"])
                need(f["bytes"]==len(payload) and f["path"]=="res://"+name,"exact independent role bytes")
                add(name,payload,"art_mesh")
        r=registry(art["palette_hex"])
        add("data/detached_registry.json",canonical(r),"registry")
        for n in STAGE_SOURCES:
            add("runtime/stage/"+n,read(HERE/"src"/n),"adapter" if n=="stage_adapter.gd" else "stage_runtime")
        m={"schema":"orom.lr127.integration-verification/1","scope":"detached_isolated_candidate",
           "edition":"public_synthetic_yard_v2_wheel_openings","stock_authority":False,"device_authority":False,
           "physics_hz":60,"physics_backend":"Jolt Physics","references":REFERENCES,
           "registry_path":"data/detached_registry.json","adapter_path":"runtime/stage/stage_adapter.gd","art_manifest_path":"generated/manifest.json",
           "files":[{"path":n,"role":role,"sha256":digest(payload)} for n,(payload,role) in sorted(files.items())]}
        b=canonical(m)
        candidate=work/"candidate"
        candidate.mkdir()
        for n,(payload,_) in files.items():
            target=candidate/n
            target.parent.mkdir(parents=True,exist_ok=True)
            target.write_bytes(payload)
        (candidate/"integration-manifest.json").write_bytes(b)
        (candidate/"project.godot").write_bytes(read(HERE/"src/project.godot"))
        shutil.move(candidate,out)
    return digest(b),len(files)

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--output",type=Path,required=True)
    a=p.parse_args()
    try:
        h,n=stage(a.output.absolute())
    except (ValueError,OSError,KeyError,subprocess.SubprocessError,TypeError) as ex:
        print("HOLD:",ex,file=sys.stderr)
        raise SystemExit(2) from ex
    print(f"PUBLIC SYNTHETIC STAGE {h}, {n} files; old source rows shipped: 0")
