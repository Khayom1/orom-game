#!/usr/bin/env python3
"""Independent detached checks on generated fixtures and frozen probe evidence."""
import json
from pathlib import Path
import struct
import unittest
import zlib

from fixtures import SIZE, KTX2_ID, atlas, ktx_raw_uint, png
from run import ART_SHA, GODOT_SHA, color_metrics, sha, step_sizes

EVIDENCE = Path(__file__).resolve().parents[1] / "evidence"
SOURCE = Path(__file__).resolve().parent


class FixtureEvidence(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.raw = (EVIDENCE / "native.json").read_bytes()
        cls.native = json.loads(cls.raw)
        cls.rows = cls.native["rows"]
        cls.lane = json.loads((EVIDENCE / "receipt.json").read_bytes())
        cls.gles = json.loads((EVIDENCE / "software-graphics.json").read_bytes())
        cls.bptc = json.loads((EVIDENCE / "desktop-bptc-observed.json").read_bytes())

    def test_source_container_integrity(self):
        for kind in ("opaque", "alpha"):
            raw = atlas(kind)
            self.assertEqual(len(raw), 4 * SIZE * SIZE)
            self.assertEqual(self.native["fixture"]["rgba_source_sha256"][kind], sha(raw))
            p = png(raw)
            self.assertEqual(self.native["fixture"]["png_source_sha256"][kind], sha(p))
            offset, idat = 8, b""
            while offset < len(p):
                length = struct.unpack_from(">I", p, offset)[0]
                body = p[offset + 4:offset + 8 + length]
                self.assertEqual(zlib.crc32(body), struct.unpack_from(">I", p, offset + 8 + length)[0])
                if body[:4] == b"IDAT":
                    idat += body[4:]
                offset += 12 + length
            scan = zlib.decompress(idat)
            stride = 1 + 4 * SIZE
            self.assertEqual(b"".join(scan[i + 1:i + stride] for i in range(0, len(scan), stride)), raw)
            expected = 1 if kind == "opaque" else 256
            self.assertEqual(len(set(raw[3::4])), expected)
        k = ktx_raw_uint(atlas("alpha"))
        self.assertEqual(k[:12], KTX2_ID)
        vk, type_sz, w, h, depth, layers, faces, levels, scheme = struct.unpack_from("<9I", k, 12)
        self.assertEqual((vk, type_sz, w, h, depth, layers, faces, levels, scheme), (41, 1, 128, 128, 0, 0, 1, 1, 0))
        pos, size, raw_size = struct.unpack_from("<3Q", k, 80)
        self.assertEqual((size, raw_size), (65536, 65536))
        self.assertEqual(k[pos:pos + size], atlas("alpha"))
        self.assertEqual(self.rows["ktx2_rgba8_uint"]["container_sha256"], sha(k))

    def test_engine_art_pins_do_not_imply_production_savings(self):
        self.assertEqual(self.lane["native_trace_sha256"], sha(self.raw))
        self.assertEqual(self.lane["godot_sha256"], GODOT_SHA)
        self.assertEqual(self.lane["native_cold_runs"], 2)
        art = self.lane["baseline_art"]
        self.assertEqual(art["sha256"], ART_SHA)
        self.assertEqual((art["model_count"], art["reverified_gltf_role_files"]), (8, 40))
        self.assertEqual((art["image_entries"], art["texture_entries"], art["external_texture_bytes"],
                          art["production_texture_savings_bytes"]), (0, 0, 0, 0))
        self.assertEqual(art["embedded_geometry_buffers_not_textures"], 40)
        self.assertGreater(art["authored_material_slots"], 0)
        self.assertFalse(art["production_texture_settings_changed"])
        self.assertEqual(self.lane["actual_android_a35_device"], "UNTESTED")
        self.assertEqual(self.lane["actual_godot_gpu_renderer"], "UNTESTED_headless_dummy")
        self.assertEqual(self.native["display_driver"], "headless")
        for name, digest in self.lane["source_sha256"].items():
            self.assertEqual(sha((SOURCE / name).read_bytes()), digest)
        self.assertEqual(self.gles["wrapper_source_sha256"], sha((SOURCE / "egl_compare.py").read_bytes()))

    def test_native_formats_geometry_and_exact_payload(self):
        expected = {
            "opaque_etc2": ("ETC2_RGB8", 8, 10936),
            "alpha_etc2": ("ETC2_RGBA8", 16, 21872),
            "opaque_astc": ("ASTC_4x4", 16, 21872),
            "alpha_astc": ("ASTC_4x4", 16, 21872),
            "opaque_desktop_s3tc": ("DXT1_RGB8", 8, 10936),
            "alpha_desktop_s3tc": ("DXT5_RGBA8", 16, 21872),
            "opaque_desktop_bptc": ("BPTC_RGBA", 16, 21872),
            "alpha_desktop_bptc": ("BPTC_RGBA", 16, 21872),
        }
        for key, (fmt, block_unit, b) in expected.items():
            row = self.rows[key]
            self.assertEqual((row["format"], row["compressed"], row["mipmaps_after_base"]), (fmt, True, 7))
            self.assertEqual(row["native_payload_bytes"], b)
            offsets = row["native_mip_offsets_with_end"]
            self.assertEqual([y - x for x, y in zip(offsets, offsets[1:])], step_sizes(SIZE, SIZE, 7, block_unit, 4))
            self.assertEqual(row["container_bytes"], b + 52)
            self.assertEqual(row["rgba_decode_bytes"], 87380)
            self.assertLess(row["native_payload_bytes"], self.rows[row["atlas"] + "_uncompressed"]["native_payload_bytes"])
        for key in ("opaque_lossless", "alpha_lossless", "opaque_uncompressed", "alpha_uncompressed"):
            row = self.rows[key]
            for m in row["mip_fidelity"]:
                self.assertEqual((m["rgb_mae_codepoints"], m["alpha_mae_codepoints"]), (0, 0))
                self.assertIsNone(m["rgb_psnr_db"])  # exactly equal; infinity is not emitted as JSON

    def test_ktx2_rewrap_cannot_change_fidelity(self):
        self.assertTrue(self.native["recognized_ktx2_texture_extension"])
        for p, q in (("ktx2_etc2_rgba8", "alpha_etc2"), ("ktx2_astc_ldr", "alpha_astc")):
            ktx, ctex = self.rows[p], self.rows[q]
            self.assertTrue(ktx["resource_loader_same_native_data"])
            self.assertEqual(ktx["native_payload_sha256"], ctex["native_payload_sha256"])
            self.assertEqual(ktx["rgba_decode_sha256"], ctex["rgba_decode_sha256"])
            self.assertEqual(ktx["native_payload_bytes"], ctex["native_payload_bytes"])
            self.assertGreater(ktx["container_bytes"], ctex["container_bytes"])
        for key in ("reject_ktx2_array", "reject_ktx2_bad_identifier"):
            self.assertTrue(self.rows[key]["empty"])
            self.assertNotEqual(self.rows[key]["native_error"], 0)
        self.assertEqual((self.lane["accepted_native_rows"], self.lane["rejected_native_rows"]), (15, 2))

    def test_variance_is_measured_and_not_normalized_into_pass(self):
        b = self.bptc
        self.assertEqual(b["pin_godot_sha256"], GODOT_SHA)
        self.assertEqual(b["exact_stable_trace_sha256"], sha(self.raw))
        self.assertTrue(b["opaque_bptc_payloads_differ"])
        self.assertTrue(b["same_format_size_mips_in_both"])
        self.assertEqual((b["opaque_bptc_payload_differing_bytes"],
                          b["opaque_bptc_decode_differing_pixels"]), (112, 96))
        a, c = b["opaque_bptc_observed_content"]
        self.assertNotEqual(a["native_payload_sha256"], c["native_payload_sha256"])
        self.assertNotEqual(a["rgba_decode_sha256"], c["rgba_decode_sha256"])
        self.assertNotEqual(a["mip_fidelity"][0]["rgb_mae_codepoints"], c["mip_fidelity"][0]["rgb_mae_codepoints"])
        self.assertEqual((self.lane["cold_exact_core_accept_rows"], self.lane["desktop_bptc_structure_only_rows"]), (13, 2))
        for key in ("opaque_desktop_bptc", "alpha_desktop_bptc"):
            row = self.rows[key]
            self.assertNotIn("native_payload_sha256", row)
            self.assertNotIn("mip_fidelity", row)
            self.assertTrue(row["byte_exact_gate"].startswith("HOLD_"))

    def test_error_metrics_measure_all_pixels_and_alpha_threshold(self):
        m = color_metrics(bytes((255, 0, 8, 127, 1, 2, 3, 128)), bytes((0, 0, 8, 128, 1, 2, 4, 127)))
        self.assertEqual((m["pixels"], m["alpha_128_changed_pixels"], m["source_alpha_ge_128_pixels"]), (2, 2, 1))
        self.assertEqual((m["rgb_max_error_codepoints"], m["alpha_max_error_codepoints"]), (255, 1))
        for key in ("alpha_etc2", "alpha_astc"):
            row = self.rows[key]
            self.assertEqual([m["pixels"] for m in row["mip_fidelity"]], [128**2, 64**2, 32**2, 16**2, 8**2, 4**2, 2**2, 1])
            m = row["mip_fidelity"][0]
            self.assertGreater(m["rgb_mae_codepoints"], 0)
            self.assertGreater(m["alpha_mae_codepoints"], 0)
            self.assertLess(m["alpha_128_changed_pixels"], m["pixels"])
            self.assertGreater(m["rgb_psnr_db"], 10)

    def test_driver_witness_is_separate_software_only(self):
        g = self.gles
        self.assertEqual(g["native_trace_sha256"], sha(self.raw))
        self.assertEqual(g["same_driver_cold_runs"], 2)
        self.assertFalse(g["actual_physical_gpu_measured"])
        self.assertFalse(g["gpu_residency_measured"])
        self.assertEqual(g["status"], "SOFTWARE_GRAPHICS_CONTROL_PASS")
        self.assertIn("llvmpipe", g["graphics_identity"]["gl_renderer"].lower())
        control = g["rows"]["rgba8_reference"]
        self.assertEqual(control["status"], "GLES_READBACK_OK")
        self.assertEqual(control["uploaded_attempt_sha256"], control["rgba8_readback_sha256"])
        reject = g["rows"]["reject_truncated_etc2"]
        self.assertEqual((reject["status"], reject["gl_error"], reject["uploaded_attempt_bytes"]),
                         ("UPLOAD_REJECT", "0x0501", 8191))
        for key in ("opaque_etc2", "alpha_etc2", "opaque_astc", "alpha_astc"):
            row = g["rows"][key]
            compressed_len = 8192 if key == "opaque_etc2" else 16384
            self.assertEqual(row["uploaded_attempt_bytes"], compressed_len)
            if row["status"] == "GLES_READBACK_OK":
                self.assertEqual(row["rgba8_readback_bytes"], 65536)
                self.assertLess(row["driver_vs_godot_cpu"]["rgb_mae_codepoints"], 1)
            else:
                self.assertEqual(row["status"], "UPLOAD_REJECT")
                self.assertNotEqual(row["gl_error"], "0x0000")


if __name__ == "__main__":
    unittest.main()
