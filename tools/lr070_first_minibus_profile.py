#!/usr/bin/env python3
"""Prepare narrowly timestamped #38 files for a disposable cold-start harness.

Only these two known source files are patched in an external output directory.
Requires separately reviewed exact source bytes; never edits a game checkout,
downloads anything, launches Godot, synthesizes a vehicle or changes behavior.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import sys

BASE = "f5a17e69f716eb12f6d90bfa97c8aa8c53fa79e8"
PARK = "game/fleet_parking_stream.gd"
BUS = "game/passenger_minibus.gd"
ART = "game/minibus_art.gd"
MODEL = "game/model.gd"
PINNED = {
    PARK:"d9d357cfa778d40af5d1db61fe2e36b11bca86b500b3e50fa5ef4540babe3dfe",
    BUS:"e81866d67e0861abbdc520596c4a4f81409c2e03f9bff7afcdc7b0a422615f8d",
    ART:"d1b2f5c8e7020767dd1f74806b29de2b6640334ca2a42ea64cbcd47842d76a9d",
    MODEL:"6e1f9fda918e070a8d2e5a662310bc82b5979238ae70bbe7b2c827e1cfa48dc2",
}
MAX_SOURCE_BYTES=32*1024
TARGET="pool_sarband_02"


class ProbeError(ValueError):
    pass


def digest(data:bytes)->str:
    return hashlib.sha256(data).hexdigest()


def insert_once(source:str, anchor:str, replacement:str)->str:
    if source.count(anchor)!=1:
        raise ProbeError(f"unexpected instrumentation anchor: {anchor.splitlines()[0]!r}")
    return source.replace(anchor,replacement,1)


def parking_overlay(source:str)->str:
    patches=[
        (
            "\tvar kind:String=bay.kind\n\tif not _models.has(kind):",
            "\tvar kind:String=bay.kind\n"
            f"\tvar lr_probe:bool=bay.id==\"{TARGET}\"\n"
            "\tvar lr_local_cold:=not _models.has(kind) if lr_probe else false\n"
            "\tvar lr_global_cached:=ResourceLoader.has_cached(spec.model) if lr_probe else false\n"
            "\tvar lr_class_start:=Time.get_ticks_usec() if lr_probe else 0\n"
            "\tif not _models.has(kind):",
        ),
        ("\tvar car:RigidBody3D=_models[kind].new()\n",
         "\tvar lr_class_end:=Time.get_ticks_usec() if lr_probe else 0\n"
         "\tvar car:RigidBody3D=_models[kind].new()\n"
         "\tvar lr_new_end:=Time.get_ticks_usec() if lr_probe else 0\n"),
        ("\tcar.transform=pose\n\tadd_child(car)\n\tif car.get_meta",
         "\tcar.transform=pose\n"
         "\tif lr_probe:car.set_meta(\"lr070_probe_cold\",true)\n"
         "\tvar lr_ready_start:=Time.get_ticks_usec() if lr_probe else 0\n"
         "\tadd_child(car)\n"
         "\tvar lr_ready_end:=Time.get_ticks_usec() if lr_probe else 0\n"
         "\tif car.get_meta"),
        ("\t\tcar.queue_free()\n\t\treturn false\n\tcar.set_meta(\"map_name\",Catalog.title(bay))\n",
         "\t\tcar.queue_free()\n\t\treturn false\n"
         "\tvar lr_save_end:=Time.get_ticks_usec() if lr_probe else 0\n"
         "\tcar.set_meta(\"map_name\",Catalog.title(bay))\n"),
        ("\t_build_peak_usec=maxi(_build_peak_usec,Time.get_ticks_usec()-began)\n\tattached.emit(car)",
         "\tvar lr_end:=Time.get_ticks_usec()\n"
         "\t_build_peak_usec=maxi(_build_peak_usec,lr_end-began)\n"
         "\tif lr_probe:\n"
         "\t\tcar.set_meta(\"lr070_attach_stages\",{\n"
         "\t\t\t\"entry_usec\":lr_class_start-began,\n"
         "\t\t\t\"class_load_usec\":lr_class_end-lr_class_start,\n"
         "\t\t\t\"instance_new_usec\":lr_new_end-lr_class_end,\n"
         "\t\t\t\"configure_usec\":lr_ready_start-lr_new_end,\n"
         "\t\t\t\"add_child_ready_usec\":lr_ready_end-lr_ready_start,\n"
         "\t\t\t\"checkpoint_attach_usec\":lr_save_end-lr_ready_end,\n"
         "\t\t\t\"finalize_usec\":lr_end-lr_save_end,\"total_usec\":lr_end-began,\n"
         "\t\t\t\"class_not_in_local_factory_cache\":lr_local_cold,\n"
         "\t\t\t\"class_present_in_resource_cache\":lr_global_cached})\n"
         "\tattached.emit(car)"),
    ]
    for old,new in patches:
        source=insert_once(source,old,new)
    return source


def minibus_overlay(source:str)->str:
    patches=[
        ("func _ready() -> void:\n\tname = ",
         "func _ready() -> void:\n"
         "\tvar lr_probe:bool=get_meta(\"lr070_probe_cold\",false)\n"
         "\tvar lr_open:=Time.get_ticks_usec() if lr_probe else 0\n\tname = "),
        ("\t_load_art()\n\t_create_audio()\n\tfor visual",
         "\tvar lr_collider_end:=Time.get_ticks_usec() if lr_probe else 0\n"
         "\t_load_art()\n"
         "\tvar lr_art_end:=Time.get_ticks_usec() if lr_probe else 0\n"
         "\t_create_audio()\n"
         "\tvar lr_audio_end:=Time.get_ticks_usec() if lr_probe else 0\n"
         "\tfor visual"),
        ("\treset_controls()\n\nfunc _load_art() -> void:\n",
         "\treset_controls()\n"
         "\tif lr_probe:\n"
         "\t\tvar lr_end:=Time.get_ticks_usec()\n"
         "\t\tset_meta(\"lr070_ready_stages\",{\"rigid_body_colliders_usec\":lr_collider_end-lr_open,\n"
         "\t\t\t\"art_and_attachments_usec\":lr_art_end-lr_collider_end,\n"
         "\t\t\t\"audio_lookup_nodes_usec\":lr_audio_end-lr_art_end,\n"
         "\t\t\t\"shadows_controls_usec\":lr_end-lr_audio_end,\"total_usec\":lr_end-lr_open})\n\n"
         "func _load_art() -> void:\n"
         "\tvar lr_probe:bool=get_meta(\"lr070_probe_cold\",false)\n"
         "\tvar lr_open:=Time.get_ticks_usec() if lr_probe else 0\n"),
        ("\tart = Coach.new().build(self,paint_color)\n\tfor i in 6:",
         "\tart = Coach.new().build(self,paint_color)\n"
         "\tvar lr_geometry_end:=Time.get_ticks_usec() if lr_probe else 0\n"
         "\tfor i in 6:"),
        ("\t_create_lights()\n\tfor light in headlights:",
         "\tvar lr_doors_end:=Time.get_ticks_usec() if lr_probe else 0\n"
         "\t_create_lights()\n\tfor light in headlights:"),
        ("\tinstruments.position = Coach.SHIFT\n\nfunc seat_transform",
         "\tinstruments.position = Coach.SHIFT\n"
         "\tif lr_probe:\n"
         "\t\tvar lr_end:=Time.get_ticks_usec()\n"
         "\t\tset_meta(\"lr070_art_stages\",{\"author_mesh_sections_usec\":lr_geometry_end-lr_open,\n"
         "\t\t\t\"door_branches_and_pivots_usec\":lr_doors_end-lr_geometry_end,\n"
         "\t\t\t\"lights_and_gauges_usec\":lr_end-lr_doors_end,\"total_usec\":lr_end-lr_open})\n\n"
         "func seat_transform"),
    ]
    for old,new in patches:
        source=insert_once(source,old,new)
    return source


def prepare(source:Path,out:Path)->dict:
    src=source.resolve(strict=True)
    dst=out.resolve()
    if out.exists() or out.is_symlink() or dst==src or src in dst.parents:
        raise ProbeError("output must be new and outside the verified source checkout")
    original={}
    for path,sha in PINNED.items():
        file=src/path
        if not file.is_file() or file.is_symlink() or not file.resolve().is_relative_to(src):
            raise ProbeError(f"missing or unsafe pinned source: {path}")
        if file.stat().st_size>MAX_SOURCE_BYTES:
            raise ProbeError(f"oversized pinned source: {path}")
        raw=file.read_bytes()
        if digest(raw)!=sha:
            raise ProbeError(f"source fingerprint mismatch: {path}")
        original[path]=raw.decode("utf-8")
    overlays={
        PARK:parking_overlay(original[PARK]).encode("utf-8"),
        BUS:minibus_overlay(original[BUS]).encode("utf-8"),
    }
    manifest={"stock_commit":BASE,"target_bay":TARGET,
              "source_sha256":PINNED,"overlays_sha256":{k:digest(v) for k,v in overlays.items()},
              "purpose":"temporary passive wall-time timestamps only; no release inputs"}
    dst.mkdir(mode=0o700)
    for path,data in overlays.items():
        target=dst/path
        target.parent.mkdir(exist_ok=True)
        target.write_bytes(data)
    (dst/"probe-manifest.json").write_text(json.dumps(manifest,indent=2,sort_keys=True)+"\n",encoding="utf-8")
    return manifest


def main(argv=None)->int:
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--source",required=True,type=Path,help="unmodified local #38 checkout")
    cli.add_argument("--out",required=True,type=Path,help="brand-new external temporary overlay directory")
    args=cli.parse_args(argv)
    try:
        print(json.dumps(prepare(args.source,args.out),sort_keys=True))
        return 0
    except (ProbeError,OSError,UnicodeError) as err:
        print(f"LR070 passive probe blocked: {err}",file=sys.stderr)
        return 2


if __name__=="__main__":
    sys.exit(main())
