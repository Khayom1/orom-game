"""Synthetic package-membership tests; not phone/emulator evidence."""
import io
from pathlib import Path
import sys
import unittest
from zipfile import ZipFile
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
from check_apk import inspect_district_fleet


class TestDistrictPackage(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        files = ['game/yozgand/district_fleet_roster.json', 'assets/yozgand_fleet/art_index.json']
        files += [f'assets/yozgand_fleet/{family}_lod{lod}.orom' for family in ('astra', 'corolla') for lod in (1, 2)]
        cls.files = {'assets/' + f: (ROOT/f).read_bytes() for f in files}
        cls.files.update({
            'assets/game/yozgand/district_main.tscn.remap': b'[remap]\npath="res://.godot/exported/game.scn"\n',
            'assets/.godot/exported/game.scn': b'fixture',
            'assets/addons/webrtc_native/webrtc_native.gdextension': b'fixture',
            'lib/arm64-v8a/libwebrtc_native.android.template_debug.arm64.so': b'fixture',
        })

    def check(self, files):
        with io.BytesIO() as buff:
            with ZipFile(buff, 'w') as write:
                for path, data in files.items():
                    write.writestr(path, data)
            with ZipFile(buff, 'r') as read:
                return inspect_district_fleet(read, 'arm64-v8a', ROOT)

    def test_pair_and_copies(self):
        self.assertEqual(self.check(self.files)['fleet'], {'opel_astra_g': 2, 'toyota_corolla_s_2012': 2})

    def test_missing_or_stale_vehicle_scene_or_extension(self):
        for name in ('assets/assets/yozgand_fleet/corolla_lod2.orom',
                     'assets/.godot/exported/game.scn', 'lib/arm64-v8a/libwebrtc_native.android.template_debug.arm64.so'):
            files = dict(self.files)
            del files[name]
            with self.subTest(name=name), self.assertRaises(ValueError):
                self.check(files)
        files = dict(self.files)
        name = 'assets/assets/yozgand_fleet/astra_lod1.orom'
        files[name] = b'0' + files[name][1:]
        with self.assertRaises(ValueError):
            self.check(files)

    def test_archived_car_does_not_ship_again(self):
        with self.assertRaises(ValueError):
            self.check(dict(self.files, **{'assets/assets/yozgand_fleet/niva.orom': b'old'}))
