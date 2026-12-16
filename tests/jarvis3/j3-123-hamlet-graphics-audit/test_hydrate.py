"""Independent fail-closed tests for exact A1 detached producer hydration."""
from copy import deepcopy
import os
from pathlib import Path
import tempfile
import unittest

import hydrate

REPO=Path(os.environ["OROM_HAMLET_PRODUCER_GIT"])


class ExactA1(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.source,cls.props,cls.packages=hydrate.source_bundle(REPO)

    def make(self,td):
        root=Path(td)/"new"
        result=hydrate.create_fixture(root,self.source,self.props)
        return root,result

    def test_actual_exact_inventory(self):
        self.assertEqual(set(self.source),set(hydrate.A1_SOURCE))
        self.assertEqual(len(self.props),12)
        self.assertEqual(sum(map(len,self.props.values())),209169)
        self.assertEqual({p["alias"] for p in self.packages},{"farm","house","rocks"})

    def test_path_and_hash_bindings(self):
        d=hydrate.strict(hydrate.HERE.joinpath("source-pins.json").read_bytes())["a1"]
        pins=d["files"]
        first=next(iter(pins))
        bad=deepcopy(pins)
        bad[first]["blob"]="0"*40
        with self.assertRaisesRegex(ValueError,"GIT_PATH_BINDINGS_MISMATCH"):
            hydrate.read_pinned(REPO,hydrate.A1_SHA,bad)

    def test_wrong_tree_is_not_materialized(self):
        with self.assertRaisesRegex(ValueError,"TREE_PIN_MISMATCH"):
            hydrate.tree_bind(REPO,hydrate.A1_SHA,"0"*40)

    def test_asset_less_fails_before_engine(self):
        with tempfile.TemporaryDirectory() as d:
            root,_=self.make(d)
            missing="dependencies/rocks/ridgeline_far.gltf"
            (root/missing).unlink()
            with self.assertRaisesRegex(ValueError,"MATERIALIZED_ASSET_MISSING_OR_SYMLINK"):
                hydrate.check_materialized(root,self.source,self.props)

    def test_nothing_written_into_existing_root(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d); check=root/"keep.user"; check.write_text("sentinel")
            with self.assertRaisesRegex(ValueError,"REFUSE_EXISTING_STAGING_PATH"):
                hydrate.create_fixture(root,self.source,self.props)
            self.assertEqual(list(root.iterdir()),[check])

    def test_one_byte_change_refused(self):
        with tempfile.TemporaryDirectory() as d:
            root,_=self.make(d)
            path=root/next(iter(self.props))
            path.write_bytes(path.read_bytes()+b" ")
            with self.assertRaisesRegex(ValueError,"MATERIALIZED_ASSET_CHANGED"):
                hydrate.check_materialized(root,self.source,self.props)

    def test_extra_asset_refused(self):
        with tempfile.TemporaryDirectory() as d:
            root,_=self.make(d)
            (root/"dependencies/extra.gltf").write_text("{}")
            with self.assertRaisesRegex(ValueError,"MATERIALIZED_EXTRA_OR_MISSING_ASSET"):
                hydrate.check_materialized(root,self.source,self.props)

    def test_symlink_payload_cannot_substitute_exact_bytes(self):
        with tempfile.TemporaryDirectory() as d:
            root,_=self.make(d)
            name=next(iter(self.props))
            copied=Path(d)/"dummy-byte-identical"; copied.write_bytes(self.props[name])
            (root/name).unlink()
            (root/name).symlink_to(copied)
            with self.assertRaisesRegex(ValueError,"MATERIALIZED_ASSET_MISSING_OR_SYMLINK"):
                hydrate.check_materialized(root,self.source,self.props)

    def test_symlink_lane_cannot_substitute_exact_bytes(self):
        with tempfile.TemporaryDirectory() as d:
            root,_=self.make(d)
            fake=(root/"dependencies"/"rocks")
            copied=Path(d)/"rocks_byte_identical"; fake.rename(copied)
            fake.symlink_to(copied,target_is_directory=True)
            with self.assertRaisesRegex(ValueError,"MATERIALIZED_ASSET_MISSING_OR_SYMLINK"):
                hydrate.check_materialized(root,self.source,self.props)

    def test_external_gltf_refused(self):
        doc=hydrate.strict(next(iter(self.props.values())))
        doc["buffers"][0]["uri"]="example.gltf"
        with self.assertRaisesRegex(ValueError,"EXTERNAL_GLTF_PAYLOAD"):
            hydrate.validate_gltf(doc)

    def test_glb_resource_drift_refused(self):
        doc=hydrate.strict(next(iter(self.props.values())))
        doc["materials"][0]["alphaMode"]="BLEND"
        with self.assertRaisesRegex(ValueError,"NONOPAQUE_GLTF_ASSET"):
            hydrate.validate_gltf(doc)

    def test_no_images_supported(self):
        doc=hydrate.strict(next(iter(self.props.values())))
        doc["images"]=[{"uri":"imaginary.png"}]
        with self.assertRaisesRegex(ValueError,"UNEXPECTED_GLTF_TEXTURE_OR_FEATURE"):
            hydrate.validate_gltf(doc)

    def test_strict_json_duplicate_and_nan_refused(self):
        for msg,value in (("JSON_DUPLICATE_KEY",b'{"x":1,"x":2}'),("JSON_NONFINITE",b'{"x":NaN}')):
            with self.assertRaisesRegex(ValueError,msg):
                hydrate.strict(value)


if __name__=="__main__":
    unittest.main()
