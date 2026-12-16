"""Offline checks bound to an already staged exact J3-010 project."""
from __future__ import annotations
import hashlib
import importlib.util
import json
import math
import os
from pathlib import Path
import re
import tempfile
import unittest

from reference import PROFILES, SHAPE_NAMES, decode, deformation
from egl_reference import adapted_sources

ROOT=Path(__file__).resolve().parent
PROJECT=Path(os.environ["OROM_WIND_PROJECT"])
SOURCE=Path(os.environ["OROM_WIND_SOURCE"])
spec=importlib.util.spec_from_file_location("prepare", SOURCE/"prepare.py")
pre=importlib.util.module_from_spec(spec)
spec.loader.exec_module(pre)
TICKS=tuple(range(0,240,17))+(60,90,120,180,210,239,240)


class VerifyWind(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.pack=PROJECT/"pack"
        cls.data={n:(cls.pack/n).read_bytes() for n in pre.FILES}
        cls.models={n:decode(cls.pack/(n+".gltf")) for n in SHAPE_NAMES}

    def mutate(self, name, change):
        doc=json.loads(self.data[name])
        change(doc)
        with tempfile.TemporaryDirectory(prefix="wind_asset_negative_") as d:
            p=Path(d)/"changed.gltf"
            p.write_text(json.dumps(doc))
            return decode(p)

    def test_all_exact_source_bytes(self):
        self.assertEqual(len(pre.verify_files(self.data)["files"]),6)

    def test_pin_rejects_changed_bytes(self):
        packed=self.data.copy()
        packed["mountain_juniper_far.gltf"]+=b" "
        with self.assertRaisesRegex(ValueError,"wrong pinned producer blob"):
            pre.verify_files(packed)

    def test_pin_rejects_missing_file(self):
        packed=self.data.copy()
        del packed["manifest.json"]
        with self.assertRaisesRegex(ValueError,"paths do not match"):
            pre.verify_files(packed)

    def test_pin_rejects_extra_file(self):
        with self.assertRaisesRegex(ValueError,"paths do not match"):
            pre.verify_files(self.data | {"foreign.gltf":b""})

    def test_prepare_never_overwrites(self):
        with tempfile.TemporaryDirectory(prefix="wind_existing_") as p:
            path=Path(p)
            marker=path/"user-source.txt";marker.write_text("unchanged")
            with self.assertRaisesRegex(ValueError,"already exists"):
                pre.prepare(path,path)
            self.assertEqual(marker.read_text(),"unchanged")

    def test_buffers_cannot_fetch_http(self):
        with self.assertRaisesRegex(ValueError,"external"):
            self.mutate("alpine_cushion_far.gltf",lambda d:d["buffers"][0].update(uri="https://example.invalid/fake"))

    def test_reject_missing_alpha(self):
        def change(doc):
            a=doc["meshes"][0]["primitives"][0]["attributes"]["COLOR_0"]
            doc["accessors"][a]["type"]="VEC3"
        with self.assertRaisesRegex(ValueError,"f32 vector"):
            self.mutate("alpine_cushion_far.gltf",change)

    def test_reject_injected_stride(self):
        with self.assertRaisesRegex(ValueError,"accessor bounds"):
            self.mutate("alpine_cushion_far.gltf",lambda d:d["bufferViews"][0].update(byteStride=124))

    def test_reject_material_transparency(self):
        with self.assertRaisesRegex(ValueError,"nonopaque"):
            self.mutate("alpine_cushion_far.gltf",lambda d:d["materials"][0].update(alphaMode="BLEND"))

    def test_root_fixed_weight_distribution_and_triangle_budget(self):
        self.assertEqual(sum(len(p)//3 for p in self.models.values()),576)
        for name,rows in self.models.items():
            species=name.rsplit("_",1)[0]
            amp,h,_=PROFILES[species]
            self.assertEqual((min(r[-1] for r in rows),max(r[-1] for r in rows)),(0.0,1.0))
            self.assertTrue(all(abs(r[-1]-r[1]/h)<0.000003 for r in rows))
            for raw in rows:
                if raw[-1]==0.:
                    self.assertEqual(raw[1],0.)
                    for tick in TICKS:
                        self.assertEqual(deformation(raw,tick,species)[0],raw[:3])
                for tick in (0,60,90,120,180,210):
                    out,n=deformation(raw,tick,species)
                    self.assertLessEqual(math.dist(out,raw[:3]),amp+1e-12)
                    self.assertEqual(out[1],raw[1])
                    self.assertAlmostEqual(math.sqrt(sum(x*x for x in n)),1.0,places=12)

    def test_phase_lod_pair_is_equal_at_matched_normalized_height(self):
        for name in PROFILES:
            for w in (0.,0.2,0.6,1.0):
                row=(1.125,w,-0.75,0.8,0.0,0.6,0.25,0.25,0.25,w)
                far=(-2.25,w,0.125,*row[3:])
                for tick in TICKS:
                    near_pos,_=deformation(row,tick,name)
                    far_pos,_=deformation(far,tick,name)
                    for n,p,raw_near,raw_far in zip(near_pos,far_pos,row[:3],far[:3]):
                        self.assertAlmostEqual(n-raw_near,p-raw_far,places=12)
                    self.assertEqual(deformation(row,tick-480,name),deformation(row,tick,name))

    def test_normal_shear_matches_tangent_finite_difference(self):
        for species,(_a,h,_o) in PROFILES.items():
            point=(0.1,h*0.64,-0.3)
            row=(*point,1.,0.,0.,0.,0.,0.,point[1]/h)
            for tick in TICKS:
                out,n = deformation(row,tick,species)
                y2=point[1]+1e-6
                out2,_=deformation((point[0],y2,*row[2:-1],y2/h),tick,species)
                tangent=tuple((b-a)*1e6 for a,b in zip(out,out2))
                self.assertLess(abs(sum(u*v for u,v in zip(tangent,n))),1e-6)

    def test_shader_opaque_mobile_budget_static(self):
        shader=(SOURCE/"sway.gdshader").read_text()
        code=re.sub(r"//[^\n]*","",shader)
        self.assertEqual(code.count("sin("),1)
        self.assertIn("cull_back",code)
        self.assertIn("specular_disabled",code)
        self.assertNotRegex(code,r"\b(ALPHA|TIME|sampler2D|while|for|texture|discard)\b")
        self.assertIn("ALBEDO = COLOR.rgb",code)
        self.assertIn("VERTEX.xz",code)
        self.assertIn("w * w",code)
        self.assertLessEqual(len(shader.encode()),1400)
        self.assertEqual((PROJECT/"sway.gdshader").read_bytes(),(SOURCE/"sway.gdshader").read_bytes())

    def test_gles_translation_copies_actual_function_bodies(self):
        v,f=adapted_sources(SOURCE/"sway.gdshader")
        self.assertIn(b"VERTEX.xz += direction * (sway * w * w);",v)
        self.assertIn(b"NORMAL.y -= shear * dot(direction, NORMAL.xz);",v)
        self.assertIn(b"ALBEDO = COLOR.rgb;",f)
        self.assertNotIn(b"ALPHA = ",f)

    def test_cull_guard_covers_max_horizontal_displacement(self):
        src=(SOURCE/"preview.gd").read_text()
        self.assertIn("plant.extra_cull_margin = Wind.MAX_AMPLITUDE_M + 0.01",src)
        self.assertLessEqual(max(p[0] for p in PROFILES.values()),0.16)

    def test_ordinary_model_import_receipt_sha_is_manifest_bound(self):
        m=pre.verify_files(self.data)
        for n,r in m["files"].items():
            self.assertEqual(r["sha256"],hashlib.sha256((self.pack/n).read_bytes()).hexdigest())


if __name__=="__main__":
    unittest.main()
